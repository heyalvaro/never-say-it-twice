#!/usr/bin/env bash
# Manage the rules kept by never-say-it-twice.
#   nsit.sh list [--all]              active and stale rules (--all: also retired ones)
#   nsit.sh end <id|words> [reason]   end an active or stale rule now (the user decides; asks permission)
#   nsit.sh dismiss                   the last message was not a lasting rule: nothing to record
#   nsit.sh index                     rebuild .claude/nsit/INDEX.md
# Options: --project /abs/path
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
args=()
while [ $# -gt 0 ]; do
  case "$1" in --project) export NSIT_PROJECT="${2:-}"; shift 2 ;; *) args+=("$1"); shift ;; esac
done
set -- "${args[@]+"${args[@]}"}"
dir="$(nsit_rules_dir)"
cmd="${1:-list}"; shift 2>/dev/null || true

case "$cmd" in
  list)
    found=0; want=live; [ "${1:-}" = --all ] && want=all
    while IFS=$'\037' read -r f id status sc av un text why who when src viol; do
      [ -n "$f" ] || continue; found=1
      tag=""; [ "$status" = active ] || tag=" ($status)"
      printf '%s%s  %s  [applies to: %s] [ends: %s]%s\n' "$id" "$tag" "$text" "${sc:-whole project}" "${un:-never}" "${av:+ [blocks: $av]}"
    done <<EOF
$(nsit_load_rules "$want")
EOF
    [ "$found" = 1 ] || echo "No active rules." ;;
  end)
    key="${1:-}"; reason="${2:-the user said it no longer applies}"
    [ -n "$key" ] || { echo "nsit end: give a rule id or words from the rule" >&2; exit 64; }
    lc="$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')"
    # Exactly one rule: an exact id, or the only active rule whose text contains the words.
    match=""; cands=""; nm=0
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      id="$(nsit_field id "$f")"; t="$(nsit_field text "$f")"
      if [ "$id" = "$key" ]; then match="$f"; nm=1; cands=""; break; fi
      case "$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')" in *"$lc"*) match="$f"; nm=$((nm+1)); cands="$cands  $id  $t"$'\n' ;; esac
    done <<LIST
$(nsit_rule_files | while IFS= read -r x; do case "$(nsit_field status "$x")" in active|stale) printf '%s\n' "$x" ;; esac; done)
LIST
    if [ "$nm" = 0 ]; then echo "No active rule matches \"$key\". Run: nsit.sh list" >&2; exit 1; fi
    if [ "$nm" -gt 1 ]; then printf 'More than one active rule matches "%s". Give the id of one:\n%s' "$key" "$cands" >&2; exit 1; fi
    nsit_set_status "$match" ended "$(printf '%s' "$reason" | nsit_redact)"
    echo "Ended: $(nsit_field id "$match")  $(nsit_field text "$match")"
    nsit_reindex ;;
  dismiss) rm -f "$dir/.state/decision"; echo "OK, nothing recorded." ;;
  index) nsit_reindex; echo "$dir/INDEX.md" ;;
  *) sed -n '2,7p' "$0"; exit 64 ;;
esac
