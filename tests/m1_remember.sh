#!/usr/bin/env bash
# Job 1: remember what was agreed, and why (who, when, source), and bring it back in a later session.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project

# Decisions phrased many ways (EN and ES) are noticed; ordinary requests are not.
for p in "From now on run the linter before every commit" "We decided to use zod, not joi, for validation" \
  "Never commit directly to main" "Acordamos con Ana usar fechas ISO porque el backend las espera" \
  "Hold off on touching billing.ts till PR 42 lands" "Let's go with pnpm instead of npm" \
  "Don't edit the generated client, it is overwritten" "De ahora en adelante usa Vitest" \
  "Use tabs, not spaces, in this repo" "No toques la carpeta legacy hasta que se fusione el rediseño"; do
  case "$(prompt "$p")" in *save-rule.sh*) ;; *) die "decision missed: $p" ;; esac
done
for p in "Add a button to the settings page" "What does this function do?" "Fix the failing test in utils" "Rename foo to bar"; do
  [ -z "$(prompt "$p")" ] || die "false decision: $p"
done

# Stop makes sure a noticed decision is either recorded or dismissed (and never loops).
prompt "We agreed to keep API handlers under 50 lines" >/dev/null
case "$(stop false)" in *'"decision":"block"'*) ;; *) die "stop did not ask to record" ;; esac
[ -z "$(stop true)" ] || die "stop looped"
prompt "From now on always use the logger" >/dev/null
bash "$S/nsit.sh" --project "$T" dismiss >/dev/null
[ -z "$(stop false)" ] || die "stop blocked after dismiss"

# Saving keeps who, when, why, source and the original words, readable in the file itself.
out="$(save --project "$T" --text "Use ISO 8601 dates in API responses" --why "the mobile app parses ISO only" \
  --who "Ana" --quote "acordamos con Ana usar fechas ISO")"
case "$out" in *"Saved rule"*) ;; *) die "not saved: $out" ;; esac
f="$(ls "$D"/*-use-iso-8601*.md)"
for want in 'who: "Ana"' "when: $(date -u +%Y-%m-%d)" 'why: "the mobile app parses ISO only"' 'source: "user message"' 'quote: "acordamos con Ana usar fechas ISO"' \
  '- Why: the mobile app parses ISO only' '- Said by: Ana' '- Applies to: the whole project'; do
  grep -qF -- "$want" "$f" || die "missing in rule file: $want"
done
[ -z "$(stop false)" ] || die "stop blocked after save"
grep -q 'Use ISO 8601 dates' "$D/INDEX.md" || die "not in INDEX.md"

# A later session gets it back, with the reason and who agreed it, plus how to keep new rules.
out="$(start)"
case "$out" in *"Use ISO 8601 dates in API responses. Why: the mobile app parses ISO only. Said by Ana"*) ;; *) die "not recalled: $out" ;; esac
case "$out" in *"save-rule.sh"*"--project"*) ;; *) die "protocol missing" ;; esac

# Saved from a subfolder without CLAUDE_PROJECT_DIR (as Claude's Bash tool does): still the project's store.
mkdir -p sub/deep; ( cd sub/deep && unset CLAUDE_PROJECT_DIR && bash "$S/save-rule.sh" --text "Keep functions pure in domain code" >/dev/null )
[ -z "$(ls sub/deep/.claude 2>/dev/null)" ] || die "rule written into a subfolder"
ls "$D"/*keep-functions-pure*.md >/dev/null || die "rule from subfolder lost"
echo "PASS m1_remember"
