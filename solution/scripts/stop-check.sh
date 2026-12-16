#!/usr/bin/env bash
# Stop hook: if the user stated a rule this turn and Claude neither recorded nor dismissed it, ask Claude
# to finish that first (once: when Claude is already continuing because of this hook, let it stop).
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
m="$(nsit_state_dir)/decision"
[ -f "$m" ] || exit 0
if [ "$(nsit_jget "$input" stop_hook_active)" = "true" ]; then rm -f "$m"; exit 0; fi
root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"; proj="$(nsit_project_dir)"
reason="Before stopping: the user's message looked like a lasting rule (\"$(cat "$m")\"). Record it with bash \"$root/scripts/save-rule.sh\" --project \"$proj\" --text ... --why ... (and --scope/--until/--avoid if they apply), or if it was not a rule run bash \"$root/scripts/nsit.sh\" --project \"$proj\" dismiss."
printf '{"decision":"block","reason":%s}\n' "$(nsit_json_str "$reason")"
