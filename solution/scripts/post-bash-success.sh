#!/usr/bin/env bash
# PostToolUse hook (Bash): when a command succeeds after a similar one failed, save the fix as a rule (M4).
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
p="$(nsit_rules_dir)/.pending"
[ -d "$p" ] || exit 0
good="$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null | tr '\r\n' '  ' | sed -E 's/^ +| +$//g' | nsit_redact)"
[ -n "$good" ] || exit 0
# Any success ends every failure streak (a streak = the same command failing in a row).
rm -f "$p"/count.*
[ -f "$p/last" ] || exit 0
# The fix must be the very next successful command and use the same program; anything else drops the failure.
pkey="$(sed -n 1p "$p/last")"; bad="$(sed -n 2p "$p/last")"; err="$(sed -n 3p "$p/last")"
rm -f "$p/last"
[ "$pkey" = "$(nsit_cmd_key "$good")" ] || exit 0
[ "$bad" != "$good" ] || exit 0   # same command now works: it was a flaky failure, not a lesson
why="\`$bad\` failed"; [ -z "$err" ] || why="$why with: $err"
"$here/save-rule.sh" --text "Use \`$good\` instead of \`$bad\`" --why "$why" \
  --source "command failure, later fixed" --who "claude" --scope "tool:Bash" --avoid "$bad" >/dev/null 2>&1
exit 0
