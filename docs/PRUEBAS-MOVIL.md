# Pruebas en el móvil

Cambios de la optimización de arquitectura (2026-12-24 y 25), pendientes de
probar a mano en el móvil. Si algo falla, el título de cada bloque dice qué
commit mirar.

## Antes de empezar

- [ ] En la app actual, crea una copia en Cuenta › Copia de seguridad y
  compártela fuera del móvil.
- [ ] Genera la versión nueva e instálala **encima** de la actual. No uses
  `flutter install` y no desinstales la app: borrarías tus datos.

```powershell
flutter build apk --release
```

```powershell
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Si `adb` dice `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, para ahí: la firma no
coincide y la solución no es desinstalar.

## 1. Apertura y copias de seguridad — `04616a7`

Va primero porque afecta a tus datos.

- [ ] La app abre con todos tus datos.
- [ ] Crea una copia, añade un movimiento de prueba y restaura la copia: el
  movimiento desaparece.
- [ ] Deshaz la restauración: el movimiento vuelve. Bórralo al terminar.

## 2. Lista de Movimientos — `138d6e0` y `cfc4303`

Quita el filtro «Este mes» para ver todo el historial.

- [ ] Baja rápido varias páginas: la lista no salta al principio (`138d6e0`).
- [ ] No hay movimientos repetidos ni huecos entre días (`cfc4303`).
- [ ] Con varias páginas cargadas, edita un movimiento y guarda: se actualiza y
  la lista no se mueve (`cfc4303`).
- [ ] Selecciona un movimiento, baja más páginas, selecciona otro y borra los
  dos: solo desaparecen esos (`cfc4303`).

## 3. Búsqueda en todo el historial — `071f5d9`

Con «Este mes» quitado.

- [ ] Busca un comercio habitual: sale casi al instante, con recuento y total
  correctos.
- [ ] Prueba una palabra sin su tilde, `>50`, `12,50`, texto con importe y el
  nombre de una categoría de un movimiento sin descripción.
- [ ] Busca «a», escribe una palabra completa y bórrala hasta dejar «a». Este
  caso es algo más lento que antes: mira si el tirón molesta.
- [ ] Con la búsqueda activa y la lista bajada, abre un resultado, edítalo y
  guarda: se actualiza sin volver arriba.
- [ ] Limpia la búsqueda: vuelve arriba con el recuento completo.

## 4. Sección de evento de Analytics — `fd53755` y `35b98a7`

- [ ] Abre un evento: total, ahorro, coste por día, gráfico y lista cuadran con
  sus movimientos (`fd53755`).
- [ ] Cambia de un evento a otro en el desplegable (`35b98a7`).
- [ ] Crea un evento de prueba, elígelo en Analytics, bórralo en Ajustes y
  vuelve: se muestra otro evento con sus cifras (`35b98a7`).

## 5. Listas que se actualizan solas — `c37a5d5`

- [ ] Cambia el nombre de una categoría usada en Movimientos y vuelve: la fila
  muestra el nombre nuevo.
- [ ] Crea una etiqueta, un método de pago, un evento y un proyecto, y abre
  enseguida un movimiento nuevo: aparecen los cuatro.
- [ ] Reordena los métodos de pago y borra el de prueba: el selector lo refleja.

## 6. Árbol de categorías en presupuestos — `a2fb0e4`

- [ ] Con un presupuesto en una categoría principal, crea una subcategoría y un
  gasto en ella: el presupuesto sube al momento en el dashboard y en
  Presupuestos.
- [ ] En Analytics por categoría, entra en una principal: los totales cuadran.

## 7. Limpieza interna — `9436cb6` y `e94b7cc`

- [ ] Pasa varios meses en el dashboard: cada uno muestra sus presupuestos
  (`9436cb6`).
- [ ] Abre todas las secciones de Analytics: cargan sin error (`e94b7cc`).

## Medición hecha

- [x] Tiempo de la búsqueda en el S24 (`071f5d9`), con la copia aislada `.perf`:
  pasos en [performance.md](performance.md), escenario `ui.searchWholeHistory`.
  Antes: 384 / 401 ms. Ahora: 320 / 326 ms. Objetivo: menos de 250 ms, sin alcanzar.
