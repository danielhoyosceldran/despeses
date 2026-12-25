# Architecture Optimization Plan

## Context

- **Inicio:** 2026-12-24.
- **App:** Flutter, Riverpod y Drift/SQLite, local y sin servidor. Sin llamadas de red.
- **Alcance:** toda la app. Se respetan `CLAUDE.md` y [database_baseline.md](database_baseline.md): no se cambia el esquema (sigue en v12).
- **Caminos calientes:** lista de Movimientos con historial largo (cargar más y buscar) y Analytics de un evento.
- **Evidencia de partida:** auditoría del 2026-12-24 con el dataset de `perf_seed` (9.499 movimientos).
- **Mode:** skills-installed.

## Phase Status

| Phase | Skill | Status | Artifact | Date |
|---|---|---|---|---|
| 1 | working-with-legacy-code | done | TESTING.md, TECH-DEBT.md, performance.md | 2026-12-24 |
| 2 | clean-architecture | done (TD-06, TD-07 y TD-09) | TECH-DEBT.md | 2026-12-25 |
| 3 | software-design-philosophy | done (TD-05) | TECH-DEBT.md | 2026-12-25 |
| 4 | refactoring-patterns | deferred: reagrupar la lista por días solo se nota con miles de filas | performance.md | 2026-12-25 |
| 5 | system-design | done (TD-02, TD-03 y TD-04 medidos en el S24; la búsqueda mejora sin llegar a 250 ms) | performance.md | |
| 6 | ddia-systems | done: solo auditoría, sin cambios (consultas e índices medidos en la fase 1) | performance.md | 2026-12-25 |
| 7 | release-it | skipped: no hay llamadas externas | — | 2026-12-24 |
| 8 | pragmatic-programmer | awaiting-evidence (hay tests que cuentan lecturas; faltan confirmar los presupuestos) | performance.md, TESTING.md | |

Statuses: pending · in-progress · awaiting-evidence · done · deferred: <reason> · skipped: <reason>

Fase 1, por separado:

- **Comportamiento fijado:** hecho. Desbloquea las fases 2-4.
- **Medición en profile en el móvil:** hecha en un Galaxy S24. Desbloquea las fases 5-6. Los presupuestos siguen siendo propuestas.

## Key Decisions

| Date | Phase | Decision | Rationale |
|---|---|---|---|
| 2026-12-24 | Intake | Saltar la fase 7 | Petición del usuario: solo si había llamadas externas, y no las hay |
| 2026-12-24 | 1 | Medir con una copia aislada, `com.dceldran.despeses.perf` | Aprobado por el usuario: la app real y sus datos no se tocan |
| 2026-12-24 | 1 | No usar `flutter run` ni `flutter drive` para medir | Pueden desinstalar el paquete equivocado |
| 2026-12-24 | 1 | El sufijo `.perf` lo pone Gradle según el punto de entrada | Así no depende de acordarse de una opción |
| 2026-12-24 | 5 | Empezar por TD-02 antes que por las fases 2-4 | Elegido por el usuario: toca el mismo código que TD-01 |
| 2026-12-24 | 5 | Una escritura relee todas las filas cargadas | Mantiene la lista fiel a la BD sin lógica de mezcla; cuesta lo mismo que antes |
| 2026-12-25 | 5 | La búsqueda sigue leyendo todas las filas, pero solo convierte las que coinciden | Convertir es lo caro; así el filtro es el mismo y seguir tecleando no relee la BD |
| 2026-12-25 | 2 | La caché de referencia son consultas vivas de Drift, no un `tableUpdates` que la vacía | Ese aviso llega después de que la escritura termine: una lectura inmediata vería datos viejos |
| 2026-12-24 | 1 | El salto de scroll (TD-01) se fija tal cual y se arregla aparte | Regla del método: no mezclar red de seguridad y cambios |

## Next Actions

- [x] Medir en el Galaxy S24 y rellenar «Baselines & Budgets» de `performance.md` (Claude, 2026-12-24)
- [x] Desinstalar la copia `.perf` al acabar (Claude, 2026-12-24)
- [x] Arreglar TD-01 en un cambio propio (Claude, 2026-12-24)
- [x] Leer solo la página nueva al cargar más, TD-02 (Claude, 2026-12-24)
- [x] Leer una sola vez los movimientos del evento, TD-04 (Claude, 2026-12-24)
- [x] Convertir solo las filas que coinciden al buscar, TD-03 (Claude, 2026-12-25)
- [x] Que la caché de referencia se actualice sola, TD-06 (Claude, 2026-12-25)
- [x] Romper la dependencia circular entre la base de datos y los backups, TD-07 (Claude, 2026-12-25)
- [x] Que el desplegable de eventos no apunte a un evento borrado, TD-08 (Claude, 2026-12-25)
- [x] Que `descendantMap` vea el árbol recién escrito, TD-09 (Claude, 2026-12-25)
- [ ] Pasar [PRUEBAS-MOVIL.md](PRUEBAS-MOVIL.md) en el móvil (Daniel)
- [x] Medir TD-03 en el Galaxy S24 (`ui.searchWholeHistory`): p50 320 / 326 ms (Claude, 2026-12-25)
- [ ] Decidir si la búsqueda se sigue optimizando o se cambia su objetivo de 250 ms
- [ ] Confirmar los presupuestos propuestos (Daniel)
- [x] Borrar el analytics sin pantalla, TD-05: autorizado por Daniel (Claude, 2026-12-25)
