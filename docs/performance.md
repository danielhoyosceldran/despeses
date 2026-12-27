# Rendimiento: medición, reglas y build de release

Referencia para medir la fluidez de la app en Android y no perderla. Las
entradas de rendimiento del backlog (BL-0xx, tipo «Rendimiento») se validan con
el procedimiento de este documento.

## 1. Dataset de perfilado (BL-056)

`lib/dev/perf_seed.dart` siembra ~5 años de datos realistas (~10k movimientos de
los cuatro tipos, tags en ~30 %, 5 presupuestos y 4 plantillas recurrentes) con
semilla fija, para que las mediciones sean comparables entre ejecuciones.

- Se activa con `--dart-define=SEED_PERF_DATA=true`.
- Solo en debug/profile: la constante es `false` en release y el código se
  elimina del binario.
- Solo actúa si la BD **no tiene ningún movimiento**: nunca toca datos reales.
  Para volver a sembrar, borra los datos de la app (Ajustes de Android › Apps ›
  canut › Almacenamiento › Borrar datos).

```bash
flutter run --profile --dart-define=SEED_PERF_DATA=true
```

## 2. Procedimiento de medición

Siempre en **modo profile** (debug no es representativo) y en un **dispositivo
físico**, preferiblemente de gama media/baja (es donde se notan los problemas).

1. `flutter run --profile --dart-define=SEED_PERF_DATA=true`
2. Abrir DevTools (la URL sale en la consola) › **Performance**.
3. Activar *Track widget builds* y, cuando haga falta, *Highlight repaints* y el
   *Performance overlay*.
4. Grabar cada escenario de la tabla 3 por separado (3 repeticiones, quedarse con
   la mediana).

Presupuesto por frame: 16 ms a 60 Hz, 11 ms a 90 Hz, 8 ms a 120 Hz, tanto en el
hilo de UI como en el de raster.

Arranque en frío:

```bash
flutter run --profile --trace-startup
```

Genera `build/start_up_info.json` con `timeToFirstFrameMicros`, entre otros.

## 3. Escenarios y métricas

Rellenar con el dataset de la sección 1. Indicar dispositivo y fecha.

| Escenario | Qué mirar | Objetivo | Medido |
|---|---|---|---|
| Arranque en frío | `timeToFirstFrameMicros` | < 1 s en gama media | 380 ms en S24 (`am start -W`) |
| Scroll del dashboard (hero colapsando) | frames UI/raster; no se reconstruyen `AmountText`/`_StatTile` | sin frames por encima del presupuesto | 1-2 frames > 16 ms de ~565; reconstrucciones sin medir |
| Swipe entre meses del dashboard | frames UI; nº de `ExpenseRow` construidos ≈ los visibles | sin jank | 3-5 frames > 16 ms de ~331; filas sin medir |
| Guardar un movimiento desde otro tab | el dashboard oculto no se reconstruye | — | pendiente |
| Entrar en Analytics sin cambios previos | ninguna consulta nueva ni spinner | — | pendiente |
| Lista de movimientos: «cargar más» varias veces | tiempo de cada página constante | < 50 ms por página | p50 de 25 ms, estable hasta 7.500 filas |
| Arrastrar el FAB de secciones en Analytics | *Highlight repaints*: solo el FAB | — | pendiente |

## 4. Reglas que mantienen la app fluida

Patrones ya aplicados; respétalos al tocar estas zonas.

- **Formateadores cacheados.** Usa `formatMoney`/`formatDecimal`/`formatDate`
  o `cachedDateFormat(...)` (`lib/core/format/`). No crees `NumberFormat` ni
  `DateFormat` en un `build`, por fila o por frame.
- **Listas perezosas.** Las listas de movimientos usan `ListView.builder` /
  `SliverList.builder` con `key` por id. Nada de `SliverList.list` /
  `ListView(children:)` con todas las filas.
- **Datos derivados memoizados.** Agrupar/filtrar/totalizar una vez por snapshot
  de datos, no en cada `build` (ver `_MonthDerived` en el dashboard).
