# Cuadres L6, agosto 2026 (hora Colombia; mes = 2026-08-01 05:00:00 a 2026-09-01 05:00:00 UTC)
Fuente: paquete crudo (`v2.Paquetes`), vigente = paquete mas reciente por caja, toma y dia. Scripts en `auditoria/comun/scripts/`. Cifras en kWh.

| Cuadre | Resultado | Cifras |
|---|---|---|
| Crudo = LecturasInversor5min | **Conforme** | 321.177 filas iguales, solo crudo 0, solo LecInv 3552; difs seg/energia/arranques/frec/corr/equipo/sonda = 0/0/0/0/0/0/0; mes 17.030,304 vs 17.030,304 |
| Tramos + CEROS = linea | **Conforme** | mes 12.746,9 + 4.283,4 = 17.030,3; dif maxima en cualquier corte 0,000 |
| Lotes en el mes + entre lotes = mes | **Conforme** | 16.663,0 + 367,3 = 17.030,3 vs 17.030,3 (tramos 12.474,1+272,8; CEROS 4.188,9+94,6) |
| Suma por equipo = linea | **Conforme** | CEROS 4.283,4 + MT 12.746,9 = 17.030,3 |
| Suma de dias = mes (CEROS) | **Conforme** | 31 dias, 4.283,4 vs 4.283,4 |
| Horas | **Conforme** | marcha lotes+intervalos 744,0 h vs mes 744,0 h; duracion lotes+intervalos 744,0 h vs mes 744,0 h; MT corregidas 14.880,0 h = 20 MT x 744,0 h (linea encendida desde 08-01 05:00 UTC) = 14.880,0 h (crudas por seg_marcha 3.720,0 h) |
| Medidor MED-L6 | **No cuadra** | 7 filas (solape 0); filas con crudo completo: medidor 26.462,2 vs crudo 18.639,6 (x1,420, dif 7.822,6); medidor prorrateado al mes 24.137,8 vs mes 17.030,3 |

Lotes completos (kWh total; parte en el mes): L6-2607-02 10.575,1 (3.323,7); L6-2608-01 4.163,4 (4.163,4); L6-2608-02 4.364,9 (4.364,9); L6-2608-03 4.811,0 (4.811,0)

## Hallazgos
1. Paquetes superados: 229.487 filas descartadas por paquete mas reciente; sumar todo el crudo daria 21.481,1 en el mes vs 17.030,3 vigente (4.450,8).
2. Cadencia MT: dias con modo distinto de 20 min: 2 (2026-07-16, 2026-07-17); seg_marcha/3600 subestima horas MT: 3.720,0 h vs 14.880,0 h.
3. Huecos: ventanas de nodo recibidas 89.280/89.280 (faltan 0); huecos de nodo 10; bloques sin toma de CERO 0; dias-caja CERO incompletos 0; MT incompletos (<72) 0; linea encendida desde 2026-08-01 05:00:00 UTC.
4. Cambios de CERO / bandeja en el mes: conexion 0 (ligados a cortes de senal); BANDEJA_ADVERTENCIA 5.
5. Paros de linea en el mes: 9 / 1.475 min, 519,6 kWh en paro; paros de equipo 43; eventos falla 0, alarma 65; intervenciones 0; eventos de red 2.
6. Filas sin equipo en Movimientos: 0; sondas no respaldadas por Asignaciones: 0; piezas del mes (caja con sensor): 1.064.526.
