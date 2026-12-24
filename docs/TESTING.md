# Testing

## Test Strategy

- `flutter analyze` y `flutter test` tienen que salir limpios antes de cada commit.
- Los tests usan una base SQLite en memoria (`NativeDatabase.memory()`) y sustituyen `databaseProvider`. No hay mocks de repositorios.
- El rendimiento se mide aparte, en un móvil y en modo profile: ver [performance.md](performance.md).

## Safety Net Map

| Module | Pinned behaviors | Test files | Gaps |
|---|---|---|---|
| `expenses_screen.dart` | Primera página, orden, totales de todo el historial, refresco tras un borrado, búsqueda en todo el historial, vuelta arriba al buscar o filtrar y scroll estable al cargar más (TD-01) | `test/presentation/transactions_paging_test.dart`, `transactions_screen_test.dart` | Selección múltiple tras cargar más páginas |
| `expense_repository.dart` | Filtros, paginación keyset y vínculos de reembolsos | `test/domain/expense_repository_test.dart`, `refund_links_test.dart` | — |
| `transaction_search.dart` | Sintaxis, acentos e importes | `test/domain/transaction_search_test.dart` | — |
| `eventSectionProvider` | Total, ahorro, coste por día, evolución, fuera de rango, orden y movimientos programados | `test/presentation/analytics_event_section_test.dart` | — |
| `analytics_events.dart` | Cálculos por separado | `test/domain/analytics/scope_test.dart` | Variante por proyecto |
| `dashboard_screen.dart` | Lista perezosa, cabecera al desplazar y pausa con la pestaña oculta | `test/presentation/dashboard_performance_test.dart` | — |
| `database.dart` | Migraciones y restauración | `test/data/`, `test/domain/backup/` | — |

## Characterization Backlog

- [ ] Selección múltiple con varias páginas cargadas (riesgo medio, antes de cambiar la paginación)
- [ ] `ReferenceDataCache`: qué pantallas ven datos viejos sin invalidar (riesgo medio, antes de TD-06)

## CI Gates

Ninguna todavía: no hay CI (BL-051). Se decide en la fase 8.