- **Animaciones guiadas por scroll/drag.** Construir los hijos una vez y en cada
  frame solo cambiar transformaciones (`Transform`, `Align.heightFactor`),
  nunca `fontSize` ni nada que obligue a recolocar texto. Evitar `Opacity` con
  valores intermedios durante mucho recorrido (capa offscreen).
- **Repaint boundaries** en gráficos, barra de navegación, FABs arrastrables y
  el hero del dashboard.
- **Lookups O(1).** Etiquetas de categoría vía `categoryLabelsProvider`, nunca
  `categories.where(...)` por fila.
- **Nada de N+1.** Cargar relaciones en lote (p. ej.
  `ExpenseRepository.tagIdsByExpense`), no un `await` por fila.
- **Paginación keyset**, no `OFFSET` (`ExpenseRepository.list(after:)`), apoyada
  en `idx_expenses_order`.
- **Listas largas en ventana.** La pestaña de movimientos usa `ExpenseWindow`
  (`watchWindow`): cada página lee solo sus 100 filas, y solo una escritura relee
  las ya cargadas. Los totales de la cabecera salen de SQL (`watchSummary`). La
  búsqueda es en cliente y por eso levanta la ventana: lee todas las filas, pero
  sin convertirlas (`watchUnmapped`), y solo crea el `Expense` de las que
  coinciden. Lo caro es convertir, no leer. No uses `watchAll` sobre todo el
  histórico.
- **Streams con ráfagas.** `watchMonthProgress` agrupa escrituras seguidas en una
  sola recomputación; los borrados múltiples van en una transacción
  (`deleteMany`). Los `StreamProvider` con `keepAlive` siguen suscritos a la BD,
  así que su TTL es corto (`budgetProgressKeepAlive`).
- **Fundidos sin capa offscreen.** Si el valor cambia en cada frame, usa el alfa
  del color (o `FadeTransition`) en vez de `Opacity`; las barras de progreso
  mueven pintura (`FractionalTranslation`), no relayout.
- **Índices nuevos** en `_createIndexes` con `IF NOT EXISTS`: se crean también
  en `beforeOpen`, así que no hace falta subir `schemaVersion`.
- **SQLite en WAL** con `synchronous = NORMAL` (`beforeOpen`). Cualquier copia
  del fichero de BD debe hacer antes `PRAGMA wal_checkpoint(TRUNCATE)` o copiar
  también los sidecars `-wal`/`-shm` (ver `BackupService`).
- **Tabs ocultos.** El shell mantiene montados los tabs visitados; un tab con
  streams en vivo debe pausarlos cuando no es visible (ver `active` en el
  dashboard y en Movimientos, y `_shown` en Presupuestos) y Analytics solo se invalida si hubo escrituras
  (`analyticsStalenessProvider`).

## 5. Build de release para Android (BL-067)

```bash
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```

- **App Bundle**: Play entrega a cada dispositivo solo su ABI y densidad.
- **`--obfuscate --split-debug-info`**: binario más pequeño y nombres
  ofuscados. **Guarda `build/symbols/` de cada versión publicada** (fuera del
  repo): sin ellos las trazas de crash no se pueden leer. Para desofuscar:
  `flutter symbolize -i <traza> -d build/symbols/app.android-arm64.symbols`.
- **R8 / shrink**: activo por defecto en release con el plugin de Flutter; no
  añadas `isMinifyEnabled = false` ni `isShrinkResources = false` en
  `android/app/build.gradle.kts`.
- **Impeller**: es el renderer por defecto en Android; no añadas el meta-data
  `io.flutter.embedding.android.EnableImpeller=false` al manifest.

APK para instalar a mano (una por ABI, más pequeñas que la universal):

