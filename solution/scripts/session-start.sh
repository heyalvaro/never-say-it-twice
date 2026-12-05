#!/usr/bin/env bash
# SessionStart hook (startup, resume, clear, compact): re-check the rules, then give Claude
#   - the short protocol for recording decisions, lessons and ended rules (absolute paths),
#   - the project-wide rules (folder-scoped rules are only named; they come back when work reaches them),
#   - notices: rules that ended or went stale, CLAUDE.md lines that cite things that no longer exist.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat 2>/dev/null || true)"
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
proj="$(nsit_project_dir)"; dir="$(nsit_rules_dir)"; st="$(nsit_state_dir)"
root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"

[ -d "$dir" ] && "$here/refresh.sh"
rm -f "$st"/seen.* "$st/decision" 2>/dev/null   # a new session starts clean

ctx="never-say-it-twice keeps this project's agreed rules in .claude/nsit/ (summary in .claude/nsit/INDEX.md).
How to keep them, without being asked:
- When the user states a lasting decision, preference, prohibition or correction, even in passing, record it once:
  bash \"$root/scripts/save-rule.sh\" --project \"$proj\" --text \"<rule, one line>\" --why \"<their reason>\" --who \"<who said it, if named; else user>\" --quote \"<their words>\" --scope \"<folder globs like src/api/** or tool:Bash; empty = whole project>\" --until \"<date:YYYY-MM-DD | branch-merged:NAME | file-exists:PATH | file-missing:PATH; empty if open-ended>\" --avoid \"<only for prohibitions: the exact command, e.g. npm install, or a path glob, e.g. gen/**>\"
- When something fails and you find out how the project really works, record that lesson the same way with --source \"command failure\" and the failed command in --why.
- When a rule stops applying (branch merged, work done, the user says so): bash \"$root/scripts/nsit.sh\" --project \"$proj\" end \"<id or words>\" \"<reason>\". List: nsit.sh list.
- If save-rule prints PROPOSAL lines, show the user the replacement and update CLAUDE.md, so there is one instruction instead of two.
Never put secrets in a rule."

glob="" scoped=0
if [ -d "$dir" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    sc="$(nsit_field scope "$f")"
    if [ -n "$sc" ]; then scoped=$((scoped+1)); continue; fi
    line="- $(nsit_field text "$f")"
    w="$(nsit_field why "$f")"; [ -z "$w" ] || line="$line. Why: $w"
    line="$line. Said by $(nsit_field who "$f") on $(nsit_field when "$f") ($(nsit_field source "$f"))"
    u="$(nsit_field until "$f")"; [ -z "$u" ] || line="$line. Ends: $u"
    a="$(nsit_field avoid "$f")"; [ -z "$a" ] || line="$line. \`$a\` is blocked"
    glob="$glob$line"$'\n'
  done <<LIST
$(nsit_active_rules)
LIST
fi
[ -z "$glob" ] || ctx="$ctx

Project-wide rules agreed in earlier sessions:
$glob"
[ "$scoped" = 0 ] || ctx="$ctx
$scoped more rule(s) apply only in specific folders or tools; they are shown when work reaches them."

notes=""
if [ -s "$st/notices" ]; then notes="$(sort -u "$st/notices")"; rm -f "$st/notices"; fi
# CLAUDE.md lines that cite paths or scripts that no longer exist.
for md in "$proj/CLAUDE.md" "$proj/.claude/CLAUDE.md"; do
  [ -f "$md" ] || continue
  rel="${md#"$proj"/}"; ln=0
  while IFS= read -r line || [ -n "$line" ]; do
    ln=$((ln+1))
    while IFS= read -r tok; do
      [ -n "$tok" ] || continue
      case "$tok" in
        "npm run "*|"pnpm run "*|"yarn run "*|"bun run "*)
          s="${tok##* }"
          if [ -f "$proj/package.json" ] && ! grep -q "\"$s\"[[:space:]]*:" "$proj/package.json"; then
            notes="$notes"$'\n'"$rel line $ln cites \`$tok\`, but package.json has no script \"$s\" any more. Propose updating or removing that line."
          fi ;;
        *[[:space:]]*|http*|*@*|*'<'*|*'$'*|*'*'*) ;;
        */*)
          # Flag only what really was a project path: once tracked in git (or, without git, a file under an
          # existing top folder). Module names (`next/font/google`), time zones and ignored folders are left alone.
          if [ ! -e "$proj/${tok#./}" ] && nsit_was_project_path "${tok#./}"; then
            nt="$(git -C "$proj" log -M --diff-filter=R --name-status --format= -n 200 2>/dev/null | awk -v p="${tok#./}" '$1 ~ /^R/ && $2 == p { print $3; exit }')"
            notes="$notes"$'\n'"$rel line $ln cites \`$tok\`, which no longer exists${nt:+ (moved to \`$nt\`)}. Propose updating or removing that line."
          fi ;;
      esac
    done <<TOKS
$(printf '%s' "$line" | grep -o '`[^`]*`' | tr -d '`')
TOKS
  done < "$md"
  n="$(wc -l < "$md" | tr -d ' ')"
  [ "$n" -le 200 ] || notes="$notes"$'\n'"$rel has $n lines (over 200): long instruction files are followed less. Propose moving folder-specific lines into scoped rules."
done
notes="$(printf '%s' "$notes" | sed '/^$/d')"
[ -z "$notes" ] || ctx="$ctx

Changes since last time, tell the user briefly:
$notes"

nsit_emit_context SessionStart "$ctx"
