#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"
cd "$t"; git init -q -b main; git config user.email a@b.c; git config user.name t
echo hi > a.txt; git add .; git -c commit.gpgsign=false commit -qm init
git branch merged-b; git checkout -q -b open-b; echo x > b.txt; git add .; git -c commit.gpgsign=false commit -qm more; git checkout -q main
echo "const flag = FEATURE_X" > code.js
mk() { "$S/save-rule.sh" --text "$1" --why w --until "$2"; }
st() { sed -n 's/^status: //p' "$1"; }
check() { # name cond expected
  f="$(mk "rule $1" "$2")"; "$S/evaluate-until.sh"
  [ "$(st "$f")" = "$3" ] || { echo "FAIL $1 ($2): got $(st "$f"), want $3"; exit 1; }
}
check date-past      "date:2000-01-01" expired
check date-future    "date:2999-01-01" active
check date-bad       "date:soon" active
check branch-merged  "branch-merged:merged-b" expired
check branch-open    "branch-merged:open-b" active
check branch-missing "branch-merged:nope" active
check file-exists-y  "file-exists:a.txt" expired
check file-exists-n  "file-exists:zzz.txt" active
check file-missing-y "file-missing:zzz.txt" expired
check file-missing-n "file-missing:a.txt" active
check text-y         "text-present:code.js::FEATURE_X" expired
check text-n         "text-present:code.js::NOT_THERE" active
check unknown-form   "whenever:ever" active
# Expired rules are not recalled at session start.
f="$(mk "recall check" "file-exists:a.txt")"
c="$("$S/session-recall.sh" || true)"
case "$c" in *"recall check"*) echo "FAIL expired rule recalled"; exit 1;; esac
# PreToolUse hook refreshes too and never blocks.
f="$(mk "pre tool" "file-exists:a.txt")"; "$S/pre-tool-use.sh" </dev/null >/dev/null; [ "$(st "$f")" = expired ] || { echo "FAIL pre-tool"; exit 1; }
jq -e '.hooks.PreToolUse' "$root/solution/hooks/hooks.json" >/dev/null
echo "PASS m2_until"
