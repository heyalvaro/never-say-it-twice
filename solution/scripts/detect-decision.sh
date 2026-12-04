#!/usr/bin/env bash
# UserPromptSubmit hook. Claude decides what is a rule; this hook makes sure it does not miss the moment:
#   - a decision, agreement, prohibition or "until" in the message  -> ask Claude to record it, and remember
#     to check at Stop that it did (or dismissed it)
#   - a correction ("no, in this project we...")                    -> ask Claude to record the lesson
#   - "it is merged / done / no longer needed"                      -> list the rules that may have ended
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
prompt="$(nsit_jget "$input" prompt)"
[ -n "$prompt" ] || exit 0
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
proj="$(nsit_project_dir)"; root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"
p="$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]' | tr '\n' ' ')"

strong='from now on|going forward|moving forward|from here on|de ahora en adelante|a partir de ahora|desde ahora|(we|i|team|they) (have )?(decided|agreed)|let.s (go with|use|stick)|decid(imos|í|i)|acordamos|quedamos en|hemos decidido|(always|never) (use|run|do|edit|touch|commit|push|call|add|write|import)|siempre (usa|usar|haz|corre|ejecuta|pon)|nunca (uses|usar|hagas|corras|toques|edites|commitees)|(don.t|do not|dont|never) (touch|modify|edit|change|use|run|commit|push|call|install|add|import|delete|remove|deploy)|no (toques|modifiques|edites|cambies|uses|corras|instales|borres|hagas)|until (the|it|we|pr|branch|after|[a-z0-9_#-]+ (is|gets|lands|ships|merges))|till (the|it|we|pr|[a-z0-9_#-]+ (is|gets|lands|ships|merges))|hold off|wait (until|till|for)|leave .* alone|hasta que|hasta (el|la|mañana|después)|instead of|rather than|en vez de|en lugar de|prefer(ir|imos|s)? |use [a-z0-9@._/-]+,? not |the rule is|la regla es|our convention|nuestra convención|policy is|make sure (to|you) always|ya te dije|i already told you|stop (using|doing|adding|running)|deja de|no vuelvas a|never again|nunca más|nunca mas'
correct='^(no|nope|wrong|incorrect)[,. !]|that.s (wrong|not (right|how))|actually,? (we|it|in this|this project)|in this (project|repo|codebase) we|aquí (usamos|no)|en este (proyecto|repo) (usamos|no)|eso (está mal|no es así)|está mal|you (keep|always) (doing|forgetting|making)|otra vez (lo mismo|el mismo)|same mistake|mismo error'
ended='(is|was|got|has been|been) (merged|shipped|released|deployed|done|finished|removed)|(merged|shipped|landed) (it|the|that)|no longer (needed|applies|relevant|required)|ya (se )?(fusion|mergeó|merge|terminó|no aplica|no hace falta|salió)|ya está (en main|fusionad|listo)|you can (now )?(touch|edit|use)|ya puedes (tocar|editar|usar)'

cmd="bash \"$root/scripts/save-rule.sh\" --project \"$proj\" --text \"...\" --why \"...\" --who \"...\" --quote \"...\" --scope \"...\" --until \"...\" --avoid \"...\""
msg=""
if printf '%s' "$p" | grep -Eq "$strong"; then
  msg="This message may contain a lasting decision or rule. If it does, record it before you finish (only the flags you need): $cmd
--until: date:YYYY-MM-DD | branch-merged:NAME | file-exists:PATH | file-missing:PATH. --avoid: only for prohibitions, the exact command or a path glob to block. --who: the person who decided, if named.
If it is not a lasting rule, run: bash \"$root/scripts/nsit.sh\" --project \"$proj\" dismiss"
  mkdir -p "$(nsit_state_dir)" && printf '%s' "$prompt" | head -c 300 | nsit_redact > "$(nsit_state_dir)/decision"
elif printf '%s' "$p" | grep -Eq "$correct"; then
  msg="The user is correcting how something works in this project. Once you know the right way, record it as a lesson so the next session does not repeat it: $cmd --source \"correction\""
fi
if printf '%s' "$p" | grep -Eq "$ended" && [ -d "$(nsit_rules_dir)" ]; then
  list="$("$here/nsit.sh" --project "$proj" list 2>/dev/null | grep -v '^No active' | head -n 15)"
  [ -z "$list" ] || msg="${msg:+$msg
}Something may have ended. If one of these rules no longer applies, end it with: bash \"$root/scripts/nsit.sh\" --project \"$proj\" end \"<id>\" \"<reason>\"
$list"
fi
[ -n "$msg" ] || exit 0
nsit_emit_context UserPromptSubmit "$msg"
