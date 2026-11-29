# F01 · Evaluación de captura A frente a B · Electrónica y sistemas embebidos

Fecha: 28/11/2026. Autor: yo, como responsable del proyecto. No recomiendo una opción sobre otra: dejo condiciones y criterios para que decida el usuario. Lo marcado **en negrilla** proviene de internet y lleva cita; lo marcado "estimado" es un cálculo mío sin medición; lo no verificado va como [PENDIENTE].

## 1. Alcance del rol

Evalué la parte electrónica y de firmware de las dos opciones: plataforma (ESP32 y alternativas), bus 1-Wire con la sonda DS18B20 y su código ROM, enlace RS-485/Modbus RTU hacia los inversores (solo B), sensor de vibración, medición de corriente (solo A), reloj, almacenamiento local, supervisión (watchdog, OTA) y protección eléctrica. No evalué costos, base de datos, interfaz ni conectividad celular en detalle (otros roles). Partí del diagnóstico `00_diagnostico.md` y del firmware actual (`firmware/vertex_prueba_envio`, ETAPA 4: una lectura por minuto con `event_time` del DS3231, cola circular de 1.440 lecturas, lotes de hasta 60, borrado solo con 2xx, 93 % de la memoria de programa ocupada).

No ejecuté mediciones en planta. Todo lo que dependa de ruido real, de los inversores reales o de pruebas de golpe queda como prueba por hacer.

## 2. Hallazgos para la Opción A (dispositivo por CERO)

**2.1 Lo que ya tengo probado.** El prototipo con DevKit, DS3231 y DS18B20 envió 377 lecturas reales del CERO-011 en 71 lotes sin conflictos (diagnóstico §5). La cadena RTC → cola → lote → HTTPS funciona.

**2.2 Lo que falta para completar A y sus riesgos técnicos.**

- **Pinza SCT-013 con ADS1115.** Las SCT-013 de salida en corriente necesitan resistencia de carga (burden) y polarización a mitad de rango; la variante con salida en voltaje ya la trae integrada (OpenEnergyMonitor, s. f.) (**"si el sensor es de salida en corriente, hay que convertirla a voltaje con una resistencia de carga; si es de salida en voltaje, se omite ese paso"**). Esto es una decisión de compra de la variante, no de firmware.
- **Riesgo propio de A que considero el mayor desde electrónica:** estas pinzas están diseñadas para 50/60 Hz. Si la pinza queda en la salida del inversor hacia el motor, la corriente es de frecuencia variable (p. ej. 10–60 Hz) con ruido de conmutación PWM; la exactitud del RMS no está garantizada y el ADS1115 muestrea a pocos cientos de muestras por segundo (≈ 14 muestras por ciclo a 60 Hz si usa su velocidad máxima de 860 SPS, dato de mi conocimiento del componente, [PENDIENTE: confirmar en la hoja de TI]). Si la pinza queda en la entrada (lado red), mide la corriente de entrada del inversor, no la del motor. Propongo evaluar ambas ubicaciones con un banco antes de aceptar la variable `CORRIENTE_MOTOR` como confiable. Para la lógica de estados del sistema solo se necesita "corriente > 0,1 A", lo cual es mucho menos exigente que medir amperios con exactitud.
- **Ventaja de A por diseño:** la pinza no tiene conexión eléctrica con el inversor, así que no hay lazo de tierra ni riesgo de dañar el equipo por un error en el cableado de datos.
- **ADXL345 en la misma caja** (sin cable largo): sin problema de bus. En A el sensor va dentro de la caja pegada al equipo, de modo que los golpes de lavado y arrastre llegan directo al acelerómetro y a la caja.
- **Energía.** Con power bank el consumo medio dependerá del Wi-Fi. Estimado: un ESP32 con Wi-Fi activo ronda 100–240 mA a 3,3 V y baja a pocos mA en sueño ligero; si se activa el radio solo para el lote cada 5 min, la autonomía de un power bank de 20.000 mAh puede ser de varios días, pero muchos power banks se apagan solos cuando el consumo es muy bajo [PENDIENTE: probar el modelo real]. Esto condiciona el diseño (modo "siempre encendido" con carga mínima).
- **Banco de pruebas disponible:** tengo un DevKit de 30 pines con DS3231 y DS18B20 ya funcionando; falta el ADXL345 y el ADS1115 para completar el prototipo.

## 3. Hallazgos para la Opción B (nodo por caja)

