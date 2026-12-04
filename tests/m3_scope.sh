#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
mkdir -p src/deep docs; touch src/a.js src/deep/b.js docs/x.md
"$S/save-rule.sh" --text "SRCRULE use strict mode" --why w --scope "src/**" >/dev/null
"$S/save-rule.sh" --text "DOCRULE docs in english" --why w --scope "docs/*.md" >/dev/null
"$S/save-rule.sh" --text "ALLRULE always applies" --why w >/dev/null
"$S/save-rule.sh" --text "BASHRULE careful with shell" --why w --scope "tool:Bash" >/dev/null
"$S/save-rule.sh" --text "DEEPRULE deep files" --why w --scope "**/deep/*.js" >/dev/null
ctx() { echo "$1" | "$S/pre-tool-use.sh" | jq -r '.hookSpecificOutput.additionalContext // empty'; }
has() { case "$1" in *"$2"*) ;; *) echo "FAIL $3: missing $2"; exit 1;; esac; }
hasnt() { case "$1" in *"$2"*) echo "FAIL $3: unexpected $2"; exit 1;; esac; }

c="$(ctx '{"tool_name":"Edit","cwd":"'$t'","tool_input":{"file_path":"'$t'/src/a.js"}}')"
has "$c" SRCRULE edit-src; has "$c" ALLRULE edit-src; hasnt "$c" DOCRULE edit-src; hasnt "$c" BASHRULE edit-src; hasnt "$c" DEEPRULE edit-src
c="$(ctx '{"tool_name":"Write","tool_input":{"file_path":"docs/x.md"}}')"
has "$c" DOCRULE write-docs; has "$c" ALLRULE write-docs; hasnt "$c" SRCRULE write-docs
c="$(ctx '{"tool_name":"Edit","tool_input":{"file_path":"src/deep/b.js"}}')"
has "$c" DEEPRULE deep; has "$c" SRCRULE deep
c="$(ctx '{"tool_name":"Bash","tool_input":{"command":"sed -i s/a/b/ src/a.js"}}')"
has "$c" SRCRULE bash-path; has "$c" BASHRULE bash-tool; hasnt "$c" DOCRULE bash-path
c="$(ctx '{"tool_name":"Bash","tool_input":{"command":"ls"}}')"
has "$c" ALLRULE bash-plain; has "$c" BASHRULE bash-plain; hasnt "$c" SRCRULE bash-plain
# Nothing applies: no output at all, exit 0.
rm -rf "$t/.claude"; mkdir -p "$t/.claude"
out="$(echo '{"tool_name":"Edit","tool_input":{"file_path":"x"}}' | "$S/pre-tool-use.sh")"; [ -z "$out" ] || { echo "FAIL empty"; exit 1; }
echo "PASS m3_scope"
