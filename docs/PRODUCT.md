# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

Un único usuario: Daniel, el autor (confirmado el 2026-12-25). La usa a diario en su móvil para apuntar cada movimiento al momento y revisar el mes. Ya conoce la app, así que no necesita primeros pasos ni textos de venta. Detalle en [CUSTOMER.md](CUSTOMER.md).

## Product Purpose

Registrar gastos, ingresos, reembolsos y ahorro, clasificarlos en segundos y ver cómo va el mes. Funciona si un gasto queda apuntado y clasificado antes de guardar el móvil en el bolsillo.

## Vision

Saber en qué se va el dinero cada mes sin tener que reconstruirlo. Ver [CUSTOMER.md](CUSTOMER.md) y la filosofía de la app en [CLAUDE.md](../CLAUDE.md).

## Operating Context

- **Dos momentos de uso:** apuntar deprisa, a menudo fuera de casa, y revisar con calma por meses.
- **Datos en el móvil:** base de datos local, sin cuenta ni servidor. Hay copias de seguridad y exportación.
- **Dispositivo de referencia:** Galaxy S24. Mediciones y presupuestos de rendimiento en [performance.md](performance.md).

## Capabilities and Constraints

- **Áreas:** resumen del mes, movimientos con búsqueda y filtros, presupuestos, objetivos y lista de deseos, análisis, recurrentes, inversiones y catálogo (categorías, etiquetas, métodos de pago, eventos, proyectos).
- **No es un espejo del banco:** no muestra saldos reales ni patrimonio, y nada debe sugerirlo. Única excepción (pedida el 2027-01-02): Inversiones, un registro aparte que no cambia ninguna otra cifra.
- **El ahorro no es gasto:** se muestra siempre como cifra propia. Balance = ingresos − gastado − ahorro.
- **Un deseo previsualizado es una hipótesis:** se ve en dorado junto a las cifras reales, que no cambian, y solo en el mes en curso.
- **Sin conexión**, salvo al leer el enlace de un deseo o la foto de una web, y solo cuando el usuario lo pide.
- **Moneda única**, de forma permanente.
- **Cinco idiomas:** castellano, catalán, inglés, francés e italiano. Los textos deben caber en todos.
- **Temas claro y oscuro**, según el sistema o elegidos en el perfil.
- **Toda vibración** pasa por `HapticsService` y respeta el ajuste del usuario.
- Las reglas completas, incluidas las de reembolsos, están en [CLAUDE.md](../CLAUDE.md), que manda si hay discrepancia.

## Brand Commitments

- **Restricción visual pedida por Daniel:** simple, limpio, muy fluido y nada sobrecargado.
- **Matices posteriores (2026-12-25):** acento verde bosque, y algún reflejo, degradado o brillo sobre esa base sencilla. Los **botones, planos**: la luz queda en la cabecera verde del mes.
- **Color y carácter propio (decidido el 2026-12-25):** figuras abstractas nacidas del nombre (un «canut» es el tubito donde se guardaban monedas) y un color por sección. Aplicado a Mes, Presupuestos (miel) y pantallas vacías; previstos melocotón en Movimientos, azul en Análisis y lila en Gestión, cuando Daniel lo pida. Ni figuras en el alta ni en formularios, ni fotos, salvo las que el usuario pone a sus deseos (pedido el 2026-12-27).
- **Descarga visual (pedida el 2026-12-26):** Mes y los gráficos de Análisis, sin figuras: ni tubo en la cabecera, ni pilas de monedas, ni marcas de categoría en sus listas. Aplicada también a Presupuestos: sin tubos ni marcas, una sola tinta por lista y previsión solo cuando avisa. Las figuras quedan solo en pantallas vacías.
- **Referencias:** Trade Republic, Revolut y Airbnb. Inspiran; no se copian su marca, colores, logotipos ni pantallas.
- **Rediseño completo (decidido el 2026-12-25):** se conservan funciones, contenido y reglas de la app. Hechos: tema común, Dashboard, alta de movimientos, Movimientos, Presupuestos, Análisis, Gestión y Ajustes ([STYLE.md](../STYLE.md)). El resto de pantallas hereda el tema y espera su propio rediseño.
- **Nombre visible:** «canut», en minúsculas (decidido el 2026-12-25). El proyecto, el paquete y los archivos de datos siguen llamándose `despeses`: cambiarlos rompería la actualización y las copias.
- **Referencia principal:** Trade Republic. Se toma su calma y su jerarquía; la app debe reconocerse como propia, no como una copia.

## Evidence on Hand

- Mediciones reales en el S24, en [performance.md](performance.md).
- Un solo testimonio, el del autor, en [CUSTOMER.md](CUSTOMER.md). No hay analítica, reseñas ni otros usuarios: no inventarlos.
- Capturas de julio de 2026 en `screenshots/`; pueden no reflejar la app actual.

## Product Principles

Derivados de las respuestas y de los documentos del proyecto.

1. **Apuntar va primero.** Ningún cambio puede alargar el alta de un movimiento.
2. **Una cosa importante por pantalla.** Si algo no ayuda a apuntar o a entender el mes, se quita o se deja un nivel más abajo.
3. **La fluidez es una función.** Sin saltos ni esperas; un efecto que haga perder frames no entra.
4. **Cifras honestas.** Cada número dice qué cuenta y no se confunde con el saldo del banco.
5. **Diseñar para el uso diario.** Pesa más la rapidez de quien ya la conoce que explicarla a quien llega.

## MVP Definition

No aplica: la app ya está en uso.

## Outcome Roadmap

### Revisión de diseño del alta (fase 9, 2026-12-24)

- **Veredicto:** SIN TERMINAR. Revisada en código, tests y pantallas renderizadas, no en un móvil; sin esa prueba no puede darse por buena.
- **Lo único que debe hacer:** dejar un gasto apuntado y clasificado antes de guardar el móvil en el bolsillo.
- **¿Cumple su promesa?** A medias. Ya no hay saltos y se ve qué falta y qué se ha guardado. La descripción obligatoria, el paso más lento, se quitó después de esta revisión.
- **Pasos con método favorito:** «+» → importe → descripción → categoría → etiquetas → «Guardar». Sin favorito, uno más.

**Recortes propuestos. Los decide Daniel.**

| Outcome / problem | Job served | Priority | Status |
|---|---|---|---|
| Recorte: la descripción deja de ser obligatoria; sin ella, las listas usan la categoría como título | Apuntarlo al momento | P1 | hecho (2026-12-24) |
| Recorte: ocultar Evento y Proyecto mientras no exista ninguno | Apuntarlo al momento | P2 | por decidir |
| Recorte: plegar Notas hasta que se toque | Apuntarlo al momento | P3 | por decidir |
| Arreglo: probar el alta en un móvil real y medir EXP-001 | Apuntarlo al momento | P1 | pendiente, Daniel |
| Arreglo: categorías recientes al principio del selector | Clasificado en segundos | P1 | pendiente |
| Arreglo: deshacer al borrar movimientos (BL-022) | Sentir que está controlado | P2 | pendiente |
| Arreglo: revisar unas 100 claves de traducción que parecen sin uso, de 465 (búsqueda de texto; alguna puede construirse al vuelo) | — | P3 | pendiente |

## Opportunity Solution Tree Notes

Sin trabajar.

## Hook Model

Sin trabajar.

## Activation & Retention Plan

Sin trabajar.

## Discovery Cadence

Sin trabajar.
