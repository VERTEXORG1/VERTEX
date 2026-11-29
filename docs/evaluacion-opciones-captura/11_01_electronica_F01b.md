# F01b · Electrónica y embebidos · Opción B detallada

Fecha: 29/11/2026. Autor: yo, responsable del proyecto. La Opción B ya está elegida; aquí propongo y comparo variantes dentro de B sin decidir por el usuario. Lo marcado **en negrilla** viene de internet y lleva cita; "estimado" es cálculo mío sin medición; lo no verificado va como [PENDIENTE]. Sin código y sin vibración (en el CERO va solo la DS18B20).

## 1. Alcance

Respondo P4 (arquitectura), P3 (anti-cruce sonda–inverter), el búfer retroactivo desde el arranque, la lógica de la baliza roja, la longitud y topología del 1-Wire junto al cable de potencia, y el guardado de 24 h con RTC. No trato blindaje en profundidad (eléctrico), tableros de 440 V, base de datos ni costos. Partí de mi informe anterior (`01_electronica_embebidos.md`).

## 2. Respuesta a los pendientes de mi rol

### 2.1 P4 · Un circuito por caja o un controlador para varias cajas

La sonda va a 2–3 m de la toma, y el 1-Wire no se debe alargar hasta un controlador central (ver 2.5). Por eso, en cualquier variante, hace falta un circuito local por caja que lea los dos GA500 (Modbus) y los dos puertos de sonda. La pregunta real es dónde queda la inteligencia (RTC, búfer, red) y cuántos módems hay.

| Variante | Qué es | Alcance de una falla | Límites |
|---|---|---|---|
| B1 · ESP32 completo por caja (60) | Cada caja con su RTC, búfer de 24 h y Wi-Fi; salida a internet por Wi-Fi de planta y, de respaldo, un router celular de 2 SIM por línea (6 en total) al que se conectan los nodos por Wi-Fi | Una caja (2 tomas). La caída del router de línea afecta solo el respaldo celular de esa línea | Si el Wi-Fi de planta cae en una zona, depende de que el router celular de línea cubra esa zona; 60 radios compiten en 2,4 GHz |
| B2 · ESP32 por caja con módem celular propio | Cada caja con 2 SIM | Una caja | 60 módems y 120 SIM: costo mensual y UART (el ESP32 clásico queda justo con 2 RS-485 + módem, ver informe anterior) |
| B3 · Nodo simple por caja + pasarela por línea (RS-485 largo) | Microcontrolador sin radio en cada caja; un bus RS-485 recorre la línea hasta una pasarela con RTC, búfer y red | Una pasarela cae = hasta 10 cajas (20 tomas) sin envío; un corto en el bus largo puede tumbar toda la línea | El RS-485 admite tramos largos (≈ 1.200 m a baja velocidad, según la norma TIA-485 [PENDIENTE: citar]), pero los 440 V y los inversores inducen ruido; exige aislamiento por caja |
| B4 · Un controlador por varias cajas con 1-Wire largo | Sondas llevadas a un controlador central | Todas las cajas conectadas | **AN148 describe redes 1-Wire de línea larga con radios de cientos de metros, pero con maestro reforzado, cable de par trenzado categoría 5e y bus de 5 V; las cifras varían entre versiones (200, 500 y 750 m)** (Analog Devices/Maxim, s. f.). Con el cable de la sonda pegado al de potencia del variador no lo propongo |

Mi lectura técnica (sin decidir): B1 minimiza el alcance de una falla y mantiene el 1-Wire corto; su punto débil es el Wi-Fi saturado y el respaldo celular compartido por línea. B3 reduce módems y centraliza el búfer, a costa de concentrar la falla. B4 lo descarto por el ruido del cable de potencia. Prueba a hacer: medir cobertura Wi-Fi real en las 6 líneas y la tasa de pérdida de tramas Modbus en banco con 2 GA500 en marcha.

### 2.2 P3 · Anti-cruce sonda–inverter

Caso del encargo: CERO 1 en inverter 3, CERO 2 en inverter 4, ambos encendidos; se conecta primero la sonda del CERO 2. El cruce nace cuando la asociación se hace por "sonda que aparece en la caja" y no por puerto. Capas que propongo, de más fuerte a más débil:

1. **Un puerto 1-Wire independiente por toma, con su conector y su bus.** La sonda del CERO 2 solo puede aparecer en el bus de la toma 4, y el nodo asocia por construcción esa ROM al inverter 4. El cruce es físicamente imposible mientras el cable de la sonda llegue a su propia toma. Con un ESP32 sobran GPIO para dos buses.
2. **Conector combinado (potencia 4 hilos + sonda en una sola ficha) [PENDIENTE: lo define el eléctrico].** Evita el error residual de enchufar la potencia en la toma 3 y la sonda en el puerto 4. Si se usan conectores separados, ese error es posible.
3. **Detección de incoherencias por el nodo:** (a) puerto con sonda y su inverter parado más de X min = "sonda sin marcha" (aviso, no baliza roja); (b) la misma ROM vista en dos puertos o dos cajas a la vez = conflicto, se marca y no se asocia; (c) inverter en marcha en la toma 3 y sonda solo en la 4 = baliza roja en la caja (ya cubierto por la regla de 2.4).
4. **Correlación arranque–conexión:** guardo el instante de arranque del inverter y el de aparición de la sonda en el mismo puerto; el servidor muestra ambos en la consola y el administrador puede ver si el orden es plausible. Es una pista, no una garantía (térmica: la temperatura sube tras el arranque, pero es lenta y ambigua).

Con (1) y (2) el ejemplo del encargo queda resuelto sin depender de la lógica.

### 2.3 Búfer desde el arranque y asociación retroactiva

Propongo que el nodo abra una **sesión de marcha** por toma cuando el GA500 pasa a marcha (bit de estado o frecuencia/corriente sobre umbral) y la cierre al parar:

- Durante la sesión guarda las variables del inverter con `event_time` del RTC y `rom = nulo`, incluyendo los picos de arranque (CERO lleno, medio o vacío).
- Cuando aparece una sonda válida (CRC correcto y lecturas sanas durante N ciclos) **en el mismo puerto y con la sesión aún abierta**, el nodo marca la sesión con esa ROM y envía el historial retroactivo con su marca de tiempo original; el servidor lo asigna al CERO de esa ROM.
- **Ventana máxima:** propongo evaluar 30 min (estimado, parámetro configurable): pasado ese tiempo sin sonda, la sesión se conserva como "huérfana" para revisión manual y no se asocia sola. Es decisión del usuario.
- **Si la sonda nunca se conecta:** la baliza se enciende (2.4); la sesión queda huérfana con sus datos en el servidor, visible en la consola para asignarla a mano o descartarla; propongo conservar huérfanas un plazo corto [PENDIENTE: definir, p. ej. 7 días].
- **Si la sonda llega con la sesión cerrada** (inverter ya parado): no asocio de forma automática, porque el CERO pudo haberse cambiado.
- **Si la ROM cambia con la sesión abierta** (cambio de CERO sin parar el inverter): cierro la sesión y abro otra; el historial anterior no pasa al CERO nuevo.
- Para que no se pierda el primer arranque, el nodo debe leer el inverter con periodo corto mientras haya marcha sin sonda (p. ej. 1–2 s; con ≈ 0,4 s por ciclo a 9.600 baudios, estimado en mi informe anterior, cabe) y luego reducir la frecuencia de guardado una vez estable [PENDIENTE: definir resolución de los picos].

### 2.4 Lógica de la baliza roja

| Estado | Condición | Acción |
|---|---|---|
| Vigilancia | Inverter en marcha y sonda válida en su puerto | Baliza apagada |
| Gracia | Inverter pasa a marcha y no hay sonda válida | Baliza apagada durante T (propongo 60–120 s, estimado, configurable) para que el operario conecte |
| Alarma | Vencida la gracia, sigue la marcha sin sonda válida (ausente, CRC inválido, lecturas fuera de rango o sin respuesta) | Baliza encendida |
| Apagado | Sonda válida y estable N lecturas seguidas, o el inverter para | Baliza apagada tras un retardo corto (antirrebote) |

Criterio de "marcha": estado de marcha del GA500 con corriente o frecuencia sobre un umbral bajo, no solo corriente (el arranque a baja frecuencia da corriente pequeña). Si falla la lectura Modbus del inverter, el nodo no puede saber si hay marcha: propongo una baliza distinta (intermitente) por "inverter sin respuesta" [PENDIENTE: decisión del usuario]. La baliza la gobierna el nodo localmente, sin depender de la red. Como una baliza por caja no dice cuál de las 2 tomas falla, evaluaré un indicador pequeño junto a cada toma.

### 2.5 Longitud y topología del 1-Wire junto al cable de potencia

**El mismo documento AN148 describe como topología básica una línea principal con derivaciones de más de 3 m y limita el peso total de la red (longitud total de cable) por el tiempo de subida, y el radio por las reflexiones** (Analog Devices/Maxim, s. f.). Para VERTEX, con 2–3 m por sonda, estoy muy por debajo de esas cifras; el límite real será el ruido del variador, no el largo. Propongo:

- Punto a punto: una sola DS18B20 por bus, sin derivaciones ni estrellas.
- Largo objetivo hasta 3 m (estimado); evaluar el máximo con ruido en banco, con el cable pegado al de potencia dentro de la coraza.
- Alimentación en modo normal (3 hilos: tierra, datos, VDD), no parásita, por la conexión y desconexión en caliente.
- Resistencia de subida del lado del nodo (4,7 kΩ o menor, estimado), TVS de baja capacitancia en el conector, validación del CRC de la ROM y de cada lectura.
- Que el cable de la sonda sea par trenzado con malla es tema del eléctrico (P2); aquí solo exijo que el nodo tolere pérdidas esporádicas con antirrebote (N ciclos).

Prueba a hacer: banco con GA500 a varias frecuencias portadoras y cable real de 3 m, midiendo errores de CRC por hora.

### 2.6 Guardado de 24 h con RTC y reenvío

- Reloj: DS3231 por nodo (ya probado) como fuente del `event_time`; NTP cuando haya red; sin cargar la celda si se usa batería de respaldo.
- Volumen estimado por nodo: 2 tomas × ~10 variables; a 1 muestra/min = unos 29 mil valores/día, de unos 100–200 KB/día con formato compacto (estimado). Sumando las sesiones de arranque a 1–2 s, el volumen sube pero sigue lejos de la capacidad de una partición LittleFS de ~1 MB.
- **Espressif describe LittleFS como sistema de archivos resiliente a cortes de energía, con nivelación de desgaste y poca RAM; la flash NOR soporta típicamente del orden de 100.000 ciclos de borrado** (Espressif Systems, s. f.). Propongo la cola en LittleFS, no en RAM, para que sobreviva a reinicios.
- Reenvío por lotes en orden de `event_time`; el borrado local solo con 2xx; la deduplicación del servidor (dispositivo + `event_time`) absorbe reintentos.
- Si el corte supera 24 h, se descartan las lecturas más antiguas de las variables de rutina, pero se conservan las sesiones de arranque y los eventos (conexión/desconexión de sonda) con prioridad. [PENDIENTE: confirmar con el usuario esa prioridad].
- Reporte en cada lote: reinicios, causa del último reinicio, voltaje de alimentación, ocupación de la cola.

## 3. Propuesta y variantes dentro de B

Propongo evaluar como línea base B1 (ESP32 por caja, 2 buses 1-Wire independientes, RS-485 aislado hacia los 2 GA500, RTC, LittleFS, baliza local) y comparar contra B3 (nodo simple + pasarela por línea) con tres pruebas: pérdida de datos al caer un componente, ruido en el 1-Wire y cobertura Wi-Fi/celular. Con cualquiera de las dos, el anti-cruce se resuelve por puerto, el búfer por sesión de marcha y la baliza es local. Variante del búfer: ventana de asociación de 30 min frente a "toda la sesión abierta"; decide el usuario.

## 4. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Cable de sonda cruzado a otra toma por conectores separados | Conector combinado; detección de ROM repetida y de "sonda sin marcha" |
| Ruido del variador sobre el 1-Wire | Punto a punto, CRC, antirrebote, TVS; prueba en banco |
| Falsos rojos por rebote del cable al arrastrar | Gracia y antirrebote; registrar eventos con hora |
| Wi-Fi saturado por 60 nodos | Medir cobertura; módem por línea o por caja si falla |
| Pérdida de sesión de arranque por reinicio | Cola en LittleFS, watchdog |
| Datos de marcha sin CERO (sonda nunca conectada) | Sesiones huérfanas visibles en consola, plazo de retención |
| Falla de una pasarela (B3) tumba 10 cajas | B1, o pasarela redundante |
| Asociación retroactiva errónea tras cambio rápido de CERO | Cerrar sesión al cambiar ROM; no asociar con sesión cerrada |

## 5. [PENDIENTE] / preguntas al usuario

1. ¿Ventana máxima de asociación retroactiva (30 min estimado) y plazo de retención de sesiones huérfanas?
2. ¿Tiempo de gracia de la baliza (60–120 s) y baliza distinta para "inverter sin respuesta"?
3. ¿Indicador adicional junto a cada toma, además de la baliza por caja?
4. ¿Conector combinado potencia+sonda (lo valida el eléctrico) o separados?
5. ¿Prioridad al descartar tras 24 h: rutina antes que sesiones de arranque y eventos?
6. ¿B1 y B3 se comparan en banco antes de decidir?
7. Verificar: mapa de registros MEMOBUS del GA500 (bit de marcha, frecuencia) y longitud máxima real con ruido (pruebas propias).

## 6. Referencias (APA 7)

Analog Devices. (s. f.). *Guidelines for reliable long line 1-Wire networks* (Application Note 148). https://www.maximintegrated.com/en/app-notes/index.mvp/id/148

Espressif Systems. (s. f.). *File system considerations*. ESP-IDF Programming Guide. https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/file-system-considerations.html