**3.1 Carga del nodo.** Por caja: 2 tomas, cada una con su sonda DS18B20, su sensor de vibración y su inversor (RS-485). El ESP32 tiene GPIO de sobra para dos buses 1-Wire independientes (uno por toma), lo que simplifica la regla "ROM → toma → CERO" y la luz roja ("corriente sin sonda"): si cada toma tiene su propio bus, la presencia o ausencia de la sonda es directa. Un solo bus 1-Wire compartido por la caja obligaría a decidir en qué toma está cada sonda; no lo propongo.

**3.2 Lectura de los inversores.** La GA500 tiene puerto MEMOBUS/Modbus RS-485 con **velocidad máxima de 115,2 kbps** (Yaskawa, s. f.-a), solo modo RTU en la familia (Yaskawa, s. f.-b); en drives de la misma familia el parámetro H5-02 selecciona la velocidad (**opciones de 1.200 a 38.400 bps** en la J1000) (Yaskawa, s. f.-c). No confirmé en el manual técnico de la GA500 la dirección de esclavo, el mapa de registros ni los códigos de velocidad: [PENDIENTE: leer el Technical Manual de la GA500, sección MEMOBUS/Modbus].

Cálculo de tiempos (estimado, Modbus RTU 9.600 baudios, 8E1 = 11 bits por carácter ≈ 1,15 ms por carácter): leer un bloque de 6 registros son 8 bytes de petición + 17 de respuesta = 25 caracteres ≈ 29 ms, más 3,5 caracteres de silencio entre tramas (≈ 4 ms) y el tiempo de respuesta del inversor [PENDIENTE: medirlo; supongo decenas de ms]. Total por lectura ≈ 50–80 ms a 9.600 y la mitad a 19.200. Dos inversores con 2 lecturas cada uno: < 0,4 s por ciclo, muy por debajo de un ciclo de 60 s (y aun de 15 s). El enlace RS-485 no es el cuello de botella.

**3.3 UART.** La API de Espressif soporta RS-485 semidúplex por hardware con la línea RTS controlando el transceptor (`UART_MODE_RS485_HALF_DUPLEX` con `uart_set_mode()`) (Espressif Systems, s. f.-a); el modo RS-485 está solo en los UART normales, no en el de bajo consumo. Dos inversores en un solo bus con direcciones distintas solo necesitan un UART y un transceptor; si cada toma tiene su inversor en un cable propio, serían dos UART y dos transceptores. Un módem celular por UART compite por ese recurso: el ESP32 clásico tiene 3 UART (dato de mi conocimiento, [PENDIENTE: verificar]) y el UART0 se usa para programación/consola. Con 2 RS-485 + módem el margen es cero en el ESP32 clásico. Una variante con USB nativo (ESP32-S3) libera el UART0 para consola; sigue siendo el mismo número de UART [PENDIENTE: verificar].

**3.4 Aislamiento.** Los inversores generan ruido de modo común y las dos tomas pueden tener potenciales de tierra diferentes; por eso propongo evaluar transceptor RS-485 aislado. Ejemplos con datos de fabricante: **ISO1500 (TI): 1 Mbps, 3.000 Vrms por 1 min** (Texas Instruments, s. f.-a); **ISOW1412 (TI): aislamiento de 5.000 Vrms por 1 min, ±16 kV de descarga por contacto IEC 61000-4-2 y ±4 kV EFT en los pines de bus, con alimentación aislada integrada** (Texas Instruments, s. f.-b); **ADM2587E (Analog Devices): 2,5 kV rms, 500 kbps, ±15 kV ESD en los pines de bus** (Analog Devices, s. f.-a), con señal y alimentación aisladas. Hay que verificar el método de ensayo de cada cifra en su hoja de datos. Lo anterior son ejemplos de familias; la selección final queda para el diseño.

**3.5 Sonda DS18B20 y ROM.** **Cada DS18B20 tiene un código de 64 bits único grabado en ROM, y su byte más significativo es un CRC calculado sobre los primeros 56 bits** (Analog Devices, s. f.-b). Esto permite validar cada lectura de ROM: un ROM con CRC inválido se descarta (ruido, contacto intermitente). Con un cable de 2–3 m la topología punto a punto (una sonda por bus) es la más favorable; no verifiqué cifras de longitud máxima de la nota de aplicación de Maxim (la consulta a la página falló por tiempo de espera): [PENDIENTE: revisar AN148 de Analog Devices sobre redes 1-Wire de línea larga]. Medidas que propongo evaluar (estimado): cable apantallado de 3 hilos con malla a tierra solo del lado del nodo, alimentación en modo normal (no parásito) por la conexión y desconexión en caliente, resistencia de subida de 4,7 kΩ o menor, protección TVS de baja capacitancia en el conector y separación del cable de los conductores de salida de los inversores (que inducen ruido).

