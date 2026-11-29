# 11_02 · Eléctrico y de accionamientos, F01b (Opción B elegida)

Fecha: 29/11/2026. No modifiqué otro archivo ni ejecuté nada contra servidores o bases. Sin código ni vibración. Mi informe anterior es `02_electrico_accionamientos.md`.

## 1. Alcance
Evalué cuatro temas dentro de la Opción B: (P2) el cable definitivo de la sonda DS18B20 pegado al cable de potencia del CERO; (a) lecturas del GA500 por Modbus para detectar marcha, arranque, picos de corriente y la baliza; (b) qué carga del CERO (lleno, medio, vacío) se puede inferir de la corriente o potencia; (c) una línea de RETIE. No decido por el usuario: comparo variantes.

## 2. Respuesta a los pendientes de mi rol

### 2.1 P2 · Cable de la sonda junto al cable de potencia
**Mecanismo del ruido.** El variador conmuta la tensión de salida en PWM con flancos muy rápidos (dv/dt alto). En un cable de 4 hilos encauchetado pegado a la sonda, ese flanco se acopla a la línea de datos 1-Wire por capacitancia (modo común) y por inducción. Un 1-Wire es una línea de un solo hilo con pull-up, de impedancia alta y flancos lentos (modo estándar); un pico durante un flanco puede desincronizar al esclavo: **Analog Devices indica que un glitch de ruido durante el flanco de subida puede hacer que el dispositivo 1-Wire pierda la sincronía con el maestro** (Analog Devices, s. f.-a). Esto implica lecturas perdidas o CRC erróneo, no necesariamente lecturas falsas, porque el DS18B20 entrega CRC de 8 bits que el firmware debe validar [PENDIENTE citar hoja de datos].

**Límite por capacitancia.** **La guía de línea larga de Analog Devices da unos 52 pF/m para par trenzado UTP categoría 5e** y limita su alcance a esa clase de cable (Analog Devices, s. f.-b). Con 2–3 m la capacitancia total es pequeña (estimado ~150 pF con ese cable); el problema de VERTEX es el ruido, no la longitud. Un cable apantallado de capacitancia mayor sigue siendo viable a 3 m. No encontré datos publicados de DS18B20 junto a salida de variador: [PENDIENTE] ensayo de campo con el variador real.

**Variantes que evalúo (todas dentro de B):**

| Variante | Qué es | Ventaja | Límite | Costo estimado |
|---|---|---|---|---|
| V1 | Dos hilos (datos + GND) en par trenzado, más +V: cable de 3 hilos con pantalla de aluminio y drenaje, malla a tierra solo en el extremo del nodo | Barata, estándar de instrumentación; la malla desvía el acople capacitivo | No frena campo magnético de baja frecuencia; hay que dar continuidad de pantalla en el conector | 3–6 USD/m el cable (estimado) |
| V2 | V1 + coraza común apantallada del cable híbrido (potencia + señal) con pantalla propia a tierra | Una sola manguera, sin separación mecánica | Cable especial, plazo de compra y reparación; no lo verifiqué en catálogo | Estimado 8–20 USD/m; [PENDIENTE] cotización |
| V3 | Cable de motor tipo VFD apantallado (pantalla del conjunto de potencia) y sonda en cable aparte pero amarrado | Reduce la emisión desde su origen: **los manuales recomiendan cable apantallado tipo VFD entre variador y motor** (Automation.com, s. f.) | Depende de que el cable de potencia ya sea apantallado; el cable actual es encauchetado, [PENDIENTE] confirmar | Lo asume el cable de potencia |
| V4 | Par trenzado de datos más aislador/ extensor 1-Wire local en la sonda | Regenera la señal y soporta más ruido | Más electrónica en el CERO, que se golpea y se lava | [PENDIENTE] |
| V5 | Separación física (otra manguera, ≥ 30 cm) | Sin costo | No es posible por decisión del usuario (misma coraza) | — |

Cruces y separación: **fuentes secundarias citan 300 mm para motores < 10 kW y cruces a 90°** (Industrial Monitor Direct, s. f.); como el usuario fijó la misma coraza, estas cifras solo sirven para justificar que el blindaje será obligatorio. El motor es de 2 HP (~1,5 kW).

**Propuesta técnica (no definitiva):** evaluar V1 como base (3 hilos, par trenzado con datos y GND, +V aparte en el tercer hilo, pantalla en el nodo) y V2 si el ensayo muestra pérdidas de lectura. Idea complementaria: pull-up de 4,7 kΩ en el nodo, no en el CERO, y un filtrado RC pequeño en la entrada del ESP32 [PENDIENTE validar]. Una sola pantalla a tierra evita bucles: **la guía de AutomationDirect y IEWC recomienda conectar la pantalla solo en un extremo** (AutomationDirect Community, s. f.; IEWC, s. f.).

