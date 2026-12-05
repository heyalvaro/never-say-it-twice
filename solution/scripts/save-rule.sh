#!/usr/bin/env bash
# Save one rule as .claude/nsit/<id>.md in the project, then rebuild .claude/nsit/INDEX.md.
#
# Usage: save-rule.sh --text "rule in one line" [--why "reason"] [--who NAME] [--quote "their words"]
#          [--source "user message|command failure|correction|..."] [--scope "src/api/**,tool:Bash"]
#          [--until "date:2026-12-20|branch-merged:redesign|file-exists:PATH|file-missing:PATH|text-present:PATH::TEXT"]
#          [--avoid "npm install" | "gen/**"] [--project /abs/path]
#
# Never duplicates: the same rule updates the existing one; a similar or contradictory rule replaces the
# old one (kept as superseded, with the reason). Lines of CLAUDE.md that the new rule repeats or contradicts
# come back as PROPOSAL lines, to replace them instead of adding a contradiction.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"

text="" why="" who="" quote="" source="user message" scope="" until="" avoid=""
while [ $# -gt 0 ]; do
  case "$1" in
    --text) text="${2:-}" ;; --why) why="${2:-}" ;; --who) who="${2:-}" ;; --quote) quote="${2:-}" ;;
    --source) source="${2:-}" ;; --scope) scope="${2:-}" ;; --until) until="${2:-}" ;; --avoid) avoid="${2:-}" ;;
    --project) export NSIT_PROJECT="${2:-}" ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "save-rule: unknown option $1" >&2; exit 64 ;;
  esac
  shift 2 2>/dev/null || { echo "save-rule: missing value for $1" >&2; exit 64; }
done
[ -n "$text" ] || { echo "save-rule: --text is required" >&2; exit 64; }

q() { printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"; }

# One line per field, secrets removed before anything touches the disk.
clean() { printf '%s' "$1" | tr '\r\n\t' '   ' | sed -E 's/  +/ /g; s/^ +| +$//g' | nsit_redact; }
cap() { local v="$1" n="$2"; [ "${#v}" -le "$n" ] && printf '%s' "$v" || printf '%s...' "${v:0:$n}"; }
text="$(cap "$(clean "$text")" 300)"; why="$(cap "$(clean "$why")" 300)"; who="$(cap "$(clean "$who")" 80)"; quote="$(cap "$(clean "$quote")" 300)"
source="$(clean "$source")"; avoid="$(clean "$avoid")"
[ -n "$who" ] || who="user"

if ! until="$(nsit_until_normalize "$until")"; then
  cat >&2 <<'EOF'
save-rule: --until must use one of these forms (or be left empty and the rule ended later with nsit.sh end):
  date:YYYY-MM-DD            e.g. date:2026-12-20
  branch-merged:NAME         e.g. branch-merged:redesign   (ends when work on that branch is merged)
  file-exists:PATH           e.g. file-exists:src/new-checkout/index.ts
  file-missing:PATH          e.g. file-missing:src/legacy
  text-present:PATH::TEXT    e.g. text-present:package.json::"react": "19
EOF
  exit 65
fi
case "$until" in date:*)
  if [[ "${until#date:}" < "$(nsit_today)" ]]; then
    echo "save-rule: --until $until is already in the past. Give a future date, or leave --until out." >&2; exit 65
  fi ;;
esac
scope="$(nsit_scope_normalize "$(clean "$scope")")"
# A scope must be something the plugin can match, or the rule would never show up.
bad_scope=""
IFS=',' read -r -a gs <<<"$scope"
for g in ${gs[@]+"${gs[@]}"}; do
  case "$g" in
    tool:[A-Za-z]*) ;;
    *[\*\?]*) ;;
    *) [ -e "$(nsit_project_dir)/$g" ] || bad_scope="$g" ;;
  esac
done
if [ -n "$bad_scope" ]; then
  echo "save-rule: --scope \"$bad_scope\" matches nothing in this project. Use a folder or file that exists (src/api), a glob (src/payments/**, *.sql) or a tool (tool:Bash)." >&2
  exit 65
fi
if nsit_avoid_is_path "$avoid"; then avoid="$(nsit_scope_normalize "$avoid")"; fi

