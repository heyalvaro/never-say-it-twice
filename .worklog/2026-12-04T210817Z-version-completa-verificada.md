**Their words:**

es para no estar viendo los issues

(Después, esta revisión la disparó el recordatorio que programé.)

**What I did:**

- Cloné `dev` en limpio. Las 13 pruebas pasan en Linux, pero `./check` fallaba porque el README.md de la raíz seguía siendo el brief: el implementador lo había escrito, pero el workflow solo guardaba `solution/`, `tests/`, PROGRESS, PLAN y el work log, y el README se perdió.
- Escribí yo el README del plugin (qué hace por cada tarea, instalación, qué escribe y dónde, sin red, cómo probarlo, límites) y lo subí a `dev`. `./check` quedó "All good".
- Cambié `round.yml` para que guarde todo lo que Claude deje sin commitear, salvo `.round/`.
- Lancé `Tests` a mano: en macOS fallaba solo `m4_learn`, porque el `wc -l` de macOS agrega espacios y la comparación con `0` no cuadraba. Lo corregí en la prueba con `tr -d ' '`.
- Volví a lanzar `Tests`: verde en Ubuntu y en macOS.
- Puse `AUTOPILOT=off`: la versión está completa y ya no hace falta gastar más uso en rondas.

**Files changed:**

- README.md (en dev)
- tests/m4_learn.sh (en dev)
- .github/workflows/round.yml
- .worklog/2026-12-04T210817Z-version-completa-verificada.md

**Where it stands:**

Versión completa verificada. Esperando a Alvaro: probarla en su Mac, grabar el video, pasar `dev` a `main`, hacer el repo público y enviar.
