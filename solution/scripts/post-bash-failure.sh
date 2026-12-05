#!/usr/bin/env bash
# PostToolUseFailure hook (Bash): remember the failed command and its real error, so that when the fix is
# found the lesson can be kept. The same command failing 3 times in a row becomes a rule by itself.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
cmd="$(nsit_jget "$input" command | tr '\r\n' '  ' | sed -E 's/  +/ /g; s/^ +| +$//g' | nsit_redact)"
[ -n "$cmd" ] || exit 0
case "$(nsit_jget "$input" is_interrupt)" in true) exit 0 ;; esac   # the user stopped it: not a failure
root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"
case "$cmd" in *"$root/scripts/"*) exit 0 ;; esac
raw="$(nsit_jget "$input" error)"; [ -n "$raw" ] || raw="$(nsit_jget "$input" stderr)"
# The real error, not "Exit code 1": first meaningful lines.
err="$(printf '%s\n' "$raw" | grep -Ev '^[[:space:]]*$|^(Exit code|exit code|Error: Command failed|Command failed)' | head -n 2 | tr '\n' ' ' | cut -c1-220 | nsit_redact)"
[ -n "$err" ] || err="$(printf '%s' "$raw" | head -n 1 | cut -c1-120 | nsit_redact)"
key="$(nsit_cmd_key "$cmd")"; [ -n "$key" ] || exit 0
st="$(nsit_state_dir)"; mkdir -p "$st"; [ -f "$st/.gitignore" ] || printf '*\n' > "$st/.gitignore"
printf '%s\n%s\n%s\n' "$key" "$cmd" "$err" > "$st/failed"

# Extension: the same command failing NSIT_REPEAT_FAILS times (default 3) in a row becomes a rule.
# Not for tests, linters, type checks and builds: failing those several times while fixing code is normal.
if printf ' %s ' "$cmd" | grep -qiE '[ /:](test|tests|spec|lint|eslint|tsc|typecheck|check|build|jest|vitest|pytest|mocha|rspec|phpunit|playwright|cypress|clippy|mypy|ruff)[ :]'; then
  nsit_emit_context PostToolUseFailure "If you find out how this project really runs this (the right command, a missing step), record it with bash \"$root/scripts/save-rule.sh\" --project '$(nsit_project_dir)' --text '...' --why '...' --source 'command failure' --scope 'tool:Bash' (values in single quotes; the error was: ${err:-unknown})"
  exit 0
fi
limit="${NSIT_REPEAT_FAILS:-3}"; case "$limit" in ''|*[!0-9]*) limit=3 ;; esac
sum="$(printf '%s' "$cmd" | cksum | awk '{print $1}')"
n=0; [ ! -f "$st/count.$sum" ] || n="$(sed -n 1p "$st/count.$sum")"
case "$n" in ''|*[!0-9]*) n=0 ;; esac
n=$((n+1))
for c in "$st"/count.*; do [ -f "$c" ] && [ "$c" != "$st/count.$sum" ] && rm -f "$c"; done
if [ "$n" -ge "$limit" ]; then
  # Only a reminder: a command that keeps failing (a server still starting, a flaky test) is not a rule.
  rm -f "$st/count.$sum"
  nsit_emit_context PostToolUseFailure "\`$cmd\` failed $n times in a row. Stop retrying it and find the cause. If the cause is something about this project the next session should know, record it with bash \"$root/scripts/save-rule.sh\" --project '$(nsit_project_dir)' --text '...' --why '...' --source 'command failure' --scope 'tool:Bash'."
  exit 0
fi
printf '%s\n%s\n' "$n" "$cmd" > "$st/count.$sum"
nsit_emit_context PostToolUseFailure "If you find out how this project really runs this (the right command, a missing step), record it so the next session does not fail the same way: bash \"$root/scripts/save-rule.sh\" --project '$(nsit_project_dir)' --text '...' --why '...' --source 'command failure' --scope 'tool:Bash' (values in single quotes; the error was: ${err:-unknown})"
