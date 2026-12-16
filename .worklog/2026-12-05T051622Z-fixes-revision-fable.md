## Their words

(no new message; this continues "podrías preguntarle a Fabble si haría alguna mejora y sino mañana lo probaré.")

## What I did

- The helper agent on the Fable model finished its review. It told me it reproduced 14 bugs by piping hook JSON into the scripts (it could not run a live Claude session), and listed README overclaims.
- I fixed them: lessons only when near certain; the auto-allow only for one exact call of the plugin's scripts and never for `nsit.sh end`; the rule files protected from edits; `branch-merged` handles squash merges, deleted branches and being on the branch, and warns about a missing branch; stale rules become active again; local dates; path rules block writes but not reads; flags in any order; unrelated rules are kept and flagged instead of replaced; scopes validated; more secret patterns; `.state` git-ignored; the Stop check only for clear decisions.
- I put every reproduced case in a new test, tests/review_regressions.sh, rewrote the README claims to match, and bumped the plugin to 0.2.0.
- The first macOS run failed (empty arrays under `set -u` on bash 3.2). I fixed it and added a portability check. The `Tests` workflow then passed on Linux and macOS (run 47482818252). I re-ran the rumbo demo on a copy: it still works, now also with a squash merge.

## Files changed

solution/scripts/lib.sh, save-rule.sh, pre-tool-use.sh, post-bash-success.sh, post-bash-failure.sh, detect-decision.sh, session-start.sh, refresh.sh, nsit.sh, solution/.claude-plugin/plugin.json, tests/review_regressions.sh (new), tests/m1_remember.sh, tests/portability.sh, README.md, PROGRESS.md

## Where it stands

Done and green. Waiting for Alvaro to try it tomorrow in a real session.
