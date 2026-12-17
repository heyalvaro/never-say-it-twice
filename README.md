# nsit: say it once, and Claude Code keeps it

`never-say-it-twice` is a Claude Code plugin for the moment you catch yourself typing the same correction again.
You say a rule in passing; it is kept with who said it, when, why and your exact words, shown only where it
applies, **enforced by a hook** when it matters, and retired by itself when its end condition is met.

Plain bash and git. No network calls, no model calls, no dependencies (`jq` is used if present).

## Before and after

**Without it.** Monday you tell Claude "don't touch `src/legacy` until the redesign branch is merged, the client
demo uses it". Thursday, in a new session, Claude refactors `src/legacy/checkout.js`. Next month the redesign is
merged and the line in `CLAUDE.md` still forbids it; nobody remembers why it is there.

**With it.** Monday's sentence becomes a rule. Thursday, Claude's edit is denied before it happens:

```
Blocked by a project rule: Do not edit src/legacy. Why: the client demo uses it. Agreed by Alvaro on 2026-12-05
(user message); applies to src/legacy/**; ends: branch-merged:redesign. Blocked 1 time(s) so far. Do not work
around this block (no other tool, script or path to the same result).
```

Edits in `src/app` see nothing. When `redesign` is merged (merge, squash or rebase), the next session says
`Rule ended on its own (branch-merged:redesign)` and the folder is open again.

## See it in ten seconds

```bash
./demo
```

Offline and without Claude: it creates a throwaway git project, sends the plugin's hooks the same JSON Claude
Code sends, and prints what Claude would be told for each of the six jobs, ending with the `INDEX.md` it kept.

## Install

