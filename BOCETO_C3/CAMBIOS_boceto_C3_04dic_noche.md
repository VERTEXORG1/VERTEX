# Boceto C3 · cambios del 04/12/2026 (noche) · pendiente del «aprobado» del usuario

Boceto: `side-session-notes/local_bb03b3d5-.../analisis_ABC_03dic/C3_unificado/boceto.html`.
Copias previas: `side-session-notes/local_7c7210d4-.../boceto_antes_ronda_{cabecera,bandeja,equipos,energia}_04dic.html`.

- Cabecera: «Lente/En vivo + reloj» y dona DISCO con clase `.soloadm` (solo visibles con `body.tab-admin`). Al salir de
  Administración el periodo vuelve a «En vivo». `#selRol` eliminado → `#usr` (Islender · Administrador, fijo). El cambio de rol
  irá en una opción de Administración (aún no hecha). Botón `#tema` Oscuro/Claro (`body.claro`, paleta básica, se guarda en localStorage).
- Árbol de Planta: cuadros → punto `.pt` a la derecha (colPunto: verde en marcha, gris detenido/apagado, rojo falla/advertencia/sin señal),
  alineado con los números (borde derecho igual).
- Bandeja: `.casod` (gráfica arriba, «Lo que la refuerza» al fondo, alineado con el dibujo); «De la señal al costo: qué afecta esta alerta»
  compacta bajo el dibujo; acciones en una línea: `.selc` (👆 Seleccionar causa, luz) · Anotar causa · Crear revisión · Mover · Ver equipo;
  aviso `.aviso1` al final. `S.causaSel` distingue causa elegida de sugerida.
- Equipos: leyenda «● VERTEX N h» bajo la dona de 24 h. `hilo()` ya no pone la clase `fijo` (sin resaltado fijo en ninguna pantalla).
- Energía (Flujo): CEROS como ventiladores (`enFan`, giran si están en marcha); tooltip «CERO · kWh / desde–hasta / ahora»;
  barra `.enbar` Por mes (dic en curso, nov, oct) / Por lote (lotes en curso + 4 terminados, `EN_LOTES_FIN`); el árbol sigue el periodo.
  Datos por periodo son de demostración (`enDiario × días × enFactor`). `'enmodo'` agregado a `ACC`.

## Ronda 2 (barra, Bandeja sin scroll, colores SAP) · copia previa `boceto_antes_ronda_barra_mant_04dic.html`
- Barra: `.tgls` apila Movimiento y Oscuro/Claro (letra 9,5 px); `#tabs .tab{flex:1 1 auto}` reparte las pestañas.
- Bandeja: dibujo `maxh: min(400px, calc(100vh - 462px))`, gráfica del caso `max-height:min(240px, calc(100vh - 575px))`; sin scroll en
  1920×1080/950, 1536×730, 1366×768/657 (la lista de la izquierda sigue con scroll).
- Colores: `colSap` = amarillo #F6B83C o rojo si ≥ 1; `colCiclo` = verde o rojo si ≥ 1 (sin tono intermedio). Morado de SAP quitado en
  Mantenimiento, Equipos (dona «Días calendario vs VERTEX») y Dashboard (dona por ciclos y textos). Leyenda: «Días calendario SAP» / «Horas reales VERTEX».

## Ronda 3 (alturas) · copia previa `boceto_antes_ronda_alturas_04dic.html`
- Bandeja: dibujo `min(438px, calc(100vh - 424px))` (+1 cm). Producción flujo `RH` 92 → 98,5 (+1 cm). Energía flujo `RH` 66 → 78,5 (+2 cm).

## Ronda 4 (alturas, 2.ª) · sin copia nueva (la de la ronda 3 sirve de punto de regreso)
- Bandeja: dibujo `min(476px, calc(100vh - 386px))` (+1 cm más).
- Producción y Energía: `ajustarRH()` al final de `render()` y en `resize` calcula el alto de fila (`S.rh`) según el espacio libre
  (svg `data-fit`). Producción llena todo el alto (72–150); Energía hasta base 78,5 + 1 cm. Sin scroll en 1920×1080, 1536×730, 1366×657.
  Bandeja a 1366×657 queda con 27 px de scroll (pantallas muy bajas).

