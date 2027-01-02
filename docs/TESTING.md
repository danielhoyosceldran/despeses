# Testing

## Test Strategy

- `flutter analyze` y `flutter test` tienen que salir limpios antes de cada commit.
- Los tests usan una base SQLite en memoria (`NativeDatabase.memory()`) y sustituyen `databaseProvider`. No hay mocks de repositorios.
- El rendimiento se mide aparte, en un móvil y en modo profile: ver [performance.md](performance.md).

## Safety Net Map

| Module | Pinned behaviors | Test files | Gaps |
|---|---|---|---|
| `expenses_screen.dart` | Primera página, orden, totales de todo el historial, refresco tras un borrado, búsqueda en todo el historial (sintaxis, totales, escrituras, selección múltiple, pestaña oculta, error y reintento, filas convertidas), vuelta arriba al buscar o filtrar y scroll estable al cargar más (TD-01), orden de las páginas, escrituras y selección múltiple con varias páginas cargadas | `test/presentation/transactions_paging_test.dart`, `transactions_screen_test.dart` | — |
| `expense_repository.dart` | Filtros, paginación keyset, ventana viva por páginas (filas leídas, escrituras a la vez), filas sin convertir para la búsqueda y vínculos de reembolsos | `test/domain/expense_repository_test.dart`, `expense_window_test.dart`, `refund_links_test.dart` | — |
| `transaction_search.dart` | Sintaxis, acentos e importes | `test/domain/transaction_search_test.dart` | — |
| `eventSectionProvider` | Total, ahorro, coste por día, evolución, fuera de rango, orden, movimientos programados y una sola lectura | `test/presentation/analytics_event_section_test.dart` | — |
| `analytics_events.dart` | Total, ahorro, coste por día y fuera de rango | `test/domain/analytics/scope_test.dart` | Variante por proyecto |
| `analytics_query.dart` | Los agregados en SQL dan lo mismo que sumar fila a fila: por mes, categoría, etiqueta y presupuesto; los movimientos programados no cuentan | `test/domain/analytics/aggregate_parity_test.dart`, `scheduled_test.dart` | — |
| `reference_data_cache.dart` | Crear, renombrar, borrar y reordenar en las seis listas y leer justo después, escritura a mitad de una lectura, transacciones, conexión nueva y en segundo plano, y ninguna relectura al escribir movimientos. Desde Ajustes, solo categorías (Movimientos) y eventos (Analytics) | `test/domain/reference_data_cache_test.dart`, `test/presentation/reference_data_refresh_test.dart` | Las otras cuatro pantallas de ajustes |
| `category_repository.dart` | `descendantMap`: leer justo después de escribir, escritura a mitad de una lectura y ninguna relectura sin cambios. Mover los usos a «Otros» al crear una subcategoría | `test/domain/category_descendants_test.dart`, `taxonomy_repository_test.dart` | — |
| `wish_repository.dart` | Etiquetas, enlaces y foto, previsualización por categoría, ascendientes y etiquetas, compra en una sola transacción y cambios de su categoría | `test/domain/wish_repository_test.dart` | — |
| `interest.dart` | Interés simple y compuesto, periodos de cálculo y pago, tramos seguidos o desactivados, valores anotados, meses cortos y puntos de la gráfica | `test/domain/investments/interest_test.dart` | — |
| `investment_repository.dart` | Ahorros con cuenta destino, borrado, cierre del tramo anterior y solapes | `test/domain/investment_repository_test.dart` | — |
| Inversiones (pantallas) | Alta, valor anotado, primer tipo de interés, cuenta destino y borrado | `test/presentation/investments_test.dart` | — |
| `link_metadata.dart`, `link_reader.dart` | JSON-LD, Open Graph, microdatos, formatos de precio, redirecciones, juego de caracteres, rechazos y espera máxima, contra un servidor local | `test/domain/links/link_metadata_test.dart` | — |
| Lista de deseos (pantallas) | Dorado en Mes, Presupuestos y Análisis, botón ✕ (lado y deshacer), rellenar solo lo vacío, página que no responde y «Lo he comprado» | `test/presentation/wishlist_test.dart` | Fotos del móvil y de una web |
| `dashboard_screen.dart` | Lista perezosa, cabecera al desplazar y pausa con la pestaña oculta | `test/presentation/dashboard_performance_test.dart` | — |
| `database.dart`, `database_files.dart`, `backup_service.dart` | Migraciones, copia previa a migrar (nombre, carpeta y contenido) y restauración | `test/data/`, `test/domain/backup/` | — |

## Characterization Backlog

- [x] Selección múltiple con varias páginas cargadas (2026-12-24)
- [x] `ReferenceDataCache`: qué se ve tras cada escritura (2026-12-25, TD-06)

## CI Gates

Ninguna todavía: no hay CI (BL-051). Se decide en la fase 8.
