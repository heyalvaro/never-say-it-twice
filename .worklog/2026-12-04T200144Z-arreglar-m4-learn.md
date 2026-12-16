# Ronda 7: m4_learn

## Their words
(corrida automática del implementador en GitHub Actions, issue #12; sin mensajes de Alvaro)

## What I did
Leí el issue, PLAN.md y los scripts. No pude ejecutar las pruebas (permiso de Bash negado). Por lectura encontré que el `tr` dejaba un espacio final en el comando y `avoid` se guardaba con ese espacio. Recorté espacios en los dos hooks, añadí diagnóstico a `tests/m4_learn.sh`, actualicé PROGRESS.md y escribí .round/comment.md.

## Files changed
solution/scripts/post-bash-failure.sh, solution/scripts/post-bash-success.sh, tests/m4_learn.sh, PROGRESS.md, .round/comment.md, .worklog/2026-12-04T200144Z-arreglar-m4-learn.md

## Where it stands
Not finished: el arreglo de M4 no está verificado y falta `./check` (M7).
