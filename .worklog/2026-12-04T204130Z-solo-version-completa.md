**Their words:**

puedes cambiar la logica que solo hasta cuando este la version completa ya pruebo yo?

incluso creo que tu puedes verificar

**What I did:**

- Cambié el flujo: Claude Lead ya no abre issues por hito. Cuando todo esté listo (las 6 tareas, M7, pruebas en verde, `./check` sin FAIL y README propio), abre un solo issue `needs-alvaro` llamado "Versión completa lista", y eso detiene las rondas. Actualicé `round.yml` y `CLAUDE.md`.
- Cerré el issue #13 (M4) con un comentario: ya no se revisan hitos por separado.
- Quedé en que yo verifico la versión completa (pruebas, `./check` y una prueba del plugin en un proyecto de ejemplo) antes de pasársela a Alvaro.

**Files changed:**

- .github/workflows/round.yml
- CLAUDE.md
- .worklog/2026-12-04T204130Z-solo-version-completa.md

**Where it stands:**

En marcha. Voy a verificar cuando el lead declare la versión completa.
