---
title: Two command-line tools for my second brain
description: Searching my notes offline with Python, and keeping their links healthy with JavaScript.
date: 2026-12-25
draft: false
---

I keep my notes on computer science, math and machine learning in Markdown, linked to each
other. As they grew I had two problems: finding things, and keeping the links healthy. I
built a command-line tool for each, working with AI agents and reviewing the code.

## Finding things: vault-rag (Python)

vault-rag searches my notes by meaning, fully offline, using local models through Ollama.
It has three main commands:

- `index` builds the search index.
- `search` finds the notes closest to a question.
- `eval` measures how often the right note comes back.

`eval` matters most to me. It turns a change into a number, so I don't have to guess
whether search got better.

## Keeping them healthy: lint and graph health (JavaScript)

`npm run lint` checks the Markdown with markdownlint, with rules adjusted to how Obsidian
notes are written.

`npm run graph:health` reads the links between notes and reports:

- broken links, separating likely typos from notes I haven't written yet
- orphan notes with no links in or out
- cycles or gaps in the subject hierarchy

It fails only on real problems, so it's ready to gate a commit or a CI run. Today I run it
by hand.

## Why command lines

CLIs are the gold standard for reusability and automation. Designing one that fits the use case, and orchestrates commands and workflows, is powerful, and sometimes more of an art than a science.
