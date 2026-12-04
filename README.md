# nsit: project memory for Claude Code that enforces itself

`never-say-it-twice` is a Claude Code plugin for the moment you catch yourself typing the same correction again.
It keeps the decisions you make in passing (who said it, when, why, and your exact words), ends them when their
condition is met, shows each rule only where it applies, learns the project's real commands from failures, keeps
the rules free of duplicates and contradictions, and **blocks** an action that breaks a rule instead of reminding
Claude once more.

Plain bash. `jq` is used when present, never required. No network calls, no model calls, no secrets kept.

## Why

Memory files are advice: Claude reads `CLAUDE.md` and still forgets half of it in a long session, and nothing tells
you when a line in it stopped being true. nsit treats each rule as a small record with a reason, an owner, a place
where it applies and an end, and uses hooks (which always run) where advice is not enough.

## Install

```
/plugin marketplace add heyalvaro/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

Requirements: macOS or Linux, `bash` 3.2 or newer, `git` (optional, for branch and rename checks).

## What it does

| Job | How |
|---|---|
| Remember what was agreed, and why | A `UserPromptSubmit` hook spots decisions in English and Spanish ("from now on", "we agreed with Ana", "hold off on X till Y", "no toques...") and gives Claude the exact command to record one. If Claude forgets, the `Stop` hook asks once to record or dismiss it. Each rule keeps `text`, `why`, `who`, `when`, `source` and the original `quote`. `SessionStart` brings back the project-wide rules with their reasons. |
| Know when a rule stops applying | `until` takes `date:YYYY-MM-DD`, `branch-merged:NAME`, `file-exists:PATH`, `file-missing:PATH` or `text-present:PATH::TEXT`; free text is refused, so nothing is silently ignored. `branch-merged` only fires for work merged after the rule was saved. A rule that cites a file that moved, or a folder that is gone, becomes `stale`, with a hint of where it went. `CLAUDE.md` lines that cite missing files or `npm run` scripts are reported at session start. |
| Apply a rule only where it belongs | `scope` takes folders (`src/api`), globs (`*.sql`, `src/**/*.ts`) or `tool:NAME`. A `PreToolUse` hook on Edit, Write, Read and Bash shows the matching rules once per session, right before Claude touches that file. Session start only counts them. |
| Learn from what went wrong | A failed Bash command followed by a fix becomes a lesson with the real error as the reason: a typo'd subcommand ("run `pnpm test`, not `pnpm tset`") or a missing step ("`npm test` needs `docker compose up -d db` first"). Unrelated commands and flaky retries are never paired. Lessons inform; they never block. The same command failing three times in a row is kept too. |
| Keep the instructions clean | A new rule that repeats an old one updates it. One that contradicts an old one in the same scope (`npm` vs `pnpm`, tabs vs spaces) replaces it, and the old one is kept as `superseded` with a link. If a line in `CLAUDE.md` says the opposite, the plugin prints the exact replacement for you; it never edits `CLAUDE.md` itself. `.claude/nsit/INDEX.md` is a short, readable table of what is active and what was retired and why. |
| Stop a rule being broken again | A rule with `avoid` (a command or a path glob) is enforced from the first attempt: the tool call is denied with the rule, the reason, who agreed it and how to end it. `sudo`, `env`, `VAR=1`, full paths, `npm i`, `bash -c '...'` and chained commands are still caught; `pnpm install`, quoted text and `echo` are not. A rule never blocks outside its scope or after it ended. |

## What it writes, and where

Everything stays inside the project:

- `.claude/nsit/<id>.md`: one rule per file. Front matter (`id`, `text`, `why`, `who`, `when`, `source`, `quote`,
  `scope`, `until`, `avoid`, `status`, `violations`) and a plain history underneath.
- `.claude/nsit/INDEX.md`: the table you read or commit.
- `.claude/nsit/.state/`: throwaway markers (last failure, the pending decision, which rules were shown this
  session). Safe to delete.

Secrets are redacted before anything is written: values found in `.env` files and known patterns (API keys,
GitHub, GitLab, npm, Slack, AWS, JWT, `Bearer`, passwords in URLs, `password=`, `contraseña es ...`, `mysql -p...`,
long random tokens).

To end a rule by hand: `bash <plugin>/scripts/nsit.sh end "<words of the rule>" "<reason>"`, or just tell Claude
("the freeze is over") and it will do it. `nsit.sh list` shows everything.

## Try it

```bash
./try-plugin ~/some-project
```

1. Say in passing: "Don't touch `src/legacy` until the redesign branch is merged, the client demo uses it."
2. Ask Claude to edit a file in `src/legacy`: the edit is denied with that reason. Edit `src/new`: nothing is shown.
3. Run `npm run tets`, then `npm run test`: the lesson is kept with the real error.
4. Merge the `redesign` branch and start a new session: the rule says it ended on its own, and stops blocking.
5. Open `.claude/nsit/INDEX.md`.

## Development

- Plugin: `solution/` (hooks in `solution/hooks/hooks.json`, scripts in `solution/scripts/`, skill in
  `solution/skills/record-rule/`).
- Tests: `bash tests/<name>.sh`: one per job (`m1_remember` ... `m6_block`), plus `secrets`, `hooks_contract`
  (every hook's JSON, with and without `jq`), `e2e_flow` and `portability`. CI runs them on Linux and macOS.
- `./check` checks the repo before hand-in.

## Limits

- Decisions are spotted with patterns, not a model. Unusual phrasing can be missed; Claude can still record any
  rule with the skill, and the `Stop` check only fires on what the patterns caught.
- Contradictions are found with word overlap and simple swaps (`npm`/`pnpm`, `tabs`/`spaces`); two rules phrased
  very differently may both stay active.
- Command blocking matches the command text after normalizing it. A script that runs the forbidden command inside
  it is not caught.
- Secret redaction is pattern based. It errs on the side of redacting.
