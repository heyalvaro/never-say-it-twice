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

# strong: clearly a lasting rule. Claude is asked to record it and Stop checks that it did.
strong='from now on|remember that|keep in mind that|for the record|note that we|recuerda que|acuérdate de que|acuerdate de que|ten en cuenta que|que no se te olvide|no te olvides de que|(we|in this (repo|project) we) (always|never|don.t|do not) [a-z]|nosotros (siempre|nunca) |aquí (siempre|nunca|no) [a-z]|en este (proyecto|repo) (siempre|nunca|no) [a-z]|going forward|moving forward|from here on|de ahora en adelante|a partir de ahora|desde ahora|(we|i|team|they) (have )?(decided|agreed)|let.s (go with|stick with)|decidimos|acordamos|quedamos en|hemos decidido|the rule is|la regla es|our convention|nuestra convención|policy is|ya te dije|i already told you|no vuelvas a|never again|nunca más|nunca mas|(we|i) use [a-z0-9@._/-]+( here| in this (repo|project))?,? (not|instead of) |aquí usamos|en este (proyecto|repo) usamos|(don.t|do not|never|no) (touch|toques|modify|edit|edites) .*(until|till|hasta que)'
# soft: may be a rule. Claude is reminded, nothing is checked at Stop. Questions and "for now" are skipped.
soft='(^|[.,;!] *|please |por favor )(always|never|siempre|nunca) (use|run|do|edit|touch|commit|push|call|add|write|import|deploy|usa|usar|haz|corre|ejecuta|pon|uses|hagas|corras|toques|edites|subas)|siempre (llevan?|deben?|van?|tienen?|usan?) |(must|should|deben?) (always )?(pass|run|be run|correr|pasar) (before|antes)|(don.t|do not|dont) (touch|modify|edit|change|use|run|commit|push|call|install|add|import|delete|remove|deploy)|no (toques|modifiques|edites|cambies|uses|corras|instales|borres)|until (the|it|we|pr|branch|after|[a-z0-9_#-]+ (is|gets|lands|ships|merges))|till (the|it|we|pr|[a-z0-9_#-]+ (is|gets|lands|ships|merges))|hold off|leave .* alone|hasta que|instead of|rather than|en vez de|en lugar de|prefer(imos)? (to )?(use|usar|run)|use [a-z0-9@._/-]+,? not |stop (using|doing|adding|running)|deja de'
correct='^(no|nope|wrong|incorrect)[,. !]|that.s (wrong|not (right|how))|actually,? (we|it|in this|this project)|in this (project|repo|codebase) we|aquí (usamos|no)|en este (proyecto|repo) (usamos|no)|eso (está mal|no es así)|está mal|you (keep|always) (doing|forgetting|making)|otra vez (lo mismo|el mismo)|same mistake|mismo error'
ended='(is|was|got|has been|been) (merged|shipped|released|deployed|done|finished|removed)|(merged|shipped|landed) (it|the|that)|no longer (needed|applies|relevant|required)|ya (se )?(fusion|mergeó|merge|terminó|no aplica|no hace falta|salió)|ya está (en main|fusionad|listo)|you can (now )?(touch|edit|use)|ya puedes (tocar|editar|usar)'

cmd="bash \"$root/scripts/save-rule.sh\" --project '$proj' --text '...' --why '...' --who '...' --quote '...' --scope '...' --until '...' --avoid '...' (values in single quotes)"
msg=""
ask="This message may contain a lasting decision or rule. If it does, record it before you finish (only the flags you need): $cmd
--until: date:YYYY-MM-DD | branch-merged:NAME | file-exists:PATH | file-missing:PATH. --avoid: only for prohibitions, the exact command or a path glob to block. --who: the person who decided, if named."
question=0
case "$p" in *'?'|*'? '|why*|what*|how*|explain*|can\ you*|could\ you*|por\ qué*|porque*|qué*|que\ *|cómo*|como\ *|explica*) question=1 ;; esac
printf '%s' "$p" | grep -Eq '(^| )(yet|first|for now|right now|todavía|todavia|primero|por ahora|aún|aun)( |[,.!]|$)' && question=1
if [ "$question" = 0 ] && printf '%s' "$p" | grep -Eq "$strong"; then
  msg="$ask
If it is not a lasting rule, run: bash \"$root/scripts/nsit.sh\" --project '$proj' dismiss"
  mkdir -p "$(nsit_state_dir)" && printf '%s' "$prompt" | head -c 300 | nsit_redact > "$(nsit_state_dir)/decision"
elif [ "$question" = 0 ] && printf '%s' "$p" | grep -Eq "$soft"; then
  msg="$ask If it is only about this task, ignore this."
elif printf '%s' "$p" | grep -Eq "$correct"; then
  msg="The user is correcting how something works in this project. Once you know the right way, record it as a lesson so the next session does not repeat it: $cmd --source 'correction'"
fi
if printf '%s' "$p" | grep -Eq "$ended" && [ -d "$(nsit_rules_dir)" ]; then
  list="$("$here/nsit.sh" --project "$proj" list 2>/dev/null | grep -v '^No active' | head -n 15)"
  [ -z "$list" ] || msg="${msg:+$msg
}Something may have ended. If one of these rules no longer applies, confirm with the user and end it with: bash \"$root/scripts/nsit.sh\" --project '$proj' end '<id>' '<reason>'
$list"
fi
# Rules for a folder or file the message names come with the message, before Claude starts working there.
if [ -d "$(nsit_rules_dir)" ]; then
  sid="$(nsit_jget "$input" session_id | tr -c 'A-Za-z0-9_-' '_')"; [ -n "$sid" ] || sid=none
  st="$(nsit_state_dir)"; mkdir -p "$st"; seen="$st/seen.$sid"; touch "$seen"
  # path-like words of the message: with a slash or a file extension; a folder also counts as anything in it
  words="$(printf '%s' "$prompt" | tr -s ' \t\r\n,;:()"`'"'"'' '\n' | sed -E 's/[.!?]+$//' | grep -E '/|\.[A-Za-z0-9]{1,5}$' | sed -E 's#^\./##' |
    while IFS= read -r w; do printf '%s\n%s/x\n' "${w%/}" "${w%/}"; done)"
  scoped=""
  if [ -n "$words" ]; then
    while IFS=$'\037' read -r f id status sc av un text why who when src viol; do
      [ -n "$f" ] && [ -n "$sc" ] || continue
      case "$sc" in tool:*) continue ;; esac
      grep -qxF "$id" "$seen" && continue
      nsit_scope_match_w "$sc" Edit "$words" || continue
      printf '%s\n' "$id" >> "$seen"
      line="- $text"; [ -z "$why" ] || line="$line. Why: $why"
      line="$line. Agreed by $who on $when; applies to $sc"; [ -z "$un" ] || line="$line; ends: $un"
      [ -z "$av" ] || line="$line; \`$av\` is blocked"
      scoped="$scoped$line"$'\n'
    done <<LIST
$(nsit_load_rules active)
LIST
  fi
  [ -z "$scoped" ] || msg="${msg:+$msg
}Project rules agreed earlier for the places this message names:
$scoped"
fi
[ -n "$msg" ] || exit 0
nsit_emit_context UserPromptSubmit "$msg"
