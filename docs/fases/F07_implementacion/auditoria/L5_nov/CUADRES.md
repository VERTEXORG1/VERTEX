# Cuadres L5, noviembre 2026 (hora Colombia; mes = 2026-11-01 05:00:00 a 2026-12-01 05:00:00 UTC)
Fuente: paquete crudo (`v2.Paquetes`), vigente = paquete mas reciente por caja, toma y dia. Scripts en `auditoria/comun/scripts/`. Cifras en kWh.

| Cuadre | Resultado | Cifras |
|---|---|---|
| Crudo = LecturasInversor5min | **Conforme** | 232.660 filas iguales, solo crudo 0, solo LecInv 0; difs seg/energia/arranques/frec/corr/equipo/sonda = 0/0/0/0/0/0/0; mes 16.918,055 vs 16.918,055 |
| Tramos + CEROS = linea | **Conforme** | mes 12.263,5 + 4.654,6 = 16.918,1; dif maxima en cualquier corte 0,000 |
| Lotes en el mes + entre lotes = mes | **Conforme** | 16.333,3 + 584,8 = 16.918,1 vs 16.918,1 (tramos 11.842,2+421,3; CEROS 4.491,1+163,5) |
| Suma por equipo = linea | **Conforme** | CEROS 4.654,6 + MT 12.263,5 = 16.918,1 |
| Suma de dias = mes (CEROS) | **Conforme** | 30 dias, 4.654,6 vs 4.654,6 |
| Horas | **Conforme** | marcha lotes+intervalos 720,0 h vs mes 720,0 h; duracion lotes+intervalos 720,0 h vs mes 720,0 h; MT corregidas 14.400,0 h = 20 MT x 720,0 h (linea encendida desde 11-01 05:00 UTC) = 14.400,0 h (crudas por seg_marcha 3.600,0 h) |
| Medidor MED-L5 | **No cuadra** | 7 filas (solape 0); filas con crudo completo: medidor 28.900,7 vs crudo 18.458,9 (x1,566, dif 10.441,8); medidor prorrateado al mes 26.566,0 vs mes 16.918,1 |

Lotes completos (kWh total; parte en el mes): L5-2610-04 4.126,6 (1.741,2); L5-2611-01 4.492,9 (4.492,9); L5-2611-02 4.882,7 (4.882,7); L5-2611-03 4.324,6 (4.324,6); L5-2611-04 4.256,9 (891,9)

## Hallazgos
1. Paquetes superados: 0 filas descartadas por paquete mas reciente; sumar todo el crudo daria 16.918,1 en el mes vs 16.918,1 vigente (0,0).
2. Cadencia MT: dias con modo distinto de 20 min: 0 (); seg_marcha/3600 subestima horas MT: 3.600,0 h vs 14.400,0 h.
3. Huecos: ventanas de nodo recibidas 86.400/86.400 (faltan 0); huecos de nodo 0; bloques sin toma de CERO 1: caja 43 11-20 15:10..11-20 16:00; dias-caja CERO incompletos 1; MT incompletos (<72) 0; linea encendida desde 2026-11-01 05:00:00 UTC.
4. Cambios de CERO / bandeja en el mes: conexion 2 (ligados a cortes de senal); BANDEJA_SIN_DATOS 6; BANDEJA_ADVERTENCIA 1. Ej.: 2026-11-20 10:10 CERO-002 SALE equipo en inversor 229 (movimiento 144, fuente TOMA) du
5. Paros de linea en el mes: 9 / 1.980 min, 735,0 kWh en paro; paros de equipo 62; eventos falla 1, alarma 123; intervenciones 2; eventos de red 0.
6. Filas sin equipo en Movimientos: 0; sondas no respaldadas por Asignaciones: 0; piezas del mes (caja con sensor): 967.303.
