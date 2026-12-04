#!/usr/bin/env bash
# PostToolUse hook (Bash): when the command that just worked is the fix for the one that failed right
# before it (same program and the same subcommand or most of the same words), keep the lesson. If they only
# share the program, ask Claude to judge instead: a wrong lesson is worse than none. Lessons never block.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
input="$(cat)"
cwd="$(nsit_jget "$input" cwd)"
[ -n "${CLAUDE_PROJECT_DIR:-}" ] || { [ -z "$cwd" ] || export CLAUDE_PROJECT_DIR="$cwd"; }
st="$(nsit_state_dir)"
[ -d "$st" ] || exit 0
good="$(nsit_jget "$input" command | tr '\r\n' '  ' | sed -E 's/  +/ /g; s/^ +| +$//g' | nsit_redact)"
[ -n "$good" ] || exit 0
root="${CLAUDE_PLUGIN_ROOT:-$(nsit_root)}"
case "$good" in *"$root/scripts/"*) exit 0 ;; esac
rm -f "$st"/count.*            # any success ends a failure streak
[ -f "$st/failed" ] || exit 0
pkey="$(sed -n 1p "$st/failed")"; bad="$(sed -n 2p "$st/failed")"; err="$(sed -n 3p "$st/failed")"
steps="$(sed -n '4,$p' "$st/failed")"          # commands that worked since the failure
gkey="$(nsit_cmd_key "$good")"
nsteps="$(printf '%s' "$steps" | grep -c . || true)"
if [ "$pkey" != "$gkey" ]; then
  # Another program in between: maybe the missing step (start a service, install, migrate...). Keep a few.
  case "$gkey" in cd|ls|cat|pwd|echo|head|tail|grep|rg|find|which|less|wc|sed|awk) exit 0 ;; esac
  if [ "$nsteps" -ge 3 ]; then rm -f "$st/failed"; exit 0; fi
  printf '%s\n' "$good" >> "$st/failed"; exit 0
fi
rm -f "$st/failed"
if [ "$bad" = "$good" ]; then
  # The same command works now. With a step in between, that step is the lesson; without one it was flaky.
  [ -n "$steps" ] || exit 0
  pre="$(printf '%s' "$steps" | awk 'NF{printf "%s%s", (n++ ? "`, then `" : ""), $0}')"
  out="$(NSIT_KEEP_DECISION=1 "$here/save-rule.sh" --text "Before \`$good\`, run \`$pre\`" --why "\`$good\` failed${err:+ ($err)} until \`$pre\` ran" \
    --source "command failure, fixed by a missing step" --who "claude" --scope "tool:Bash" 2>&1 | head -n 1)"
  nsit_emit_context PostToolUse "Lesson kept: \`$good\` needs \`$pre\` first. ($out) If that is wrong, end it with nsit.sh end."
  exit 0
fi
bn="$(nsit_cmd_norm "$bad")"; gn="$(nsit_cmd_norm "$good")"
sub_b="$(printf '%s' "$bn" | awk '{print $2}')"; sub_g="$(printf '%s' "$gn" | awk '{print $2}')"
sim="$(NSIT_A="$bn" NSIT_B="$gn" awk 'BEGIN{n=split(ENVIRON["NSIT_A"],a," ");m=split(ENVIRON["NSIT_B"],b," ");for(i=1;i<=n;i++)A[a[i]]=1;for(i=1;i<=m;i++)B[b[i]]=1;for(k in A){na++;if(k in B)x++}for(k in B)nb++;u=na+nb-x;printf "%d", (u?100*x/u:0)}')"
# Typo in the subcommand (tset/test, isntall/install): edit distance of 2 or less.
typo="$(NSIT_A="$sub_b" NSIT_B="$sub_g" awk 'BEGIN{a=ENVIRON["NSIT_A"];b=ENVIRON["NSIT_B"];n=length(a);m=length(b);if(!n||!m||a==b){print 99;exit}for(i=0;i<=n;i++)d[i,0]=i;for(j=0;j<=m;j++)d[0,j]=j;for(i=1;i<=n;i++)for(j=1;j<=m;j++){c=(substr(a,i,1)==substr(b,j,1))?0:1;x=d[i-1,j]+1;y=d[i,j-1]+1;z=d[i-1,j-1]+c;d[i,j]=(x<y?(x<z?x:z):(y<z?y:z))}print d[n,m]}')"
if { [ -n "$sub_b" ] && [ "$sub_b" = "$sub_g" ]; } || [ "$typo" -le 2 ] || [ "$sim" -ge 50 ] || { [ -n "$sub_b" ] && printf ' %s ' "$gn" | grep -qF -- " $sub_b "; }; then
  out="$(NSIT_KEEP_DECISION=1 "$here/save-rule.sh" --text "In this project run \`$good\` (not \`$bad\`)" --why "\`$bad\` failed${err:+: $err}" \
    --source "command failure, fixed by the next command" --who "claude" --scope "tool:Bash" 2>&1 | head -n 1)"
  nsit_emit_context PostToolUse "Lesson kept: \`$bad\` failed and \`$good\` worked. ($out) If that is wrong, end it with nsit.sh end."
else
  nsit_emit_context PostToolUse "Earlier \`$bad\` failed${err:+ ($err)} and now \`$good\` worked. If the second one is how this project really does it, record that lesson with bash \"$root/scripts/save-rule.sh\" --project \"$(nsit_project_dir)\" --text ... --why ... --source \"command failure\" --scope \"tool:Bash\"."
fi
