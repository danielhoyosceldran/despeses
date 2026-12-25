# Technical Debt

Los `BL-xxx` son entradas de `backlog.csv`.

## Debt Ledger

| Item | Location | Type | Risk | Effort | Priority | Status |
|---|---|---|---|---|---|---|
| **TD-01** Cargar otra página recrea la lista y puede saltar al principio | `expenses_screen.dart`, `NotificationListener` de la lista | Bug | Alto: visible | Bajo | P1 | Hecho (2026-12-24) |
| **TD-02** Cada página relee todas las anteriores | `expense_repository.dart`, `ExpenseWindow` | Rendimiento | Medio | Medio | P1 | Hecho (2026-12-24) |
| **TD-03** Buscar en todo el historial carga todas las filas | `expenses_screen.dart`, `_watch` | Rendimiento | Medio | Medio | P2 | Hecho (2026-12-25); en el S24, de 384 / 401 a 320 / 326 ms |
| **TD-04** La sección de evento repite la misma consulta 4-6 veces | `analytics_events.dart`, `EventAnalytics.summary` | Rendimiento | Bajo | Bajo | P2 | Hecho (2026-12-24) |
| **TD-05** 547 líneas de analytics que ninguna pantalla usa | `analytics_{cashflow,timeseries,behavior,payment,dashboard}.dart` | Código sin uso | Bajo | Bajo | P3 | Hecho (2026-12-25): borradas |
| **TD-06** Caché de referencia invalidada a mano (BL-049) | `reference_data_cache.dart` | Diseño | Medio | Medio | P2 | Hecho (2026-12-25) |
| **TD-07** Dependencia circular | `database.dart` ↔ `backup_service.dart` | Arquitectura | Bajo | Bajo | P3 | Hecho (2026-12-25) |
| **TD-08** Al borrar el evento elegido en Analytics, el desplegable apunta un frame a un evento que ya no existe (en debug salta un assert) | `analytics_sections.dart`, `initialValue: _selectedEventId` | Bug | Bajo | Bajo | P3 | Hecho (2026-12-25) |
| **TD-09** Un presupuesto, objetivo o gráfico calculado justo después de cambiar las categorías podía usar el árbol anterior | `category_repository.dart`, `descendantMap` | Bug | Medio: cifras | Bajo | P2 | Hecho (2026-12-25) |

## Smell Inventory

| Smell | Location | Refactoring | Status |
|---|---|---|---|
| Clave de mes `YYYY-MM` duplicada | `dashboard_screen.dart` (2), `budgets_screen.dart`, `perf_seed.dart` | Usar `monthKeyOf` | Hecho (2026-12-25) |
| Signo de un movimiento repetido | `analytics_events.dart`, `timeline` | Usar `spentContribution` | Hecho (2026-12-24) |
| Pantallas de más de 1.000 líneas | `dashboard_screen.dart`, `expense_entry_screen.dart` | Extraer solo cuando haya que cambiarlas | Aplazado |

## Sprout / Wrap Register

Nada registrado.

## Debt Budget & Broken-Windows Policy

Se decide en la fase 8.

## Adopted Conventions

- Un bug encontrado al fijar comportamiento se fija tal cual, se apunta aquí y se arregla en un commit aparte.
