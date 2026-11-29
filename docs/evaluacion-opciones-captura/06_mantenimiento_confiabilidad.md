# 06 · Mantenimiento y confiabilidad: captura A frente a B

Fecha: 28/11/2026. Rol: especialista en mantenimiento por condición (CBM) y confiabilidad. No recomiendo una opción; señalo condiciones. Base: `00_diagnostico.md` y el encargo común.

## 1. Alcance del rol

Evalué qué variables sirven para el mantenimiento por condición de motores pequeños con reductor en equipos móviles, cómo se obtienen las horas reales y por ciclo, qué gana y pierde cada opción, la confiabilidad del propio sistema de captura, y el efecto sobre las reglas actuales de estados de VERTEX (corriente > 0 = encendido; hueco > 30 min = mantenimiento). Propongo evaluar con las cifras del sitio; no las tengo, por eso aparecen como [PENDIENTE].

Marco normativo: ISO 17359 es la guía general de monitoreo de condición y diagnóstico de máquinas; su contenido incluye auditoría del equipo, análisis de confiabilidad y criticidad, método e intervalo de monitoreo, datos de referencia y adquisición (**ISO 17359:2018, según el índice publicado por DIN y la vista previa de ANSI**; ISO, 2018). No verifiqué el texto de ISO 13374 ni una fuente sobre la curva P-F; los uso solo como marco conceptual y los dejo en [PENDIENTE] para citarlos con fuente.

## 2. Qué variables sirven para CBM en este tipo de motor

| Variable | Falla que anticipa | Qué exige a la captura | Estado en VERTEX |
|---|---|---|---|
| Horas de funcionamiento y arranques | Desgaste general, vida de rodamientos y de aceite del reductor, intervalos por calendario de uso | Continuidad temporal; saber qué CERO es | Calculadas por estados; solo demo |
| Temperatura del motor/carcasa | Sobrecarga, rodamiento, ventilación tapada, humedad | Sonda bien acoplada; tendencia más que valor absoluto | Real (CERO-011) |
| Vibración | Rodamientos, desalineación, holgura, desbalance, reductor | Velocidad constante o conocida; sin golpes | Simulada; sensor sin integrar |
| Corriente | Sobrecarga, atascamiento, fricción del reductor, aislamiento | Medición o dato del inversor | Simulada; en 0 en el prototipo |
| Frecuencia/velocidad (solo B) | Contextualizar corriente y vibración | Lectura del inversor | No existe |
| Fallas e historial del inversor (solo B) | Sobrecorriente, sobrecarga, sobrecalentamiento, subtensión | Lectura Modbus | No existe |
| Voltaje, potencia | Calidad de energía, carga real | Inversor (B) o medición adicional (A) | Simulado |

Observaciones para el motor pequeño con reductor:
- La temperatura y la corriente son las de mayor valor por costo; la vibración es la que más adelanta la falla de rodamiento, pero la más sensible al contexto (velocidad variable y golpes).
- La curva P-F (intervalo entre el punto en que una falla es detectable y el fallo funcional) determina cada cuánto hay que medir: si la vibración detecta el deterioro semanas antes, un lote cada 5 min sobra; lo que importa es no perder días enteros de datos. [PENDIENTE: fuente de intervalos P-F para rodamientos de motores pequeños.]
- Con velocidad variable la vibración solo es comparable entre lecturas a la misma frecuencia. Los motores con inversor trabajan a 1760 RPM a 60 Hz (dato del encargo), pero se cambian con frecuencia: sin la frecuencia registrada, un aumento de vibración puede ser solo una velocidad distinta.

## 3. Hallazgos para la Opción A (dispositivo por CERO)

Gana:
- El dato viaja con el equipo: la identidad del CERO está en el dispositivo, sin depender de la toma. Las horas por CERO son continuas aunque cambie de toma o de línea, que es lo que pide el mantenimiento por ciclo.
- El modelo actual de VERTEX ya lo soporta (`Dispositivos.equipo_id`, un dispositivo por CERO).
- Cola de 24 h y microSD: el dispositivo guarda datos aunque no haya Wi-Fi.
- Un fallo afecta a un solo CERO (aislamiento).

Pierde:
- Sin datos del inversor: frecuencia, fallas y estado de marcha. La corriente y el estado de encendido dependen de la pinza SCT-013 (más el ADS1115); con inversor, la corriente de salida puede ser no sinusoidal y la pinza puede medirla mal [PENDIENTE: verificar con prueba en un GA500].
- La corriente de la pinza no distingue "inversor energizado en vacío" de "motor girando" con certeza; la vibración no sabe a qué frecuencia trabaja el motor.
- Alimentación por power bank: la autonomía es un riesgo propio (hay que recargar en cada uno de ~70 equipos).
- El dispositivo viaja con el equipo: golpes al arrastrarlo, caída al voltearlo y lavado (humedad, agua, esmalte) son modos de falla del dispositivo más frecuentes que en una caja fija.
- ~70 unidades que mantener (batería, sonda, cable, caja, imanes).

