# Shared test helpers. Source after: set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; S="$root/solution/scripts"
. "$S/lib.sh"
new_project() {  # fresh git project in a temp dir; sets T and CLAUDE_PROJECT_DIR
  T="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$T"; cd "$T"
  git init -q; git config user.email t@t; git config user.name t; git commit -q --allow-empty -m init
  D="$T/.claude/nsit"
}
die() { echo "FAIL $*"; exit 1; }
js() { nsit_json_str "$1"; }
prompt() { printf '{"session_id":"s1","cwd":%s,"prompt":%s}' "$(js "$T")" "$(js "$1")" | bash "$S/detect-decision.sh"; }
pre() { printf '{"session_id":"%s","cwd":%s,"tool_name":%s,"tool_input":{"file_path":%s,"command":%s}}' "${SID:-s1}" "$(js "${CWD:-$T}")" "$(js "$1")" "$(js "${2:-}")" "$(js "${3:-}")" | bash "$S/pre-tool-use.sh"; }
start() { printf '{"session_id":"s1","cwd":%s,"source":"startup"}' "$(js "$T")" | bash "$S/session-start.sh"; }
fail_cmd() { printf '{"session_id":"s1","cwd":%s,"tool_name":"Bash","tool_input":{"command":%s},"error":%s}' "$(js "$T")" "$(js "$1")" "$(js "$2")" | bash "$S/post-bash-failure.sh"; }
ok_cmd() { printf '{"session_id":"s1","cwd":%s,"tool_name":"Bash","tool_input":{"command":%s},"tool_response":{"stdout":""}}' "$(js "$T")" "$(js "$1")" | bash "$S/post-bash-success.sh"; }
stop() { printf '{"session_id":"s1","cwd":%s,"stop_hook_active":%s}' "$(js "$T")" "${1:-false}" | bash "$S/stop-check.sh"; }
save() { bash "$S/save-rule.sh" "$@"; }
status_of() { grep -l "^text: \"$1\"" "$D"/*.md | head -n 1 | xargs grep '^status: ' | sed 's/status: //'; }
active_count() { nsit_active_rules | grep -c . || true; }
# denied: blocked by a rule (or the store guard). gated: refused once to show the rules of a place first.
denied() { case "$1" in *'"permissionDecision":"deny"'*'Not an error: before your first change'*) return 1 ;; *'"permissionDecision":"deny"'*) return 0 ;; *) return 1 ;; esac; }
gated() { case "$1" in *'"permissionDecision":"deny"'*'Not an error: before your first change'*) return 0 ;; *) return 1 ;; esac; }
