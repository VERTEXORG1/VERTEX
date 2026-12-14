# Cuadres L2, septiembre 2026 (hora Colombia; mes = 01/09 05:00 a 01/10 05:00 UTC)
Fuente: paquete crudo (`v2.Paquetes`, JSON aplanado), vigente = el paquete más reciente por caja, toma y día. Scripts en `scripts/`.

| Cuadre | Resultado | Cifras (kWh) |
|---|---|---|
| Crudo = LecturasInversor5min | **Conforme** | 186.028 filas iguales; 0 diferencias en seg_marcha, energía, arranques, frecuencia, corriente y sonda; mes 16.934,248 en ambos |
| Referencia del mes | **Confirmada** | 16.934,2 = tramos 12.308,8 + CEROS 4.625,4 |
| Entre lotes | **Confirmada** | 312,3 = 15,8 (0,75 h) + 158,8 (6 h) + 137,7 (6 h) |
| Lotes dentro del mes + entre lotes = mes | **Conforme** | 16.621,9 + 312,3 = 16.934,2 (tramos 12.087,6 + 221,2 = 12.308,8; CEROS 4.534,3 + 91,1 = 4.625,4) |
| Tramos + CEROS = línea | **Conforme** | 12.308,823 + 4.625,425 = 16.934,248 (cada corte cuadra a 0,000) |
| Suma por CERO = total CEROS | **Conforme** | 4.625,425 (equipos_por_corte, mes) y en cero_por_dia; los MT también suman 12.308,823 |
| Días = mes | **Conforme** | 30 días, suma diaria 4.625,425 (CEROS) |
| Horas | **Conforme** | lotes en mes + intervalos = 720,0 h de línea |
| Medidor MED-L2 | **No cuadra** | 5 filas (semanas 01/09→29/09 y 29/09→01/10), sin solape ni huecos; 23.413,6 kWh en el mes contra 16.934,2 del crudo: +6.479,4 (+38,3 %); por fila 1,34 a 1,41 veces. El medidor incluye otras cargas o su siembra es independiente |

Cortes completos (kWh total): L2-2608-04 4.127,3 (3.229,0 en el mes); L2-2609-01 4.540,6; L2-2609-02 4.934,6; L2-2609-03 4.311,7 (3.917,6 en el mes).

## Hallazgos que afectan los cuadres
1. **Paquetes superados.** Del 30/08 al 01/09 (05:00 UTC) hay hasta tres generaciones de paquetes por caja (recibidos 09, 10 y 12/12) con valores distintos y tramos a 5 min. Sumar todo el crudo da 5.026,5 kWh para L2-2608-04 completo en vez de 4.127,3 (+899,2; 28.028 filas sobran). Septiembre no se afecta: la regla "paquete más reciente por toma y día" reproduce LecturasInversor5min exacto.
2. **Tramos a 20 min** desde el 14/07 (no desde agosto); del 02 al 13/07 fueron de 5 min. Cada lectura trae `seg_marcha`=300 y la energía de 20 min (energía = 4,0 × potencia×300 s). Horas de tramos: 3.600 h sumando seg_marcha contra 14.400 h reales (20 MT × 720 h). Quien use seg_marcha/3600 en tramos subestima las horas 4 veces.
3. Piezas: solo C10 (`sensor_piezas`=1) las cuenta, por ventana de 5 min (1.002.969 en el mes); C01–C09 no tienen sensor y no se suman. Los m² (246.388,8) salen de piezas × área de cada lote.
4. Los MT no paran ni en paros de línea: horas de línea en marcha = 720 h; los paros de línea (1.295 min) son consumo sin producir (468,0 kWh).
5. Sin cortes de señal reales: 8.640/8.640 ventanas de nodo en las 10 cajas. Único hueco: C01 sin lectura del CERO 19/09 10:10–10:55 (10 ventanas; cambio de CERO-060 a CERO-043 en la toma 166). Igual el 01/10 10:10 en C09 (fuera del mes, dentro del lote L2-2609-03).
6. 117 filas del 01/10 17:55 a 22:55 (inversores 175 y 178, mantenimiento trimestral) sin equipo en Movimientos; con 0 s y 0 Wh. LecturasInversor5min les pone equipo_num; el registro, no.
