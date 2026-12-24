# Improve App Plan

## Context

- **Inicio:** 2026-12-24.
- **App:** gastos y ahorros mensuales, Flutter nativa, moneda única. No refleja el saldo del banco (ver CLAUDE.md, *App philosophy*).
- **Trabajo (elegido en el intake):** «Cuando gasto a lo largo del mes, quiero apuntarlo al momento, para saber en qué se me va el dinero sin tener que reconstruirlo».
- **Lo más tosco:** añadir un movimiento (`lib/presentation/screens/expense_entry/expense_entry_screen.dart`).
- **Roce señalado por el usuario:** saltos entre teclado y paneles. Además: «Me gustaría poner etiquetas siempre y que sea una transición fina».
- **Evidencia:** solo el uso diario del propio usuario. Sin analítica, tickets ni reseñas.
- **Superficies de venta:** ninguna.
- **Fuentes de verdad:** [STYLE.md](../STYLE.md) (estilo) y [LAYOUT.md](../LAYOUT.md) (estructura). `docs/DESIGN.md` recogerá hallazgos y decisiones y enlazará a ellas, sin duplicarlas. Todo cambio de UI actualiza el documento que corresponda en el mismo cambio.
- **Alcance:** fases 1-6 y 9, centradas en el alta de un movimiento.
- **Adaptación de la fase 4:** tokens y widgets Flutter (`AppSpacing`, `AppDimens`, `AppColors`, `TextTheme`) en lugar de CSS.

## Phase Status

| Phase | Skill | Status | Artifact | Date |
|---|---|---|---|---|
| 1 | jobs-to-be-done | done | CUSTOMER.md | 2026-12-24 |
| 2 | ux-heuristics | done | DESIGN.md, EXPERIMENTS.md | 2026-12-24 |
| 3 | design-everyday-things | done | DESIGN.md, EXPERIMENTS.md | 2026-12-24 |
| 4 | refactoring-ui | done | DESIGN.md, EXPERIMENTS.md | 2026-12-24 |
| 5 | microinteractions | done | DESIGN.md, EXPERIMENTS.md | 2026-12-24 |
| 6 | made-to-stick | done | POSITIONING.md, EXPERIMENTS.md | 2026-12-24 |
| 7 | influence-psychology | skipped: la app no tiene superficies de venta | — | 2026-12-24 |
| 8 | high-perf-browser | skipped: app nativa, sin navegador | — | 2026-12-24 |
| 9 | steve-jobs-design-review | awaiting-evidence | PRODUCT.md, DESIGN.md, EXPERIMENTS.md | 2026-12-24 |

Statuses: pending · in-progress · awaiting-evidence · done · deferred: <reason> · skipped: <reason>

## Key Decisions

| Date | Phase | Decision | Rationale |
|---|---|---|---|
| 2026-12-24 | Intake | Centrar el journey en añadir un movimiento | Es lo más tosco según el usuario |
| 2026-12-24 | Intake | Saltar la fase 7 | No hay paywall ni ventas en la app |
| 2026-12-24 | Intake | Saltar la fase 8 | App nativa; petición del usuario |
| 2026-12-24 | Intake | Las etiquetas son un paso habitual del alta, no un extra | El usuario quiere ponerlas siempre; hoy quedan fuera de la cadena de pasos |
| 2026-12-24 | 1 | Trabajo confirmado; peor dimensión: funcional; fallo de tipo Little Hire | Aprobado por el usuario |
| 2026-12-24 | 1 | Desarrollar en `main`, sin push, un commit por fase | Petición del usuario |
| 2026-12-24 | 2 | Arreglar los hallazgos de severidad 3 y los de severidad 2 sin coste de diseño | Elegido por Claude con el «adelante» del usuario |
| 2026-12-24 | 2 | La descripción sigue siendo obligatoria | Cambia cómo se leen los movimientos en las listas; lo decide el usuario |
| 2026-12-24 | 3 | «Guardar» siempre activo, con mensaje y salto al campo que falta | Un botón desactivado no explica nada; elegido por Claude |
| 2026-12-24 | 3 | Mantener la confirmación al descartar | Patrón común de todas las pantallas de alta |
| 2026-12-24 | 4 | Mejorar dentro del sistema actual, sin tokens nuevos | STYLE.md es la fuente de verdad |
| 2026-12-24 | 5 | Momento firma: el paso del teclado a los selectores | Es lo que el usuario pidió («una transición fina») |
| 2026-12-24 | 5 | El panel nuevo se aplica a las cuatro pantallas de alta | Es un widget compartido |
| 2026-12-24 | 6 | El aviso al guardar dice importe y categoría | Es lo único que hay que confirmar tras un alta |
| 2026-12-24 | 6 | «Movimiento» como término para cualquier tipo | Es el que ya usan los avisos en castellano |
| 2026-12-24 | 9 | Veredicto: sin terminar | Falta la prueba en móvil y decidir los recortes |
| 2026-12-24 | 9 | La descripción pasa a opcional, con la categoría como título | Decidido por el usuario; sustituye a la decisión de la fase 2 |

## Next Actions

- [ ] Medir EXP-001 en el móvil: 10 altas antes y 10 después (Daniel)
- [ ] Decidir los dos recortes que quedan en `docs/PRODUCT.md`: ocultar Evento y Proyecto vacíos, plegar Notas (Daniel)
- [ ] Probar en el móvil la transición teclado → selector, también en presupuestos, objetivos y recurrentes (Daniel)
- [ ] Decidir si la pestaña «Transacciones» pasa a «Movimientos» (Daniel)
- [ ] Repasar los textos nuevos en catalán, francés e italiano: no los ha revisado un hablante nativo (Daniel)
