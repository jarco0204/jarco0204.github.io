#!/usr/bin/env bash
# Pre-push check for this PUBLIC repo. Run it before every push: ./scripts/prepush.sh
# Exit 0 = safe to push. Any finding exits non-zero.
#
# What it checks:
#   1. gitleaks over the whole git history (values are redacted).
#   2. Every commit's author and committer email is a GitHub no-reply address.
#   3. Generic private patterns (below) and the patterns in .prepush-patterns.local,
#      in the tracked files, in the git history, and in a fresh build of dist/.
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
# scan_tree <patterns>: tracked files, except this script (it holds the generic patterns).
scan_tree() {
  git ls-files -z -- . ':!scripts/prepush.sh' \
    | xargs -0 -r grep -I -H -n -s -E -f "$1" | cut -d: -f1,2 || true
}

# scan_history <patterns>: how many added or removed lines in any commit match.
# Counts only, so a past leak that was later deleted is still caught.
scan_history() {
  git log --all -p --format= -- . ':!scripts/prepush.sh' | grep -c -E -f "$1" || true
}

check_patterns() { # <label> <patterns file>
  local label=$1 pats=$2 hits n
  [ -s "$pats" ] || return 0
  echo "== $label: tracked files"
  hits=$(scan_tree "$pats")
  if [ -n "$hits" ]; then
    printf '%s\n' "$hits" >&2
    fail "$label pattern found in tracked files (file:line above)"
  fi
  echo "== $label: git history"
  n=$(scan_history "$pats")
  if [ "$n" -gt 0 ]; then
    fail "$label pattern found on $n line(s) in git history. Find it: git log -p -G '<pattern>'"
  fi
}

check_patterns "generic" "$generic"
check_patterns "local" "$local_p"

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

if [ "$failed" -ne 0 ]; then
  echo "NOT SAFE TO PUSH" >&2
  exit 1
fi
echo "OK: safe to push"