## Ronda 5 (Red y nodos) · copia previa `boceto_antes_ronda_red_04dic.html`
- Nodo seleccionado: sin círculo rojo ni parpadeo; marco cian (`#nodoFoco` es ahora un rect con brillo). Rojo/parpadeo solo para «sin señal».

## Ronda 6 (Bandeja −5 mm)
- Dibujo `min(457px, calc(100vh - 405px))`. Además `ajustarRH()` en Bandeja: si `#view` se desborda, el `svg.esc` del caso pierde justo
  lo que sobra (mín. 200 px); al redimensionar se restablece. Sin scroll en 1920×1080, 1536×730 y 1366×657.

## Ronda 7 (Bandeja al máximo) · copia previa `boceto_antes_ronda_bandeja2_04dic.html`
- Quitados «Lo que la refuerza» (lista 1/2/3 y su título) y el aviso «Es una advertencia…» (REFUERZOS queda sin uso).
- `grafCaso(b, H)`: alto variable (B = H−40, A = H−70).
- `ajustarBandeja()` (desde `ajustarRH`): vacía la gráfica, da al dibujo el mayor ancho posible (gráfica ≥ 42 % y ≥ 300 px),
  lo reduce hasta que no haya scroll y luego dibuja la gráfica con el mismo alto. Reajuste con `resize` y `ResizeObserver(#view)`.
  Nota de prueba: el emulador de tamaño del panel no dispara `resize`; medir recargando.

## Ronda 8 (Producción · Flujo) · copia previa `boceto_antes_ronda_prod_04dic.html`
- Quitado «Programa de diciembre 🔒 confirmado» de la franja (sigue en el árbol).
- Lienzo del flujo de 1500 → 1200 de ancho (`data-w`), columnas recompuestas y letras más grandes (lote 16, producto 13,5,
  m² 13, kWh 16, kWh/m² 22): todo se ve ~25 % más grande. `ajustarRH` usa `data-w` para la escala; sin scroll en 1920×1080, 1536×730, 1366×657.
- `body[data-tab]` (lo pone `render`); en Producción las subpestañas de la cabecera llenan el espacio (botones 13 px, ~38 px de alto).
- Corrección: en Producción la franja de la cabecera y sus recuadros no se encogen (`flex:none`); las subpestañas toman solo el resto.
  Lotes y cierre: textos cortos («Diciembre · Confirmado», «Noviembre · Cerrado», «+ Abrir lote»). Sin cortes en 1366 ni 1920.
- Subpestañas de Producción con ancho fijo `clamp(108px, 8.5vw, 150px)` (≤ 1600 px: 8,1vw, letra 11,5) y alineadas a la derecha:
  mismo ancho y posición en Flujo, Calendario, Lotes y cierre, Pegar programa y Programa del mes (111 px a 1366, 124 a 1536, 150 a 1920).

## Producción · bloque de arriba a la izquierda (copia: boceto_antes_ronda_prodcab_04dic.html)
- Programa / Filas / Modificaciones (y los bloques de las demás subpestañas) quedan en una tarjeta con borde, divisiones verticales y tres renglones parejos: etiqueta, valor y nota.
- Se quitó el margen que lo pegaba arriba: queda centrado con los botones, con el mismo alto (56 px) en las 5 subpestañas.
- Verificado en 1366×768, 1536×730 y 1920×1080: nada cortado, sin scroll, ancho de botones igual, sin errores.
- Corrección (copia: boceto_antes_ronda_prodcab2_04dic.html): en Programa del mes se quitaron «confirmado 🔒» (y «en edición») y «con quién y por qué»; cifras a 21 px y casillas de al menos 92 px de ancho. Sin cortes ni scroll en 1366 y 1920.
- Corrección: «Filas 4» y «Modificaciones 0» centrados en su casilla (también en las demás subpestañas de Producción, salvo la primera casilla).

## APROBADO (04/12/2026)
El usuario aprobó el boceto de todas las pantallas tal como está («cumplen el propósito»; quedan ajustes para después).
Copia fija de la versión aprobada: analisis_ABC_03dic/C3_unificado/boceto_aprobado_04dic.html (junto a boceto.html).
Pendiente para la sesión principal: decidir si se pasa al repositorio y con qué commit.
