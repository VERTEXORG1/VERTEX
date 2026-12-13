# Seguimiento de siembras especiales (VERTEX_PRUEBA)

Tabla viva (pedido del usuario, 11/12/2026): una sola tabla que se actualiza con cada minado. Sirve para comprobar en el
dashboard que cada falla, mantenimiento, relevo y traslado sembrado se ve bien. Horas de Colombia (UTC−5).
Columna «Dashboard»: `por verificar` → `visto OK` / `visto con error (nota)`, la marca el usuario al revisarlo.

## 1 · Dónde está cada CERO (al corte de julio, consultado en la base el 11/12)

`D` = doble motor (2 inversores, 2 puntos de caja). En marcha = puestos que usa el lote; el resto queda conectado y apagado.

| Línea | Sencillos | Dobles | Total | En marcha en julio |
|---|---|---|---|---|
| L1 | 011, 014, 037, 047 | 013, 022, 027, 038, 048, 062 | 10 | apagada |
| L2 | 010, 033, 056, 060, 069 | 029, 039 ⚠, 053, 058 | 9 ⚠ | 060, 010, 053D, 033, 056 (6 motores) |
| L3 | 004, 008, 023, 025, 040, 046, 055, 065 | 059, 070 | 10 | 008, 070D, 065, 059D (6 motores) |
| L4 | 019, 031, 042, 050, 051, 061 | 007, 035, 049, 068 | 10 | apagada |
| L5 | 001, 002, 006, 020, 028, 030, 041, 057, 067 | 016 | 10 | 6 puestos, 016D (7 motores) |
| L6 | 034, 036, 064 | 003, 005, 009, 012, 018, 052, 054 | 10 | 7 puestos, 4 dobles (11 motores) |
| Banco · disponibles | 021 (reserva L2 sin toma ⚠), 024, 043, 066 | 017, 032, 045, 063 | 8 | — |
| Mantenimiento | 015, 026, 044 | — | 3 | — |

## 2 · Registro de siembras (cronológico)

Tipos: `ANOMALÍA` (primera marca que el sistema captura; se acumula hacia el 30 %) · `FALLA` (cruza 30 %, sale de la toma) ·
`MANTENIMIENTO` (sale al banco de mantenimiento) · `RELEVO` (otro CERO entra a la toma; entre una y otra la toma queda sin señal) ·
`TRASLADO` (entra o sale un CERO de la línea) · `CORRECTIVA` (orden sembrada).

