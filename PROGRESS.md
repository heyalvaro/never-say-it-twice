# Progress

- [x] M1 Recordar qué se acordó y por qué (hooks, save-rule con filtro de secretos, skill record-rule; pruebas tests/m1_*.sh)
- [x] M2 Saber cuándo una regla deja de aplicar (evaluate-until.sh, detect-stale.sh, cableados en SessionStart y PreToolUse; pruebas tests/m2_*.sh)
- [ ] M3 Aplicar la regla solo donde corresponde
- [ ] M4 Aprender de lo que falló
- [ ] M5 Mantener las instrucciones limpias
- [ ] M6 Impedir que una regla se rompa otra vez
- [ ] M7 Entrega (README, ./check, video)

## Notas
- Rama de trabajo: `dev`. Alvaro aprueba cada hito y fusiona en `main`.
- M1 usa `jq` y bash; las reglas viven en `.claude/nsit/<id>.md` del proyecto donde se usa.
- Pendiente de M1: el skill pide a Claude llamar a `save-rule.sh`; no se probó dentro de una sesión real de Claude.
- M2: gramática de `until` estricta (`date:`, `branch-merged:`, `file-exists:`, `file-missing:`, `text-present:PATH::TEXTO`); una condición rara o rota nunca vence la regla. `date:` vence el día después. `stale` = ruta citada entre backticks, script `npm run X` o glob de `scope` que ya no existe.
- M2 sin probar en una sesión real de Claude (solo con scripts y fixtures).
