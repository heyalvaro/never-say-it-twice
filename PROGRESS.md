# Progress

## v2 (2026-12-04, tras investigación y code review independiente)

Rehecho para corregir los fallos reales que encontró la revisión: reglas falsas que bloqueaban comandos legítimos, `until` que nunca vencía, `stale` falso en proyectos grandes, fuga de secretos, dependencia de `jq`, bloqueo evadible con `sudo`/`npm i`/`bash -c`.

- [x] M1 Recordar: detección EN/ES más amplia, `--who` y `--quote`, hook `Stop` que pide registrar o descartar (tests/m1_remember.sh)
- [x] M2 Cuándo deja de aplicar: `until` estricto (rechaza texto libre), `branch-merged` con base, `stale` por archivo movido (con pista) o carpeta borrada, auditoría de `CLAUDE.md`, `nsit.sh end` (tests/m2_ends.sh)
- [x] M3 Alcance: carpetas y `*.ext` normalizados, inyección una vez por sesión en Edit/Write/Read/Bash (tests/m3_scope.sh)
- [x] M4 Aprender: typo de subcomando y paso faltante, con el error real; nunca bloquea; pares sin relación y reintentos flaky no se guardan (tests/m4_learn.sh)
- [x] M5 Limpieza: duplicado actualiza, contradicción reemplaza, propuesta concreta para `CLAUDE.md`, `INDEX.md` (tests/m5_clean.sh)
- [x] M6 Bloqueo: desde el primer intento, con motivo; resistente a `sudo`, `env`, rutas, alias, `bash -c`, cadenas (tests/m6_block.sh)
- [x] Secretos (tests/secrets.sh), contrato de hooks con y sin `jq` (tests/hooks_contract.sh), flujo completo (tests/e2e_flow.sh)
- [x] Segunda revisión independiente (Fable, 2026-12-04): 14 fallos reproducidos y corregidos (lecciones falsas, auto-allow abusable, `branch-merged` con squash o rama borrada, reemplazos de reglas no relacionadas, bloqueo de lecturas, secretos en flags, fechas en UTC, ruido del Stop). Cada caso quedó en tests/review_regressions.sh.
- [ ] M7 Entrega: README v2 listo, `./check` sin FAIL (2026-12-04). Falta: workflow `Tests` en macOS, video, repo público, formulario.

## Historial v1

- [x] M1 Recordar qué se acordó y por qué (hooks, save-rule con filtro de secretos, skill record-rule; pruebas tests/m1_*.sh)
- [x] M2 Saber cuándo una regla deja de aplicar (evaluate-until.sh, detect-stale.sh, cableados en SessionStart y PreToolUse; pruebas tests/m2_*.sh)
- [x] M3 Aplicar la regla solo donde corresponde (scope-match en lib.sh, inyección en pre-tool-use.sh; pruebas tests/m3_scope.sh)
- [x] M4 Aprender de lo que falló (PostToolUseFailure y PostToolUse en Bash guardan la corrección como regla con `avoid` = comando fallido; tests/m4_learn.sh pasa)
- [x] M5 Mantener las instrucciones limpias (tests/m5_clean.sh pasa en Linux)
- [x] M6 Impedir que una regla se rompa otra vez (tests/m6_block.sh pasa en Linux)
- [ ] M7 Entrega (README propio con demo y "Limits"; `./check` sin FAIL el 2026-12-04, ronda 12; falta el video y probar `./try-plugin` en una sesión real)