**Conectores IP67 (estimado, sin cotización):** el conjunto es una toma M12 de 3–4 polos en la caja (panel) y un enchufe M12 en el cable de la sonda, con tapa para cuando no esté enchufado. Estimado 6–15 USD por conjunto toma-enchufe; con 120 tomas, 720–1.800 USD, más tapas [PENDIENTE cotizar]. Riesgos: lavado de los CEROS (los conectores deben ser IP67/IP69K con tapa); el enchufe del CERO se golpea al voltearlo, por lo que propongo un alivio de tensión y un cable corto con bucle. Como el código ROM de la sonda ya identifica al CERO, el conector no necesita codificación por posición; basta tres contactos útiles (+V, datos, GND) más pantalla.

**Sobre P3 (cruce sonda-inversor):** no es de mi rol, pero la corriente del GA500 lo ayuda: si el inversor A reporta marcha y la sonda nueva aparece al conectarse, la correlación temporal (arranque de corriente en el mismo periodo) es una pista, no una regla. [PENDIENTE] definirlo con firmware/base.

### 2.2 Lecturas del GA500 por Modbus (solo lectura)
No pude abrir el manual técnico del GA500 (tabla MEMOBUS). Todo registro va como **[por confirmar en el manual del GA500]** hasta contrastar. Lo verificado en la familia:

- **Tablas de P7/GA700/GA800 de Yaskawa muestran 0020H como estado del variador (marcha, reversa, listo, falla), 0024H como referencia de frecuencia (60,00 Hz = 1770H) y 0026H como corriente de salida** (Yaskawa, s. f.-a; Yaskawa, s. f.-b). Parecido pero no idéntico en cada serie; para el GA500 no está confirmado. Registros relacionados que espero en el GA500: voltaje de salida 0025H (H5-10 elige unidad 0,1 V o 1 V) y falla actual 0080H (Yaskawa, s. f.-c).
- Frecuencia de salida: [PENDIENTE] confirmar el registro (podría ser 0023H o el monitor U1-02); no asumir que 0024H es la salida real.
- Potencia de salida, horas de operación, código de falla: [PENDIENTE].

**Uso en VERTEX:**

| Necesidad | Señal propuesta | Estado |
|---|---|---|
| Marcha | Bit de marcha del registro de estado (0020H por confirmar), con respaldo: corriente > umbral | [PENDIENTE] |
| Arranque | Transición parada→marcha del bit, o frecuencia/corriente que sube de 0 | [PENDIENTE] |
| Picos de arranque | Muestreo rápido de corriente de salida durante los primeros segundos tras el arranque (ver abajo) | [PENDIENTE ensayo] |
| Baliza (marcha sin sonda) | Marcha = verdadero y ninguna sonda con lectura válida asociada | Lógica de firmware |
| Falla | Código de falla y alarma | [PENDIENTE] |

**Tasa de consulta y picos.** El arranque de un motor de inducción de 2 HP con rampa de variador no genera el pico de 6–8 veces de arranque directo: el variador limita la corriente y el pico depende de la rampa. Para capturarlo propongo, tras detectar el arranque, subir la consulta a una cadencia alta (p. ej. 5–10 lecturas/s durante 10–30 s; estimado, depende de que el GA500 responda a 115,2 kbps) y luego bajar a lenta (cada 5 min el lote, 1–5 s de muestreo). **Un documento de Yaskawa indica 115,2 kbps como velocidad del RS-485 del GA500** (Yaskawa, s. f.-d). Con dos variadores en el mismo bus y trama de ~8–16 registros, el tiempo por vuelta es de decenas de milisegundos [estimado], suficiente. [PENDIENTE] ensayo del tiempo de respuesta real.

**Lectura desde el arranque aunque la sonda se conecte después:** es viable porque el ESP32 consulta los dos GA500 siempre; la corriente se guarda sin necesitar la sonda. El lote queda asociado a la toma y, al aparecer la sonda, se asigna a un CERO retroactivamente (decisión de base de datos, F02a).

**Solo lectura:** el nodo emite solo funciones de lectura (03/04). **El riesgo es de configuración: con H5-01 ≠ 0 el variador responde como esclavo** (Yaskawa, s. f.-e), pero la fuente de marcha debe seguir en terminales; si alguien la cambia a comunicación, un maestro podría arrancar el motor. El nodo no debe tener código de escritura; los electricistas fijan b1-01/b1-02 y H5 [PENDIENTE confirmar numeración en GA500].

### 2.3 Carga del CERO con la corriente o potencia del inversor
- **Qué se puede inferir:** un CERO (esmalte en tambor o recipiente agitado, según equipo) con más masa de esmalte exige más par al arrancar y en régimen. Con corriente de salida y frecuencia se puede estimar una potencia relativa; **la corriente de un motor de inducción crece con el par de carga y es poco lineal por debajo de ~30–50 % de carga** (comportamiento general de motores; [PENDIENTE] citar fuente con dato). Por eso propongo distinguir niveles (vacío, medio, lleno), no una masa en kg.
- **Qué la altera:** la frecuencia variable cambia el par disponible y la corriente en vacío (flujo/magnetización); el esmalte se asienta o cambia de viscosidad; el rozamiento de las ruedas frenadas o con esmalte seco aumenta la corriente sin que la masa cambie. Mezclar corrientes a frecuencias distintas sin normalizar sería engañoso.
- **Método propuesto a evaluar:** (1) calibrar por CERO y por frecuencia con tres cargas conocidas (vacío, medio, lleno) y guardar la corriente de régimen y el pico de arranque; (2) clasificar por cercanía a esas referencias; (3) mostrar el resultado como "estimado" con la frecuencia usada. Hace falta que los electricistas confirmen si el GA500 está en control V/f o de vector (cambia la corriente en vacío) [PENDIENTE]. La precisión del GA500 en corriente y potencia: [PENDIENTE] (manual).
- Un CERO sin variador propio (no aplica: todas las tomas llevan variador).