proj="$(nsit_project_dir)"; dir="$(nsit_rules_dir)"; mkdir -p "$dir/.state"; [ -f "$dir/.state/.gitignore" ] || printf '*\n' > "$dir/.state/.gitignore"
base=""; tip=""
case "$until" in branch-merged:*)
  base="$(git -C "$proj" rev-parse -q --verify HEAD 2>/dev/null)"
  tip="$(nsit_branch_tip "${until#branch-merged:}")" ||
    echo "save-rule: warning: there is no branch \"${until#branch-merged:}\" here (local or origin) yet; the rule ends once it exists and is merged. Check the name." >&2 ;;
esac

# Things the rule cites that exist today: if one disappears later, the rule has gone stale.
refs=""
while IFS= read -r tok; do
  [ -n "$tok" ] || continue
  case "$tok" in
    "npm run "*|"pnpm run "*|"yarn run "*|"bun run "*)
      s="${tok##* }"
      [ -f "$proj/package.json" ] && grep -q "\"$s\"[[:space:]]*:" "$proj/package.json" && refs="${refs:+$refs,}script:$s" ;;
    *[[:space:]]*|http*|*@*) ;;
    */*|*.[A-Za-z]*) [ -e "$proj/${tok#./}" ] && refs="${refs:+$refs,}${tok#./}" ;;
  esac
done <<EOF
$(printf '%s' "$text" | grep -o '`[^`]*`' | tr -d '`')
EOF

# Remember whether the scope matched something today, so "matches nothing any more" means it moved.
scope_seen=no
if [ -n "$scope" ]; then
  IFS=',' read -r -a gs <<<"$scope"
  for g in ${gs[@]+"${gs[@]}"}; do
    case "$g" in tool:*) continue ;; esac
    re="$(nsit_glob_to_regex "$g")"; case "$g" in */\*\*) re="$re|$(nsit_glob_to_regex "${g%/\*\*}")" ;; esac
    if nsit_any_path_matches "$re"; then scope_seen=yes; break; fi
  done
fi

out=""   # what Claude reads back

# Same rule already kept: update it instead of adding a copy (new details win).
while IFS= read -r f; do
  [ -n "$f" ] || continue
  [ "$(nsit_field text "$f")" = "$text" ] || continue
  old="$(nsit_field scope "$f")"
  if [ "$old" != "$scope" ] && [ -n "$old" ] && [ -n "$scope" ]; then
    nsit_set_field "$f" scope "\"$old,$scope\""; nsit_note "$f" "Scope widened to $old,$scope"
  elif [ -z "$scope" ] && [ -n "$old" ]; then
    nsit_set_field "$f" scope '""'; nsit_note "$f" "Scope widened to the whole project"
  fi
  [ -z "$why" ] || [ "$why" = "$(nsit_field why "$f")" ] || nsit_set_field "$f" why "$(q "$why")"
  # A block is never weakened from here (Claude runs this without asking): changing what a rule blocks or
  # when it ends is the user's call, through nsit.sh end and a new rule.
  oav="$(nsit_field avoid "$f")"; oun="$(nsit_field until "$f")"; kept_note=""
  if [ -n "$avoid" ] && [ "$avoid" != "$oav" ]; then
    if [ -z "$oav" ]; then nsit_set_field "$f" avoid "$(q "$avoid")"; nsit_note "$f" "Now blocks: $avoid"
    else kept_note="$kept_note It still blocks \`$oav\`."; fi
  fi
  if [ -n "$until" ] && [ "$until" != "$oun" ]; then
    if [ -z "$oun" ] && [ -z "$oav" ]; then
      nsit_set_field "$f" until "$(q "$until")"; nsit_set_field "$f" until_base "$base"; nsit_set_field "$f" until_tip "$tip"; nsit_note "$f" "Ends: $until"
    else kept_note="$kept_note Its end condition stays ${oun:-open}."; fi
  fi
  [ "${NSIT_KEEP_DECISION:-0}" = 1 ] || rm -f "$dir/.state/decision"
  nsit_reindex
  echo "Already kept: $(basename "$f" .md) (updated, no duplicate added).${kept_note:+$kept_note To change that, ask the user to end the rule (nsit.sh end) and record a new one.}"
  exit 0
done <<EOF
$(nsit_active_rules)
EOF

slug="$(printf '%s' "$text" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '-' | tr -s '-' | sed -E 's/^-|-$//g' | cut -c1-40 | sed -E 's/-$//')"
id="$(date -u +%Y%m%d%H%M%S)-${slug:-rule}"
n=1; b="$id"; while [ -e "$dir/$id.md" ]; do n=$((n+1)); id="$b-$n"; done

