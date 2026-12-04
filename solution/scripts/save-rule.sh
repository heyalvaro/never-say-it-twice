#!/usr/bin/env bash
# Save one rule as .claude/nsit/<id>.md in the current project.
# Usage: save-rule.sh --text "..." --why "..." [--who NAME] [--source SRC] [--scope GLOBS] [--until COND] [--avoid CMD_OR_GLOB]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"

text="" why="" who="${USER:-user}" source="user message" scope="" until="" avoid=""
while [ $# -gt 0 ]; do
  case "$1" in
    --avoid) avoid="$2" ;;
    --text) text="$2" ;; --why) why="$2" ;; --who) who="$2" ;;
    --source) source="$2" ;; --scope) scope="$2" ;; --until) until="$2" ;;
    *) echo "save-rule: unknown option $1" >&2; exit 64 ;;
  esac
  shift 2 || { echo "save-rule: missing value" >&2; exit 64; }
done
[ -n "$text" ] || { echo "save-rule: --text is required" >&2; exit 64; }

# One line per field, secrets removed.
clean() { printf '%s' "$1" | tr '\r\n' '  ' | nsit_redact; }
text="$(clean "$text")"; why="$(clean "$why")"; who="$(clean "$who")"
source="$(clean "$source")"; scope="$(clean "$scope")"; until="$(clean "$until")"; avoid="$(clean "$avoid")"

dir="$(nsit_rules_dir)"; mkdir -p "$dir"
slug="$(printf '%s' "$text" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '-' | tr -s '-' | sed -E 's/^-|-$//g' | cut -c1-40 | sed -E 's/-$//')"
id="$(date -u +%Y%m%d%H%M%S)-${slug:-rule}"
n=1; base="$id"; while [ -e "$dir/$id.md" ]; do n=$((n+1)); id="$base-$n"; done

# M5: an active rule with the same scope that is similar or contradictory is replaced, not duplicated.
for old in "$dir"/*.md; do
  [ -f "$old" ] || continue
  [ "$(nsit_field status "$old")" = "active" ] || continue
  [ "$(nsit_field scope "$old")" = "$scope" ] || continue
  oldtext="$(nsit_field text "$old")"
  rel="$(nsit_relation "$text" "$oldtext")"
  [ "$rel" != "none" ] || continue
  nsit_supersede "$old" "$id"
  echo "superseded ($rel): $(basename "$old" .md)" >&2
  # Never edit CLAUDE.md here: only propose the change.
  if [ -f "$(nsit_project_dir)/CLAUDE.md" ] && grep -qF -- "$oldtext" "$(nsit_project_dir)/CLAUDE.md"; then
    echo "PROPOSAL: in CLAUDE.md replace the line \"$oldtext\" with \"$text\" (the old rule is now superseded by $id)" >&2
  fi
done

q() { printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"; }
{
  echo "---"
  echo "id: $id"
  echo "text: $(q "$text")"
  echo "why: $(q "$why")"
  echo "who: $(q "$who")"
  echo "when: $(date -u +%Y-%m-%d)"
  echo "source: $(q "$source")"
  echo "scope: $(q "$scope")"
  echo "until: $(q "$until")"
  echo "avoid: $(q "$avoid")"
  echo "status: active"
  echo "violations: 0"
  echo "---"
  echo "$text"
  if [ -n "$why" ]; then echo; echo "Why: $why"; fi
} > "$dir/$id.md"
echo "$dir/$id.md"