## 4. Hallazgos para la Opción B (nodo por caja de inversores)

Gana:
- Datos ricos del inversor por RS-485 en solo lectura: estado, frecuencia, corriente, voltaje, potencia y fallas. En los manuales de la familia GA de Yaskawa, la corriente por MEMOBUS/Modbus viaja escalada a la corriente nominal del variador (**8192 = corriente nominal**), y existen monitores de frecuencia y corriente al momento de la falla (**Yaskawa, manual GA500 / GA800, según manualslib**). Los registros exactos del GA500 los dejo en [PENDIENTE] (los encontrados son de GA700).
- Horas de marcha con la verdad del inversor (comando de marcha y frecuencia > 0), y vibración interpretable porque se conoce la frecuencia.
- Menos dispositivos en el entorno agresivo móvil: el nodo es fijo; el CERO lleva solo sonda y vibración.
- Fuente y baterías ya no recaen en el CERO.

Pierde:
- Depende de saber qué CERO está en qué toma. Hoy esa información la da la sonda (código ROM) o el puerto; si falla la sonda o el cable, el nodo ve corriente "sin dueño" (luz roja prevista).
- Punto único de falla ampliado: un nodo caído deja 2 tomas sin datos (hasta 2 CEROS activos a la vez); un fallo de energía de la caja, o del enlace a la nube, puede afectar a varias cajas.
- Inversores no GA500 (<20 %) exigen otro mapa de registros o quedan sin datos de inversor [PENDIENTE: modelos y su protocolo].
- Todo el cableado sensor-nodo (2–3 m) está expuesto: tirones al arrastrar el CERO, y vapor a 120 °C.
- Los datos solo existen mientras el CERO está en una toma instrumentada. Un CERO fuera de las tomas (en lavado, mantenimiento, bodega) no tiene captura; un hueco no distingue "apagado y conectado" de "fuera de línea".

## 5. Horas de operación reales y por ciclo entre mantenimientos

Hoy VERTEX calcula los ciclos por huecos de más de 30 min entre registros (`TOLERANCIA_HUECO_MIN`) y el estado desde la corriente. Para las horas por ciclo del CERO:

| Aspecto | A | B |
|---|---|---|
| Identidad del CERO | Del dispositivo (fija) | De la sonda ROM, vía asignación con historial |
| Continuidad por CERO | Alta mientras el dispositivo tenga batería | Se interrumpe al desconectar el CERO de una toma |
| Hora de marcha | Corriente de pinza (aproximada) | Estado/frecuencia del inversor (directa) |
| Riesgo de horas mal asignadas | Bajo (el dispositivo no cambia de CERO salvo que se reasigne) | Medio: una asignación errónea o tardía mueve horas a otro CERO |
| Correcciones | Reasignar el dispositivo | Reasignar la sonda y recalcular el intervalo afectado |

Condición: si el criterio principal es la exactitud de horas por CERO sin depender de una asignación correcta, A es más robusta; si lo es la riqueza del dato de marcha y de falla, B aporta más.

## 6. Impacto en las reglas actuales de estados

Reglas vigentes (diagnóstico y CLAUDE.md): hueco > 30 min → MANTENIMIENTO y ciclo nuevo; corriente > `CORRIENTE_CERO_MAX` (0,1 A) → ENCENDIDO; con corriente 0 y marcas → EVENTO; si no → APAGADO. El estado sale solo de valores y `event_time`.

Problema central: el hueco se interpreta hoy como "el equipo estuvo en mantenimiento". Eso presupone que si el CERO opera, hay datos.

| Situación | Efecto en A | Efecto en B |
|---|---|---|
| CERO desconectado de una toma (se traslada) | No hay hueco: el dispositivo viaja con él y sigue enviando | Hueco: el nodo no ve sonda; si pasa de 30 min, VERTEX lo marca como MANTENIMIENTO y cierra el ciclo falsamente |
| CERO en otra toma | Sin efecto | La asignación pasa a otro nodo/puerto; si el cambio no se detecta, las horas quedan en el CERO anterior o en ninguno |
| Batería agotada o dispositivo caído | Hueco > 30 min → falso MANTENIMIENTO | No aplica al CERO; el nodo caído afecta a 2 tomas |
| Corriente con inversor energizado y motor parado | Pinza ≈ 0: APAGADO (correcto) | Inversor reporta corriente baja o 0 y frecuencia 0 |
| Corriente en toma sin sonda | No aplica | "Corriente sin dueño": no hay CERO al que asignar; luz roja |
| Falla del inversor | No visible | Visible (código de falla) |
| Rangos de frecuencia | Sin dato | Los umbrales de corriente deben ser relativos a frecuencia y a la corriente nominal (8192 = nominal), no el 0,1 A fijo |