| # | Fecha y hora | Línea · lote | CERO | Toma | Tipo | Detalle | Dashboard |
|---|---|---|---|---|---|---|---|
| 1 | 01/07 12:25 | L3 · L3-2607-01 | 065 | 45 | ANOMALÍA | Corriente 3,22 A > 2,40 A (leve, queda < 30 %) | por verificar |
| 2 | 01/07 15:20 | L3 · L3-2607-01 | 008 | 42 | ANOMALÍA | Temperatura 68,5 °C > 65 °C (leve) | por verificar |
| 3 | 01/07 16:05 | L5 · L5-2607-01 | 041 | 87 | ANOMALÍA | Corriente 3,24 A (leve) | por verificar |
| 4 | 01/07 17:05 | L6 · L6-2607-01 | 036 | 118 | ANOMALÍA | Corriente 3,22 A (leve) | por verificar |
| 5 | 01/07 17:25 | L5 · L5-2607-01 | 002 | 85 | ANOMALÍA | Temperatura 68,5 °C (leve) | por verificar |
| 6 | 02/07 00:50 | L2 · L2-2607-01 | 053D | 27 | ANOMALÍA | Corriente 3,32 A; 04/07 03:25 temperatura 67,5 °C | por verificar |
| 7 | 02/07 01:05 | L5 · L5-2607-01 | 015 | 81 | ANOMALÍA | Temperatura 68,5 °C; 03/07 19:05 corriente 3,24 A (camino a falla) | por verificar |
| 8 | 02/07 07:25 | L6 · L6-2607-01 | 064 | 109 | ANOMALÍA | Temperatura 68,5 °C (leve) | por verificar |
| 9 | 02/07 21:05 | L6 · L6-2607-01 | 044 | 103 | ANOMALÍA | Temperatura 68,5 °C; 03/07 05:05 corriente 3,05 A (camino a falla) | por verificar |
| 10 | 03/07 02:05 | L5 · L5-2607-01 | 026 | 83 | ANOMALÍA | Temperatura 68,5 °C; 05/07 04:05 corriente 3,12 A (camino a falla) | por verificar |
| 11 | 06/07 03:40 | L2 · L2-2607-01 | 010 | 26 | ANOMALÍA | Temperatura 67,5 °C (leve) | por verificar |
| 12 | 13/07 09:50 | L6 · L6-2607-01 | 044 | 103 | FALLA → MANTENIMIENTO | Corriente (oC), cruza 30 %; última señal 09:50 | por verificar |
| 13 | 13/07 11:00 | L6 · L6-2607-01 | 034 | 103 | RELEVO | Entra por 044, desde el banco (toma sin señal 09:50–11:00) | por verificar |
| 14 | 17/07 09:50 | L5 · L5-2607-01 | 015 | 81 | FALLA → MANTENIMIENTO | Corriente (oC), cruza 30 % (37 %) | por verificar |
| 15 | 17/07 11:00 | L5 · L5-2607-01 | 001 | 81 | RELEVO | Entra por 015, desde el banco | por verificar |
| 16 | 18/07 03:55 | L2 · L2-2607-01 | 060 | 22 | ANOMALÍA | Temperatura 67,5 °C (candidato a falla en sep–oct) | por verificar |
| 17 | 21/07 01:40 | L2 · L2-2607-01 | 056 | 34 | ANOMALÍA | Corriente 3,08 A (leve) | por verificar |
| 18 | 23/07 09:50 | L5 · L5-2607-01 | 026 | 83 | FALLA → MANTENIMIENTO | Horas (oH1), cruza 30 % | por verificar |
| 19 | 23/07 11:00 | L5 · L5-2607-01 | 006 | 83 | RELEVO | Entra por 026, desde el banco | por verificar |
| 20 | jul | L2 · L2-2607-01 | 039D, 069 | — | CORRECTIVA | Correctivas sembradas sin causa, aceptadas a mano (11/12) | por verificar |
| 21 | 21/07 08:00–14:00 | L2 · L2-2607-02 | (línea) | — | CAMBIO DE FORMATO | Paro conectado 60x60 → 30x60, sin producción; 053D, 058D, 060 y 010 consumen | por verificar |
| 22 | 21/07 08:00 | L2 · L2-2607-02 | 021 | 39 (L2-C10 toma 1) | ENTRADA | 021 pasa de reserva a toma como 10.º CERO de L2, conectado y apagado | por verificar |
| 23 | 21/07 – 05/08 | L2 · L2-2607-02 | 053D, 060 | 27/28, 22 | ANOMALÍA | Leves minadas: 053D 13 episodios (26/07 05:10 … 05/08 10:20, casi todos temperatura, 1 sobrecorriente 28/07 08:35); 060 3 episodios de temperatura (30/07 02:35, 31/07 20:10, 02/08 06:30). Acumulado al 05/08: 053 0,77 %, 060 0,15 %, 010 0,18 %, 058 0,10 % (lejos del 30 %) | por verificar |
| 24 | 25/07 10:00 | L2 · L2-2607-02 | 058D | 23/24 | ANOMALÍA | Sobrecorriente 15 min (leve nueva, 1.ª de 3) | por verificar |
| 25 | 30/07 15:00 | L2 · L2-2607-02 | 058D | 23/24 | ANOMALÍA | Sobrecorriente 15 min (2.ª de 3) | por verificar |
| 26 | 03/08 09:00 | L2 · L2-2607-02 | 058D | 23/24 | ANOMALÍA | Sobrecorriente 15 min (3.ª de 3) | por verificar |
| 27 | 21/07 08:00 | L2 · L2-2607-02 | (nodos 54 y 55) | L2-C06, L2-C07 | ERROR DE MINADO | Los nodos de las cajas C06 y C07 dejaron de enviar al terminar el lote A: 2 interrupciones SIN_DATOS abiertas (92 y 93). Deben seguir enviando: cajas conectadas | abierto |
| 28 | 11/12 (corrección) | L2 · L2-2607-02 | 010, 053D, 058D, 060, 033, 056 | — | CORRECCIÓN | Borrados 6 avisos SIN_DATOS falsos/duplicados (quedan los PENDIENTE verdaderos de 033 y 056); sello de consumo por CERO del lote 2: jul 4 CEROS 1.181 kWh, ago 4 CEROS 523 kWh | por verificar |
| 29 | 16/07 08:00–08:45 | L3 · L3-2607-02 | (línea) | — | CAMBIO DE REFERENCIA | Paro conectado Cervino blanco → Solera (30x60), sin producción; los 7 motores del lote giran (aceptado) | por verificar |
| 30 | 16/07 08:05 | L3 · L3-2607-02 | 004, 023, 025 | C09, C06, C04 | ENTRADA EN MARCHA | Apagados en julio, arrancan con el lote 2 (con 059D, 008, 065: 6 puestos / 7 motores) | por verificar |
| 31 | 16/07 – 11/08 | L3 · L3-2607-02 | 070D, 040, 046, 055 | C02, C07, C10, C08 | CONECTADO APAGADO | Solo la sonda informa al nodo qué CERO está en la toma (sin inversor); 0 SIN_DATOS | por verificar |
| 32 | 16/07 – 11/08 | L3 · L3-2607-02 | 008, 065 | 42, 45 | ANOMALÍA | Leves con ritmo: 008 temperatura, 065 sobrecorriente; acumulado 3,45 % y 3,62 % (máx. ventana 8,8 % y 11,8 %), lejos del 30 % | por verificar |
| 33 | 16/07 08:00 | L3 · L3-2607-02 | MT-041..060, 008, 065, 070D | — | ERROR DE MINADO | 23 paros EQUIPO SIN_SENAL_WIFI abiertos (fin vacío), enlazados a SesionesMarcha del lote 1; 008/065 no deberían tenerlo | abierto |
| 34 | 11/12 (corrección) | L3 · L3-2607-02 | varios | — | CORRECCIÓN | Borrados 9 SIN_DATOS falsos de L3 y 3 duplicados de otras líneas (015, 033, 056); 033/056 verdaderos devueltos a PENDIENTE; MED-L3 semanas 15 y 22/07 resembradas + 29/07 y 05/08 (continuo 01/07–12/08) | por verificar |
| 35 | ago–dic | L2, L3, L5, L6 (L4 dic.) | (lotes) | — | LOTES | 3–4 lotes por mes y línea con cambios de referencia (45 min) y formato (6–8 h); L5/L6 lote 2 Crosella/Itria; L4 arranca 01/12 y L5 se apaga 07/12 | por verificar |
| 36 | 17/09 → 19/09 | L2 | 060 | 22 | FALLA → MANTENIMIENTO | Temperatura cruza 30 % el 17/09; correctivo 19/09–26/09, relevo desde el banco, vuelve al banco | por verificar |
| 37 | 06/09 → 01/10 | L2 | 069 | — | FALLA → MANTENIMIENTO | Corriente cruza 30 % el 06/09 (rojo casi un mes: reacción tardía); correctivo 01/10–11/10 con relevo | por verificar |
| 38 | 20/10 → 04/11 | L6 | 064 | — | FALLA → MANTENIMIENTO | Temperatura cruza 30 % el 20/10; correctivo 04/11–12/11 con relevo | por verificar |
| 39 | 05/11 → 20/11 | L5 | 002 | — | FALLA → MANTENIMIENTO | Temperatura cruza 30 % el 05/11; correctivo 20/11–28/11 con relevo | por verificar |
| 40 | oct | L2, L3, L5, L6 | 033, 056, 016, 028, 009, 052, 054, 059, 070… | — | PREVENTIVO | Preventivo trimestral en la primera parada de cambio de octubre; 8 CEROS quedan vencidos a propósito (010, 053, 002, 041, 003, 036, 064, 008) | por verificar |
| 41 | 12/12 | L2, L6, L3 | 053, 036, 008 | — | ANOMALÍA | Cerca del 30 % al corte (22 %, 21 %, 20 %): posible mantenimiento | por verificar |
| 42 | 11/08 | L3 · L3-2608-01 | (2 dobles) | — | FALTANTE | Crosella corrió con 9 motores: no había dobles en el banco (desde sept. se traen de L1/L4) | por verificar |

