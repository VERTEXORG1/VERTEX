# Cuadres L4, diciembre 2026 (hora Colombia; mes = 2026-12-01 05:00:00 a 2026-12-12 05:00:00 UTC)
Fuente: paquete crudo (`v2.Paquetes`), vigente = paquete mas reciente por caja, toma y dia. Scripts en `auditoria/comun/scripts/`. Cifras en kWh.

| Cuadre | Resultado | Cifras |
|---|---|---|
| Crudo = LecturasInversor5min | **Conforme** | 58.368 filas iguales, solo crudo 0, solo LecInv 0; difs seg/energia/arranques/frec/corr/equipo/sonda = 0/0/0/0/0/0/0; mes 5.560,344 vs 5.560,344 |
| Tramos + CEROS = linea | **Conforme** | mes 4.294,1 + 1.266,3 = 5.560,3; dif maxima en cualquier corte 0,000 |
| Lotes en el mes + entre lotes = mes | **Conforme** | 5.433,1 + 127,2 = 5.560,3 vs 5.560,3 (tramos 4.194,2+99,9; CEROS 1.238,9+27,4) |
| Suma por equipo = linea | **Conforme** | CEROS 1.266,3 + MT 4.294,1 = 5.560,3 |
| Suma de dias = mes (CEROS) | **Conforme** | 11 dias, 1.266,3 vs 1.266,3 |
| Horas | **Conforme** | marcha lotes+intervalos 255,7 h vs mes 255,7 h; duracion lotes+intervalos 264,0 h vs mes 264,0 h; MT corregidas 5.113,3 h = 20 MT x 255,9 h (linea encendida desde 12-01 13:05 UTC) = 5.118,3 h (crudas por seg_marcha 1.278,3 h) |
| Medidor MED-L4 | **No cuadra** | 2 filas (solape 0); filas con crudo completo: medidor 3.333,6 vs crudo 2.053,6 (x1,623, dif 1.280,0); medidor prorrateado al mes 9.379,6 vs mes 5.560,3 |

Lotes completos (kWh total; parte en el mes): L4-2612-01 4.165,1 (4.165,1); L4-2612-02 1.274,0 (1.268,1)

## Hallazgos
1. Paquetes superados: 0 filas descartadas por paquete mas reciente; sumar todo el crudo daria 5.560,3 en el mes vs 5.560,3 vigente (0,0).
2. Cadencia MT: dias con modo distinto de 20 min: 0 (); seg_marcha/3600 subestima horas MT: 1.278,3 h vs 5.113,3 h.
3. Huecos: ventanas de nodo recibidas 30.710/30.710 (faltan 0); huecos de nodo 0; bloques sin toma de CERO 0; dias-caja CERO incompletos 10; MT incompletos (<72) 10; linea encendida desde 2026-12-01 13:05:00 UTC.
4. Cambios de CERO / bandeja en el mes: conexion 0 (ligados a cortes de senal); BANDEJA_ADVERTENCIA 4.
5. Paros de linea en el mes: 3 / 540 min, 178,8 kWh en paro; paros de equipo 16; eventos falla 0, alarma 0; intervenciones 0; eventos de red 0.
6. Filas sin equipo en Movimientos: 0; sondas no respaldadas por Asignaciones: 0; piezas del mes (caja con sensor): 318.199.
