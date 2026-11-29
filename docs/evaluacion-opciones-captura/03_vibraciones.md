# 03 · Vibraciones y variables de funcionamiento: evaluación de las opciones A y B

Fecha: 28/11/2026. Rol: especialista en vibraciones / análisis de maquinaria. No modifiqué código ni base; este documento solo evalúa. Lo que no pude verificar va como [PENDIENTE] o "estimado".

## 1. Alcance del rol

Evalué si la vibración del motor de 2 HP de un CERO es una variable viable en las dos opciones (A: dispositivo por CERO con ADXL345; B: nodo por caja con sensor de vibración por cable de 2–3 m) dado que los CEROS se arrastran, se frenan y se voltean para lavarlos, y que en B el motor trabaja a velocidad variable por inversor. Si la vibración no es viable, evalué qué variables bastan para detectar fallas de consumo y funcionamiento. No comparé costos totales ni recomiendo una opción.

## 2. Norma y umbral

- Los valores de ISO 10816-3 que encontré en fuentes secundarias aplican a máquinas de más de 15 kW; para el grupo 2 (15–300 kW, base rígida) los límites de zona son **1,12 / 2,8 / 7,1 mm/s RMS** (Siemens, s. f.; Vibromera, s. f.). La clasificación "Clase I, máquinas pequeñas hasta 15 kW, **0,71 / 1,8 / 4,5 mm/s**" corresponde al esquema de ISO 10816-1, y de ahí viene el umbral demo de 4,5 mm/s (Tractian, s. f.). Un motor de 2 HP (1,5 kW) queda **fuera del alcance de ISO 10816-3 y de su sucesora ISO 20816-3:2022** (**más de 15 kW**, 120–30 000 r/min; ISO, 2022), así que 4,5 mm/s es una referencia orientativa de la Clase I histórica, no un límite normativo vigente. No pude leer los textos de pago de ISO 10816-1 ni de ISO 20816-1 [PENDIENTE: confirmar la tabla de clases en el texto oficial].
- Consecuencia: el umbral de VERTEX debe presentarse como "referencia de severidad por tendencia" y conviene definir la alarma real por **desviación respecto de la línea base del propio motor** (p. ej., +50 % o el doble de su RMS inicial en el mismo punto de operación), no por el valor absoluto.
- Estas normas evalúan velocidad RMS en banda de **10 a 1000 Hz**, medida en cojinetes/carcasa con el motor en régimen estable. Eso fija el requisito del sensor y de la condición de medida.

## 3. Sensores

| Sensor | Datos verificados | Lectura para VERTEX |
|---|---|---|
| ADXL345 (digital, I2C/SPI) | Densidad de ruido **290 µg/√Hz en X e Y y 430 µg/√Hz en Z**; ODR hasta 3200 Hz; el ancho de banda (−3 dB) es la mitad del ODR, es decir ~1600 Hz (Analog Devices, 2015). El ruido sube ~√2 por cada duplicación del ODR sobre 100 Hz | Con RMS = densidad × √(BW·π/2) (Analog Devices, s. f.), estimo ~14 mg RMS en 1600 Hz (cálculo mío). 4,5 mm/s a 30 Hz equivale a ~86 mg y a 60 Hz a ~170 mg (a = 2πf·v, cálculo mío), así que el sensor distingue ese umbral, pero con poco margen para ver 0,7–1 mm/s. Es un acelerómetro de consumo (movimiento, golpes); no está pensado para análisis de vibración continuo. A 3200 Hz por I2C del ESP32 hay riesgo de pérdida de muestras; SPI y FIFO son más adecuados [PENDIENTE: prueba] |
| ADXL355 | Densidad de ruido **22,5 µg/√Hz** (Analog Devices, s. f.-a) | Unas 13 veces menos ruido que el ADXL345; ancho de banda máximo menor (el ODR llega a 4 kHz [PENDIENTE: confirmar]), suficiente para 10–1000 Hz |
| ADXL1002 | Analógico, un eje, ancho de banda **11 kHz (−3 dB)**, **25 µg/√Hz** (Analog Devices, s. f.-b) | Excelente en ruido, pero exige un ADC externo rápido; a 2–3 m de cable analógico hay que cuidar el ruido; no es la solución más simple con ESP32 |
| IIS3DWB | **Ancho de banda de 6 kHz** a 26,7 kHz de ODR, ruido **75 µg/√Hz en X/Y y 110 µg/√Hz en Z** (3 ejes) (STMicroelectronics, 2025) | Pensado para monitoreo de condición, digital por SPI; buena opción de mayor calidad frente al ADXL345 |
| IEPE / 4–20 mA industriales y sensores inalámbricos comerciales | [PENDIENTE: cotizar y verificar] | Los IEPE necesitan acondicionador de corriente constante; los 4–20 mA entregan velocidad RMS ya calculada (útil: una sola lectura analógica), pero son más caros y voluminosos. Los inalámbricos comerciales traen su propia plataforma, y el ajuste con el modelo de datos de VERTEX no está evaluado |

