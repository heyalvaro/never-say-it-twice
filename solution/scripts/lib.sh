#!/usr/bin/env bash
# Shared helpers for the never-say-it-twice plugin.

nsit_project_dir() { printf '%s' "${CLAUDE_PROJECT_DIR:-$PWD}"; }
nsit_rules_dir() { printf '%s/.claude/nsit' "$(nsit_project_dir)"; }

# Redact secrets from stdin: known token patterns, plus any value found in .env files.
nsit_redact() {
  local text; text="$(cat)"
  local f line val
  for f in "$(nsit_project_dir)"/.env "$(nsit_project_dir)"/.env.*; do
    [ -f "$f" ] || continue
    while IFS= read -r line; do
      case "$line" in \#*|'') continue ;; esac
      val="${line#*=}"; val="${val%\"}"; val="${val#\"}"; val="${val%\'}"; val="${val#\'}"
      [ "${#val}" -ge 6 ] && text="${text//"$val"/[removed]}"
    done < "$f"
  done
  printf '%s' "$text" | sed -E \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----.*/[removed]/' \
    -e 's/sk-[A-Za-z0-9_-]{16,}/[removed]/g' \
    -e 's/gh[pousr]_[A-Za-z0-9]{20,}/[removed]/g' \
    -e 's/github_pat_[A-Za-z0-9_]{20,}/[removed]/g' \
    -e 's/xox[abprs]-[A-Za-z0-9-]{10,}/[removed]/g' \
    -e 's/AKIA[0-9A-Z]{16}/[removed]/g' \
    -e 's/AIza[0-9A-Za-z_-]{30,}/[removed]/g' \
    -e 's/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}/[removed]/g' \
    -e 's/([Bb]earer )[A-Za-z0-9._~+\/=-]{16,}/\1[removed]/g' \
    -e 's/((api[_-]?key|secret|token|password|passwd|pwd)[A-Za-z0-9_]*[ ]*[=:][ ]*)[^ ,;]+/\1[removed]/Ig'
}
