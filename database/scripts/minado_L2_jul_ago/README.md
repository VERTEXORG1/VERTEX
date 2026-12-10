# Minado de la linea 2 · julio y agosto 2026 (VERTEX_PRUEBA)
Escrito el 10/12/2026, **sin correr**. Uso: `bash database/scripts/minado_L2_jul_ago/corre_L2.sh [desde_etapa]` (Git Bash, SQL Server local). Solo VERTEX_PRUEBA; sin respaldos ni reversas.
Etapas (cada una en su transaccion con guarda; si una falla se detiene y dice cual; la 20 usa una por dia): 00 vaciar jul-ago COMPLETO · 10 calendario y programa · 15 relevos de CERO (historial de tomas) · 20 lecturas y sesiones · 30 paros del plan y derivados · 40 produccion y cierres · 50 mantenimiento de los relevos · 60 revision (`sp_vx_minado_revisar`; errores a MinadoError, sin detenerse). `verificar_sintaxis.sh` = bash -n + SET PARSEONLY.

## Plan fijo de L2 (L1 y L4 apagadas fijas; L2, L3, L5, L6 activas; solo se mina L2; sin rotacion)
| Tramo | Colombia | UTC | m2 / piezas | Cierre 1ª/2ª/rotura | CEROS |
|---|---|---|---|---|---|
| A Itria gris 60x60 | 01/07 14:00 → 21/07 08:00 | 01/07 19:00 → 21/07 13:00 | 180.000 / 500.000 | 90/9/1 | 060, 010, 053, 033, 056 |
| Cambio de formato (CAMBIO_FORMATO) | 21/07 08:00–14:00 | 21/07 13:00–19:00 | 0 | — | equipos encendidos (los de A) |
| B Cervino blanco 30x60 | 21/07 14:00 → 05/08 17:00 | 21/07 19:00 → 05/08 22:00 | 127.500 / 708.333 | 92/5/3 | 060, 010, 053, 033 (056 parado) |
| Hueco (CAMBIO_REFERENCIA) | 05/08 17:00–18:00 | 05/08 22:00–23:00 | 0 | — | equipos encendidos (los de B) |
| C Solera 30x60 | 05/08 18:00 → 31/08 16:00 | 05/08 23:00 → 31/08 21:00 | 221.000 / 1.227.778 | 89/9/2 | 060, 010, 053, 033, 056, 069 (+021, +039 al relevar) |
Lotes: PROGRAMADO → EN_PROCESO (INICIAR a la hora exacta) → TERMINADO; nunca DETENIDO/CANCELADO; sin SIGUE. B queda abierto al fin de julio («En transicion»). Tramos MT (motores de tramo) y CEROS consumen tambien en cambio de formato y hueco (paros con conectado = 1).

## Fallas y candidatos
- **053** (caja L2-C04): anomalias crecientes (60 % sobrecorriente, 40 % temperatura), falla oC el **18/08 10:00 Col** (15:00 UTC); sale 10:10, llega al banco 10:40 con correctiva; **021** entra en su toma a las 11:00 Col; DISPONIBLE el **22/08 14:00 Col**.
- **010** (L2-C03): igual con mas temperatura; falla oH1 el **22/08 10:00 Col**; entra **039** (solo su motor 1); DISPONIBLE el **26/08 14:00 Col**.
- **Candidatos sep-oct** (no fallan): **060** (temperatura alta) y **069** (sobrecorriente): 0,02 → 0,24 episodios/dia; su primera anomalia deja una advertencia PENDIENTE en la Bandeja. Los demas CEROS: 0,01 episodios/dia (aislados).
- Umbral CORRIENTE_MOTOR del modelo GA500 = 2,4 A (se crea en la etapa 10; temperatura 65 C ya existia).

## Pestañas que deben mostrar datos (solo L2)
Produccion (3 lotes, m2 por calidad, kWh por lote, En transicion de B al 31/07) · Paros (cambio de formato, hueco, fallas) · Mantenimiento (2 correctivas con horas-hombre y repuestos, banco, DISPONIBLES) · Equipos/Ubicacion (relevos) · Bandeja (advertencias RECALENTAMIENTO/SOBRECORRIENTE, paros por clasificar) · Energia (contadores de L2 y planta) · Lecturas/Tendencia, Estados y sesiones de L2 · Calendario (L1/L4 apagadas). Sin datos por ahora: L1, L3–L6, huecos de nodo, cortes de planta, bajones, sondas perdidas y huerfanas (se agregan al minar las demas lineas).

## Supuestos
Capacidad de L2 se reemplaza (60x60 ≈ 22,8 pz/min; 30x60 ≈ 42,3) para que la duracion estimada cuadre con el plan · piezas (variable PIEZAS) repartidas parejo por ventana y CERO · corriente programada de los MT = nominal de placa (no se escribe en la base) · hueco B→C con causa CAMBIO_REFERENCIA · 039 entra con un solo motor (la toma 1 de L2-C03 no tiene corriente programada) · tomas que quedan sin CERO no envian lecturas.