Conclusión de sensores: el ADXL345 sirve para detectar cambios gruesos (desbalance, soltura, rodamiento muy deteriorado) con montaje rígido; para fallas incipientes de rodamiento (bandas de alta frecuencia) el ruido y el ancho de banda lo limitan. Un sensor de calidad media (ADXL355 o IIS3DWB) mejora mucho el margen con poco aumento de complejidad; el costo de cada uno es **estimado**/[PENDIENTE: cotizar], sin dar listas de compra.

## 4. Montaje y cable

- La respuesta en alta frecuencia depende del montaje: perno o adhesivo rígido transmiten bien; el imán reduce la frecuencia de resonancia de montaje (típicamente a pocos kHz, [PENDIENTE: cita]) pero para 10–1000 Hz es aceptable si la superficie es plana y limpia. Cinta o adhesivo blando amortigua y degrada la señal.
- Imanes y golpes: un imán se desplaza con un golpe o al voltear el CERO, lo que cambia el punto y la orientación y rompe la comparación de tendencia. Adhesivo estructural o base atornillada es más repetible; el imán solo si hay posición marcada.
- Cable de 2–3 m: con sensores digitales por I2C la longitud es un límite (capacitancia; I2C está pensado para distancias de decenas de centímetros), por lo que en B el sensor debería ser SPI con buena integridad o con un acondicionador que convierta la señal (RS-485 u otra) [PENDIENTE: validar con prueba]. Con sensor analógico, el cable largo introduce ruido y el cable se convierte en punto de falla mecánica por los golpes y el lavado.

## 5. Hallazgos para la Opción A

- El ADXL345 va **dentro de la caja del dispositivo**, que viaja con el CERO; la señal depende de cómo se fije la caja al motor/bastidor. Una caja con imanes sujeta al CERO mide una mezcla de motor y estructura.
- **Sin datos del inversor**, A no sabe la frecuencia de giro. Solo conoce la corriente (pinza SCT-013 + ADS1115). Corriente ≈ 0 ⇒ motor apagado; corriente estable ⇒ motor girando, pero **no se puede saber a qué frecuencia**, y la severidad (mm/s) cambia con ella.
- Variante posible: estimar la frecuencia de giro del propio espectro de vibración (pico 1×) con un FFT en el ESP32 (muestreo ≥ 2 kHz) y usarlo para validar la medida. Es calculable pero implica carga de firmware y no la probé [PENDIENTE: prueba con el CERO-010].
- Consumo: el muestreo continuo de vibración en un ESP32 con power bank gasta más que una lectura por minuto; hay que medir en ráfagas (p. ej., 2 s cada 5 min), solo cuando la corriente indica motor girando.

## 6. Hallazgos para la Opción B

- B **sí conoce la frecuencia de salida, la corriente, la RPM estimada y el estado** por MEMOBUS/Modbus, por lo que puede decidir **cuándo medir y cómo normalizar**. Esa es su ventaja técnica para vibración.
- La vibración del sensor llega por un solo cable de 2–3 m al nodo; el nodo la muestrea (ráfagas) al mismo tiempo que lee el inversor y asocia ambas al CERO por el puerto de la toma.
- El cable largo, el vapor y las salpicaduras y los volteos hacen que el sensor y su cable sean la parte más expuesta; el nodo fijo en la caja queda protegido de los golpes del CERO pero el cable no.

## 7. Medición a velocidad variable

Lo establecido: la amplitud de vibración depende de la velocidad (el desbalance crece con el cuadrado de la frecuencia de giro) y la banda 10–1000 Hz de la norma supone régimen estable. Con un inversor, la medida de un mismo motor puede variar mucho entre 30 y 60 Hz sin que haya falla.

Propuesta (para evaluar, no probada):

1. **Ventanas a frecuencia estable.** B solo mide cuando la frecuencia leída del inversor no varió más de ±0,5 Hz (valor estimado a calibrar) durante la ventana de 2–5 s; en A se mide cuando la corriente es estable (variación < 5 %, estimado).
2. **Clasificar por "contenedor" de frecuencia.** Guardar el valor junto a la frecuencia (p. ej., contenedores de 5 Hz) y comparar solo dentro del mismo contenedor. Eso evita normalizar con una ley teórica; da línea base por CERO y por contenedor.
3. **Normalizar por frecuencia** (opcional): dividir por f² para desbalance, pero es modelo; no sustituye la comparación por contenedor.
4. **Seguimiento de orden (order tracking).** Con la frecuencia del inversor se pueden calcular componentes 1×, 2×, y bandas de rodamiento por orden en lugar de Hz. Es más rico, pero exige muestreo sincronizado y procesamiento; lo marco como etapa posterior.
5. El **resonancia estructural** del CERO (bastidor y ruedas) puede dar picos en una frecuencia de operación concreta; la comparación por contenedor la revela.

