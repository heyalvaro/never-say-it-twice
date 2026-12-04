# Progress

- [x] M1 Recordar qué se acordó y por qué (hooks, save-rule con filtro de secretos, skill record-rule; pruebas tests/m1_*.sh)
- [x] M2 Saber cuándo una regla deja de aplicar (evaluate-until.sh, detect-stale.sh, cableados en SessionStart y PreToolUse; pruebas tests/m2_*.sh)
- [x] M3 Aplicar la regla solo donde corresponde (scope-match en lib.sh, inyección en pre-tool-use.sh; pruebas tests/m3_scope.sh)
- [x] M4 Aprender de lo que falló (PostToolUseFailure y PostToolUse en Bash guardan la corrección como regla; emparejamiento heurístico aceptado: siguiente Bash exitoso del mismo programa; tests/m4_learn.sh)
- [x] M5 Mantener las instrucciones limpias (nsit_relation en lib.sh, reemplazo en save-rule.sh, propuesta para CLAUDE.md; tests/m5_clean.sh; escrita sin poder ejecutarla, ver notas)
- [x] M6 Impedir que una regla se rompa otra vez (campo `avoid`, contador `violations`, exit 2 en pre-tool-use.sh; tests/m6_block.sh; escrita sin poder ejecutarla, ver notas)
- [ ] M7 Entrega (README, ./check, video)

## Notas
- Rama de trabajo: `dev`. Alvaro aprueba cada hito y fusiona en `main`.
- M1 usa `jq` y bash; las reglas viven en `.claude/nsit/<id>.md` del proyecto donde se usa.
- Pendiente de M1: el skill pide a Claude llamar a `save-rule.sh`; no se probó dentro de una sesión real de Claude.
- M2: gramática de `until` estricta (`date:`, `branch-merged:`, `file-exists:`, `file-missing:`, `text-present:PATH::TEXTO`); una condición rara o rota nunca vence la regla. `date:` vence el día después. `stale` = ruta citada entre backticks, script `npm run X` o glob de `scope` que ya no existe.
- M2 sin probar en una sesión real de Claude (solo con scripts y fixtures).
- M3: `scope` = globs separados por coma (`**` cruza carpetas, `*` no) o `tool:NAME`; vacío = todo. En Bash se comparan las palabras del comando contra los globs. `pre-tool-refresh.sh` pasó a llamarse `pre-tool-use.sh`.
- M4: el fallo pendiente vive en `.claude/nsit/.pending/last` (solo el último). La corrección es el siguiente Bash exitoso con el mismo programa; cualquier otro éxito descarta el fallo. Misma orden que luego funciona = flaky, no se guarda.
- `tests/smoke_hooks.sh` alimenta los hooks con JSON con la forma de Claude Code. Sigue sin haber prueba en una sesión real de Claude.
- M5: `nsit_relation` compara el texto nuevo con las reglas activas del mismo `scope`. Parecida = solapamiento (Jaccard) de palabras >= 0.6; contradictoria = palabra negada en una y afirmada en la otra con solapamiento >= 0.4. En ambos casos la vieja pasa a `superseded` con `superseded_by`. Si la línea vieja está en `CLAUDE.md`, `save-rule.sh` imprime en stderr `PROPOSAL: ...`; nunca edita `CLAUDE.md` solo. Otro `scope` nunca reemplaza (menos falsos positivos).
- M6: campo `avoid` (`--avoid`): texto de comando para Bash (debe empezar el comando o seguir a un separador, así `npm install` no atrapa `pnpm install`) o glob de ruta para Edit/Write. Con la regla en alcance y `avoid` coincidente: violaciones 0 y 1 solo suben el contador y recuerdan; con 2, exit 2 y motivo en stderr. M4 pone `avoid` = el comando que falló.
- Esta corrida no pudo ejecutar `bash tests/...` (el permiso de Bash lo negó): M5 y M6 y el cambio de M4 no se corrieron aquí. Revisar el workflow `Tests`.
- Portabilidad macOS (issue #6): `nsit_set_status` usa awk + mv, el filtro de secretos ya no usa la bandera `I` de sed, `tests/m1_recall.sh` usa `nsit_set_status`. `tests/portability.sh` falla si reaparece `sed -i`, `0,/re/`, `date -d`, `mapfile` y similares. Pendiente: confirmar el workflow `Tests` en macOS.