**3.6 Detección de conexión/desconexión en caliente.** Esquema que propongo implementar y probar:

1. Cada ciclo (p. ej. cada 1–5 s para la luz roja; la medición de temperatura cada minuto) enviar un pulso de reset: la presencia de la sonda se detecta por su pulso de presencia.
2. Si hay presencia, leer el ROM y validar el CRC; si cambia respecto al anterior, es un evento de "sonda conectada/cambiada".
3. Antirrebote: considerar ausente solo tras N ciclos consecutivos sin presencia (el cable colgado se mueve al arrastrar el CERO).
4. Filtrar lecturas inválidas de la sonda (CRC de scratchpad incorrecto; el valor de encendido de 85 °C y el -127 °C de error son conocidos de la hoja de datos [PENDIENTE: citar]).
5. Registrar cada conexión/desconexión con `event_time` del RTC para que el servidor reconstruya el historial.

En A la sonda va fija en la caja del dispositivo (el ROM identifica el dispositivo, no se cambia en caliente salvo reemplazo), por lo que esta lógica es opcional.

**3.7 Vibración con cable de 2–3 m.** El ADXL345 soporta interfaz I2C y SPI (3 y 4 hilos); en I2C su dirección es 0x53 (o 0x1D con el pin alterno), de modo que dos sensores caben en un bus (Analog Devices, s. f.-c). I2C sin buffer sobre 2–3 m es mala práctica por la capacitancia del cable y el ruido de los inversores (juicio de ingeniería, sin cifra citada: [PENDIENTE: revisar la especificación de capacitancia del bus en la hoja]). Alternativas a evaluar para B: (a) SPI con chip-select por toma y cable corto apantallado; (b) buffer/extensor diferencial de I2C en el extremo del nodo y en el del sensor; (c) sensor con microcontrolador local en la placa pequeña del extremo del CERO que filtre y entregue una trama digital robusta por RS-485 (aísla el ruido, pero añade una placa con firmware por CERO y cambia la identidad del dispositivo); (d) acelerómetro analógico con acondicionamiento diferencial [PENDIENTE: no evalué modelos]. En todo caso el cable del CERO llevaría 1-Wire más el bus del sensor más alimentación: del orden de 6–8 conductores apantallados con conector sellado (estimado).

**3.8 Vibración a velocidad variable.** El motor de 1.760 RPM a 60 Hz (4 polos) girará a ≈ 29,3 RPM por Hz (sin deslizamiento); a 20 Hz son ≈ 587 RPM (≈ 9,8 Hz de rotación). Dos implicaciones: (i) la vibración global (RMS de velocidad en banda de 10 a 1.000 Hz de ISO 10816) a baja velocidad queda en el borde inferior de la banda; (ii) las comparaciones con un umbral fijo (hoy 4,5 mm/s) pierden sentido sin conocer la velocidad. En B la frecuencia de salida llega del inversor y puedo etiquetar cada medida de vibración con la frecuencia y medir solo en régimen estable (primera ventaja clara de B). En A la velocidad no se conoce: se podría estimar el pico dominante con FFT en el ESP32 (p. ej. 1.024 puntos a 800 Hz da resolución de 0,78 Hz) o aceptar la vibración sin normalizar. El ADXL345 (ruido y resolución de 13 bits a ±16 g, datos de mi memoria del componente, [PENDIENTE: citar]) es suficiente para detectar cambios gruesos, no para diagnóstico fino: [PENDIENTE: comparar con alternativas de menor ruido como la ADXL355; la consulta no devolvió cifras].

**3.9 Golpes.** Los impactos al voltear o arrastrar el CERO saturan el acelerómetro y contaminan la medida. Propongo el mismo tratamiento en ambas opciones: ventanas cortas (p. ej. 1 s por minuto), calcular RMS y factor de cresta, descartar o marcar ventanas con picos fuera de rango, y reportar la mediana de varias ventanas por intervalo de 5 min en lugar de la media. Se debe medir con un golpe real para fijar el umbral.

