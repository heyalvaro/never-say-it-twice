#!/usr/bin/env bash
# PreToolUse hook (Edit, Write, MultiEdit, NotebookEdit, Bash, Read):
#   - lets the plugin's own scripts run without a permission prompt (except ending a rule),
#   - keeps the rule store from being changed around those scripts,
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
pdir="$(nsit_project_dir)"; export NSIT_PROJ="$pdir"
# Where the Bash command runs, relative to the project ("" at the root): relative paths start there.
NSIT_CWD_REL=""
case "$cwd" in "$pdir"/*) NSIT_CWD_REL="${cwd#"$pdir"/}" ;; esac
export NSIT_CWD_REL
case "$path" in ''|/*) ;; *) path="${NSIT_CWD_REL:+$NSIT_CWD_REL/}$path" ;; esac

# The plugin's own bookkeeping (recording a rule, listing, dismissing) needs no approval, but only when the
# whole command is exactly one call of those scripts, with plain quoted arguments. Ending a rule is left to
# the user's permission prompt, so Claude cannot lift a block by itself.
own_call() {
  local c="$1" rest sub
  case "$c" in *$'\n'*|*$'\r'*) return 1 ;; esac
  for s in save-rule nsit; do
    for pre in "bash \"$root/scripts/$s.sh\" " "bash '$root/scripts/$s.sh' " "bash $root/scripts/$s.sh "; do
      case "$c" in "$pre"*) rest="${c#"$pre"}"; break 2 ;; esac
    done
  done
  [ -n "${rest+x}" ] || return 1
  # Single-quoted text is inert; double-quoted text is inert when it has no $, backtick or backslash.
  rest="$(printf '%s' "$rest" | sed -e "s/'[^']*'/Q/g" -e 's/"[^"$`\\]*"/Q/g')"
  case "$rest" in *[\'\"\;\&\|\<\>\`\$\(\)\\]*) return 1 ;; esac
  if [ "$s" = nsit ]; then
    sub="$(printf '%s' "$rest" | sed -E 's/--project +[^ ]+ *//' | awk '{print $1}')"
    case "$sub" in list|dismiss|index) ;; *) return 1 ;; esac
  fi
  return 0
}
if [ "$tool" = Bash ] && own_call "$cmd"; then nsit_emit_decision allow "never-say-it-twice bookkeeping"; exit 0; fi

# Paths a Bash command writes, resolved against its cwd and any `cd` (so `cd src && rm legacy/a.js` is about
# src/legacy/a.js).
targets=""
[ "$tool" = Bash ] && targets="$(nsit_bash_write_targets "$cmd" "$NSIT_CWD_REL" | while IFS= read -r w; do nsit_rel_path "$w"; echo; done)"
export NSIT_TARGETS="$targets"

# The rule store is changed only through the plugin's scripts. Reading it is fine.
store_msg="The rules in .claude/nsit/ are changed only with the plugin's scripts, so every change is recorded. Tell the user what you wanted to change; to end a rule they run nsit.sh end."
case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    case "$(nsit_rel_path "$path")" in .claude/nsit|.claude/nsit/*) nsit_emit_decision deny "$store_msg"; exit 0 ;; esac ;;
  Bash)
    if printf '%s\n' "$targets" | grep -qE '^\.claude(/nsit(/|$)|/?$)'; then nsit_emit_decision deny "$store_msg"; exit 0; fi ;;
esac

dir="$(nsit_rules_dir)"; st="$(nsit_state_dir)"
[ -d "$dir" ] || exit 0
mkdir -p "$st"
"$here/refresh.sh" --if-older-than 120 >/dev/null 2>&1

seen="$st/seen.$sid"; touch "$seen"
words="$(nsit_words_of "$path" "$cmd")"$'\n'"$targets"
prog=""; [ "$tool" = Bash ] && prog="$(nsit_cmd_key "$cmd")"
show=""
while IFS=$'\037' read -r f id status sc av un text why who when src viol; do
  [ -n "$f" ] || continue
  [ -n "$sc$av" ] || continue                      # project-wide, nothing to block: given at session start
  nsit_scope_match_w "$sc" "$tool" "$words" || continue
  if [ -n "$av" ] && nsit_avoid_match "$av" "$tool" "$path" "$cmd"; then
    case "$viol" in ''|*[!0-9]*) viol=0 ;; esac
    viol=$((viol+1)); nsit_set_field "$f" violations "$viol"
    what="${cmd:-$path}"; nsit_note "$f" "Blocked: $(printf '%s' "$what" | head -c 120 | nsit_redact)"
    reason="Blocked by a project rule: $text."
    [ -z "$why" ] || reason="$reason Why: $why."
    reason="$reason Agreed by $who on $when ($src); applies to ${sc:-the whole project}${un:+; ends: $un}. Blocked $viol time(s) so far. Do not work around this block (no other tool, script or path to the same result). Tell the user what you needed; only they can end the rule, with: bash \"$root/scripts/nsit.sh\" --project \"$pdir\" end $id"
    nsit_reindex
    nsit_emit_decision deny "$reason"
    exit 0
  fi
  [ -n "$sc" ] || continue
  grep -qxF "$id" "$seen" && continue
  # A lesson about one command is shown when that command runs, not on every first Bash call.
  case "$sc" in tool:*)
    if [ -n "$prog" ] && printf '%s' "$text" | grep -q '`'; then
      printf '%s' "$text" | grep -o '`[^`]*`' | tr -d '`' | awk '{print $1}' | grep -qxF -- "$prog" || continue
    fi ;;
  esac
  printf '%s\n' "$id" >> "$seen"
  line="- $text"
  [ -z "$why" ] || line="$line. Why: $why"
  line="$line. Agreed by $who on $when; applies to $sc"
  [ -z "$un" ] || line="$line; ends: $un"
  show="$show$line"$'\n'
done <<LIST
$(nsit_load_rules active)
LIST
[ -n "$show" ] || exit 0
# Text a PreToolUse hook adds reaches Claude only after the tool has run, too late for a change. So before
# the first change in a place with rules, the change is refused once, with the rules as the reason; Claude
# reads them and tries again (they are marked as shown, so the retry goes through). Reads only get context.
change=0
case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit) change=1 ;;
  Bash) [ -n "${targets//[[:space:]]/}" ] && change=1 ;;
esac
if [ "$change" = 1 ]; then
  nsit_emit_decision deny "Not an error: before your first change here this session, read the project rules agreed for this place. Follow them, then make the change again (it will go through):
$show"
  exit 0
fi
nsit_emit_context PreToolUse "Project rules agreed earlier that apply to ${path:-this command}:
$show"