Notas de la base al 11/12: 069 es candidato a sobrecorriente en sep–oct (sin anomalía en julio). Solo el relevo de 026 tiene
evento REEMPLAZADO en CambiosEstado; 015 y 044 lo tienen como SIN_DATOS → MANTENIMIENTO: revisar en el dashboard (filas 12–15).

## 3 · Residuos a limpiar (datos fuera del fin de los lotes de julio)

Restos del minado viejo de agosto (descartado). Limpieza aprobada por el usuario el 11/12; se ejecuta con guion revisado y «sí».

| Tabla | Filas | Fechas | Qué es |
|---|---|---|---|
| TomaInversorHistorial | 2 | 18/08 y 22/08 | Tomas cerradas en agosto (incluye toma 29 del 039D) |
| AvisosLecturasSinIdentificar | 4 | 10/08 – 01/09 | Avisos de lecturas de agosto |
| CambiosEstado | 1 | 24/08 (detectado 01/09) | SIN_DATOS de CERO-040 |
| Equipos.revisar_desde | 2 | 12/08 y 26/08 | Marcas de revisión de agosto |
| LecturasMedidorEnergia.periodo_hasta | 3 | 29/07 | Por revisar: periodo más allá del último dato (27/07) |
| ProduccionLotes.fin_tentativo | 1 | 25/08 | L5-2607-01: estimado con 20 pz/min (mejora 27); no es residuo de lecturas |
