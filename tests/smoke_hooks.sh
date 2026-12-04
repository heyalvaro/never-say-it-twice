#!/usr/bin/env bash
# Feed every hook the JSON shape Claude Code sends (session_id, cwd, hook_event_name, ...) and check stdout is valid JSON.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; unset CLAUDE_PROJECT_DIR; cd "$t"; mkdir -p src; touch src/a.js
base='"session_id":"s1","transcript_path":"/tmp/t.jsonl","cwd":"'$t'"'
# hooks.json is valid and every script it names exists and is executable.
jq -e . "$root/solution/hooks/hooks.json" >/dev/null
for s in $(jq -r '.. | .command? // empty' "$root/solution/hooks/hooks.json" | sed 's|.*/scripts/||'); do
  [ -x "$S/$s" ] || { echo "FAIL hooks.json names missing/non-executable $s"; exit 1; }
done
valid() { [ -z "$1" ] || echo "$1" | jq -e '.hookSpecificOutput.hookEventName' >/dev/null || { echo "FAIL $2: invalid JSON: $1"; exit 1; }; }
o="$(echo "{$base,\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":\"de ahora en adelante no toques src hasta el viernes porque x\"}" | "$S/detect-decision.sh")"
[ -n "$o" ] || { echo "FAIL decision not detected"; exit 1; }; valid "$o" prompt
CLAUDE_PLUGIN_ROOT="$root/solution" "$S/save-rule.sh" --text "SMOKE keep src small" --why w --scope "src/**" >/dev/null
o="$(echo "{$base,\"hook_event_name\":\"SessionStart\",\"source\":\"startup\"}" | "$S/session-recall.sh")"
[ -n "$o" ] || { echo "FAIL session empty"; exit 1; }; valid "$o" session
o="$(echo "{$base,\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$t/src/a.js\",\"old_string\":\"a\",\"new_string\":\"b\"}}" | "$S/pre-tool-use.sh")"
case "$o" in *SMOKE*) ;; *) echo "FAIL pretool did not inject"; exit 1;; esac; valid "$o" pretool
echo "{$base,\"hook_event_name\":\"PostToolUseFailure\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm tset\"},\"error\":\"Command exited with non-zero status code 1\"}" | "$S/post-bash-failure.sh"
echo "{$base,\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm test\"},\"tool_response\":{\"stdout\":\"ok\"}}" | "$S/post-bash-success.sh"
grep -rq 'npm test' "$t/.claude/nsit" || { echo "FAIL M4 rule not saved via real-shaped input"; exit 1; }
echo "PASS smoke_hooks"