En A, la misma lógica por contenedores no se puede aplicar a la frecuencia, solo a "motor girando"; la comparación es menos fina y mezcla frecuencias.

## 8. Golpes, arrastre y lavado

Condiciones: el CERO se arrastra con ruedas frenadas, se voltea al suelo para lavarlo y recibe golpes. La vibración se contamina o la lectura carece de sentido en esos momentos.

Estrategia propuesta:

- **Condición de medida (gating):** medir solo con el motor girando a régimen estable (A: corriente estable y por encima del umbral; B: frecuencia estable y estado de marcha del inversor). Mientras el CERO se arrastra con el motor apagado, no se mide. Cuando se voltea para lavar, el motor está apagado y la corriente es ~0, así que el gating lo descarta casi siempre.
- **Rechazo de impactos:** en cada ventana calcular **curtosis** y **factor de cresta** (pico/RMS); una ventana con curtosis muy alta o pico excesivo se descarta y se marca (no se promedia). Umbrales a calibrar [PENDIENTE: calibrar en planta]. Ventanas de 2–5 s permiten tener varias por intervalo y quedarse con la **mediana** de las limpias, que resiste a los golpes.
- **Orientación:** el acelerómetro mide la gravedad; si el CERO está volteado o inclinado, la orientación cambia de forma brusca. Un cambio de la componente DC fuera de lo normal marca "CERO movido/volteado" y descarta la ventana. Eso se usa también como evento útil.
- **Daño físico:** un golpe fuerte puede soltar el sensor, el imán o el cable. Se detecta cuando la señal cae a un nivel plano o cambia la base de ruido de repente (se puede alertar "sensor suelto").
- **Arrastre con el motor girando:** si el CERO se arrastra con el motor en marcha, las ruedas generan vibración de baja frecuencia y la lectura es inválida. Es difícil de distinguir sin otra señal; queda como limitación [PENDIENTE: observar en planta si ocurre].

Viabilidad: con gating por corriente/frecuencia y rechazo por curtosis, la vibración es **viable como indicador de tendencia** en ambas opciones, pero en **A** la caja viaja y recibe más golpes directos, y en **B** el sensor y el cable reciben los golpes mientras el nodo no. No pude comprobarlo con datos reales; todo es hipótesis a probar en el CERO-010.

## 9. Si se descarta la vibración: variables que bastan

| Falla o condición | Variable | A (sin datos del inversor) | B (con datos del inversor) |
|---|---|---|---|
| Sobrecarga mecánica (rozamiento, rodamiento duro, atasco) | Corriente | Sí: tendencia de la corriente en régimen frente a su línea base | Sí, mejor: corriente en la misma frecuencia (contenedor) y con la potencia/par |
| Sobrecalentamiento | Temperatura (DS18B20) | Sí | Sí; el inversor puede además dar su alarma de sobrecarga/sobretemperatura [PENDIENTE: confirmar registros del GA500] |
| Falla de alimentación o fase | Voltaje, desequilibrio de corriente | Solo si hay pinza por fase (hoy una sola) | Voltaje de salida/bus y fallas del inversor |
| Motor encendido pero el equipo no gira (eje roto, correa, acople) | Corriente baja con velocidad esperada | Difícil: sin frecuencia no se sabe qué corriente esperar | Sí: frecuencia/RPM del inversor y corriente baja frente a la esperada |
| Desviación de velocidad (deslizamiento) | RPM estimada vs. frecuencia | No | Sí (RPM estimada del inversor) |
| Disparos y paradas | Fallas del inversor | No | Sí: códigos de falla y estado de MEMOBUS |
| Horas de operación | Corriente > umbral | Sí (ya funciona así) | Sí, más preciso con el estado de marcha del inversor |

Resumen: **sin vibración**, A detecta calentamiento y sobrecarga en la corriente, pero la corriente varía con la frecuencia (que A no ve) y mezcla carga con velocidad. B, con frecuencia, potencia y fallas del inversor, detecta mucho más: sobrecarga, falta de carga, deslizamiento y disparos, y compara a igual frecuencia. Ninguna de las dos, sin vibración, detecta bien el desgaste incipiente de rodamientos o desbalance antes de que se note en corriente o temperatura.

## 10. Riesgos y mitigaciones

