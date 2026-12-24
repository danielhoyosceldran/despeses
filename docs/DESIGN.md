# Design System

El sistema visual vive en [STYLE.md](../STYLE.md) y la estructura de las pantallas en [LAYOUT.md](../LAYOUT.md). Este documento solo recoge hallazgos y decisiones del journey de mejora.

## Design Direction

Mono-ink minimalista (ver STYLE.md). Momento firma del alta: el paso del teclado a los selectores sin que el formulario se mueva de sitio.

## Typography

Ver STYLE.md §2.

## Tokens

Ver STYLE.md §1 y §3. La fase 4 no añade tokens: usa la escala `AppSpacing` y los `TextTheme` existentes.

## Components

| Component | Decision | Status |
|---|---|---|
| Fila de campo del alta | Nombre atenuado a la izquierda y valor a la derecha; el nombre no desaparece al rellenar | hecho (fase 4) |
| Evento y Proyecto | Una fila cada uno, para que quepan nombre y valor | hecho (fase 4) |
| Botonera con panel abierto | «Guardar» único botón relleno; «Siguiente» con contorno | hecho (fase 4) |
| Selector de categorías | La categoría abierta se nombra una vez, en la cabecera; filas a la izquierda con marca en la elegida y flecha si hay subcategorías | hecho (2026-12-24) |
| Selector de tipo | Misma apariencia, zona táctil más alta | hecho (fase 4) |
| Chips y avisos | Heredan Inter; antes caían en la fuente del sistema | hecho (fase 4), en toda la app |

## UX Audit Findings

Pantalla auditada: alta de un movimiento (`expense_entry_screen.dart`). Método: lectura del código y tests de widget; sin pruebas en dispositivo. Responsable de los pendientes: Daniel.

| Issue | Heuristic | Severity (0-4) | Fix | Status |
|---|---|---|---|---|
| Elegir evento o proyecto, o cerrar etiquetas, devolvía el foco al importe y reabría el teclado | Control y libertad | 3 | Los campos opcionales cierran su panel y no avanzan | hecho (fase 2) |
| Las etiquetas no formaban parte de la cadena, aunque se ponen siempre | Flexibilidad y eficiencia | 3 | Paso de etiquetas tras el método de pago, solo en altas nuevas | hecho (fase 2) |
| La fila de etiquetas decía «2 seleccionadas», no cuáles | Reconocer antes que recordar | 2 | La fila muestra los nombres | hecho (fase 2) |
| El botón «Siguiente» de etiquetas no llevaba a ningún paso siguiente | Correspondencia con el mundo real | 2 | Vuelve a llamarse «Siguiente» y ahora sí abre el paso siguiente: evento, proyecto, gastos asociados y notas | hecho (2026-12-24, pedido por Daniel) |
| Las filas de los selectores pintaban su fondo tras el del panel (error interno de Flutter en depuración, sin efecto visible para el usuario) | Visibilidad del estado | 1 | `Material` transparente dentro del panel | hecho (fase 2) |
| «Guardar» se desactivaba sin decir qué faltaba | Norman: golfo de evaluación | 3 | Siempre activo; al pulsarlo nombra lo que falta y abre el primer campo | hecho (fase 3) |
| Un evento o proyecto elegido no se podía quitar | Norman: recuperación del error | 3 | Fila «Ninguno» al principio del selector | hecho (fase 3) |
| Cambiar de tipo por error borraba la categoría | Norman: desliz | 2 | Se recuerda la categoría de cada tipo | hecho (fase 3) |
| Con el selector de categoría abierto, cambiar de tipo dejaba las categorías del tipo anterior y permitía guardarlas | Norman: restricciones | 3 | El selector se recarga con el tipo nuevo | hecho (fase 3) |
| El selector no indicaba qué estaba elegido | Norman: golfo de evaluación | 2 | Marca en el elemento actual | hecho (fase 3) |
| Sin eventos, proyectos o etiquetas, el panel salía en blanco | Norman: golfo de ejecución | 2 | Mensaje que dice dónde crearlos | hecho (fase 3) |
| Descartar cambios pide confirmación en vez de permitir deshacer | Norman: deshacer antes que confirmar | 1 | Se mantiene: es el patrón común de todas las pantallas de alta y solo aparece si hay cambios | aceptado |
| Borrar movimientos no se puede deshacer | Norman: recuperación del error | 3 | Ya recogido como BL-022 en el backlog | pendiente, fuera del alta |
| Campo relleno y campo vacío se veían igual; al rellenarlo se perdía su nombre | Refactoring UI: etiqueta frente a valor | 3 | Fila nombre/valor | hecho (fase 4) |
| «Guardar» y «Hecho» competían con el mismo peso | Refactoring UI: jerarquía de botones | 2 | «Hecho» secundario | hecho (fase 4) |
| «Descripción» flotaba montada sobre el borde del campo | Refactoring UI: detalles | 2 | La etiqueta ya no flota | hecho (fase 4) |
| La primera categoría quedaba cortada por la curva del panel | Refactoring UI: espaciado | 1 | Margen en la lista | hecho (fase 4) |
| Un movimiento sin descripción aparece en las listas como `expense`, el tipo interno sin traducir (`expense_row.dart`) | Trastienda | 2 | Usar la categoría como título de reserva | hecho: categoría o, si falta, el tipo traducido |
| La descripción es obligatoria en la pantalla, aunque los datos permiten omitirla | Flexibilidad y eficiencia | 2 | Opcional; la cadena sigue pasando por ella y se salta con «Siguiente» | hecho |
| Elegir categoría obliga a bajar por el árbol en cada alta, sin recientes | Flexibilidad y eficiencia | 2 | Fila de categorías recientes | pendiente |

**Trunk Test del alta.** Falla en «¿en qué pantalla estoy?»: la cabecera solo muestra la fecha. Lo compensa el selector de tipo, justo debajo. Se acepta; se revisa en la fase 9.

## Microinteraction Inventory

| Interaction | Trigger/Rules/Feedback/Loops | Fix | Status |
|---|---|---|---|
| **Teclado → selector (momento firma)** | «Siguiente» en el teclado / abre el paso que toca / el panel ocupa el hueco del teclado / se repite en cada alta | El panel arranca a la altura del teclado; test fotograma a fotograma | hecho (fase 5) |
| Un selector → el siguiente | Elegir un valor / avanza si queda paso / fundido del contenido | El panel ya no se cierra y se reabre | hecho (fase 5) |
| Cerrar un panel | «Hecho», último paso o tocar un texto / cierra / se desliza con su contenido | Antes el contenido desaparecía de golpe | hecho (fase 5) |
| Bajar por las categorías | Tocar una rama / muestra sus hijas / fundido | Sin destello de carga | hecho (fase 5) |
| Campo activo | Abrir un panel / marca su fila / fila teñida y a la vista | Nuevo | hecho (fase 5) |
| Guardar | Pulsar «Guardar» / valida / vibración ligera y aviso | Antes se cerraba sin decir nada | hecho (fase 5) |
| Guardar con campos vacíos | Pulsar «Guardar» / nombra y abre el primero / vibración y mensaje | Ver fase 3 | hecho (fase 3) |

**Prueba de retirada del momento firma:** sin él vuelven los saltos, que eran la queja principal del usuario. La supera.

**Estados del alta:** vacío (importe enfocado), parcial (campos pendientes nombrados al guardar), completo, guardando (botón desactivado), error (aviso y la pantalla sigue abierta), cargando un movimiento existente (indicador), selector sin elementos (mensaje).
