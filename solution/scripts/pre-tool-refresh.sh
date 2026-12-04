#!/usr/bin/env bash
# PreToolUse hook: keep rule statuses fresh. Silent and never blocks (M3/M6 add injection and blocking).
here="$(cd "$(dirname "$0")" && pwd)"
"$here/evaluate-until.sh" >/dev/null 2>&1
"$here/detect-stale.sh" >/dev/null 2>&1
exit 0
