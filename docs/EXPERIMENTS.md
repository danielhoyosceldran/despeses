# Experiments

Un solo usuario: no hay A/B posible. Cada cambio se valida comparando altas propias.

## Experiment Cards

### EXP-001 — Alta con etiquetas sin saltos

- Hypothesis: We believe el alta será más corta si el usuario encadena importe → descripción → categoría → método → etiquetas because ya no tiene que abrir etiquetas a mano ni cerrar el teclado del importe
- Type: antes/después con uso real
- Primary metric & threshold (pre-committed): mediana de segundos desde pulsar «+» hasta guardar, en 10 altas con etiqueta, **al menos un 20 % menor** que en 10 altas con la versión `8ef5d8d`
- Guardrail metric: 0 altas en las que el teclado del importe se reabra solo
- Decision rule (pivot / persevere / iterate): ≥ 20 % mantener; 0-20 % iterar; peor que antes, revertir el paso de etiquetas
- Result & verdict: pendiente; falta medir en dispositivo

## Experiment Backlog

| Idea | ICE (impact/confidence/ease) | Status |
|---|---|---|
| Etiquetas dentro de la cadena y campos opcionales que no saltan | 9/9/8 | implementado; medir con EXP-001 |
| Nombres de etiquetas en la fila. Métrica: 0 reaperturas del selector solo para comprobar | 4/8/9 | implementado |
| «Guardar» activo que nombra lo que falta. Métrica: 0 veces buscando a mano el campo pendiente en 10 altas | 7/8/8 | implementado |
| Quitar evento o proyecto. Métrica: 0 altas descartadas por no poder quitarlo | 5/9/8 | implementado |
| Filas nombre/valor. Métrica: 0 movimientos corregidos después por un campo mal puesto, en 10 altas | 7/8/8 | implementado |
| Transición teclado → selector sin rebote. Métrica: el formulario nunca crece mientras se abre el panel (test automático) | 8/8/5 | implementado; test en verde |
| Aviso al guardar. Métrica: 0 comprobaciones en la lista tras guardar, en 10 altas | 5/7/9 | implementado |
| Textos concretos en avisos y vacíos. Métrica: 0 dudas anotadas sobre qué se guardó o dónde se crea algo, en 10 altas | 4/7/9 | implementado |
| Categorías recientes en el selector. Métrica: toques hasta elegir categoría | 8/6/5 | pendiente |
| Ocultar Evento y Proyecto si no hay ninguno. Métrica: filas visibles en el alta (5 → 3) | 4/7/9 | pendiente de decisión |
| Descripción opcional. Métrica: segundos por alta | 6/5/9 | implementado; medir con EXP-001 |
