#!/usr/bin/env bash
# Job 6: stop a rule being broken again: block the action (with the reason), not another reminder.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
mkdir -p gen src docs; : > gen/client.ts; : > src/a.ts

save --text "Use pnpm, never npm install" --why "the lockfile is pnpm" --who "Ana" --avoid "npm install" --scope tool:Bash >/dev/null
out="$(pre Bash "" "npm install left-pad")"
denied "$out" || die "first violation not blocked: $out"
case "$out" in *"Why: the lockfile is pnpm"*"Agreed by Ana"*) ;; *) die "reason lacks why/who: $out" ;; esac

# Rewordings of the same command are still caught.
for c in "npm i" "npm  install" "sudo npm install" "FOO=1 npm install" "/usr/local/bin/npm install" "bash -c 'npm install lodash'" "cd app && npm install"; do
  denied "$(pre Bash "" "$c")" || die "evasion not blocked: $c"
done
# Not the same action: allowed.
for c in "pnpm install" "npm run build" "git commit -m 'drop npm install from docs; use pnpm'" "echo npm install"; do
  ! denied "$(pre Bash "" "$c")" || die "wrongly blocked: $c"
done
grep -q '^violations: 8' "$D"/*use-pnpm*.md || die "violations not counted"

# A path rule blocks edits and Bash writes inside its scope, nothing outside.
save --text "Do not edit generated code in gen" --why "overwritten by codegen" --scope gen --avoid "gen/**" >/dev/null
denied "$(pre Edit "$T/gen/client.ts")" || die "edit in gen not blocked"
denied "$(pre Bash "" "cp /tmp/x gen/client.ts")" || die "bash write in gen not blocked"
! denied "$(pre Edit "$T/src/a.ts")" || die "edit outside gen blocked"
! denied "$(pre Read "$T/gen/client.ts")" || die "reading gen blocked"

# A rule scoped to docs never blocks elsewhere; an ended rule never blocks.
save --text "In docs avoid make clean" --scope "docs/**" --avoid "make clean" >/dev/null
! denied "$(pre Bash "" "make clean")" || die "out-of-scope command blocked"
bash "$S/nsit.sh" end "never npm install" "moved back to npm" >/dev/null
! denied "$(pre Bash "" "npm install")" || die "ended rule still blocks"

# The plugin's own bookkeeping is allowed without a prompt.
case "$(pre Bash "" "bash \"$S/save-rule.sh\" --project \"$T\" --text x")" in *'"permissionDecision":"allow"'*) ;; *) die "own script not auto-allowed" ;; esac
echo "PASS m6_block"