**3.10 Compatibilidad con inversores distintos de la GA500 (<20 %).** Cada marca tiene su mapa de registros. Propongo un perfil de mapa de registros por toma, definido en configuración, no en el firmware. Eso exige un canal de descarga de configuración desde el servidor al nodo (hoy `POST /api/captura/lotes` es solo de subida): cambio de firmware y de API. Como el inversor está fijo a la toma (no viaja con el CERO), el perfil pertenece a la toma, no al CERO.

## 4. Respuesta a los interrogantes de mi rol

### 4.1 Plataforma: ESP32 DevKit frente a alternativas

| Plataforma | Condiciones en que conviene (juicio mío) | Límites para VERTEX |
|---|---|---|
| ESP32 DevKit (hoy) | Prototipo y A (un sensor por CERO, bajo consumo, Wi-Fi integrado) | Placa de desarrollo sin protección ni aislamiento; conectores y regulador de prototipo; 93 % de memoria de programa ya usada |
| ESP32-S3 | Si se necesita más RAM (FFT, colas grandes), USB nativo y más GPIO | Mismo número de UART [PENDIENTE: verificar]; cambio de plataforma de compilación |
| ESP32 industriales (Olimex, Kincony, Norvi) | B: llevan en ficha entradas aisladas, RS-485, carril DIN o Ethernet (según modelo) | [PENDIENTE: verificar fichas de cada modelo]; menos flexibles que una PCB propia |
| PLC o pasarela Modbus industrial | B si el taller prefiere hardware certificado y soporte | Costo y bibliotecas propietarias; no verifiqué modelos |
| Raspberry Pi/CM4 | Gateway por área con varios nodos | Mayor consumo y tamaño; tarjeta SD sensible a cortes; sobredimensionado para 2 tomas |

### 4.2 Almacenamiento local

**Espressif indica que LittleFS es un sistema de archivos por bloques para microcontroladores, con resiliencia a cortes de energía, nivelación dinámica de desgaste y poca RAM; que las tarjetas SD traen su propia nivelación de desgaste; y que los ciclos de borrado de la flash NOR son típicamente del orden de 100.000** (Espressif Systems, s. f.-b). Con eso, estimado: una lectura de ~120 bytes cada minuto en LittleFS (1.440 lecturas/día ≈ 170 KB) escribe del orden de 40 bloques de 4 KB al día; repartido sobre una partición de ~1 MB (≈ 250 bloques) cada bloque se borra menos de una vez al día: desgaste irrelevante frente a 100.000 ciclos incluso en años. La microSD agrega un conector móvil (humedad, vibración), riesgo de corrupción por corte de energía (relevante con power bank) y costo; solo se justificaría si se quiere guardar días o semanas de lecturas de alta frecuencia. La cola actual (RAM circular de 1.440 lecturas) se pierde en un reinicio: en cualquiera de las dos opciones propongo evaluar mover la cola a LittleFS (con lote agregado antes de escribir, no lectura a lectura) para que sobreviva a reinicios y cortes. El borrado de un lote debe seguir siendo solo con 2xx.

### 4.3 Reloj y sincronización

El DS3231 sigue siendo útil en ambas opciones (el `event_time` es la clave de deduplicación del servidor). En B la conexión será más continua (alimentación de red) y NTP se puede usar con frecuencia; el RTC cubre cortes del enlace y arranques sin Wi-Fi. En A con Wi-Fi intermitente el RTC es imprescindible. Pendiente de A: cortar el diodo de carga del DS3231 si se alimenta con batería (ya anotado en el proyecto). Con módem celular, NTP también debe poder obtenerse por esa vía [PENDIENTE: depende del módem elegido].

### 4.4 Supervisión, OTA y protecciones

- **Watchdog.** Activar el watchdog de tareas del ESP32 y el de hardware, y un contador de reinicios reportado en cada lote. Es crítico en B, donde el nodo está en un tablero y no se reinicia a mano; en A es deseable.
- **OTA.** Hoy el firmware ocupa el 93 % de la partición de aplicación del esquema por defecto; una actualización por aire exige dos particiones de aplicación y vuelta atrás automática si el nuevo firmware falla (rollback). En una placa de 4 MB eso reduce el espacio por aplicación a ~1,9 MB y deja ~0 de LittleFS salvo cambio de esquema [PENDIENTE: confirmar el tamaño de flash de las placas finales y la documentación de OTA de Espressif; no la obtuve]. Para 60 nodos fijos (B) el OTA es casi obligatorio; para ~70 dispositivos móviles (A) también, pero con ventanas de conexión irregulares.
- **ESD y sobretensión.** En B hay conectores por toma (cable de sonda y RS-485): propongo TVS en cada línea externa, transceptor RS-485 aislado, convertidor de alimentación aislado y descarga del apantallado del lado del nodo. En A los únicos puntos expuestos son la sonda, el sensor y la pinza; el riesgo principal es agua y golpe, más que sobretensión de planta.

