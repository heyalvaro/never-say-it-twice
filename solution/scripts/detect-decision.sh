#!/usr/bin/env bash
# UserPromptSubmit hook: if the prompt states a lasting decision, ask Claude to record it.
set -uo pipefail
input="$(cat)"
prompt="$(printf '%s' "$input" | jq -r '.prompt // ""' 2>/dev/null)"
[ -n "$prompt" ] || exit 0
p="$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]')"

pat='de ahora en adelante|a partir de ahora|desde ahora|no vuelvas a|nunca más|nunca mas|siempre (usa|haz|corre|ejecuta)|no (toques|modifiques|edites|cambies) .+ hasta|ya te dije|from now on|going forward|never again|always (use|run|do)|do not (touch|modify|edit|change) .+ until|don.t (touch|modify|edit|change) .+ until|stop (using|doing)|i already told you|until (the|it|we)'
printf '%s' "$p" | grep -Eq "$pat" || exit 0

root="${CLAUDE_PLUGIN_ROOT:-solution}"
msg="The user just stated a lasting decision. Before continuing, use the record-rule skill to save it: run \"$root/scripts/save-rule.sh\" with --text (one-line rule), --why (the reason, if given), --scope (path globs, empty = whole project) and --until (end condition, if any). Never include secrets. If it is not really a lasting rule, ignore this."
jq -n --arg m "$msg" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$m}}'
