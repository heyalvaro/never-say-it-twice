**Their words:**

listo

**What I did:**

- Confirmé que el secreto `CLAUDE_CODE_OAUTH_TOKEN` ya existe en el repo.
- Lancé la ronda 1 a mano desde Actions. El job `lead` falló a los pocos segundos.
- Agregué `show_full_output: true` al workflow para ver el error completo y lancé la ronda 2.
- En el log de la ronda 2, Claude Code responde "Invalid auth token" (`invalid_credential_header`): el valor guardado en el secreto no es un token válido. Lo más probable es que al copiarlo se hayan colado espacios, saltos de línea o texto de más.

**Files changed:**

- .github/workflows/round.yml
- .worklog/2026-12-04T170903Z-primera-ronda-falla-token.md

**Where it stands:**

Bloqueado: Alvaro tiene que volver a pegar en el secreto solo el token. Después yo relanzo la ronda.