```
/plugin marketplace add heyalvaro/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

Or try it on one of your projects from this repo: `./try-plugin ~/some-project`.

## The six jobs

| Job | What happens |
|---|---|
| **1. Remember what was agreed, and why** | A hook spots decisions in English and Spanish ("from now on", "we agreed with Ana", "don't touch X until Y", "de ahora en adelante") and hands Claude the exact command to record one. For clear decisions, the `Stop` hook makes sure Claude recorded or dismissed it. Each rule keeps `text`, `why`, `who`, `when`, `source` and your `quote`; project-wide rules come back at every session start. |
| **2. Know when a rule stops applying** | `until`: `date:`, `branch-merged:`, `file-exists:`, `file-missing:`, `text-present:`. Free text is refused. A rule citing a file or folder that disappears turns `stale` (with a hint if it moved) and comes back if it reappears. `CLAUDE.md` lines citing missing files or `npm run` scripts are reported. |
| **3. Apply a rule only where it belongs** | `scope`: a folder, a glob or `tool:Bash`. A message that names a folder brings its rules with it. Before Claude's first change in a folder with rules, that change is refused once with the rules as the reason (text a hook adds before a tool reaches Claude only after the tool ran, so a refusal is the only way to be in time); the retry goes through. Reads get the rules as context. |
| **4. Learn from what went wrong** | A mistyped subcommand that the tool called unknown, or a missing setup step after an environment error (`docker compose up -d db` before `npm test`), is kept with the real error as the reason. Ordinary fail, fix, re-run work keeps nothing. Lessons inform; they never block. |
| **5. Keep the instructions clean** | The same rule again updates the old one. A clear contradiction (`npm` vs `pnpm`, a negated sentence, a code token allowed and forbidden) replaces it, kept as `superseded` with a link. Rules that only look related are both kept and flagged for you. A `CLAUDE.md` line that says the same or the opposite gets an exact replacement proposal. `INDEX.md` shows what is active and what was retired, and why. |
| **6. Stop a rule being broken again** | A rule with `avoid` (a command, a path, a script) is denied from the first attempt, with the reason. Rewordings are caught (`sudo`, `npm i`, `--prefix`, `-f`/`--force`, flags in any order, `bash -c`, `cd x &&`, subfolders); reading is not blocked. Claude cannot lift a block: changing a block goes through `nsit.sh end`, which asks for your permission, and the rule files are protected. |

## Numbers

- 13 test files run on Linux and macOS in CI (no model calls), including every bug found by two independent
  reviews (`tests/review_regressions.sh`, `tests/review2_regressions.sh`).
- `tests/live/run` for real headless sessions (written, not yet run at scale).
- About 1 second per tool call with 150 active rules (measured on Linux); a fraction of that with a few dozen.
- 0 network calls, 0 model calls, 0 required dependencies beyond bash 3.2 and git.

## What it writes, and where

Everything stays inside the project:

- `.claude/nsit/<id>.md`: one rule per file. Front matter (`id`, `text`, `why`, `who`, `when`, `source`, `quote`,
  `scope`, `until`, `avoid`, `status`, `violations`) and a plain history underneath.
- `.claude/nsit/INDEX.md`: the table you read or commit.
- `.claude/nsit/.state/`: throwaway markers, git-ignored.

Known secret patterns are removed before anything is written: values from `.env` files (not `.env.example`),
API keys (OpenAI, Anthropic, Stripe, GitHub, GitLab, npm, Slack, AWS, Google, Supabase), JWTs, `Bearer`, passwords
in URLs, `-u user:pass`, `--token X`, `password=`, `contraseña es ...`, `mysql -p...`, `docker login -p`, hex keys
and long random tokens.

Commands: `nsit.sh list [--all]`, `nsit.sh end <id> '<reason>'` (asks your permission), `nsit.sh dismiss`.

## How it runs

- **Interactive or headless (`claude -p`):** the hooks behave the same. Blocks are hook denies, which also apply
  when permissions are auto-approved. In headless runs the `Stop` check can add one extra turn so Claude records
  a decision it noticed.
- **Several sessions on one working copy:** everything lives in the project (`.claude/nsit/`), so a later
  session picks up what an earlier one kept. Nothing is written outside the project.
- **A team:** commit `.claude/nsit/` and teammates with the plugin get the same rules, with who agreed them.
  `.state/` is git-ignored.
- **What the machine needs:** `bash` (3.2 or newer), `git`, and the standard `awk`, `sed`, `grep`. No `node`,
  `python3` or `jq` required.

## How it was built

This started as an entry for the Proxify "Never say it twice" hackathon (December 2026) and is maintained
as a standalone plugin. The Claude Code setup used to build it is in the repo:

- `CLAUDE.md`: the project rules Claude Code followed (roles, branch rules, portability, language).
- `.claude/settings.json`: the permissions given to Claude Code in this repo (work log only).
- `.github/workflows/round.yml`: the review loop that ran Claude Code in GitHub Actions as lead and implementer
  during the hackathon, with `--permission-mode default` and an explicit list of allowed tools. It is off now.
- `.worklog/`: a dated log of every working session, kept as the hackathon asked.
- `.claude-plugin/marketplace.json` and `solution/.claude-plugin/plugin.json`: how the plugin is published and
  installed.

## Real sessions

`tests/live/run` plays seven scenarios in real headless Claude Code sessions (`claude -p`), each on a fresh
project with only this plugin loaded: a decision said in passing and recalled later (who and why), a
prohibition that blocks and then ends at a squash merge, a folder rule followed in its folder and nowhere else,
a lesson from a mistyped command, a contradiction that retires the old rule, an ordinary request that keeps
nothing, and a secret that is never kept. It uses your Claude usage (about 15 short sessions per round);
`NSIT_LIVE_TRIES=3` runs three rounds and reports N of M. Raw session output is kept for every run.

## Development

- Plugin: `solution/` (hooks in `solution/hooks/hooks.json`, scripts in `solution/scripts/`, skill in
  `solution/skills/record-rule/`).
- Tests: `bash tests/<name>.sh`, one per job (`m1_remember` ... `m6_block`) plus `secrets`, `hooks_contract` (every
  hook's JSON, with and without `jq`), `e2e_flow`, the two review suites, `demo_runs` and `portability`.
- `./check` checks the repo before hand-in.

## Limits

- Decisions are spotted with patterns, not a model. Unusual phrasing gets no reminder; Claude can still record
  any rule with the skill, and the `Stop` check only fires on clear decision language.
- Contradictions are found with word overlap and a list of known alternatives. Two rules phrased very
  differently may both stay active, and the `CLAUDE.md` check rarely fires on free prose.
- Blocking reads the command text. A script or alias that runs a forbidden command inside it is not caught, only
  common file-writing programs count as writes, and a Bash path with spaces is only matched for Edit and Write.
- Only rules saved with `avoid` are blocked; the others are shown to Claude where they apply. Claude is told to
  add `avoid` for prohibitions, so a rule it records without one stays a reminder.
- Rules block actions (editing a folder, running a command), not code content: "don't import X" is shown to
  Claude, not enforced.
- Secret redaction is pattern based; a secret in an unusual shape can slip through.

## License

MIT. See `LICENSE`.
