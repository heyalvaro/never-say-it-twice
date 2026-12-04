## Their words

Podrías ver mis repos y decirme cómo sería un ejemplo real de lo cool q es este plugin? Sigo sin verle el valor aun

## What I did

- I listed Alvaro's GitHub repos and cloned two of his own projects (rumbo and oat) read only. I left out every FCTG repo.
- I ran the plugin's hooks on a throwaway copy of rumbo (in /tmp, nothing pushed to rumbo): recorded three rules, saw an edit and a `git push origin main` denied with the reason, saw a scoped rule shown only in `src/app`, a typo lesson kept, a rule end by itself when a branch was merged, and a PROPOSAL for a CLAUDE.md line that the new rule repeated.
- That first run showed a real bug: the CLAUDE.md audit flagged `next/font/google`, `America/Costa_Rica` and the ignored `node_modules/...` as missing files. I fixed it (only paths once tracked in git are flagged), added the case to tests/m2_ends.sh, ran all tests and ./check, and pushed to dev.

## Files changed

solution/scripts/lib.sh, solution/scripts/session-start.sh, tests/m2_ends.sh

## Where it stands

Done. Explained the value with the rumbo example; waiting for Alvaro to decide whether this is the demo for the video.
