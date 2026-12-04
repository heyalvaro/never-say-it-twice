#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"
[ -z "$("$root/solution/scripts/session-recall.sh")" ] || { echo "FAIL expected empty"; exit 1; }
"$root/solution/scripts/save-rule.sh" --text "Use pnpm, not npm" --why "npm lockfile breaks CI" --scope "**/package.json" >/dev/null
f="$("$root/solution/scripts/save-rule.sh" --text "Old rule" --why "x")"
source "$root/solution/scripts/lib.sh"; nsit_set_status "$f" expired
out="$("$root/solution/scripts/session-recall.sh")"
echo "$out" | jq -e '.hookSpecificOutput.hookEventName=="SessionStart"' >/dev/null
c="$(echo "$out" | jq -r '.hookSpecificOutput.additionalContext')"
case "$c" in *"Use pnpm, not npm (why: npm lockfile breaks CI) [scope: **/package.json]"*) ;; *) echo "FAIL missing rule: $c"; exit 1;; esac
case "$c" in *"Old rule"*) echo "FAIL expired rule shown"; exit 1;; esac
jq -e '.hooks.UserPromptSubmit and .hooks.SessionStart' "$root/solution/hooks/hooks.json" >/dev/null
echo "PASS m1_recall"