### 4.5 Cambios de firmware respecto al actual

| Cambio | Opción A | Opción B |
|---|---|---|
| Identidad de lectura | Igual (`equipo` del dispositivo); añadir `rom` de la sonda para reflejar la reasignación | `equipo` deja de ser único por nodo: cada lectura lleva caja, toma y ROM de la sonda; el servidor resuelve el CERO |
| Variables | Añadir vibración (RMS) y corriente (ADS1115) | Añadir variables del inversor (frecuencia, corriente, RPM estimada, voltaje, potencia, estado, fallas) y vibración |
| Lotes y `seq` | Igual | Un lote puede mezclar 2 tomas; `seq` por nodo |
| Cola | 1.440 lecturas/24 h en RAM; evaluar LittleFS | El volumen sube de 1 a hasta 2 CEROs con ~10 variables cada uno (estimado ×10–15 bytes por cola); se necesita LittleFS |
| Eventos de conexión | Opcional (reemplazo de sonda) | Obligatorio (sonda conectada/desconectada, corriente sin sonda) |
| Configuración remota | Mínima | Perfil de registros por toma, direcciones y velocidad; requiere canal de bajada y cambio de API |
| OTA y watchdog | Recomendable | Obligatorio |
| Particionado de flash | Cambiar esquema para OTA | Igual |
| Conectividad | Solo Wi-Fi | Wi-Fi + celular con conmutación; mayor complejidad y pila de red |

### 4.6 Interrogantes generales donde mi rol aporta

- **ESP32 por caja frente a otras arquitecturas:** técnicamente viable para B (carga de 2 RS-485 + 2 buses 1-Wire + 2 sensores de vibración). El límite está en los UART si se añade módem celular y en el ruido eléctrico; no en la capacidad de cómputo.
- **Emparejamiento CERO-toma:** en B la sonda con su ROM define el CERO y el puerto define el inversor; los dos datos deben llegar con la misma marca de tiempo; el nodo debe reportar el emparejamiento del momento. En A no hay ambigüedad porque el dispositivo y el CERO viajan juntos.
- **Redundancia de alimentación:** en B conviene reportar el voltaje de alimentación del nodo y la causa del último reinicio; la fuente centralizada con cableado largo implica caídas de voltaje y ruido: [PENDIENTE: coordinar con el rol de energía].
- **Entorno (vapor a 120 °C, humedad):** [PENDIENTE: verificar el rango de temperatura del módulo y del RTC; el DS3231 comercial opera en un rango acotado según su variante].

## 5. Riesgos y mitigaciones

| # | Riesgo | Opción | Mitigación propuesta |
|---|---|---|---|
| R1 | Pinza SCT-013 inexacta con frecuencia variable | A | Medir en banco en ambas ubicaciones; aceptar solo "corriente > umbral" si la exactitud no alcanza |
| R2 | Ruido de inversores sobre 1-Wire y bus del sensor | B | Cable apantallado, separación, TVS, transceptor aislado, validación CRC, antirrebote |
| R3 | Golpes que contaminan la vibración | A y B | Ventanas cortas, factor de cresta, mediana por intervalo |
| R4 | Cable de sonda arrancado o conector dañado al arrastrar | B | Conector sellado con alivio de tensión; alarma por desconexión |
| R5 | Power bank que se apaga solo o se agota | A | Probar el modelo real; consumo medio medido; aviso de batería (variable `NIVEL_BATERIA` ya prevista) |
| R6 | Pérdida de lecturas en reinicio | A y B | Cola en LittleFS, watchdog, contador de reinicios |
| R7 | Agotamiento de UART con módem | B | Elegir placa/variante con UART suficientes, o módem por interfaz alternativa [PENDIENTE] |
| R8 | Inversores no GA500 con mapa distinto | B | Perfil por toma con canal de configuración |
| R9 | Memoria de programa insuficiente para OTA | A y B | Rediseñar particiones o cambiar a placa con más flash |
| R10 | Calor de la caja sellada | A y B | Medir temperatura interna; disipación; ubicación de la fuente fuera del nodo |

## 6. Criterios medibles propuestos

