# Plan

Plugin de Claude Code para el reto "Never say it twice" (Proxify Hackathon 2026).
Meta: terminar las 6 tareas entre el viernes 4 y el sábado 5 de diciembre; domingo a martes, pulido, README y video.
Se califica la rama `main` al cierre: miércoles 9 dic, 09:00 CET (martes 8 en la noche, hora Costa Rica).

Nota (v2, 5 dic): el diseño de abajo se ajustó tras dos revisiones independientes: bloqueo desde el primer intento, lecciones solo cuando son casi seguras, y quitar una regla siempre pasa por el usuario. El README describe el comportamiento actual.

## Diseño

Todo vive en `solution/`. Sin llamadas a red ni a modelos externos: solo hooks, skills, comandos y scripts locales.
El plugin guarda lo que aprende en el proyecto donde se usa, en `.claude/nsit/` (una regla por archivo Markdown con
frontmatter), y propone cambios a `CLAUDE.md` cuando una regla debe vivir ahí.

Cada regla guarda:
- `text`: la regla en una línea.
- `why`: la razón.
- `who` y `when`: quién la dijo y cuándo (fecha local).
- `source`: de dónde salió (mensaje del usuario, fallo de un comando, revisión).
- `scope`: dónde aplica (globs de rutas, tipo de tarea o herramienta). Vacío = todo el proyecto.
- `until`: condición de fin (fecha, rama fusionada, archivo que existe o desaparece, texto que aparece en el código).
- `status`: active | expired | stale | superseded (con `superseded_by`).
- `avoid`: la acción que se bloquea (un comando o una ruta). Se bloquea desde el primer intento, con el motivo.
- `violations`: cuántas veces se bloqueó.

Nunca guarda secretos: filtro de valores de `.env`, llaves, tokens y patrones conocidos antes de escribir.

## Hitos (uno por tarea calificada)

| Hito | Tarea | Mecanismo principal | Prueba que lo demuestra |
|---|---|---|---|
| M1 | Recordar qué se acordó y por qué | Hook `UserPromptSubmit` detecta decisiones ("de ahora en adelante", "no toques X hasta Y", "porque…") y pide a Claude registrarlas con un skill; `SessionStart` las trae de vuelta | `tests/m1_*.sh` |
| M2 | Saber cuándo una regla deja de aplicar | Evaluador de `until` en `SessionStart` y `PreToolUse`; detector de reglas obsoletas (rutas o comandos que ya no existen en el código) | `tests/m2_*.sh` |
| M3 | Aplicar la regla solo donde corresponde | `PreToolUse` en Edit/Write/Bash inyecta solo las reglas cuyo `scope` coincide con la ruta o comando | `tests/m3_*.sh` |
| M4 | Aprender de lo que falló | `PostToolUse`/`PostToolUseFailure` en Bash: guarda el comando fallido y, cuando se corrige, la forma correcta como regla | `tests/m4_*.sh` |
| M5 | Mantener las instrucciones limpias | Al guardar, busca reglas parecidas o contradictorias y reemplaza en vez de duplicar; propone editar la línea vieja de `CLAUDE.md` | `tests/m5_*.sh` |
| M6 | Impedir que una regla se rompa otra vez | `PreToolUse` niega (`permissionDecision: deny` con motivo) la acción que la regla evita, desde el primer intento | `tests/m6_*.sh` |
| M7 | Entrega | README propio, `./check` sin FAIL, demo con `./try-plugin`, video | checklist del README del reto |

## Extensiones (si sobra tiempo)
- Convertir un comando que falla seguido en instrucción.
- Retirar reglas que nunca se usan.
- Respaldar una regla con una prueba o lint cuando aplique.
