#!/usr/bin/env bash
# Re-check every active rule: end it when its `until` condition is met, mark it stale when something it
# cites (a path, a package.json script, its folder scope) no longer exists. Each change is written into
# the rule's own history and queued as a notice for the next SessionStart. Silent, never fails the caller.
# Usage: refresh.sh [--if-older-than SECONDS]
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
dir="$(nsit_rules_dir)"; st="$(nsit_state_dir)"; proj="$(nsit_project_dir)"
[ -d "$dir" ] || exit 0
mkdir -p "$st"
now="$(date +%s)"
if [ "${1:-}" = "--if-older-than" ]; then
  last="$(cat "$st/refreshed" 2>/dev/null || echo 0)"; case "$last" in ''|*[!0-9]*) last=0 ;; esac
  [ $((now - last)) -ge "${2:-120}" ] || exit 0
fi
printf '%s' "$now" > "$st/refreshed"

renamed_to() {  # best guess of where a path went, from git history
  git -C "$proj" log -M --diff-filter=R --name-status --format= -n 200 2>/dev/null |
    awk -v p="$1" '$1 ~ /^R/ && ($2 == p || index($2, p "/") == 1) { sub("^" p, "", $2); print $3; exit }'
}
changed=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  status="$(nsit_field status "$f")"
  case "$status" in active|stale) ;; *) continue ;; esac
  t="$(nsit_field text "$f")"
  u="$(nsit_field until "$f")"
  case "$u" in branch-merged:*)   # remember the branch tip, so a deleted branch still resolves
    tip="$(nsit_branch_tip "${u#branch-merged:}" "$(nsit_field until_tip "$f")")" && [ "$tip" != "$(nsit_field until_tip "$f")" ] && nsit_set_field "$f" until_tip "$tip" ;;
  esac
  if [ -n "$u" ] && nsit_until_met "$u" "$(nsit_field until_base "$f")" "$(nsit_field until_tip "$f")"; then
    nsit_set_status "$f" expired "End condition met: $u."
    echo "Rule ended on its own ($u): $t" >> "$st/notices"; changed=1; continue
  fi
  why_stale=""
  refs="$(nsit_field refs "$f")"
  if [ -n "$refs" ]; then
    IFS=',' read -r -a rs <<<"$refs"
    for r in ${rs[@]+"${rs[@]}"}; do
      case "$r" in
        script:*) [ -f "$proj/package.json" ] && grep -q "\"${r#script:}\"[[:space:]]*:" "$proj/package.json" || { why_stale="package.json no longer has the script \`${r#script:}\`"; break; } ;;
        *) [ -e "$proj/$r" ] || { nt="$(renamed_to "$r")"; why_stale="\`$r\` no longer exists${nt:+ (it seems to have moved to \`$nt\`)}"; break; } ;;
      esac
    done
  fi
  if [ -z "$why_stale" ] && [ "$(nsit_field scope_seen "$f")" = yes ]; then
    sc="$(nsit_field scope "$f")"; any=0; matched=0
    IFS=',' read -r -a gs <<<"$sc"
    for g in ${gs[@]+"${gs[@]}"}; do
      case "$g" in tool:*|\**) continue ;; esac
      any=1
      re="$(nsit_glob_to_regex "$g")"
      case "$g" in */\*\*) re="$re|$(nsit_glob_to_regex "${g%/\*\*}")" ;; esac
      if nsit_any_path_matches "$re"; then matched=1; break; fi
    done
    if [ "$any" = 1 ] && [ "$matched" = 0 ]; then nt="$(renamed_to "${sc%%/\**}")"; why_stale="nothing matches its scope \`$sc\` any more${nt:+ (the folder seems to have moved to \`$nt\`)}"; fi
  fi
  if [ -n "$why_stale" ] && [ "$status" = active ]; then
    nsit_set_status "$f" stale "Stale: $why_stale. Update or end it."
    echo "Rule is stale, $why_stale: $t (id $(nsit_field id "$f")). Ask the user whether to update or end it." >> "$st/notices"; changed=1
  elif [ -z "$why_stale" ] && [ "$status" = stale ]; then
    # What it cites is back (a branch switch, a restored folder): the rule applies again.
    nsit_set_status "$f" active "What it cites exists again; active again."
    echo "Rule applies again (what it cites is back): $t" >> "$st/notices"; changed=1
  fi
done <<LIST
$(nsit_rule_files)
LIST
[ "$changed" = 0 ] || nsit_reindex
exit 0
