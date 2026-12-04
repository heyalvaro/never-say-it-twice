#!/usr/bin/env bash
# PreToolUse hook (Edit|Write|Bash): refresh rule statuses, then inject the active rules whose
# scope matches this tool call (M3). Never blocks (M6 adds blocking).
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
dir="$(nsit_rules_dir)"
[ -d "$dir" ] || exit 0

"$here/evaluate-until.sh" >/dev/null 2>&1
"$here/detect-stale.sh" >/dev/null 2>&1

tool="$(printf '%s' "$input" | jq -r '.tool_name // ""' 2>/dev/null)"
path="$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)"
cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)"

out=""
for f in "$dir"/*.md; do
  [ -f "$f" ] || continue
  [ "$(nsit_field status "$f")" = "active" ] || continue
  nsit_scope_match "$(nsit_field scope "$f")" "$tool" "$path" "$cmd" || continue
  # M6: repeating what the rule says to avoid. Violations 0 and 1 only remind; at 2 the action is blocked.
  av="$(nsit_field avoid "$f")"
  if nsit_avoid_match "$av" "$tool" "$path" "$cmd"; then
    v="$(nsit_field violations "$f")"; case "$v" in ''|*[!0-9]*) v=0 ;; esac
    if [ "$v" -ge 2 ]; then
      echo "Blocked by project rule: $(nsit_field text "$f") (broken $v times already; why: $(nsit_field why "$f"))" >&2
      exit 2
    fi
    nv="$(nsit_bump_violations "$f")"
    out="${out}- REMINDER $nv/2, repeating this will be blocked: $(nsit_field text "$f")"$'\n'
    continue
  fi
  line="- $(nsit_field text "$f")"
  w="$(nsit_field why "$f")"; [ -z "$w" ] || line="$line (why: $w)"
  out="$out$line"$'\n'
done
[ -n "$out" ] || exit 0
jq -n --arg c "Project rules that apply to this action:"$'\n'"$out" \
  '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
