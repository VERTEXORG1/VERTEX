# Minado mensual ago–dic 2026 · plan (orquestador, 12/12/2026)

Decisiones del usuario (12/12): minar hasta la fecha (cierre 12/12/2026 00:00 Colombia = 12/12 05:00 UTC); el orquestador aprueba
las corridas; un generador por línea, corridas mes a mes con todas las líneas; CEROS a 5 min, motores de tramo a 20 min
(`minado_tramos`); 3–4 lotes por mes y línea desde septiembre (un lote puede cruzar de mes); los errores no detienen el
minado: van a la tabla de errores (`MinadoError`/`MinadoChequeo`) y se corrigen después; no queda ningún error abierto.
Lote 1 de L5 ya está cerrado (27/07 13:00); su `fin_tentativo` 25/08 es dato viejo y se corrige al fin real.

## Productos y CEROS por producto (fijo)
| Producto | id | Formato | Puestos / dobles | Motores | m² por lote (desde sep) |
|---|---|---|---|---|---|
| Itria gris | 55 | 60x60 | 5 / 1 | 6 | 72.000 |
| Cervino blanco | 54 | 30x60 | 4 / 2 | 6 | 68.000 |
| Solera | 56 | 30x60 | 6 / 1 | 7 | 68.000 |
| Crosella plata | 71 | 90x45 | 7 / 4 | 11 | 60.000 |
Rotación por línea: Itria → Cervino → Solera → Crosella → Itria… Cervino↔Solera = cambio de REFERENCIA 45 min; el resto =
cambio de FORMATO 6 h (L5: 8 h). Si a la línea le faltan CEROS del tipo, se traen del banco (disponibles, luego reparados)
dentro de la parada de cambio; los que sobran quedan conectados y apagados (solo sonda). La duración sale de la capacidad
`CapacidadLineaFormato` y las horas de marcha (como L3 lote 2).

## Lotes en curso y siguientes
| Línea | Último dato | Siguiente lote | Luego |
|---|---|---|---|
| L2 | 05/08 19:00 (Cervino cerrado) | Solera (ref. 45 min) | Crosella, Itria, Cervino… |
| L3 | 11/08 13:45 (Solera cerrado) | Crosella (formato 6 h) | Itria, Cervino, Solera… |
| L5 | 27/07 13:00 (Solera cerrado) | **Lote 2 Crosella 127.500 m²** desde 27/07 21:00 (formato 13:00–21:00 UTC) | Itria, Cervino, Solera… |
| L6 | 18/07 13:00 (Crosella cerrado) | **Lote 2 Itria 180.000 m²** desde 18/07 19:00 (formato 13:00–19:00 UTC) | Cervino, Solera, Crosella… |
- Lote 2 de L5 y L6 conserva m² y ritmo del producto en su línea de origen (decisión del 11/12). Desde ahí, lotes del tamaño de la tabla.
- **Diciembre:** L5 termina el lote que tenga en curso y queda APAGADA (sin consumo, MT sin datos); **L4 arranca** el 01/12 08:00
  Colombia con Itria (sus CEROS 019, 031, 042, 050, 051, 061 / 007D, 035D, 049D, 068D). L1 sigue apagada.
- El último lote de cada línea queda EN_PROCESO al corte del 12/12.

## Dona: estados que deben verse cada mes
- Marcha y parado: paros de cambio (referencia/formato) + 1–2 paros no programados por lote y línea (30–150 min, causas existentes
  de `CausasParo`, p. ej. falta de material, mecánico, eléctrico), conectados (los CEROS siguen enviando con seg_marcha 0).
- Eventos leves que crecen (regla del 30 %) y fallas que lo cruzan → MANTENIMIENTO → relevo.
- Mantenimiento: preventivo trimestral y correctivo (abajo).

## Mantenimiento
- **Preventivo trimestral:** cada CERO con ~90 días de marcha desde el 01/07 (o desde su último mantenimiento) recibe preventivo
  en la primera parada de cambio de su línea a partir del 01/10 (la parada se alarga a ≥ 6 h si era de referencia); sin relevo.
  Los que entraron en marcha después (p. ej. 004, 023, 025 desde el 16/07; los traídos del banco) cumplen sus 90 días en
  nov–dic: quedan **vencidos o por vencer en noviembre** (preventivo pendiente visible).
- **Correctivo (falla que cruza 30 %) → MANTENIMIENTO → relevo desde el banco; reparado vuelve al banco a los 7–12 días:**
  L2 060 (temperatura) cruza ~15/09; L2 069 (corriente) cruza ~05/10; L6 064 (temperatura) cruza ~25/10; L5 002 (temperatura) cruza ~08/11.
- **Al 30/11 cerca del 30 % (posible mantenimiento):** L2 053D ~27 %, L3 008 ~25 %, L5 041 ~26 %, L6 036 ~24 %; 053D cruza ~05/12.
- Leves nuevas suaves (≤ 8 %) en 1–2 CEROS por línea y lote; las de los tramos según `minado_tramos` (< 30 %).

## Orden de corridas (cada una con «cuenta» simulada y luego «completa», aprobadas por el orquestador)
1. L5 y L6 hasta 31/08 (cierra la brecha de julio–agosto) + tramos de L5/L6 + corte de agosto.
2. Septiembre, octubre, noviembre: las 4 líneas, tramos, contadores MED-Lx, `resolver_mes`, `minado_indexar/revisar`, `corte_mes`.
3. Diciembre hasta el 12/12 05:00 UTC (sin corte de mes: el mes sigue abierto).
Después de cada mes: verificador aparte (agente 13) y corrección directa de lo que falle; actualizar `SEGUIMIENTO_SIEMBRAS.md`.