| Criterio | Cómo medirlo | Valor A | Valor B |
|---|---|---|---|
| Tiempo de ciclo de lectura de un inversor (2 lecturas) | Medir en banco con GA500 | no aplica | estimado < 0,4 s a 9.600 baudios |
| Detección de conexión de sonda | Segundos entre conexión y evento | [PENDIENTE] | objetivo ≤ 5 s (estimado) |
| Falsos "sonda ausente" por rebote del cable | Eventos por día en prueba con arrastre simulado | [PENDIENTE] | [PENDIENTE] |
| Lecturas de ROM con CRC inválido | Porcentaje sobre las lecturas | [PENDIENTE] | [PENDIENTE] |
| Pérdida de lecturas en una desconexión de 24 h | Lecturas guardadas/recibidas | Cola de 1.440 (24 h) | [PENDIENTE] |
| Autonomía | Horas con batería real y Wi-Fi | [PENDIENTE: probar] | no aplica (alimentación de red) |
| Error de corriente frente a un instrumento patrón | % en 3 velocidades del inversor | [PENDIENTE] | lectura del inversor, [PENDIENTE: error frente a patrón] |
| Falsas alarmas de vibración por golpe | Eventos por golpe de prueba | [PENDIENTE] | [PENDIENTE] |
| Uso de memoria de programa y espacio para OTA | % de partición | 93 % hoy | [PENDIENTE] |
| Reinicios no planificados | Por semana | [PENDIENTE] | [PENDIENTE] |

## 7. [PENDIENTE] / preguntas para el usuario

1. ¿Dónde irá la pinza en A: salida del inversor (corriente del motor) o entrada (red)?
2. ¿El inversor tiene configurada una velocidad y dirección Modbus, y puedo hacer una prueba de lectura con un GA500 en banco?
3. ¿La sonda y el sensor de vibración compartirán un mismo cable en B? ¿Admite un conector sellado de 6–8 pines?
4. ¿El módem celular iría al nodo por UART o por otro puerto (hoy no lo definí)?
5. ¿Se acepta añadir una placa pequeña con microcontrolador en el extremo del CERO (opción 3.7 c), sabiendo que cambia la identidad del dispositivo?
6. ¿Cuánta flash tienen las placas finales (4 MB o más) para decidir el esquema de OTA?
7. Verificar en fuentes: manual técnico de la GA500 (registros, velocidad, dirección), AN148 de Analog Devices (1-Wire línea larga), hojas del ADXL345 (ruido, capacitancia del bus), del ADS1115 (velocidad, ganancia) y de las placas industriales mencionadas.

## 8. Referencias (APA 7)

Analog Devices. (s. f.-a). *ADM2587E: Signal and power isolated RS-485 transceiver with ±15 kV ESD protection*. https://www.analog.com/en/products/ADM2587E.html

Analog Devices. (s. f.-b). *DS18B20: Programmable resolution 1-Wire digital thermometer* [Hoja de datos]. https://www.analog.com/en/products/ds18b20.html

Analog Devices. (s. f.-c). *ADXL345: 3-axis, ±2 g/±4 g/±8 g/±16 g digital accelerometer*. https://www.analog.com/en/products/adxl345.html

Espressif Systems. (s. f.-a). *Universal Asynchronous Receiver/Transmitter (UART)*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/v6.0.2/esp32/api-reference/peripherals/uart.html

Espressif Systems. (s. f.-b). *File System Considerations*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/file-system-considerations.html

OpenEnergyMonitor. (s. f.). *CT sensors: Interfacing with an Arduino*. https://docs.openenergymonitor.org/electricity-monitoring/ct-sensors/interface-with-arduino.html

Texas Instruments. (s. f.-a). *ISO1500: Robust EMC, low-power, 1-Mbps isolated RS-485/RS-422 transceiver*. https://www.ti.com/product/ISO1500

Texas Instruments. (s. f.-b). *ISOW1412: Low-emissions 5000-VRMS isolated RS-485 transceiver with integrated power*. https://www.ti.com/product/ISOW1412

Yaskawa. (s. f.-a). *GA500 quick setup sheet* [Hoja de configuración rápida]. Consultada vía resumen de búsqueda; ficha en https://www.manualslib.com/manual/3372202/Yaskawa-Ga500.html

Yaskawa. (s. f.-b). *RS-485 MEMOBUS/Modbus user manual*. https://www.manualsdir.com/manuals/802217/yaskawa-rs-485-memobus.html

Yaskawa. (s. f.-c). *J1000 manual*. https://www.manualslib.com/manual/1581819/Yaskawa-J1000.html
