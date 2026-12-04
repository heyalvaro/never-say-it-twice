**Their words:**

(ninguno: esta revisión la disparó el recordatorio que programé, no un mensaje de Alvaro)

**What I did:**

- Revisé la cadena: entre las 20:00 y las 20:15 UTC avanzó de la ronda 6 a la 12 con trabajo real, sin bucle vacío. Hay un issue abierto de hito listo para revisión (#13, M4).
- Cloné `dev` en limpio y corrí las 13 pruebas: todas pasan en Linux. `./check` tiene 1 FAIL: el README.md de la raíz sigue siendo el brief del reto, aunque el implementador había dicho que lo reemplazó.
- Comenté en el issue #17 lo del README para que el lead lo pida en la siguiente ronda.
- Las corridas del día llegaron al tope de 40. Lo subí a 60 y lancé una ronda a mano para el README.
- Lancé a mano el workflow `Tests`, porque las corridas automáticas que había eran viejas y anteriores a las correcciones.
- Programé una revisión en 25 minutos para confirmar el README, `./check` y macOS.

**Files changed:**

- .github/workflows/round.yml
- .worklog/2026-12-04T203020Z-pruebas-verdes-readme-pendiente.md

**Where it stands:**

Casi listo: falta el README y la confirmación de macOS. Después queda lo de Alvaro: el video, pasar `dev` a `main`, hacer el repo público y enviar.
