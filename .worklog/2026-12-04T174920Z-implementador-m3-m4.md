# Implementador: M3 y empiezo de M4 (issue #5)

## Their words
(corrida automática del implementador en GitHub Actions, issue #5; sin mensajes de Alvaro)

## What I did
- Leí CLAUDE.md, PLAN.md y el issue #5 (lead-review).
- M3: añadí `nsit_scope_match` a `lib.sh` y renombré `pre-tool-refresh.sh` a `pre-tool-use.sh`, que ahora inyecta las reglas activas cuyo scope coincide. Encontré y corregí un bug: el scope se expandía como glob contra el cwd.
- Escribí `tests/smoke_hooks.sh` con JSON con la forma de Claude Code.
- M4: escribí `post-bash-failure.sh` y `post-bash-success.sh`, los cableé en hooks.json y escribí `tests/m4_learn.sh`.
- Corrí todas las pruebas: pasan. `./check` solo falla por el README, que es M7.
- Actualicé PROGRESS.md y comenté en el issue. No probé nada en una sesión real de Claude.

## Files changed
solution/scripts/lib.sh, pre-tool-use.sh (antes pre-tool-refresh.sh), post-bash-failure.sh, post-bash-success.sh, solution/hooks/hooks.json, tests/m2_until.sh, m3_scope.sh, m4_learn.sh, smoke_hooks.sh, PROGRESS.md

## Where it stands
M3 completo. M4 con mecanismo y prueba, pendiente de revisión de Claude Lead. M5 a M7 sin empezar.