Ajustes que propongo evaluar (sin implementarlos aquí):
1. Separar "sin datos" de "mantenimiento": un estado de cobertura (SIN_DATOS / DESCONECTADO) distinto de MANTENIMIENTO; solo el mantenimiento real (intervención registrada o hueco con dispositivo/nodo en línea y CERO presente) cierra el ciclo.
2. Latido (heartbeat) del dispositivo o nodo, con su propio tiempo de último contacto, para distinguir "el CERO no está" de "el sistema de captura no está".
3. Para B: registrar el evento de conexión/desconexión del CERO (por sonda ROM presente o ausente) con tiempo, para que el hueco tenga causa.
4. Umbral de hueco configurable por causa; los 30 min actuales se calibraron con una captura de 1 min.

## 7. Confiabilidad del propio sistema de captura

| Aspecto | A | B |
|---|---|---|
| Unidades | ~70 dispositivos móviles | 60 nodos fijos (o menos si un nodo atiende varias cajas) [PENDIENTE: confirmar relación nodo-caja] |
| Puntos únicos de falla | Dispositivo, batería, sonda, cable de la pinza, caja con imanes | Nodo, fuente, bus RS-485, cable CERO-nodo, enlace Wi-Fi/celular |
| Alcance de una falla | 1 CERO | 2 tomas por nodo; falla del enlace puede afectar varias cajas |
| Entorno | Golpes, caídas, lavado, vapor en cada ciclo | Humedad y vapor permanentes; tirones de cable |
| Autonomía | Depende de batería (power bank) | Fuente; sin batería propia salvo respaldo [PENDIENTE] |
| Memoria local | microSD + cola | Cola en el nodo [PENDIENTE: dimensionar] |

MTBF: no tengo datos medidos de campo. Propongo medirlo desde VERTEX (el último contacto y los huecos ya lo permiten): MTBF = tiempo de operación acumulado del dispositivo/nodo ÷ número de fallas del sistema de captura. Hasta tener datos de planta, las cifras son [PENDIENTE]. Una referencia del sensor: la DS18B20 tiene exactitud de ±0,5 °C entre -10 y +85 °C y su registro vuelve a 85 °C al encender (**Analog Devices / Maxim, DS18B20 datasheet**; Analog Devices, s. f.), lo que permite detectar lecturas dudosas.

### Plan de mantenimiento del sistema de captura (propuesto, a validar)

| Elemento | A | B | Actividad e indicador |
|---|---|---|---|
| Batería | Revisión de nivel (ya existe `NIVEL_BATERIA`) y recarga programada | No aplica salvo respaldo | Aviso al bajar de 30 % (`BATERIA_AVISO_PCT`) |
| Sondas | Inspección de acople y prueba contra referencia periódica | Igual, más prueba de continuidad del cable | Desviación frente a una referencia; lecturas de 85 °C o -127 °C |
| Cables y conectores | Inspección tras cada traslado brusco | Inspección periódica en cada toma | Resistencia de contacto; cortes intermitentes (huecos cortos repetidos) |
| Cajas y sellado | Revisar sello, imanes y entrada de agua | Revisar sello y condensación | Humedad dentro de la caja si hay sensor |
| Reloj (RTC) | Verificar deriva contra NTP | Igual | Diferencia entre `event_time` y `received_time` |
| Firmware | Actualización en 70 equipos (logística) | Actualización en nodos fijos | Versión reportada por dispositivo |

Con B el mantenimiento es en sitio y de menos puntos accesibles; con A es sobre un parque móvil. Cuál cuesta menos en horas depende de la frecuencia real de golpes y lavados [PENDIENTE: medir en el prototipo].

## 8. Detección de datos dudosos (ambas opciones)

Propongo reglas de calidad que ya caben en `Mediciones.calidad`, sin alterar la medición original:
- Valores fijos de fábrica (85 °C de reset; -127 °C de sensor desconectado) → marcar dudosos.
- Saltos físicamente imposibles (temperatura que cambia más de X °C por minuto) [PENDIENTE: X].
- Vibración con picos aislados de decenas de veces la mediana, coincidentes con golpes: marcarlos como "choque" y no como evento del motor. Con velocidad variable (B), comparar solo a igual frecuencia.
- Desfase entre `event_time` y `received_time` fuera de lo esperado (RTC desajustado).
- Lecturas repetidas idénticas durante mucho tiempo (sensor congelado).
- En B: corriente en un puerto sin sonda; sonda presente con inversor sin corriente prolongada; dos sondas con el mismo código ROM; ROM no registrado.
- En A: batería baja con huecos siguientes; dispositivo que reporta desde un lugar sin movimiento esperado [PENDIENTE: no hay sensor de ubicación].

