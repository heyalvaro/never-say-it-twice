**Their words:**

1. never-say-it-twice/tests on  dev took 2s 

❯ bash m1_recall.sh
sed: 1: "/var/folders/35/nl0v6k3 ...": invalid command code f

2. no veo ninguno que diga needs-alvaro
3. que hago cuando reviso cada uno?

**What I did:**

- Encontré la causa del error en su Mac: el código usa `sed -i` y una dirección que solo existe en GNU sed (`0,/re/`), en `solution/scripts/lib.sh` y `tests/m1_recall.sh`. En macOS eso falla, y el reto exige macOS o Linux.
- Agregué a `CLAUDE.md` la regla de que todo script sea portable entre macOS y Linux, con la lista de cosas que no se deben usar.
- Creé el workflow `Tests`. Corre todas las pruebas en Ubuntu y en macOS sobre `dev` al terminar cada ronda, sin usar Claude.
- Hice que cada ronda fusione `main` en `dev` antes de trabajar (merge, nunca rebase), para que los Claude lean las reglas al día.
- Abrí un issue `lead-review` para que el implementador corrija la compatibilidad con macOS.

**Files changed:**

- CLAUDE.md
- .github/workflows/tests.yml
- .github/workflows/round.yml
- .worklog/2026-12-04T175334Z-compatibilidad-macos.md

**Where it stands:**

En marcha: el implementador tiene la corrección de macOS como prioridad.
