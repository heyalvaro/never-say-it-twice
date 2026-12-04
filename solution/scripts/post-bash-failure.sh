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
exit 0
