# Progress

Estado al 16 de diciembre de 2026 (rama `dev`). La entrada al hackathon no se envió; el proyecto sigue como herramienta propia.

## Las 6 tareas

- [x] M1 Recordar qué se acordó y por qué (tests/m1_remember.sh)
- [x] M2 Saber cuándo una regla deja de aplicar (tests/m2_ends.sh)
- [x] M3 Aplicar la regla solo donde corresponde (tests/m3_scope.sh)
- [x] M4 Aprender de lo que falló (tests/m4_learn.sh)
- [x] M5 Mantener las instrucciones limpias (tests/m5_clean.sh)
- [x] M6 Impedir que una regla se rompa otra vez (tests/m6_block.sh)
- [ ] M7 Entrega: README y `./demo` listos, `./check` sin FAIL. Falta: probar en una sesión real de Claude Code, fusionar `dev` en `main`, video, repo público y formulario.

## Qué está verificado y dónde

- 13 archivos de prueba en verde en Linux y macOS (workflow `Tests`), incluidos secretos, el contrato JSON de cada hook con y sin `jq`, el flujo completo y `./demo`.
- Dos revisiones independientes (4 y 5 de diciembre) reprodujeron fallos pasando a los hooks el JSON que manda Claude Code. Todos están corregidos y cada caso quedó como prueba en `tests/review_regressions.sh` y `tests/review2_regressions.sh`.
- Probado sobre una copia del repo real de Rumbo (proyecto propio de Alvaro, no de cliente).
- No verificado todavía: una sesión real de Claude Code con el plugin instalado. `tests/live/run` (16 dic) ya lo prueba con `claude -p`; falta correrlo en una máquina con sesión iniciada.

## Historia corta

- v1 (4 dic): las 6 tareas con pruebas propias, construidas por rondas entre el lead y el implementador en GitHub Actions.
- v2 (4 dic): reescritura tras la investigación y la primera revisión: bloqueo desde el primer intento, `INDEX.md`, hook `Stop`, sin dependencia de `jq`.
- v2.2 (16 dic): ideas de las entradas ganadoras. Antes del primer cambio en una carpeta con reglas, ese cambio se rechaza una vez con las reglas (el contexto de PreToolUse llega después de que corre la herramienta). Las reglas de una carpeta que nombra el mensaje llegan con el mensaje. Batería de sesiones reales en `tests/live/run`.
- v2.1 (5 dic): correcciones de las dos revisiones; quitar una regla siempre pasa por el usuario; carga de reglas en una sola pasada (unas 5 veces más rápido con 150 reglas); `./demo`.
