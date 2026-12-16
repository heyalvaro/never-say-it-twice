#!/usr/bin/env bash
# Every hook in hooks.json exists, and every hook answers with the JSON shape Claude Code expects,
# with and without jq installed.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"
hj="$root/solution/hooks/hooks.json"
for s in $(grep -o 'scripts/[a-z-]*\.sh' "$hj"); do [ -f "$root/solution/$s" ] || die "hooks.json names missing $s"; done
for ev in SessionStart UserPromptSubmit PreToolUse PostToolUse PostToolUseFailure Stop; do grep -q "\"$ev\"" "$hj" || die "no $ev hook"; done

check_json() {  # validate with whatever parser exists
  if command -v python3 >/dev/null 2>&1; then printf '%s' "$1" | python3 -c 'import json,sys; json.load(sys.stdin)' || die "$2: invalid JSON: $1"
  elif command -v jq >/dev/null 2>&1; then printf '%s' "$1" | jq -e . >/dev/null || die "$2: invalid JSON: $1"; fi
}
run_all() {
  new_project; mkdir -p gen; : > gen/a.ts
  save --text "Never edit gen, it is \"generated\"" --why $'build\twrites it' --scope gen --avoid "gen/**" >/dev/null
  o="$(start)"; check_json "$o" SessionStart; case "$o" in *'"hookEventName":"SessionStart"'*) ;; *) die "SessionStart shape" ;; esac
  o="$(prompt "From now on use \"pnpm\" — always")"; check_json "$o" UserPromptSubmit; case "$o" in *'"additionalContext"'*) ;; *) die "UserPromptSubmit shape" ;; esac
  o="$(pre Edit "$T/gen/a.ts")"; check_json "$o" PreToolUse; denied "$o" || die "PreToolUse deny shape"
  o="$(fail_cmd "npm tset" "Missing script")"; check_json "$o" PostToolUseFailure
  o="$(ok_cmd "npm test")"; check_json "$o" PostToolUse
  o="$(stop false)"; check_json "$o" Stop; case "$o" in *'"decision":"block"'*) ;; *) die "Stop shape" ;; esac
}
run_all
# Without jq on PATH.
nojq="$(mktemp -d)"; for b in bash sh git awk sed grep tr cut head tail sort find date mkdir rm mv cat ls wc dirname basename mktemp touch printf cksum xargs env python3 tty uname; do
  for d in /bin /usr/bin; do [ -x "$d/$b" ] && { ln -sf "$d/$b" "$nojq/$b"; break; }; done; done
( PATH="$nojq"; hash -r; NSIT_HAVE_JQ=0; . "$S/lib.sh"; [ "$NSIT_HAVE_JQ" = 0 ] || die "jq still visible"; run_all )
echo "PASS hooks_contract"
