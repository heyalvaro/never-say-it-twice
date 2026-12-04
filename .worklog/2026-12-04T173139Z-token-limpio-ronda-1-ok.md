**Their words:**

listo

porque sigue dando error?

**What I did:**

- Relancé la ronda 3. Volvió a fallar con `invalid_credential_header`, aunque el secreto se había actualizado a las 11:18 hora Costa Rica. Al copiarlo se sigue colando un espacio o un salto de línea.
- Agregué al workflow un paso que limpia el token antes de usarlo: quita los espacios en blanco, lo enmascara en los logs y verifica que empiece con `sk-ant-oat01-`.
- Relancé la ronda 4 y funcionó. Claude Lead abrió el issue #1 con las prioridades de M1. Según su comentario en el issue, el implementador hizo M1 en `dev` (commit 3e2c06b): guardar reglas con filtro de secretos, detectar decisiones y recordarlas al iniciar sesión, con 3 pruebas que pasan. También preguntó si Alvaro aprueba M1.

**Files changed:**

- .github/workflows/round.yml
- .worklog/2026-12-04T173139Z-token-limpio-ronda-1-ok.md

**Where it stands:**

Funcionando. M1 espera la aprobación de Alvaro.
