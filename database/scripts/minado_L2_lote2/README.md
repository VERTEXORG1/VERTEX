# Minado L2 · lote 2 (VERTEX_PRUEBA)
Escrito el 11/12/2026 por el agente 09, **sin correr** (solo `verificar_sintaxis.sh`: bash -n + SET PARSEONLY, sin errores). Solo VERTEX_PRUEBA. Todo parametro vive en `plan.inc.sql` (reutilizable para L3/L5/L6 cambiando ese archivo).
Uso: `bash corre.sh cuenta` (una transaccion con ROLLBACK, 2 dias de lecturas) · `CONFIRMO=SI bash corre.sh completa [etapa]` · `BORRA_SD=1` borra ademas los 5 SIN_DATOS falsos (por defecto solo los muestra).
Lote: Cervino blanco 30x60, L2-2607-02, 127.500 m2 / 708.333 piezas, 21/07 19:00 -> 05/08 19:00 UTC (inicio real 19:05), cierre 92/6/2 %. Cambio de formato 21/07 13:00-19:00 UTC.

| Etapa | Que hace |
|---|---|
| 00 | Limpieza de agosto con guardas por conteo exacto: TomaInversorHistorial 4 filas (borra 2 vacias, reabre 039 toma 29 y deja vacia la toma 39 de 021), 4 avisos, 1 cambio de estado de CERO-040, 2 marcas `revisar_*` (012, 054). Las 3 lecturas de medidor (MED-L3/L5/L6, periodo 22-29/07) son de julio (minado L3/5/6): se dejan |
| 05 | CERO-021 -> L2-C10 toma 1 desde 21/07 13:00 UTC (10.o CERO), `sp_vx_inversor_asignar_toma` |
| 10 | `sp_vx_programa_modificar @agregar` en el programa 25; capacidad L2 30x60 copiada de L3 (42,44 pz/min) |
| 15 | Paro de linea CAMBIO_FORMATO conectado 13:00-19:00 UTC |
| 20 | Lecturas + sesiones dia a dia; CEROS en marcha 053D, 058D, 060, 010 (6 motores, 6 puntos); piezas por el nodo sensor L2-C10 (como el lote A); leves 053/060 con ritmo creciente y 3 episodios fijos en 058 |
| 30 | Derivados con `@desde` = 21/07 05:00 UTC; luego `resolver_mes` jul y ago |
| 40 / 45 | Inicio y cierre del lote; contador MED-L2 21/07-06/08 |
| 50 | `sp_vx_minado_indexar/revisar` jul y ago + `corte_mes` jul y ago (reparto por mes del lote que cruza) |
| 60 | Comprobacion (0 ABIERTOS, piezas, regla 30 %) y tabla de siembras; corre.sh compara L3/L5/L6 antes/despues |

## Decisiones / dudas para el revisor
1. Apagados (033, 056, 069, 029, 039, 021): sin lecturas, como el lote A. 033 y 056 (en marcha en A) quedan en silencio desde 21/07 13:00: la revision creara sus SIN_DATOS (verdaderos). Su sesion termina a las 13:00 y puede abrir paros PROPUESTO de equipo hasta el corte (revisar si cuentan como error ABIERTO).
2. Cambio de formato: consumen los CEROS del lote nuevo (053D, 058D, 060, 010), no los de A. 058 tiene sus 2 tomas en L2 (23, 24).
3. Fila de 021 (toma 39, 07-01 a 18/08): se vuelve toma vacia desde 01/07 (como la toma 40); si el usuario prefiere otro tratamiento, cambiar la etapa 00.
4. SIN_DATOS CERRADOS falsos (010/033/053/056/060, detectado 27/07, ultima lectura = cierre 21/07): `sp_vx_cambios_estado_detectar` solo cierra los abiertos que vuelven a leer; no corrige los cerrados. Propuesta: borrarlos con BORRA_SD=1.
5. Misma semilla 20260701 que julio (continuidad de contadores). Lecturas en 13:00 de 060/010/053 se toman de la base para no crear un arranque falso.
6. Cuenta no ejecuta el cierre del lote con las 15 jornadas: los chequeos de piezas/lote se ven completos solo en `completa`.
