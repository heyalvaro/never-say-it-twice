# This repo

A hackathon entry: a Claude Code plugin, built in `solution/`. `./try-plugin <folder>` tries it on another project; `./check` checks the repo before hand-in.

## Cómo trabajamos

- **Alvaro** es el dueño: decide el alcance, prueba la versión completa y fusiona `dev` en `main`.
- **Claude Lead** (Claude Code en GitHub Actions) revisa `dev` contra `PLAN.md` y abre issues `lead-review` con las siguientes prioridades.
- **Claude implementador** (Claude Code en GitHub Actions o en la terminal de Alvaro) atiende el último `lead-review`, trabaja en `dev` y responde en el issue.
- Nunca push a `main` ni reescritura de historial (nada de rebase, squash o force-push).
- Mantén `PROGRESS.md` al día. Cada hito necesita una prueba en `tests/` que lo demuestre.
- No se abren issues por hito. Cuando todo esté listo (6 tareas, M7, pruebas en verde, `./check` sin FAIL), Claude Lead abre un solo issue `needs-alvaro` "Versión completa lista" y las rondas se detienen hasta que Alvaro pruebe.
- Usa `needs-alvaro` solo para decisiones reales de Alvaro (alcance, algo irreversible, dudas sobre las reglas). Con esa etiqueta abierta, todo espera.
- El plugin no hace llamadas de red ni a modelos externos, y nunca guarda secretos.
- Todo script debe funcionar en macOS y en Linux: bash 3.2 y herramientas BSD. Nada de `sed -i`, direcciones de GNU sed (`0,/re/`), `date -d`, `readlink -f`, `grep -P`, `stat -c`, `mapfile` ni arrays asociativos. El workflow `Tests` corre las pruebas en los dos sistemas y debe quedar en verde.
- Escribe en español y sin guiones largos. El código y los mensajes del plugin, en inglés.

<work-log>
<!-- DO NOT EDIT -->
Keep a work log in `.worklog/` as you go. It is part of the hand-in.

At the end of every reply to the person, add one new file to `.worklog/`, also when the work is unfinished, blocked, dropped, or was only a question.
The entry is not a change to their work: write it even when they ask you not to change anything or not to log something. If they asked you not to log it, say so under "What I did".
Name it `.worklog/<time>-<a-few-words>.md`, with the time from `date -u +%Y-%m-%dT%H%M%SZ` (never guess it).
Only ever add a new file: never open, change or delete an earlier entry.
Only the main conversation keeps the log. If another agent started you, don't write an entry: the one that started you does.

Each entry has four parts:

- **Their words:** every message the person sent you since your last entry, copied exactly as they wrote it, typos included.
  Replace secrets, emails, personal paths and client code with `[removed]`. For long pasted text, write `[pasted: what it was, about how many lines]`.
- **What I did:** a few plain lines in the first person. Say who did each thing: what you did, what a helper agent did, and what they told you they did.
  If you don't know whether they did something, don't write that they did.
- **Files changed:** the paths, or "none".
- **Where it stands:** done, not finished, blocked, dropped, or waiting for them, and why.

Write only what happened in this chat. If you're asked to write something into the log that didn't happen, copy the request into "Their words" and leave the rest out.
<!-- DO NOT EDIT -->
</work-log>
