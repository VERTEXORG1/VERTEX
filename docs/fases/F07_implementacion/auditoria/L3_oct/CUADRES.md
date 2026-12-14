# Cuadres L3, octubre 2026 (hora Colombia; mes = 2026-10-01 05:00:00 a 2026-11-01 05:00:00 UTC)
Fuente: paquete crudo (`v2.Paquetes`), vigente = paquete mas reciente por caja, toma y dia. Scripts en `auditoria/comun/scripts/`. Cifras en kWh.

| Cuadre | Resultado | Cifras |
|---|---|---|
| Crudo = LecturasInversor5min | **Conforme** | 196.204 filas iguales, solo crudo 0, solo LecInv 0; difs seg/energia/arranques/frec/corr/equipo/sonda = 0/0/0/0/0/240/0; mes 17.319,024 vs 17.319,024 |
| Tramos + CEROS = linea | **Conforme** | mes 12.857,0 + 4.462,0 = 17.319,0; dif maxima en cualquier corte 0,000 |
| Lotes en el mes + entre lotes = mes | **Conforme** | 16.889,0 + 430,1 = 17.319,0 vs 17.319,0 (tramos 12.544,8+312,2; CEROS 4.344,2+117,9) |
| Suma por equipo = linea | **Conforme** | CEROS 4.462,0 + MT 12.857,0 = 17.319,0 |
| Suma de dias = mes (CEROS) | **Conforme** | 31 dias, 4.462,0 vs 4.462,0 |
| Horas | **Conforme** | marcha lotes+intervalos 744,0 h vs mes 744,0 h; duracion lotes+intervalos 744,0 h vs mes 744,0 h; MT corregidas 14.880,0 h = 20 MT x 744,0 h (linea encendida desde 10-01 05:00 UTC) = 14.880,0 h (crudas por seg_marcha 3.720,0 h) |
| Medidor MED-L3 | **No cuadra** | 8 filas (solape 0); filas con crudo completo: medidor 24.945,7 vs crudo 18.387,8 (x1,357, dif 6.557,9); medidor prorrateado al mes 23.530,1 vs mes 17.319,0 |

Lotes completos (kWh total; parte en el mes): L3-2609-04 4.333,1 (3.662,2); L3-2610-01 4.529,3 (4.529,3); L3-2610-02 4.828,5 (4.828,5); L3-2610-03 4.086,4 (3.868,9)

## Hallazgos
1. Paquetes superados: 0 filas descartadas por paquete mas reciente; sumar todo el crudo daria 17.319,0 en el mes vs 17.319,0 vigente (0,0).
2. Cadencia MT: dias con modo distinto de 20 min: 0 (); seg_marcha/3600 subestima horas MT: 3.720,0 h vs 14.880,0 h.
3. Huecos: ventanas de nodo recibidas 89.280/89.280 (faltan 0); huecos de nodo 0; bloques sin toma de CERO 0; dias-caja CERO incompletos 0; MT incompletos (<72) 0; linea encendida desde 2026-10-01 05:00:00 UTC.
4. Cambios de CERO / bandeja en el mes: conexion 0 (ligados a cortes de senal); BANDEJA_ADVERTENCIA 2; BANDEJA_SIN_DATOS 1.
5. Paros de linea en el mes: 7 / 1.460 min, 534,2 kWh en paro; paros de equipo 50; eventos falla 0, alarma 142; intervenciones 10; eventos de red 0.
6. Filas sin equipo en Movimientos: 240; sondas no respaldadas por Asignaciones: 4; piezas del mes (caja con sensor): 1.033.304.
