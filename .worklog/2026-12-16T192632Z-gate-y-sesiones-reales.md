## Their words

si

## What I did

- I added the "gate". Before Claude's first change in a folder that has rules, that change is refused once with the rules as the reason, and the retry goes through. Reads still get the rules as context. This fixes scoped reminders that reached Claude too late, because a PreToolUse hook's context arrives after the tool has run.
- A message that names a folder now brings that folder's rules with it, so the gate does not fire again there.
- I fixed a lesson case I found while doing this: `npm run tset` followed by `npm test` is now paired.
- I added tests/live/run, a battery of seven scenarios in real headless `claude -p` sessions with only this plugin loaded:
  - remember, then recall who and why;
  - block, then end at a squash merge;
  - a folder rule followed only in its folder;
  - a typo lesson;
  - a contradiction;
  - an ordinary request that keeps nothing;
  - a secret never kept.
- I could not run the battery for real here: `claude -p` in this workspace is not logged in (api_error), and I did not use any credentials. I checked that the script itself runs end to end with a stand-in `claude`.
- I updated m3_scope, the test helpers, ./demo and its test, the README, PROGRESS.md and the version (0.4.0). All tests and ./check passed, and the Tests workflow passed on Linux and macOS (run 49882963729). Pushed to dev.

## Files changed

solution/scripts/pre-tool-use.sh, solution/scripts/detect-decision.sh, solution/scripts/post-bash-success.sh, solution/.claude-plugin/plugin.json, tests/live/run (new), tests/helpers.sh, tests/m3_scope.sh, tests/demo_runs.sh, tests/portability.sh, demo, README.md, PROGRESS.md

## Where it stands

Done on my side. Waiting for Alvaro to run tests/live/run on his Mac, where Claude Code is logged in.
