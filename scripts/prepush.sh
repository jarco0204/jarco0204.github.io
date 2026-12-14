#!/usr/bin/env bash
# Pre-push check for this PUBLIC repo. Run it before every push: ./scripts/prepush.sh
# Exit 0 = safe to push. Any finding exits non-zero.
#
# What it checks:
#   1. gitleaks over the whole git history (values are redacted).
#   2. Every commit's author and committer email is a GitHub no-reply address.
#   3. Generic private patterns (below) and the patterns in .prepush-patterns.local,
#      in the tracked files, in the git history, and in a fresh build of dist/.
#      The local patterns are also run over this script; the generic ones skip it
#      (it contains them). Commit messages, tag messages and branch and tag names are
#      scanned too: they are public as well.
#   4. Images (tracked files and dist/) carry no GPS location in their metadata.
#      Needs exiftool; without it the push is refused, not skipped.
#
# It stops first if tracked files have uncommitted changes (the scans read the working
# copy, not the commits being pushed) or if a pattern file is not a valid regex (grep would
# otherwise fail quietly and the check would pass without checking anything).
#
# Private values (hostnames and the like) must NEVER be written in this file: it is public.
# They go in .prepush-patterns.local, which is git-ignored: one extended regex per line,
# blank lines and lines starting with # are skipped.
#
# Findings print as file:line only, never the matching text.

set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

LOCAL_PATTERNS=.prepush-patterns.local
failed=0
fail() { echo "FAIL: $*" >&2; failed=1; }

# The scans and the build read the working copy, so it must match the commits. Untracked
# files count too (gitignored ones do not): a new file under scripts/ or .githooks/ must
# not run unreviewed.
if [ -n "$(git status --porcelain)" ]; then
  echo "FAIL: the working tree has uncommitted or untracked files. Commit, stash or remove them first." >&2
  exit 1
fi

generic=$(mktemp)
local_p=$(mktemp)
buildlog=$(mktemp)
trap 'rm -f "$generic" "$local_p" "$buildlog"' EXIT

# Generic patterns (extended regex), one per line. Not secret, so fine to publish.
cat > "$generic" <<'EOF'
ts\.net
(^|[^0-9.])100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.[0-9]{1,3}\.[0-9]{1,3}
(^|[^0-9.])10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}($|[^0-9])
(^|[^0-9.])172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}
(^|[^0-9.])192\.168\.[0-9]{1,3}\.[0-9]{1,3}
[Ff][Dd]7[Aa]:115[Cc]:[Aa]1[Ee]0
/home/
-----BEGIN [A-Z ]*PRIVATE KEY-----
EOF

# --- the local patterns file must exist and hold at least one pattern ------------------
if [ ! -f "$LOCAL_PATTERNS" ]; then
  echo "FAIL: $LOCAL_PATTERNS is missing. Create it with your private patterns" >&2
  echo "      (hostnames, tailnet name, ...), one regex per line. It is git-ignored." >&2
  exit 1
fi
grep -v -E '^[[:space:]]*(#|$)' "$LOCAL_PATTERNS" > "$local_p" || true
if [ ! -s "$local_p" ]; then
  fail "$LOCAL_PATTERNS has no patterns (only comments or blank lines)"
fi

# A pattern that does not compile makes grep exit 2, which the scans below would swallow.
# Test both files once here, against /dev/null: 1 = valid (no match), 2 = invalid.
for pair in "built-in:$generic" "$LOCAL_PATTERNS:$local_p"; do
  rc=0
  grep -E -q -f "${pair#*:}" /dev/null 2> /dev/null || rc=$?
  [ "$rc" -eq 1 ] || { echo "FAIL: ${pair%%:*} has a pattern that is not a valid regex" >&2; exit 1; }
done

# exiftool is not on PATH in a non-login shell (a hook started by an editor, say), so look in
# its known location too. If it is missing the push is refused: the image check must not be
# skipped quietly.
exiftool_bin=$(command -v exiftool || true)
if [ -z "$exiftool_bin" ] && [ -x /usr/bin/vendor_perl/exiftool ]; then
  exiftool_bin=/usr/bin/vendor_perl/exiftool
fi
if [ -z "$exiftool_bin" ]; then
  echo "FAIL: exiftool is not installed (needed to check images for GPS data)" >&2
  exit 1
fi

# --- 1. gitleaks -----------------------------------------------------------------------
echo "== gitleaks: whole history"
command -v gitleaks > /dev/null || { echo "FAIL: gitleaks is not installed" >&2; exit 1; }
gitleaks git --redact --no-banner . || fail "gitleaks found something (values are redacted)"

# --- 2. commit emails ------------------------------------------------------------------
# Counts only: the emails themselves are not printed. To see them: git log --format='%h %ae %ce'
echo "== commit emails"
bad=$(git log --all --format='%ae%n%ce' | sort -u \
  | grep -v -E '(@users\.noreply\.github\.com|^noreply@github\.com)$' || true)
if [ -n "$bad" ]; then
  fail "$(printf '%s\n' "$bad" | wc -l) distinct author/committer email(s) are not GitHub no-reply addresses"
fi

# --- 3. pattern scans ------------------------------------------------------------------
# The generic patterns skip this script (it contains them). The local ones do not: a
# private value typed into this script must be caught.
# scan_tree <patterns> <skip-self 1|0>: tracked files.
scan_tree() {
  local spec=(.)
  if [ "$2" = 1 ]; then spec+=(':!scripts/prepush.sh'); fi
  git ls-files -z -- "${spec[@]}" \
    | xargs -0 -r grep -I -H -n -s -E -f "$1" | cut -d: -f1,2 || true
}

