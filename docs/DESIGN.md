# Design System

El sistema visual vive en [STYLE.md](../STYLE.md) y la estructura de las pantallas en [LAYOUT.md](../LAYOUT.md). Este documento solo recoge hallazgos y decisiones del journey de mejora.

## Design Direction

Mono-ink minimalista (ver STYLE.md). Momento firma del alta: ver *Microinteraction Inventory*.

## Typography

Ver STYLE.md §2.

## Tokens

Ver STYLE.md §1 y §3.

## Components

| Component | Decision | Status |
|---|---|---|

## UX Audit Findings

Pantalla auditada: alta de un movimiento (`expense_entry_screen.dart`). Método: lectura del código y tests de widget; sin pruebas en dispositivo. Responsable de los pendientes: Daniel.

| Issue | Heuristic | Severity (0-4) | Fix | Status |
|---|---|---|---|---|
| Elegir evento o proyecto, o cerrar etiquetas, devolvía el foco al importe y reabría el teclado | Control y libertad | 3 | Los campos opcionales cierran su panel y no avanzan | hecho (fase 2) |
| Las etiquetas no formaban parte de la cadena, aunque se ponen siempre | Flexibilidad y eficiencia | 3 | Paso de etiquetas tras el método de pago, solo en altas nuevas | hecho (fase 2) |
| La fila de etiquetas decía «2 seleccionadas», no cuáles | Reconocer antes que recordar | 2 | La fila muestra los nombres | hecho (fase 2) |
| El botón «Siguiente» de etiquetas no llevaba a ningún paso siguiente | Correspondencia con el mundo real | 2 | Se llama «Hecho» | hecho (fase 2) |
| Pulsar una fila de un selector no mostraba respuesta: se pintaba tras el fondo del panel | Visibilidad del estado | 2 | `Material` transparente dentro del panel | hecho (fase 2) |
| La descripción es obligatoria en la pantalla, aunque los datos permiten omitirla | Flexibilidad y eficiencia | 2 | Decidir si pasa a opcional | pendiente: decide Daniel |
| Elegir categoría obliga a bajar por el árbol en cada alta, sin recientes | Flexibilidad y eficiencia | 2 | Fila de categorías recientes | pendiente |

**Trunk Test del alta.** Falla en «¿en qué pantalla estoy?»: la cabecera solo muestra la fecha. Lo compensa el selector de tipo, justo debajo. Se acepta; se revisa en la fase 9.

## Microinteraction Inventory

| Interaction | Trigger/Rules/Feedback/Loops | Fix | Status |
|---|---|---|---|
