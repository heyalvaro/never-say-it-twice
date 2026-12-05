#!/usr/bin/env bash
# PostToolUse hook (Bash): keep a lesson only when it is near certain: a mistyped subcommand that the tool
# itself called unknown, or a missing step (start a service, install) after an environment error. Anything
# else is left to Claude's judgment with a nudge: a wrong lesson is worse than none. Lessons never block.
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
  case "$gkey" in cd|ls|cat|pwd|echo|head|tail|grep|rg|find|which|less|wc|sed|awk|git|gh|diff|stat|file|type|true) exit 0 ;; esac
  if [ "$nsteps" -ge 3 ]; then rm -f "$st/failed"; exit 0; fi
  printf '%s\n' "$good" >> "$st/failed"; exit 0
fi
rm -f "$st/failed"
if [ "$bad" = "$good" ]; then
  # The same command works now. With a step in between, that step is the lesson; without one it was flaky.
  [ -n "$steps" ] || exit 0
  # Only after an environment error (service down, missing file or tool). A failing test fixed by edits
  # is ordinary work, not a missing step.
  setup=1
  while IFS= read -r stp; do
    [ -n "$stp" ] || continue
    case "$(nsit_cmd_norm "$stp")" in
      docker\ *|docker-compose\ *|podman\ *|supabase\ *|make\ *|brew\ *|systemctl\ *|service\ *|pg_ctl\ *|redis-server*|*" install"|*" install "*|*" i"|"npm ci"*|"pnpm i"*|"yarn"|"bundle install"*|"pip install"*|"uv sync"*|"poetry install"*|*migrate*|*" db:"*|*" prisma "*) ;;
      *) setup=0 ;;
    esac
  done <<STEPS
$steps
STEPS
  if [ "$setup" = 0 ] || ! printf '%s' "$err" | grep -qiE 'ECONNREFUSED|connection refused|could not connect to|Is the docker daemon|is not running|command not found|is not installed|cannot find module|ERR_MODULE_NOT_FOUND|no such table|relation .* does not exist|database .* does not exist'; then
    nsit_emit_context PostToolUse "\`$good\` works now. If something you ran before it was a required step, record that lesson with save-rule.sh; otherwise ignore this."
    exit 0
  fi
  pre="$(printf '%s' "$steps" | awk 'NF{printf "%s%s", (n++ ? "`, then `" : ""), $0}')"
  out="$(NSIT_KEEP_DECISION=1 "$here/save-rule.sh" --text "Before \`$good\`, run \`$pre\`" --why "\`$good\` failed${err:+ ($err)} until \`$pre\` ran" \
    --source "command failure, fixed by a missing step" --who "claude" --scope "tool:Bash" 2>&1 | head -n 1)"
  nsit_emit_context PostToolUse "Lesson kept: \`$good\` needs \`$pre\` first. ($out) If that is wrong, end it with nsit.sh end."
  exit 0
fi
strip_cd() { sed -E 's/^cd [^&;]+ *&& *//'; }
bn="$(nsit_cmd_norm "$bad" | strip_cd)"; gn="$(nsit_cmd_norm "$good" | strip_cd)"
sub_b="$(printf '%s' "$bn" | awk '{print $2}')"; sub_g="$(printf '%s' "$gn" | awk '{print $2}')"
[ "$sub_b" = run ] && sub_b="$(printf '%s' "$bn" | awk '{print $3}')" && sub_g="$(printf '%s' "$gn" | awk '{print $3}')"
p_b="$(printf '%s' "$bn" | awk '{print $1}')"; p_g="$(printf '%s' "$gn" | awk '{print $1}')"
# Typo in the subcommand (tset/test, isntall/install): edit distance of 2 or less, and the tool said it
# does not know the command. Two different real commands (push/pull, lint/build) are never paired.
typo="$(NSIT_A="$sub_b" NSIT_B="$sub_g" awk 'BEGIN{a=ENVIRON["NSIT_A"];b=ENVIRON["NSIT_B"];n=length(a);m=length(b);if(!n||!m||a==b){print 99;exit}for(i=0;i<=n;i++)d[i,0]=i;for(j=0;j<=m;j++)d[0,j]=j;for(i=1;i<=n;i++)for(j=1;j<=m;j++){c=(substr(a,i,1)==substr(b,j,1))?0:1;x=d[i-1,j]+1;y=d[i,j-1]+1;z=d[i-1,j-1]+c;d[i,j]=(x<y?(x<z?x:z):(y<z?y:z))}print d[n,m]}')"
unknown=0
printf '%s' "$err" | grep -qiE 'missing script|unknown (command|script|subcommand|option)|not a [a-z-]+ command|command not found|no such (command|task|script)|did you mean|invalid choice|is not a task|unrecognized command|ERR_PNPM_NO_SCRIPT|Couldn.t find a script' && unknown=1
if [ "$p_b" = "$p_g" ] && [ "$typo" -le 2 ] && [ "$unknown" = 1 ]; then
  out="$(NSIT_KEEP_DECISION=1 "$here/save-rule.sh" --text "In this project run \`$good\` (not \`$bad\`)" --why "\`$bad\` failed${err:+: $err}" \
    --source "command failure, fixed by the next command" --who "claude" --scope "tool:Bash" 2>&1 | head -n 1)"
  nsit_emit_context PostToolUse "Lesson kept: \`$bad\` failed and \`$good\` worked. ($out) If that is wrong, end it with nsit.sh end."
else
  nsit_emit_context PostToolUse "Earlier \`$bad\` failed${err:+ ($err)} and now \`$good\` worked. If the second one is how this project really does it, record that lesson with bash \"$root/scripts/save-rule.sh\" --project '$(nsit_project_dir)' --text '...' --why '...' --source 'command failure' --scope 'tool:Bash' (values in single quotes); otherwise ignore this."
fi