# scan_history <patterns> <skip-self 1|0>: how many added or removed lines in any commit
# match. Counts only, so a past leak that was later deleted is still caught.
scan_history() {
  local spec=(.)
  if [ "$2" = 1 ]; then spec+=(':!scripts/prepush.sh'); fi
  git log --all -p --format= -- "${spec[@]}" | grep -c -E -f "$1" || true
}

# scan_messages <patterns>: how many lines match in commit messages (all refs), tag
# messages, and branch and tag names. Counts only. The diffs above never see these.
scan_messages() {
  {
    git log --all --format='%B'
    git for-each-ref refs/tags --format='%(contents)'
    git for-each-ref --format='%(refname)'
  } | grep -c -E -f "$1" || true
}

check_patterns() { # <label> <patterns file> <skip-self 1|0>
  local label=$1 pats=$2 skip=$3 hits n m
  [ -s "$pats" ] || return 0
  echo "== $label: tracked files"
  hits=$(scan_tree "$pats" "$skip")
  if [ -n "$hits" ]; then
    printf '%s\n' "$hits" >&2
    fail "$label pattern found in tracked files (file:line above)"
  fi
  echo "== $label: git history"
  n=$(scan_history "$pats" "$skip")
  if [ "$n" -gt 0 ]; then
    fail "$label pattern found on $n line(s) in git history. Find it: git log -p -G '<pattern>'"
  fi
  echo "== $label: commit and tag messages, ref names"
  m=$(scan_messages "$pats")
  if [ "$m" -gt 0 ]; then
    fail "$label pattern found on $m line(s) in commit or tag messages or ref names. Find it: git log --all --grep='<pattern>'"
  fi
}

check_patterns "generic" "$generic" 1
check_patterns "local" "$local_p" 0

# --- 4. a fresh build of dist/ ----------------------------------------------------------
echo "== build"
npm run build > "$buildlog" 2>&1 || { cat "$buildlog" >&2; fail "the build failed"; }
if [ -d dist ]; then
  for pair in "generic:$generic" "local:$local_p"; do
    label=${pair%%:*}
    pats=${pair#*:}
    [ -s "$pats" ] || continue
    echo "== $label: dist/"
    hits=$(grep -r -I -H -n -s -E -f "$pats" dist | cut -d: -f1,2 || true)
    if [ -n "$hits" ]; then
      printf '%s\n' "$hits" >&2
      fail "$label pattern found in dist/ (file:line above)"
    fi
  done
else
  fail "dist/ does not exist after the build"
fi

# --- 5. images: GPS location in the metadata ----------------------------------------------
# Phone photos carry GPS coordinates. exiftool prints one line per image, with "-" for a
# missing tag, and awk sorts each file into one of three groups. Only file names are ever
# printed, never the coordinates or the warning text.
#   GPS: has a latitude or longitude.
#   BAD: exiftool does not recognise it as one of the expected image types (a text file named
#        .jpg shows up as TXT), or reported a warning or error (a truncated file). Such a
#        file could hide GPS data from the check, so it fails instead of passing as clean.
# An exit status other than 0 (e.g. file not found) is a failure too: a filter such as -if
# would treat an unreadable file as clean.
IMAGE_EXTS=(jpg jpeg png webp heic heif tif tiff gif avif)
EXIF_FORMAT=$'$Directory/$FileName\t$FileType\t$Warning\t$Error\t$GPSLatitude\t$GPSLongitude'
EXIF_CLASSIFY='
  $2 !~ /^(JPEG|PNG|WEBP|HEIC|HEIF|TIFF|GIF|AVIF)$/ || $3 != "-" || $4 != "-" { print "BAD\t" $1; next }
  $5 != "-" || $6 != "-" { print "GPS\t" $1 }'

# check_images <label>: image paths on stdin, one per line.
check_images() {
  local label=$1 list out sorted names rc=0
  list=$(cat)
  if [ -z "$list" ]; then
    echo "== images in $label: none"
    return 0
  fi
  echo "== images in $label: GPS metadata"
  out=$(printf '%s\n' "$list" | "$exiftool_bin" -q -f -p "$EXIF_FORMAT" -@ -) || rc=$?
  if [ "$rc" -ne 0 ]; then
    fail "exiftool could not read every image in $label"
    return 0
  fi
  sorted=$(printf '%s\n' "$out" | awk -F'\t' "$EXIF_CLASSIFY")
  names=$(printf '%s\n' "$sorted" | awk -F'\t' '$1 == "BAD" { print $2 }')
  if [ -n "$names" ]; then
    printf '%s\n' "$names" >&2
    fail "image(s) in $label could not be checked: not a recognised image type, or damaged (file names above)"
  fi
  names=$(printf '%s\n' "$sorted" | awk -F'\t' '$1 == "GPS" { print $2 }')
  if [ -n "$names" ]; then
    printf '%s\n' "$names" >&2
    fail "image(s) in $label carry GPS location data (file names above). Strip it: magick in.jpg -strip out.jpg"
  fi
}

# Process substitution (not a pipe), so fail() still sets $failed in this shell.
pathspecs=()
find_args=()
for e in "${IMAGE_EXTS[@]}"; do
  pathspecs+=(":(icase)*.$e")
  find_args+=(-o -iname "*.$e")
done
check_images "tracked files" < <(git -c core.quotePath=false ls-files -- "${pathspecs[@]}")
if [ -d dist ]; then
  check_images "dist/" < <(find dist -type f \( "${find_args[@]:1}" \))
fi

if [ "$failed" -ne 0 ]; then
  echo "NOT SAFE TO PUSH" >&2
  exit 1
fi
echo "OK: safe to push"
