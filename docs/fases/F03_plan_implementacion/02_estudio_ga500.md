# F03 · Estudio del variador Yaskawa GA500 por Modbus (agente 7)

**29/11/2026.** Este estudio lo hizo el agente 7, especialista en variadores, con Sonnet 5.5.

**Fuentes:** **el Technical Reference SIEPC71061752B y el manual de instalación TOEPC7106170Y (Yaskawa, s. f.-a; s. f.-b)**. En el repositorio no había ningún manual.

**Decisión D5:** el ESP32 lee el GA500, calcula dentro del nodo y envía al servidor el formato actual. A ese formato se le suman variables nuevas en el catálogo `Variables`.

## 1. Registros que se leen (solo lectura)

**Importante: el GA500 admite solo las funciones Modbus 03, 08 y 10 (hex), no la 04 (Yaskawa, s. f.-a).** Por eso el nodo lee en bloques con la función 03, por ejemplo 0020–0028 y 0041–0049.

| Variable | Registro (hex) | Unidad y escala | Confirmado en el manual |
|---|---|---|---|
| Estado 1 | 0020 | Bits: 0 marcha, 1 reversa, 2 listo, 3 falla | Sí |
| Falla por grupos | 0021 | Bits: oC, ov, oL2, oH1, oL1, Uv, LF/PF… | Sí |
| Frecuencia de salida | 0041 (U1-02) | 0,01 Hz (depende de o1-03) | Sí |
| Corriente de salida | 0042 (U1-03) o 0026 | 0042: 8192 = corriente nominal del variador; 0026: 0,1 A | Sí. Se elige en la prueba de banco. |
| Voltaje de salida | 0045 (U1-06) | 0,1 V | Sí |
| Voltaje del bus DC | 0046 (U1-07) | 1 V | Sí |
| Potencia de salida | 0047 (U1-08) | Pendiente de confirmar en banco | Solo la dirección |
| Par | 0048 (U1-09) | 0,1 % del nominal, con signo | Sí |
| Corriente nominal del variador | 00AB | 0,01 A o 0,1 A según el modelo | Sí |
| Velocidad estimada | 00AC | min⁻¹ | Sí |
| Temperatura del disipador | 0068 (U4-08) | 1 °C | Sí |
| Horas de operación | 0098/0099 | 1 h | Sí |
| Horas del ventilador | 009A/009B | 1 h | Sí |
| Contador de arranques | 0075 (U4-02) | Hasta 65 535 | Sí |
| Energía (kWh) | 005C + 005D | 0,1 kWh + MWh | Sí |
| Código de falla actual | 0080 (U2-01) | Código | Sí |
| Alarma | 002A y 007F | Bits y código | Sí |
| Sobrecarga térmica del motor | 07D8 (U4-16) | 0,1 % del nivel oL1 | Sí |
| Pico de corriente | 07CF (U4-13) | 8192 = nominal | Sí |

## 2. Indicadores que calcula el ESP32

| Indicador | Cálculo | Qué dice y qué no dice |
|---|---|---|
| Carga % | Corriente ÷ corriente nominal del motor (placa) | La base es la placa del motor, no la del variador. |
| Marcha en vacío | En marcha y con carga baja | El umbral se calibra por CERO. |
| Sobrecarga | Carga > 100 % sostenida, o U4-16 alto, o la falla oL1/oL2 | Es confiable, porque el variador ya integra el modelo térmico. |
| Esfuerzo | Potencia ÷ frecuencia, o par % | Se calibra con el CERO vacío, a media carga y lleno. |
| **Anomalía mecánica** (reemplaza a la vibración) | Variación de la corriente a frecuencia constante, comparada con la línea base del CERO | **El variador no mide vibración.** Detecta rozamiento, atascos, desbalance fuerte y rodamientos muy gastados. No detecta fallas incipientes. |
| Energía por ciclo | Potencia × tiempo, integrada en el nodo | Es más precisa que la diferencia de kWh, que solo resuelve 0,1 kWh. |
| Térmico | Temperatura del disipador menos la del ambiente | Si sube con la misma carga, el ventilador o el filtro están sucios. |
| Desgaste | Horas del ventilador, arranques y % de mantenimiento | Sirve para el mantenimiento preventivo. |

## 3. Paso al formato actual

| Variable actual | Se llena con |
|---|---|
| Corriente | Corriente de salida en amperios |
| Voltaje | Voltaje de salida (y el del bus DC como variable nueva) |
| Temperatura | **La sonda DS18B20 del CERO, como hoy.** El disipador va como variable nueva. |
| Vibración | **Queda vacía.** El índice de anomalía va como variable nueva marcada como "estimada", para no mezclarlos. |
| Producción | La marcha y las horas de operación |
| Estado del motor | Se calcula con los umbrales, como hoy, sobre marcha, carga % y fallas |

**Variables nuevas para el catálogo:**
- Frecuencia
- Potencia
- Par %
- Carga %
- Temperatura del disipador
- Voltaje del bus DC
- kWh
- Horas del variador
- Horas del ventilador
- Arranques
- Código de falla
- Código de alarma
- Índice de anomalía
- Sobrecarga térmica

## 4. Configuración del GA500 (la hacen los electricistas)

| Parámetro | Valor |
|---|---|
| H5-01 (dirección) | Una por variador, de 1 a 31 (por ejemplo, 1 y 2 en cada caja). **Con 0 el variador no responde.** |
| H5-02 (velocidad) | 3 = 9600 bps, o 4 = 19,2 kbps |
| H5-03 (paridad) | Debe coincidir con la del ESP32 |
| H5-05, H5-06, H5-09 | Detección de error de comunicación: dejar los valores de fábrica |
| Terminación | Interruptor DIP S2 en ON **solo en el último variador del bus**. Bornes D+, D− y AC de TB4. |
| Arranque | Para solo monitorear no se toca H5-12. Conviene fijar b1-01 y b1-02 en terminales, para que nadie pueda arrancar el motor por Modbus. |

Después de cambiar H5-01 a H5-03 hay que reiniciar el variador.

**Frecuencia de lectura:**
- Estado, corriente, frecuencia, potencia y par: 1 lectura por segundo, y de 5 a 10 por segundo durante el arranque.
- Horas, kWh y disipador: cada 10 a 60 s.

El ESP32 envía al servidor el **promedio y el máximo de cada intervalo**, no cada lectura.

## Pendientes de la prueba de banco (internos del convertidor del ESP32)
- Comprobar la escala con la que el GA500 entrega la potencia (registro 0047). Así el ESP32 la convierte bien a kW.
- La corriente sale de dos registros (0042 o 0026). Hay que elegir el más preciso para convertirla a amperios.
- Los umbrales no son pendientes de banco: el administrador los ajusta desde la consola. Ver "Umbrales y parámetros" en `01_plan_por_etapas.md`.

## Referencias

Yaskawa Electric Corporation. (s. f.-a). *GA500 Drive Technical Reference* (SIEPC71061752B). https://assets.acdcdrives.co.uk/uploads/pdfs/ga500/ga500_technical-manual.pdf

Yaskawa America, Inc. (s. f.-b). *GA500 Drive Installation & Primary Operation* (TOEPC7106170Y). https://www.yaskawa.com/delegate/getAttachment?documentId=TOEPC7106170Y&cmd=documents&documentName=TOEPC7106170Y.pdf
