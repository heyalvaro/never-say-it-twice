#!/usr/bin/env bash
# PostToolUseFailure hook (Bash): remember the failed command until a similar one succeeds (M4).
# Pending failures live in .claude/nsit/.pending/ (not *.md, so they are never recalled as rules).
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null | tr '\r\n' '  ' | sed -E 's/^ +| +$//g' | nsit_redact)"
err="$(printf '%s' "$input" | jq -r '.error // .tool_response.stderr // ""' 2>/dev/null | head -n 1 | cut -c1-200 | nsit_redact)"
[ -n "$cmd" ] || exit 0
key="$(nsit_cmd_key "$cmd")"; [ -n "$key" ] || exit 0
p="$(nsit_rules_dir)/.pending"; mkdir -p "$p"
printf '%s\n%s\n%s\n' "$key" "$cmd" "$err" > "$p/last"   # only the latest failure is kept

# Extension: the same command failing NSIT_REPEAT_FAILS times (default 3) in a row becomes a rule.
# Counter file: .pending/count.<cksum of the command>; line 1 = count, line 2 = command.
limit="${NSIT_REPEAT_FAILS:-3}"; case "$limit" in ''|*[!0-9]*) limit=3 ;; esac
sum="$(printf '%s' "$cmd" | cksum | awk '{print $1}')"
n=0; [ ! -f "$p/count.$sum" ] || n="$(sed -n 1p "$p/count.$sum")"
case "$n" in ''|*[!0-9]*) n=0 ;; esac
n=$((n+1))
for c in "$p"/count.*; do [ -f "$c" ] && [ "$c" != "$p/count.$sum" ] && rm -f "$c"; done   # another command failed: streak broken
if [ "$n" -ge "$limit" ]; then
  rm -f "$p/count.$sum"
  why="\`$cmd\` failed $n times in a row"; [ -z "$err" ] || why="$why, last error: $err"
  "$here/save-rule.sh" --text "\`$cmd\` keeps failing: find the cause before running it again" --why "$why" \
    --source "repeated command failure" --who "claude" --scope "tool:Bash" >/dev/null 2>&1
else
  printf '%s\n%s\n' "$n" "$cmd" > "$p/count.$sum"
fi
exit 0