## 9. Riesgos y mitigaciones

| Opción | Riesgo | Mitigación propuesta |
|---|---|---|
| A | Batería agotada genera falsos mantenimientos | Estado SIN_DATOS; aviso de batería; plan de recarga |
| A | Daño del dispositivo por golpes y lavado | Caja IP65, anclaje, inspección; medir tasa de fallas |
| A | Sin datos del inversor, sin frecuencia | Aceptar la limitación o añadir lectura del inversor en una fase posterior |
| A | Vibración contaminada por velocidad variable y golpes | Marcar choques; registrar al menos corriente como proxy |
| B | Asignación errónea CERO-toma | Alertas de corriente sin sonda; historial de asignaciones; validación cruzada sonda-puerto |
| B | Nodo caído deja 2 tomas sin datos | Latido y alarma; repuesto frío; memoria local |
| B | Hueco al trasladar el CERO se lee como mantenimiento | Estado DESCONECTADO separado y evento de conexión |
| B | Inversores no GA500 sin mapa de registros | Inventario previo y mapa por modelo |
| B | Cable sensor dañado por arrastre | Conector desacoplable, alivio de tracción |

## 10. Criterios medibles para comparar

| Criterio | Cómo medirlo | A | B |
|---|---|---|---|
| Disponibilidad de captura (% de minutos de operación con dato) | Minutos con lectura ÷ minutos con CERO en marcha | [PENDIENTE: medir] | [PENDIENTE: medir] |
| MTBF del sistema de captura | Horas acumuladas ÷ fallas | [PENDIENTE] | [PENDIENTE] |
| Falsos MANTENIMIENTO por hueco | Huecos > 30 min sin intervención registrada | Esperado bajo, ligado a batería | Esperado ligado a traslados; depende del flujo operativo |
| Error de asignación CERO-horas | Horas asignadas mal ÷ horas totales (auditoría manual) | Bajo por diseño | Depende de la sonda y de la asignación |
| Cobertura de variables CBM | Variables útiles disponibles de las 7 de la sección 2 | Temperatura, vibración, corriente (pinza) | Todas, incluida frecuencia y fallas |
| Calidad de la hora de marcha | Diferencia entre horas del sistema y horas por observación manual | [PENDIENTE] | [PENDIENTE] |
| Alcance de una falla | CEROS afectados por evento | 1 | Hasta 2 por nodo; más si cae el enlace |
| Tiempo de reposición | Horas desde la falla hasta la captura recuperada | [PENDIENTE] | [PENDIENTE] |
| Datos dudosos | % de lecturas marcadas dudosas | [PENDIENTE] | [PENDIENTE] |
| Esfuerzo de mantenimiento del sistema | Horas-persona por mes | [PENDIENTE] | [PENDIENTE] |

## 11. [PENDIENTE] y preguntas para el usuario

1. ¿Con qué frecuencia se trasladan los CEROS entre tomas y cuánto tiempo pasan desconectados? Define cuántos huecos serán falsos mantenimientos en B.
2. ¿Cuántas veces por semana se lavan o se golpean los CEROS? Define la tasa de fallas de A.
3. ¿Qué horizonte de P-F necesito para rodamientos y reductores (fuente y valor)? Define si basta una captura cada 5 min.
4. Mapa de registros MEMOBUS del GA500 y modelos de inversor del <20 % restante.
5. ¿Una intervención de mantenimiento se registra siempre en VERTEX? Si no, un hueco no tiene contraparte con qué validarlo.
6. ¿Aceptaría un estado nuevo (SIN_DATOS/DESCONECTADO) en el dashboard y en el cálculo de ciclos?
7. Cifras de MTBF y vida de batería: dependen de un piloto; propongo medirlas con el CERO-011.
8. ISO 13374 y la curva P-F: citar con fuente verificable.

## Referencias (APA 7)

Analog Devices. (s. f.). *DS18B20 programmable resolution 1-Wire digital thermometer* [Hoja de datos]. https://www.analog.com/en/products/ds18b20.html

International Organization for Standardization. (2018). *ISO 17359:2018 Condition monitoring and diagnostics of machines — General guidelines*. Vista previa: https://webstore.ansi.org/preview-pages/ISO/preview_ISO+17359-2018.pdf

Yaskawa Electric Corporation. (s. f.). *GA500 AC drive technical manual: U Monitors y comunicación MEMOBUS/Modbus*. https://www.manualslib.com/manual/3372202/Yaskawa-Ga500.html

Yaskawa Electric Corporation. (s. f.). *GA800 AC drive technical manual: MEMOBUS/Modbus communications*. https://www.manualslib.com/manual/2908851/Yaskawa-Ga800.html