```bash
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

Tamaño: revisar de vez en cuando qué ocupa más en el binario.

```bash
flutter build appbundle --release --analyze-size --target-platform android-arm64
```

Genera un JSON que se abre en DevTools › *App Size*.

## 6. Arnés de medición automático

`perf/perf_main.dart` arranca la app real, la maneja sola y escribe una línea
`PERF {json}` por escenario. Es la herramienta de referencia para comparar antes
y después.

**Escribe en la base de datos, así que nunca debe correr sobre la app real.** Dos
barreras lo impiden: Gradle le da siempre el identificador
`com.dceldran.despeses.perf`, y el arnés se niega a seguir si el proceso no
termina en `.perf`. No uses `flutter run` ni `flutter drive` con él.

Compilar:

```powershell
flutter build apk --profile --target-platform android-arm64 -t perf/perf_main.dart --dart-define=SEED_PERF_DATA=true
```

Instalar y abrir la copia:

```powershell
adb install build/app/outputs/flutter-apk/app-profile.apk
```

```powershell
adb shell am start -W -n com.dceldran.despeses.perf/com.dceldran.despeses.MainActivity
```

Con `--dart-define=PERF_ONLY=transactions` (o `queries`, `dashboard`, `fab`,
`analytics`, `save`) se ejecuta solo esa parte; admite varias separadas por comas.

Cada arranque escribe además `startup`: ms desde `main()` hasta el primer frame,
hasta ver los movimientos y hasta ver los presupuestos. Mantén la pantalla
desbloqueada: con el móvil bloqueado no se dibuja nada y las cifras no valen.

Leer los resultados cuando aparezca el escenario `done`:

```powershell
adb logcat -d -s flutter
```

Desinstalar solo la copia:

```powershell
adb uninstall com.dceldran.despeses.perf
```

## Baselines & Budgets

Galaxy S24 (SM-S921B), Android 17, modo profile, 2026-12-24, 9.499 movimientos.
Es de gama alta: un móvil modesto dará peores cifras. Donde hay dos valores son
las dos pasadas completas del arnés. Los presupuestos son propuestas sin confirmar.

| Metric | Baseline (2026-12-24) | Budget | Gate |
|---|---|---|---|
| Arranque en frío (`am start -W`, 11 arranques) | p50 380 ms, máx. 416 ms | < 1 s ✅ | — |
| Cargar más, en scroll rápido y continuo | Antes de TD-02: p50 55 / 46 ms, y 72 / 75 ms en la página 30. Ahora: p50 25 / 26 ms, máx. 50 / 48 ms | < 50 ms ✅ | `expense_window_test.dart` (filas leídas por página) |
| Buscar en todo el historial, con los 150 ms de espera al teclear | Antes de TD-03: p50 384 / 401 ms, máx. 427 / 429 ms. Ahora (2026-12-25): p50 320 / 326 ms, máx. 349 / 362 ms | < 250 ms, sin confirmar ❌ | `transactions_paging_test.dart` (filas convertidas) |
| Sección de evento con 300 movimientos | Antes de TD-04: p50 60 / 62 ms. Ahora: p50 11 / 12 ms, p95 21 / 22 ms | p50 < 16 ms ✅ | `analytics_event_section_test.dart` (una sola lectura) |
| Abrir Analytics | 46 / 32 ms (una muestra por pasada) | < 100 ms ✅ | — |
| Guardar un movimiento (`create`) | p50 4,7 / 4,8 ms | < 50 ms ✅ | — |
| Frames > 16 ms al desplazar Movimientos | 2 de 312 / 3 de 311 | 0 ❌ | — |
| Frames > 16 ms al desplazar el dashboard | 1 de 565 / 2 de 568 | 0 ❌ | — |
| Abrir el alta arrastrando el botón (`fab`, 8 veces) | Antes del cambio: interfaz p50 1,33 / 1,30 ms; 5 de 812 / 8 de 816 frames > 16 ms. Ahora (2026-12-25): p50 0,87 / 0,88 ms; 5 de 1.293 / 4 de 1.293 | 0 frames > 16 ms ❌ | `drag_up_fab_test.dart` (nada se reconstruye al arrastrar) |
| Frames > 16 ms al cambiar de mes | 3 de 332 / 5 de 331 | 0 ❌ | — |
| Frames > 16 ms al cargar páginas en scroll continuo | 6 de 2.911 / 15 de 2.981 | 0 ❌ | — |
| Frames > 16 ms en 8 búsquedas | Antes de TD-03: 15 de 209 / 16 de 212. Ahora: 12 de 218 / 11 de 218 | 0 ❌ | — |

**Corrección:** la primera versión de esta tabla daba 214-232 ms para la página
30. Ese método saltaba de golpe al final de la lista: cada salto podía cargar
varias páginas y obligaba a colocar cientos de filas en un frame. El arnés mide
ahora con un desplazamiento continuo. No compares cifras de los dos métodos.

Lecturas sueltas, p50 en ms:

| Consulta | Pasada 1 | Pasada 2 |
|---|---|---|
| Ventana de 1 página | 6,0 | 5,9 |
| Ventana de 5 páginas | 13,1 | 13,2 |
| Ventana de 20 páginas | 39,8 | 46,9 |
| Ventana de 50 páginas | 79,5 | 79,6 |
| Keyset, página 50 | 3,6 | 3,7 |
| Todo el historial | 148,1 | 159,4 |
| Un mes | 10,0 | 10,4 |

Las lecturas de pocos milisegundos dependen de la frecuencia de la CPU: en una
pasada previa, con el móvil recién usado, el mes salió a 3,1 ms y una página a
2,0 ms. No des por buena una mejora de menos de unos 10 ms sin repetirla.

## Load Reality

- Dataset de medida: 9.499 movimientos en 5 años (unos 5 al día) y una base de 5,2 MiB.
- El volumen real del usuario no se ha medido.

## Profile Findings

Evidencia del PC (Windows, JIT, SQLite en disco, 2026-12-24), que sirve para
comparar filas entre sí. En el móvil se confirman los tres problemas: las cifras
están en «Baselines & Budgets».

| Hotspot | Evidence | Suspected cause | Fix | Status |
|---|---|---|---|---|
| Reagrupar por días toda la lista en cada página | S24: frames de interfaz de hasta 23-26 ms con unas 7.500 filas | `_ListDerived` se recalcula entero | Agrupar solo la página nueva | Aplazado: solo se nota con miles de filas |
| Cargar más movimientos | p50: página 1, 3,1 ms; página 20, 63,6 ms; página 50, 168,8 ms. Keyset en la página 50: 2,7 ms | Relee toda la ventana | Pedir solo la página nueva | Hecho (TD-02) |
| Buscar en todo el historial | p50 de 304 ms en leer 9.499 filas; unos 10 ms en filtrar | Convertir cada fila en objeto: leerlas sin convertir cuesta unos 37 ms | Convertir solo las que coinciden | Hecho (TD-03). En el S24 mejora, pero no llega a 250 ms |
| Sección de evento | p50 de 27,9 ms: 6 consultas iguales y 1.800 filas para 300 movimientos | Cada cifra repite la consulta | Una sola lectura | Hecho (TD-04) |
| Frames largos sueltos al desplazar | S24: raster de hasta 41 ms con p95 de 4-6 ms | Sin identificar; hace falta una traza en DevTools | — | Por investigar |
| Presupuestos, categorías y etiquetas | p50 por debajo de 1 ms | — | Ninguno | Sin problema |
| Índice `idx_expenses_date` redundante | Alta: 0,440 ms con él y 0,407 ms sin él; lecturas iguales | `idx_expenses_order` ya cubre la fecha | Ninguno: no compensa | Descartado |

## Optimization Ledger

| Change | Before | After | Verdict (keep/revert) | Date |
|---|---|---|---|---|
| TD-02: leer solo la página nueva (`ExpenseWindow`) | Espera p50 55 / 46 ms, máx. 81 / 75 ms, hasta 3.000 filas; crece con la lista | Espera p50 25 / 26 ms, máx. 50 / 48 ms, hasta 7.400-7.600 filas; no crece | keep | 2026-12-24 |
| TD-04: una sola lectura por evento (`EventAnalytics.summary`) | p50 60 / 62 ms, p95 118 / 77 ms | p50 11 / 12 ms, p95 21 / 22 ms | keep | 2026-12-24 |
| TD-03: convertir solo las filas que coinciden (`watchUnmapped`) | S24, 917-919 resultados: p50 384 / 401 ms | p50 320 / 326 ms | keep; objetivo de 250 ms sin alcanzar | 2026-12-25 |

TD-03 en el S24: las cifras incluyen los 150 ms de espera al teclear. Sin ellos,
el trabajo baja de unos 234-251 ms a 170-176 ms (cerca de un 30 %), y para llegar
a 250 ms tendría que quedar en 100 ms. El arnés no separa lectura, filtrado y
pintado, así que no se sabe qué parte domina. El «antes» se midió el día anterior,
en la pasada completa del arnés; el «ahora», con `PERF_ONLY=transactions`.

Detalle de TD-03 en PC (Windows, SQLite en disco, 9.499 movimientos, 15
repeticiones, dos pasadas; sin la espera al teclear ni el pintado). p50 en ms:

| Caso | Profile (AOT), antes → ahora | JIT, antes → ahora |
|---|---|---|
| Primera búsqueda, 917 resultados | 188 → 63-64 | 333-342 → 73 |
| Primera búsqueda, 7.634 resultados | 232-233 → 188-195 | 372-386 → 198-206 |
| Primera búsqueda, todas las filas | 237-240 → 213-215 | 381-397 → 232-234 |
| Añadir texto a una búsqueda (129 resultados) | 2,7 → 2,8-2,9 | 2,9-3,0 → 3,5 |
| Pasar de 917 a 7.634 resultados borrando texto | 51-52 → 139-141 | 53 → 146 |

El último caso empeora: esas filas se convierten la primera vez que aparecen y
no al empezar a buscar. Se paga una sola vez mientras no haya escrituras.

Nota sobre TD-02: en la versión nueva muchas páginas llegan dentro del mismo
frame y el arnés no las cuenta (29 esperas medidas de unas 73-75 cargas), así que
su p50 real es menor. En la página 2 las esperas medidas fueron 36 / 42 ms frente
a 19 / 24 ms: con listas cortas no hay mejora demostrada.

### Arranque y pestañas ocultas (2026-12-27)

S24, 9.507 movimientos, versiones alternadas. «Interfaz» es la suma del tiempo de
construcción de todos los frames de 10 guardados (`uiTotal`); dos pasadas.

| Change | Before | After | Verdict |
|---|---|---|---|
| Presupuestos y Movimientos ocultos no siguen las escrituras | Guardar con todas las pestañas visitadas: interfaz 172 / 166 ms, frame p50 5,9 / 6,8 ms | 62 / 63 ms, p50 1,8 / 1,8 ms: lo mismo que sin visitarlas | keep; lo vigila `budgets_screen_test.dart` (Presupuestos) |
| Abrir la base con un solo script y soltar antes el primer frame (juntos) | 12 arranques: `am start -W` p50 443 ms; movimientos y presupuestos a los 165 ms de `main()` | 438 ms; movimientos a los 150 ms, presupuestos a los 175 ms | revert: el total no baja y los presupuestos entran después |
| Pedir los presupuestos a la vez que los movimientos | Presupuestos a los 170 ms | 889 ms; causa sin investigar | revert |
| Conservar los presupuestos del Dashboard al desplazar | 10 guardados con la lista desplazada: interfaz 59 / 60 ms, 20 frames | 304 / 321 ms, unos 250 frames: se animan barras que no se ven | revert |
| Alta con el método favorito ya puesto | Interfaz al abrirla 8 veces: 1.254 / 1.259 ms | 1.226 / 1.293 ms | revert |
| Retrasar la copia diaria al arrancar | — | Sin medir: la copia de pruebas no la tiene activada | revert |

El arranque deja poco margen: de unos 440 ms, solo unos 165 son de código Dart, y
el primer frame ya sale con los movimientos. Compara siempre versiones alternadas:
las cifras absolutas cambian entre tandas con la frecuencia de la CPU.