## 3. Propuesta y variantes dentro de B
1. Sonda: V1 como base; V2 o V4 solo si el ensayo en planta pierde lecturas. Conector M12 IP67 con tapa, 3 contactos útiles más pantalla.
2. Variador: lectura de estado, corriente, frecuencia, voltaje, falla; consulta lenta en régimen y rápida tras arranque.
3. Carga: clasificación por referencias calibradas por CERO y frecuencia.
4. Orden de ensayo propuesto: (i) banco con un GA500 para confirmar la tabla MEMOBUS; (ii) ensayo de campo con la sonda en el cable real con el variador a 20, 40 y 60 Hz, midiendo tasa de CRC erróneo.

## 4. Riesgos y mitigaciones
| Riesgo | Mitigación |
|---|---|
| Ruido sobre 1-Wire por PWM | Par trenzado apantallado, pantalla en un extremo, pull-up en el nodo, validar CRC y reintentar |
| Pantalla discontinua en el conector, que se golpea y lava | Conector IP67/IP69K con tapa, alivio de tensión, revisión periódica |
| Registros distintos al esperado en el GA500 | Confirmar tabla en banco antes de fijar firmware |
| Arranque no capturado (consulta lenta) | Consulta rápida tras la transición a marcha |
| Falsa carga por frecuencia, rueda frenada o esmalte seco | Normalizar por frecuencia, mostrar como estimado |
| Escritura accidental al variador | Solo funciones de lectura; fuente de marcha en terminales |

## 5. [PENDIENTE] / preguntas al usuario
1. ¿El cable de potencia del CERO es apantallado o encauchetado sin pantalla? ¿Qué frecuencia portadora usa el GA500?
2. ¿Puedo disponer de un GA500 para leer la tabla MEMOBUS y confirmar 0020H/0024H/0026H, la frecuencia de salida, potencia y fallas?
3. ¿Qué equipos concretos (tambor, agitador) son los CEROS y se pueden pesar para calibrar vacío/medio/lleno?
4. ¿Acepta un ensayo con la sonda en el cable real antes de fijar la variante V1/V2?
5. RETIE (una línea): los electricistas deben dictaminar/validar el cableado nuevo, aplicar bloqueo y etiquetado (LOTO) y esperar la descarga del bus de CC antes de abrir (Ministerio de Minas y Energía, 2024).

## 6. Referencias (APA 7)
- Analog Devices. (s. f.-a). *1-Wire extended network standard* [nota de diseño]. https://www.analog.com/en/resources/design-notes/1wirereg-extended-network-standard.html
- Analog Devices. (s. f.-b). *Guidelines for reliable long line 1-Wire networks* [artículo técnico]. https://www.analog.com/en/resources/technical-articles/guidelines-for-reliable-long-line-1wire-networks.html
- AutomationDirect Community. (s. f.). *Is it the noise from VFD?* https://community.automationdirect.com/s/question/0D53u00002AhhxPCAR/is-it-the-noise-from-vfd
- Automation.com. (s. f.). *Factors to consider in cabling a reliable VFD system.* https://www.automation.com/article/factors-to-consider-in-cabling-a-reliable-vfd-syst
- IEWC. (s. f.). *Managing control cable in high EMI environments.* https://www.iewc.com/resources/technical-guide/managing-control-cable-in-high-emi-environments
- Industrial Monitor Direct. (s. f.). *Resolving RS-485 Modbus network noise from VFD interference.* https://industrialmonitordirect.com/blogs/knowledgebase/resolving-rs-485-modbus-network-noise-from-vfd-interference
- Ministerio de Minas y Energía. (2024). *Resolución 40117 de 2024 (RETIE).* https://cancilleria.gov.co/normograma/compilacion/docs/resolucion_minminas_40117_2024.htm
- Yaskawa. (s. f.-a). *P7: Monitor data.* https://www.manualslib.com/manual/1392452/Yaskawa-P7.html?page=224
- Yaskawa. (s. f.-b). *GA800: MEMOBUS/Modbus communications.* https://www.manualslib.com/manual/2908851/Yaskawa-Ga800.html?page=334
- Yaskawa. (s. f.-c). *GA500: U monitors y H5-10.* https://www.manualslib.com/manual/3372202/Yaskawa-Ga500.html?page=174
- Yaskawa. (s. f.-d). *GA500 communication specifications* [PENDIENTE URL exacta; cita heredada de mi informe 02].
- Yaskawa. (s. f.-e). *GA700/GA800 Technical Manual: H5 parameters.* https://www.manualslib.com/manual/1342671/Yaskawa-Ga700.html?page=462
