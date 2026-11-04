#!/usr/bin/env bash
# Rejects commit messages containing skip-ci markers (PLAN 2.1 #7: never use them in this demo).
# Usage: as a commit-msg hook (receives the message file path), or:
#   scripts/check-commit-msg.sh <file>        # check a message file
#   git log -1 --format=%B | scripts/check-commit-msg.sh -   # check stdin
set -euo pipefail

src="${1:-.git/COMMIT_EDITMSG}"
if [ "$src" = "-" ]; then msg="$(cat)"; else msg="$(cat "$src")"; fi

if printf '%s' "$msg" | grep -Eiq '\[(skip ci|ci skip)\]|\[skip-ci\]|\[ci-skip\]'; then
  echo "check-commit-msg: commit message contains a skip-ci marker; not allowed in this repo." >&2
  exit 1
fi
