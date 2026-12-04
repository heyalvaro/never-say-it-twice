#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
fail() { jq -n --arg c "$1" --arg e "$2" '{tool_name:"Bash",tool_input:{command:$c},error:$e}' | "$S/post-bash-failure.sh"; }
ok() { jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c},tool_response:{}}' | "$S/post-bash-success.sh"; }
n() { ls "$t"/.claude/nsit/*.md 2>/dev/null | wc -l | tr -d ' '; }

# A success with no earlier failure saves nothing.
ok "npm test"; [ "$(n)" = 0 ] || { echo "FAIL spurious rule"; exit 1; }
# Unrelated success does not pair.
fail "pnpm tset" "ERR_PNPM_NO_SCRIPT Missing script"; ok "git status"; [ "$(n)" = 0 ] || { echo "FAIL unrelated paired"; exit 1; }
# Failure then a corrected command: one rule with both commands and the reason.
# The unrelated success dropped the failure, so a later pnpm success pairs with nothing.
ok "pnpm test"; [ "$(n)" = 0 ] || { echo "FAIL stale failure paired"; exit 1; }
fail "pnpm tset" "ERR_PNPM_NO_SCRIPT Missing script"
ok "pnpm test"
[ "$(n)" = 1 ] || { echo "FAIL expected 1 rule, got $(n)"; exit 1; }
f="$(ls "$t"/.claude/nsit/*.md)"
grep -E '^(scope|avoid|text|why):' "$f" | cat -e | sed 's/^/rule: /'
grep -q 'pnpm test' "$f" && grep -q 'pnpm tset' "$f" && grep -q 'Missing script' "$f" || { echo "FAIL rule content"; cat "$f"; exit 1; }
grep -q '^scope: "tool:Bash"' "$f" || { echo "FAIL scope"; cat "$f"; exit 1; }
grep -q '^avoid: "pnpm tset"' "$f" || { echo "FAIL avoid not saved"; echo "--- $f"; cat "$f"; ls -la "$t/.claude/nsit"; exit 1; }
# The lesson is injected on a later Bash call, and the pending file is gone.
c="$(echo '{"tool_name":"Bash","tool_input":{"command":"ls"}}' | "$S/pre-tool-use.sh" | jq -r .hookSpecificOutput.additionalContext)"
case "$c" in *"pnpm test"*) ;; *) echo "FAIL not injected"; exit 1;; esac
[ -z "$(ls -A "$t/.claude/nsit/.pending")" ] || { echo "FAIL pending left"; exit 1; }
# Secrets in the failed command never reach the rule.
tok="abcdefghijklmnop""1234567890"
fail "curl -H 'Authorization: Bearer $tok' https://x" "401"; ok "curl https://x"
grep -rq abcdefghijklmnop "$t/.claude" && { echo "FAIL secret saved"; exit 1; }
# Identical command succeeding later is a flake, not a lesson.
before="$(n)"; fail "make build" "boom"; ok "make build"; [ "$(n)" = "$before" ] || { echo "FAIL flake saved"; exit 1; }
echo "PASS m4_learn"
