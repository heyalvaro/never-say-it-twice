#!/usr/bin/env bash
# Mark active rules as stale when they cite things that no longer exist:
#   - a `backticked/path` in the rule text that is missing from the project
#   - a `npm|pnpm|yarn|bun run NAME` whose script NAME is not in package.json
#   - a scope glob that matches no file (only when the scope names a concrete directory or file)
# Silent, never fails the caller.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
dir="$(nsit_rules_dir)"; proj="$(nsit_project_dir)"
[ -d "$dir" ] || exit 0

is_stale() {
  local f="$1" text scope tok s
  text="$(nsit_field text "$f")"; scope="$(nsit_field scope "$f")"
  while IFS= read -r tok; do
    [ -n "$tok" ] || continue
    case "$tok" in
      "npm run "*|"pnpm run "*|"yarn run "*|"bun run "*)
        s="${tok##* }"
        [ -f "$proj/package.json" ] || return 0
        jq -e --arg s "$s" '.scripts[$s]' "$proj/package.json" >/dev/null 2>&1 || return 0 ;;
      *[[:space:]]*|*[\*\?\[]*) ;;
      */*|*.[A-Za-z]*)
        case "$tok" in http*|*@*) continue ;; esac
        [ -e "$proj/${tok#./}" ] || return 0 ;;
    esac
  done < <(printf '%s' "$text" | grep -o '`[^`]*`' | tr -d '`')
  # Scope globs: stale if none of them matches anything.
  if [ -n "$scope" ]; then
    local any=0 matched=0 g re
    local IFS=','
    for g in $scope; do
      g="$(printf '%s' "$g" | sed -E 's/^ +| +$//g')"; [ -n "$g" ] || continue
      case "$g" in tool:*) continue ;; esac     # tool:NAME is a tool selector, not a path
      case "$g" in \*\**|\*) continue ;; esac   # starts with a wildcard: cannot judge
      any=1
      # No globstar (bash 3.2 on macOS lacks it): match the project's paths against the glob as a regex.
      g="${g#./}"; re="$(nsit_glob_to_regex "$g")"
      case "$g" in */\*\*) re="$re|$(nsit_glob_to_regex "${g%/\*\*}")" ;; esac
      if ( cd "$proj" && find . -name .git -prune -o -print 2>/dev/null | sed -e 's|^\./||' | grep -Eq "$re" ); then matched=1; fi
    done
    [ "$any" = 1 ] && [ "$matched" = 0 ] && return 0
  fi
  return 1
}

for f in "$dir"/*.md; do
  [ -f "$f" ] || continue
  [ "$(nsit_field status "$f")" = "active" ] || continue
  if is_stale "$f"; then nsit_set_status "$f" stale; fi
done
exit 0
