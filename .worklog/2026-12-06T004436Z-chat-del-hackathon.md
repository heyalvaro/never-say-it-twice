## Their words

@"[removed]" mira el chat del hackaton por si hay que aclarar algo

[pasted: the hackathon Slack channel, questions from participants and organizer notes, about 240 lines]

## What I did

- I read the channel and compared it with the repo. I found three things to cover in the README: the submission asks for "your Claude Code configuration", judges asked how the plugin runs (headless or interactive, the same working copy, what is installed), and whether rules can be shared with a team.
- I added two README sections: "Running it the way it will be judged" and "Claude Code configuration" (CLAUDE.md, .claude/settings.json, round.yml, the plugin manifests). I ran ./check and the portability test, then pushed to dev. PR #19 picks it up.
- I drafted for Alvaro a short message to the organizers with the open questions that affect us: whether the work log may be redacted, headless or interactive runs, and what "Claude Code configuration" should contain.

## Files changed

README.md

## Where it stands

Done on my side. Waiting for Alvaro to post the questions if he wants, merge PR #19, make the repo public and run the real session test.
