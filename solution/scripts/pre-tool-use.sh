#!/usr/bin/env bash
# PreToolUse hook (Edit, Write, MultiEdit, NotebookEdit, Bash, Read):
#   - lets the plugin's own scripts run without a permission prompt,
#   - blocks (deny, with the reason) an action that a rule says to avoid, inside that rule's scope,
#   - otherwise shows the rules that apply to this file or command, once per session.
# Project-wide rules were already given at SessionStart and are not repeated here.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
tool="$(nsit_jget "$input" tool_name)"
path="$(nsit_jget "$input" file_path)"; [ -n "$path" ] || path="$(nsit_jget "$input" notebook_path)"
cmd=""; [ "$tool" = Bash ] && cmd="$(nsit_jget "$input" command)"
sid="$(nsit_jget "$input" session_id | tr -c 'A-Za-z0-9_-' '_')"; [ -n "$sid" ] || sid=none
root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"

# The plugin's own bookkeeping (recording a rule, listing, dismissing) needs no approval, but only when the
# whole command is exactly one call of those scripts. Ending a rule is left to the user's permission prompt,
# so Claude cannot lift a block by itself.
if [ "$tool" = Bash ]; then
  case "$cmd" in
    *$'\n'*|*'&'*|*';'*|*'|'*|*'`'*|*'$('*|*'<'*|*'>'*) ;;
    "bash \"$root/scripts/save-rule.sh\" "*|"bash $root/scripts/save-rule.sh "*|\
    "bash \"$root/scripts/nsit.sh\" "*|"bash $root/scripts/nsit.sh "*)
      case "$cmd" in *" end "*|*" end") ;; *) nsit_emit_decision allow "never-say-it-twice bookkeeping"; exit 0 ;; esac ;;
  esac
fi

# The rule store is changed only through the plugin's scripts.
pdir="$(nsit_project_dir)"
case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    case "$path" in "$pdir/.claude/nsit/"*|.claude/nsit/*)
      nsit_emit_decision deny "The rules in .claude/nsit/ are changed only with the plugin's scripts (save-rule.sh, nsit.sh end), so every change is recorded. Ask the user if a rule is wrong."; exit 0 ;; esac ;;
  Bash)
    case "$cmd" in *.claude/nsit*)
      case "$cmd" in *"$root/scripts/"*) ;; *)
        if printf '%s' "$cmd" | grep -qE '(^|[;&|( ])(rm|mv|cp|tee|truncate|touch|chmod|sed[[:space:]]+-i)( |$)|>'; then
          nsit_emit_decision deny "The rules in .claude/nsit/ are changed only with the plugin's scripts, so every change is recorded. Ask the user if a rule is wrong."; exit 0
        fi ;; esac ;;
    esac ;;
esac

dir="$(nsit_rules_dir)"; st="$(nsit_state_dir)"
[ -d "$dir" ] || exit 0
mkdir -p "$st"
"$here/refresh.sh" --if-older-than 120 >/dev/null 2>&1

seen="$st/seen.$sid"; touch "$seen"
# Paths a Bash command writes, resolved against `cd` (so `cd src && rm legacy/a.js` is about src/legacy).
targets=""; [ "$tool" = Bash ] && targets="$(nsit_bash_write_targets "$cmd" | tr '\n' ' ')"
show=""; changed=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  sc="$(nsit_field scope "$f")"
  nsit_scope_match "$sc" "$tool" "$path" "$cmd $targets" || continue
  av="$(nsit_field avoid "$f")"
  if [ -n "$av" ] && nsit_avoid_match "$av" "$tool" "$path" "$cmd"; then
    v="$(nsit_field violations "$f")"; case "$v" in ''|*[!0-9]*) v=0 ;; esac
    v=$((v+1)); nsit_set_field "$f" violations "$v"
    what="${cmd:-$path}"; nsit_note "$f" "Blocked: $(printf '%s' "$what" | head -c 120 | nsit_redact)"
    reason="Blocked by a project rule: $(nsit_field text "$f")."
    w="$(nsit_field why "$f")"; [ -z "$w" ] || reason="$reason Why: $w."
    reason="$reason Agreed by $(nsit_field who "$f") on $(nsit_field when "$f") ($(nsit_field source "$f")); applies to ${sc:-the whole project}. Blocked $v time(s) so far. Do it another way; if the rule no longer applies, ask the user, then end it with: bash \"$root/scripts/nsit.sh\" end $(nsit_field id "$f")"
    nsit_reindex
    nsit_emit_decision deny "$reason"
    exit 0
  fi
  [ -n "$sc" ] || continue
  id="$(nsit_field id "$f")"
  grep -qxF "$id" "$seen" && continue
  printf '%s\n' "$id" >> "$seen"
  line="- $(nsit_field text "$f")"
  w="$(nsit_field why "$f")"; [ -z "$w" ] || line="$line. Why: $w"
  line="$line. Agreed by $(nsit_field who "$f") on $(nsit_field when "$f"); applies to $sc"
  u="$(nsit_field until "$f")"; [ -z "$u" ] || line="$line; ends: $u"
  show="$show$line"$'\n'
  nsit_set_field "$f" last_hit "$(nsit_today)"
done <<LIST
$(nsit_active_rules)
LIST
[ -n "$show" ] || exit 0
nsit_emit_context PreToolUse "Project rules agreed earlier that apply to ${path:-this command}:
$show"