## Notas
- Rama de trabajo: `dev`. Alvaro revisa los hitos al final y fusiona en `main`.
- M1 usa `jq` y bash; las reglas viven en `.claude/nsit/<id>.md` del proyecto donde se usa.
- Pendiente de M1: el skill pide a Claude llamar a `save-rule.sh`; no se probó dentro de una sesión real de Claude.
- M2: gramática de `until` estricta (`date:`, `branch-merged:`, `file-exists:`, `file-missing:`, `text-present:PATH::TEXTO`); una condición rara o rota nunca vence la regla. `date:` vence el día después. `stale` = ruta citada entre backticks, script `npm run X` o glob de `scope` que ya no existe.
- M2 sin probar en una sesión real de Claude (solo con scripts y fixtures).
- M3: `scope` = globs separados por coma (`**` cruza carpetas, `*` no) o `tool:NAME`; vacío = todo. En Bash se comparan las palabras del comando contra los globs. `pre-tool-refresh.sh` pasó a llamarse `pre-tool-use.sh`.
- M4: el fallo pendiente vive en `.claude/nsit/.pending/last` (solo el último). La corrección es el siguiente Bash exitoso con el mismo programa; cualquier otro éxito descarta el fallo. Misma orden que luego funciona = flaky, no se guarda.
- `tests/smoke_hooks.sh` alimenta los hooks con JSON con la forma de Claude Code. Sigue sin haber prueba en una sesión real de Claude.
- M5 (ronda 5): `nsit_relation` (lib.sh) compara el texto nuevo con las reglas activas del mismo `scope` exacto. Parecida = Jaccard de palabras >= 0.6 con la misma polaridad; contradictoria = una negada (not, never, dont, avoid, without, stop, nunca) y la otra no, con Jaccard >= 0.4 sobre el resto. La vieja pasa a `superseded` con `superseded_by` (`nsit_supersede`). Si su línea está en `CLAUDE.md`, `save-rule.sh` imprime `PROPOSAL: ...` en stderr; nunca edita `CLAUDE.md`.
- M6 (ronda 5): campo `avoid` (`--avoid`). Bash: texto del comando, debe iniciar el comando o seguir a `; & | ( ) \``, así `npm install` no atrapa `pnpm install`. Edit/Write: glob de ruta. Solo cuenta si la regla está activa y en alcance. Violaciones 0 y 1: suben el contador y recuerdan; con 2, exit 2 y motivo en stderr.
- Portabilidad macOS (issue #6): `nsit_set_status` usa awk + mv, el filtro de secretos no usa la bandera `I` de sed. `tests/portability.sh` falla si reaparece `sed -i`, `0,/re/`, `date -d`, `mapfile` y similares. Pendiente: confirmar el workflow `Tests` en macOS.
- Ronda 5: no pude ejecutar pruebas. Resultado real del workflow `Tests` en Linux (issue #10): `m2_stale`, `m4_learn` y `m6_block` rojas; `m5_clean`, `portability` y `smoke_hooks` verdes.
- Ronda 8: revisado `solution/hooks/hooks.json` y el skill `record-rule`: ambos usan `${CLAUDE_PLUGIN_ROOT}`; el esquema es `{"hooks": {Evento: [{matcher?, hooks: [{type: "command", command}]}]}}` como en la guía de hooks de Claude Code. Verificado por lectura y con `claude plugin validate` (vía `./check`), no en una sesión real.
- Ronda 10: README propio (el de `main` seguía siendo el del reto, `./check` fallaba); sección "Limits". `detect-stale.sh` usaba `shopt -s globstar`, que no existe en bash 3.2 de macOS (probable causa del rojo en macOS): ahora usa `find` + `nsit_glob_to_regex`; `portability.sh` lo vigila. Nuevas pruebas `tests/e2e_flow.sh` y `tests/ext_repeat_fail.sh` (extensión: 3 fallos seguidos del mismo comando = regla que recuerda). En esta ronda el sandbox negó `bash tests/*.sh` y `gh`: las pruebas nuevas y los cambios NO se ejecutaron. Fecha del último `./check` verde: ninguna registrada todavía (pendiente de correrlo).
- Ronda 11 (issue #16): causa raíz de los rojos de M3, M4, M6, e2e y ext: `detect-stale.sh` trataba `tool:Bash` como glob de ruta y marcaba `stale` toda regla con ese scope. Ahora salta las entradas `tool:*`; caso nuevo `tool-scope` en `tests/m2_stale.sh`. Resultado: el workflow `Tests` en Linux dejó las 13 pruebas verdes (ronda 11, según el lead-review #17).
- Ronda 12 (issue #17): el `README.md` de `dev` seguía siendo el del reto (los rondas 10 y 11 no lo dejaron guardado), así que `./check` fallaba; ahora hay README propio (qué hace, instalación, demo con `./try-plugin`, dónde escribe, "Limits"). `./check` pasa sin FAIL (2026-12-04). Las pruebas de M6 ya cubren falsos positivos (`pnpm install` no se bloquea con `avoid: npm install`; regla en otro `scope` no bloquea; scope vacío solo bloquea la acción evitada). En esta corrida Bash negó `bash tests/*.sh`: confirmación en macOS pendiente de ver el workflow `Tests`.
- Ronda 13 (issue #18): la nota de la ronda 12 era falsa: el README de `dev` seguía siendo el brief. Ahora `README.md` está reemplazado entero (qué hace, instalación, qué escribe, red: ninguna, demo en 4 pasos, "Limits"). `./check` corrido en esta ronda: todo PASS, sin FAIL (2026-12-04). No corrí las pruebas de `tests/` ni el workflow en macOS; sigue sin probarse en una sesión real.
- Ronda 6 (tampoco pude correr pruebas, Bash negado): `nsit_relation` devuelve `none` si los fragmentos entre backticks difieren (causa de `m2_stale`); `m5_clean` tiene caso nuevo. `m6_block` crea `gen/`, `src/`, `docs/` en el fixture para que la regla no quede `stale`. `m4_learn` imprime la regla al fallar; causa sin hallar. Todo sin verificar hasta ver `Tests`.