| Opción | Riesgo | Mitigación propuesta |
|---|---|---|
| A | Medidas mezcladas por frecuencia variable desconocida | Estimar 1× del espectro; comparar solo con corriente estable |
| A | Golpes e impactos sobre la caja y el sensor | Gating por corriente, curtosis, detección de volteo; fijación rígida |
| A | Consumo del muestreo con power bank | Ráfagas cortas solo con motor girando |
| B | Cable sensor de 2–3 m dañado, ruido o límite de I2C | Sensor con salida robusta (SPI/analógico acondicionado); cable blindado y anclado [PENDIENTE: prueba] |
| B | Datos del inversor no disponibles en inversores no GA500 | Caer a corriente/temperatura y vibración en modo A para esa toma [PENDIENTE: inventario] |
| Ambas | Umbral de 4,5 mm/s no normativo para 2 HP | Línea base propia por CERO y contenedor de frecuencia |
| Ambas | Sensor de baja calidad no ve fallas incipientes | Evaluar ADXL355/IIS3DWB frente al ADXL345 en prueba |

## 11. Criterios medibles propuestos

| Criterio | A | B |
|---|---|---|
| Fracción de ventanas válidas (motor estable y sin impactos) | [PENDIENTE: medir] | [PENDIENTE: medir] |
| Conocimiento de la frecuencia de giro durante la medida | No (solo estimada) | Sí (lectura del inversor) |
| Comparabilidad entre medidas (mismo contenedor de frecuencia) | Baja | Alta |
| Piso de ruido del sensor (mg RMS en 10–1000 Hz) | ADXL345 ~14 mg (estimado con la fórmula del fabricante) | Igual si se usa el mismo sensor; menor con ADXL355/IIS3DWB |
| Exposición del sensor a golpes | Caja y sensor | Sensor y cable (el nodo no) |
| Variables que detectan fallas sin vibración | Corriente, temperatura | Corriente, potencia, frecuencia, RPM, estado, fallas, temperatura |
| Falsos descartes por golpes (curtosis) | [PENDIENTE: calibrar] | [PENDIENTE: calibrar] |

## 12. [PENDIENTE] y preguntas para el usuario

1. ¿Existen mediciones de vibración previas del motor (CERO-010) para fijar la línea base real? ¿Qué valor RMS se ve con el motor sano?
2. ¿La orientación y el punto de fijación del sensor en el motor están definidos (carcasa, tapa del lado del ventilador)?
3. ¿El motor se arrastra a veces con el motor en marcha? Es la condición más difícil de filtrar.
4. ¿Hay motores no estándar o inversores distintos del GA500 en los que haya que caer a corriente y temperatura?
5. Prueba de campo: medir ruido real del ADXL345 montado, frente a un sensor de mayor calidad, con el motor a distintas frecuencias.
6. Confirmar con el texto de ISO 20816-1 / 10816-1 las clases y los límites de severidad aplicables a motores de menos de 15 kW.

## 13. Referencias (APA 7)

- Analog Devices. (2015). *ADXL345: 3-axis, ±2 g/±4 g/±8 g/±16 g digital accelerometer* [Hoja de datos]. https://www.analog.com/en/products/adxl345.html (copia consultada: https://people.ece.ubc.ca/edc/7660.jan2018/ADXL345.pdf)
- Analog Devices. (s. f.). *ADXL345 FAQ*. https://www.analog.com/cn/resources/product-faqs/adxl345.html
- Analog Devices. (s. f.-a). *ADXL355: low noise, low drift, low power, 3-axis MEMS accelerometer*. https://www.analog.com/en/products/adxl355.html
- Analog Devices. (s. f.-b). *ADXL1002: ±50 g, low noise, wide bandwidth, MEMS accelerometer*. https://www.analog.com/en/products/adxl1002.html
- International Organization for Standardization. (2022). *ISO 20816-3:2022: Mechanical vibration — Measurement and evaluation of machine vibration — Part 3: Industrial machinery with a rated power above 15 kW*. https://webstore.ansi.org/preview-pages/ISO/preview_ISO+20816-3-2022.pdf
- Siemens. (s. f.). *Vibration monitoring: ISO 10816-3 limit values* [Documento técnico]. https://cache.industry.siemens.com/dl/files/877/38709877/att_108911/v1/38709877_76.pdf
- STMicroelectronics. (2025). *IIS3DWB: ultra-wide bandwidth, low-noise, 3-axis digital vibration sensor* (DS12569, Rev. 8) [Hoja de datos]. https://www.st.com/resource/en/datasheet/iis3dwb.pdf
- Tractian. (s. f.). *Vibration alarm thresholds: how to set ISO standards*. https://tractian.com/en/glossary/vibration-alarm-thresholds
- Vibromera. (s. f.). *ISO 10816-3: vibration limits for industrial machines*. https://vibromera.eu/bs/glossary/iso-10816-3/
