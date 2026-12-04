#!/usr/bin/env bash
# Extension: the same command failing 3 times in a row becomes a rule (counter in .claude/nsit/.pending).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
fail() { jq -n --arg c "$1" --arg e "$2" '{tool_name:"Bash",tool_input:{command:$c},error:$e}' | "$S/post-bash-failure.sh"; }
ok() { jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c},tool_response:{}}' | "$S/post-bash-success.sh"; }
n() { ls "$t"/.claude/nsit/*.md 2>/dev/null | wc -l | tr -d ' '; }
die() { echo "FAIL $1"; exit 1; }

# Two failures are not enough.
fail "make deploy" "no rule to make target"; fail "make deploy" "no rule to make target"
[ "$(n)" = 0 ] || die "rule saved too early"
# The third in a row saves one rule that carries the command and the error.
fail "make deploy" "no rule to make target"
[ "$(n)" = 1 ] || die "expected 1 rule, got $(n)"
f="$(ls "$t"/.claude/nsit/*.md)"
grep -q 'make deploy' "$f" && grep -q 'no rule to make target' "$f" && grep -q '^scope: "tool:Bash"' "$f" || { cat "$f"; die "rule content"; }
# It is injected on a later Bash call and never blocks.
c="$(echo '{"tool_name":"Bash","tool_input":{"command":"make deploy"}}' | "$S/pre-tool-use.sh" | jq -r .hookSpecificOutput.additionalContext)"
case "$c" in *"keeps failing"*) ;; *) die "not injected";; esac
rc=0; echo '{"tool_name":"Bash","tool_input":{"command":"make deploy"}}' | "$S/pre-tool-use.sh" >/dev/null 2>&1 || rc=$?
[ "$rc" = 0 ] || die "repeat-fail rule must not block"

# A different failing command in between breaks the streak.
fail "npm run lint" "boom"; fail "npm run lint" "boom"; fail "ls /nope" "missing"; fail "npm run lint" "boom"
[ "$(n)" = 1 ] || die "broken streak counted"
# A success in between breaks it too.
fail "go build" "x"; fail "go build" "x"; ok "git status"; fail "go build" "x"
[ "$(n)" = 1 ] || die "streak survived a success"
# Secrets in the error never reach the rule.
tok="abcdefghijklmnop""1234567890"
for i in 1 2 3; do fail "curl https://x" "401 Bearer $tok"; done
grep -rq abcdefghijklmnop "$t/.claude" && die "secret saved"
echo "PASS ext_repeat_fail"