# A similar or contradictory active rule that applies in the same place is replaced, not kept beside it.
while IFS= read -r f; do
  [ -n "$f" ] || continue
  osc="$(nsit_field scope "$f")"
  # Same place, or a project-wide rule replacing a narrower one; never a narrow rule replacing a wide one.
  [ "$osc" = "$scope" ] || [ -z "$scope" ] || continue
  ot="$(nsit_field text "$f")"
  rel="$(nsit_relation "$text" "$ot")"
  [ "$rel" != "none" ] || continue
  oav="$(nsit_field avoid "$f")"; oun="$(nsit_field until "$f")"
  # A rule that blocks something is never retired from here: a contradiction, or a restatement that would
  # block something else, is shown to the user instead.
  if [ "$rel" = related ] || { [ -n "$oav" ] && { [ "$rel" = contradicts ] || { [ -n "$avoid" ] && [ "$avoid" != "$oav" ]; }; }; }; then
    out="${out}POSSIBLE CONFLICT with $(nsit_field id "$f"): \"$ot\". Both are kept; ask the user whether the new rule replaces it (if so, they end the old one: nsit.sh end $(nsit_field id "$f"))."$'\n'
    continue
  fi
  # The same rule in other words keeps the old one's place, end condition and block unless given new ones.
  if [ "$rel" = similar ]; then
    if [ -z "$scope" ] && [ -n "$osc" ]; then scope="$osc"; scope_seen="$(nsit_field scope_seen "$f")"; fi
    if [ -z "$avoid" ] && [ -n "$oav" ]; then avoid="$oav"; fi
    if [ -z "$until" ] && [ -n "$oun" ]; then until="$oun"; base="$(nsit_field until_base "$f")"; tip="$(nsit_field until_tip "$f")"; fi
  fi
  nsit_set_field "$f" superseded_by "$id"
  nsit_set_status "$f" superseded "Replaced by $id ($rel newer instruction: \"$text\")."
  out="${out}Replaced older rule ($rel): \"$ot\""$'\n'
done <<EOF
$(nsit_active_rules)
EOF

# CLAUDE.md lines that repeat or contradict the new rule: propose replacing them (one source of truth).
for md in "$proj/CLAUDE.md" "$proj/.claude/CLAUDE.md" "$proj/CLAUDE.local.md"; do
  [ -f "$md" ] || continue
  ln=0; fence=0
  while IFS= read -r line || [ -n "$line" ]; do
    ln=$((ln+1))
    case "$line" in *'```'*) fence=$((1-fence)); continue ;; esac
    [ "$fence" = 0 ] || continue
    l="$(printf '%s' "$line" | sed -E 's/^[[:space:]]*([-*+]|[0-9]+\.)[[:space:]]+//')"
    [ "${#l}" -ge 8 ] || continue
    case "$l" in \#*|\<*|\|*) continue ;; esac
    rel="$(nsit_relation "$text" "$l")"
    case "$rel" in similar|contradicts) ;; *) continue ;; esac
    out="${out}PROPOSAL: ${md#"$proj"/} line $ln $( [ "$rel" = similar ] && echo repeats || echo contradicts ) the new rule. Replace \"$l\" with \"$text\" so there is one instruction, not two."$'\n'
  done < "$md"
done

where="${scope:-the whole project}"; ends="${until:-no end condition (end it with nsit.sh end when it no longer applies)}"
{
  echo "---"
  echo "id: $id"
  echo "text: $(q "$text")"
  echo "why: $(q "$why")"
  echo "who: $(q "$who")"
  echo "when: $(nsit_today)"
  echo "source: $(q "$source")"
  echo "quote: $(q "$quote")"
  echo "scope: $(q "$scope")"
  echo "until: $(q "$until")"
  echo "until_base: $base"
  echo "until_tip: $tip"
  echo "avoid: $(q "$avoid")"
  echo "refs: $(q "$refs")"
  echo "scope_seen: $scope_seen"
  echo "status: active"
  echo "violations: 0"
  echo "---"
  echo "$text"
  echo
  echo "- Why: ${why:-not given}"
  echo "- Said by: $who, on $(nsit_today), from: $source${quote:+. Original words: \"$quote\"}"
  echo "- Applies to: $where"
  echo "- Ends: $ends"
  [ -z "$avoid" ] || echo "- Enforced: \`$avoid\` is blocked while this rule is active"
} > "$dir/$id.md"

[ "${NSIT_KEEP_DECISION:-0}" = 1 ] || rm -f "$dir/.state/decision"
nsit_reindex
printf 'Saved rule %s: %s\n  applies to: %s\n  ends: %s\n%s' "$id" "$text" "$where" "${until:-no end condition}" "${avoid:+  blocks: $avoid
}"
[ -z "$out" ] || printf '%s' "$out"
exit 0
