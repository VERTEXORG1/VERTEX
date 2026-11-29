# 11_04b · Alimentación por caja, respaldo del reloj y baliza roja (F01b, ajuste)

Fecha: 29/11/2026. Rol: alimentación. Sustituye en lo que choque al informe 11_04 (que comparaba fuente por línea y banco de baterías, ya descartados). Los datos de internet van en **negrilla** con (Autor, año); "estimado" es cálculo o precio mío sin cotización; lo no verificado va como [PENDIENTE]. Sin código.

## 1. Alcance

Una fuente independiente por caja, sin banco de baterías y sin módem (la planta ya tiene Wi-Fi con dos proveedores). Carga del nodo: ESP32 con Wi-Fi, 2 transceptores RS-485 aislados, 2 puertos 1-Wire, un LED por toma, la baliza y el reloj. Todo a 5 V; el ESP32 a 3,3 V con su regulador. No toco los tableros de 440 V.

## 2. Fuente por caja

### 2.1 Consumo del nodo (estimado, a medir con el prototipo)

| Bloque | Media | Pico |
|---|---|---|
| ESP32 con Wi-Fi (≈ 100–150 mA a 3,3 V en media; ráfagas de transmisión mayores) | 0,5–0,7 W | ~1,7 W |
| 2 RS-485 aislados + 2 DS18B20 + RTC | 0,2–0,3 W | 0,4 W |
| LED por toma (2 × ~10 mA a 5 V, si están encendidos) | 0–0,1 W | 0,1 W |
| Baliza (solo en alarma; ver sección 4) | 0 W | 1–2,6 W según la opción |
| Pérdidas del convertidor (~15 %) | 0,1–0,2 W | 0,3–0,6 W |
| **Total por nodo** | **~0,8–1,3 W (~0,2–0,25 A a 5 V)** | **~3,5–5 W (~0,7–1 A a 5 V)** |

Una fuente de 5 V y 10–15 W queda holgada (trabaja a menos del 10 % de carga media, lo que además la mantiene fría). Una de 5 W sirve solo si la baliza es de ≤ 1 W.

### 2.2 Entrada, calor, humedad y protección

- **Tensión de entrada:** [PENDIENTE: confirmar con los electricistas desde qué tensión del tablero se toma; el nodo no debe colgar de los 440 V del variador]. Lo habitual en tablero es una derivación monofásica de 120/220 V CA protegida por un breaker pequeño; debe ser una línea sin ruido de los inversores.
- **Calor y humedad:** la caja está sellada y a ~40–45 °C (estimado, [PENDIENTE medir]). La fuente en carril DIN **tiene rango de trabajo de -30 a +70 °C con convección natural** (Mean Well, s. f.); la encapsulada tipo módulo **trabaja de -25 a +60 °C, 5–95 % de humedad relativa y sin condensación, con temperatura de carcasa limitada a 60 °C** (Hi-Link, 2022) [PENDIENTE: otros listados citan -20 °C; confirmar en la hoja vigente]. Con 40–45 °C en caja el módulo encapsulado queda cerca de su límite; la de carril DIN, con margen.
- **Protección (propuesta):** fusible o breaker de 1–2 A aguas arriba, varistor y filtro en la entrada, TVS de 5 V a la salida, y aislamiento galvánico entre fuente y 1-Wire/RS-485. Todo dentro de la caja sellada; recubrimiento (conformal coating) de la placa del nodo por la humedad. Definitivo: lo valida el electricista [PENDIENTE: norma colombiana aplicable].

### 2.3 Opciones

| Opción | Descripción | Cifras | Precio estimado (COP) |
|---|---|---|---|
| F1 · Fuente en carril DIN de 5 V (p. ej. Mean Well HDR-15-5) | **15 W, 5 V, 2,4 A, salida 4,5–5,5 V, montaje en carril TS35, convección natural** (Mean Well, s. f.) | Holgura 3× el pico; más robusta al calor; ocupa ~2 módulos de carril | 60.000–110.000 (estimado) |
| F2 · Módulo encapsulado AC-DC de 5 V (p. ej. Hi-Link HLK-5M05, 5 W, o su versión de 10 W) | **5 W, -25 a +60 °C, 5–95 % HR, enfriamiento natural** (Hi-Link, 2022) | Menor tamaño y costo; justa con la baliza de 12 V + elevador; menos margen térmico | 20.000–45.000 (estimado) |

Por la regla del encargo (calor), en este informe no decido: F1 da margen térmico y de potencia; F2 es más barato y exige medir la temperatura de la caja. El costo de 60 fuentes es 1,2–2,7 millones (F2) a 3,6–6,6 millones (F1), estimado.

## 3. Respaldo del reloj (RTC)

### 3.1 Cálculo

El DS3231 consume en modo batería **0,84 µA típico y 3,0 µA máximo** (Analog Devices/Maxim, s. f.). La pila CR2032 tiene **220 mAh nominales** (Murata, s. f.); la LIR2032, **40 mAh a 3,6 V** (RS PRO, s. f.) (las cifras de la LIR2032 son de listados de distribuidor, no de hoja de datos). Una batería de 9 V no se puede conectar directo: el pin VBAT del DS3231 admite un rango bajo [PENDIENTE: confirmar 2,3–5,5 V en la hoja], por lo que exigiría un regulador de bajo consumo (estimado ~2 µA de reposo).

| Respaldo | Capacidad | Consumo | Duración ideal (peor caso, 3 µA) | Limitante real |
|---|---|---|---|---|
| CR2032 (no recargable) | 220 mAh | 0,84–3 µA | ~8 años (típico, más de 10; **estimado**, límite por autodescarga) | Se cambia cada ~5 años |
| LIR2032 (recargable) | 40 mAh | 0,84–3 µA | ~1,5 años (peor caso); ~5 años (típico) | Autodescarga y ciclos |
| 9 V NiMH (~200 mAh, estimado) + regulador | ~200 mAh | 3 µA + ~2 µA | ~4,6 años ideales | Autodescarga NiMH ~20–30 %/mes (estimado): en la práctica meses |
| 9 V Li-ion recargable (~500 mAh, estimado) + regulador | ~500 mAh | 3 µA + ~2 µA | ~11 años ideales | Protección y regulador propios; sobrecarga si se cargan en el módulo |

Recarga: la CR2032 no se recarga (con el nodo alimentado, el DS3231 toma energía del VCC y la pila casi no se gasta); la LIR2032 se recarga en el módulo; las de 9 V se recargarían con cargador externo o con circuito propio.

### 3.2 Riesgos

- **Muchos módulos DS3231 baratos incluyen un diodo y una resistencia de 200 Ω que cargan la pila: con CR2032 no recargable puede dañarse, y se recomienda quitar la resistencia o el diodo** (Foro Arduino, s. f.; fuente de foro, no del fabricante). Con 5 V el módulo alimenta esa carga; cualquier cifra de corriente de carga que vi en foros es discordante [PENDIENTE: medir en el módulo real].
- Calor: dentro de una caja a 40–45 °C acorta la vida de cualquier celda recargable (estimado, [PENDIENTE: curva del fabricante]).
- La batería de 9 V añade más piezas (regulador, protección, soporte) y una fuente de fallas.

### 3.3 Valoración honesta

La batería de 9 V **no es necesaria**. El nodo estará siempre alimentado; solo en un corte de red depende de la pila, y los cortes serán de horas o días, mientras la CR2032 aguanta años de operación del RTC. Además, si la caja pierde energía, los GA500 también paran: no hay nada que medir (decisión del usuario). Para el prototipo propongo mantener la CR2032 con el módulo modificado (quitar la carga) o comprar un módulo sin circuito de carga; la LIR2032 solo si el módulo ya está diseñado para ella y se mide la carga. Si el usuario quiere probar la de 9 V para un prototipo con apagones largos, la opción con sentido es Li-ion con regulador, no NiMH (por la autodescarga). La decisión es del usuario. Costo estimado: CR2032 ~3.000–6.000 COP; LIR2032 ~10.000–20.000; 9 V recargable con regulador ~40.000–80.000.

## 4. Baliza roja (visible, no audible)

Criterio: luz roja intensa, IP65 o superior, baja tensión, sin zumbador (o desconectable). No encontré una baliza industrial verificada de 5 V con IP65 [PENDIENTE: buscar en proveedores locales]; las verificadas son de 12 V, con elevador desde 5 V.

| Opción | Datos | Consumo | IP | Precio estimado (COP) |
|---|---|---|---|---|
| Baliza 12 V roja de panel RS PRO (ref. 220-5003) | **LED, fija o intermitente, 12 V, 180 mA, IP66, sin zumbador** (RS PRO, s. f.) | ~2,2 W a 12 V; con elevador desde 5 V ~2,6 W (~0,5 A) | IP66 | 120.000–250.000 (estimado) |
| Baliza 12 V roja AUER Signal serie M22 | **Roja, fija o intermitente, 12 V, LED, IP65** (AUER Signal, s. f.) | [PENDIENTE: consumo de la hoja; estimado ~2–3 W] | IP65 | 150.000–350.000 (estimado) |
| Torre Werma Kompakt 37 (si se elige) | **Torre de 12 V, IP65, con zumbador de 80 dB en las versiones con alarma** (Werma, s. f.) | [PENDIENTE] | IP65 | 300.000–600.000 (estimado) |
| LED de alta intensidad + driver de corriente constante a 5 V | LED rojo Cree XP-E: **hasta 700 mA, 2,1–2,3 V directos, 67,2 lm (el listado no indica la corriente de prueba)** (Cree/RS Components, s. f.) | A 350 mA: ~0,8 W de LED, ~1 W desde 5 V con un driver reductor (estimado) | Lo da la carcasa/lente que se elija (IP65 con prensaestopa y lente sellada) | LED + driver + carcasa IP65: 40.000–90.000 (estimado) |

Notas:
- El LED con driver es el único que trabaja directo a 5 V y consume menos; con 2,1–2,3 V directos y 5 V de entrada, el driver reductor trabaja con ciclo alto: revisar la caída mínima del integrado a 350 mA [PENDIENTE: elegir driver]. Sin resistencia limitadora, porque desperdiciaría casi la mitad de la potencia.
- La torre Werma lleva zumbador de fábrica; solo la propongo si el modelo permite desconectarlo [PENDIENTE]. La luz del LED es visible desde lejos, pero la intensidad en luxes de ninguna opción está verificada: [PENDIENTE: comparar candelas en la hoja].
- La baliza va solo en alarma y está apagada en el resto, por lo que su consumo no afecta la media del nodo (sección 2.1).

## 5. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Fuente cerca de su límite térmico en caja con vapor | Opción F1 o medir temperatura antes; ventilar caja anexa solo si se decide |
| Línea de 120/220 V ruidosa por los variadores | Filtro, varistor y aislamiento; línea separada del 440 V |
| Pila CR2032 dañada por la carga del módulo | Quitar diodo/resistencia o usar módulo sin carga |
| Baliza que no se ve bajo luz/vapor | Medir en planta; usar la de mayor intensidad, o añadir indicador junto a cada toma |
| 60 fuentes independientes: inventario | Un solo modelo por toda la planta; repuesto por línea [PENDIENTE] |

## 6. [PENDIENTE] / preguntas al usuario

1. Tensión y punto del tablero de donde se toma la entrada de la fuente (electricistas).
2. Temperatura real dentro de la caja con vapor (decide F1 o F2).
3. ¿La batería de 9 V es para cortes de más de unos días, o basta la CR2032 modificada?
4. ¿Se acepta una baliza de 12 V con elevador, o se busca 5 V local?
5. Intensidad mínima de la baliza (luxes/candelas) y distancia a la que debe verse.

## 7. Referencias (APA 7)

Analog Devices/Maxim. (s. f.). *DS3231 extremely accurate I²C-integrated RTC/TCXO/crystal* [Hoja de datos]. https://www.analog.com/en/products/DS3231.html

AUER Signal. (s. f.). *M22 series red flashing, steady beacon 12V, LED, IP65*. RS Components. https://uk.rs-online.com/web/p/beacons/0617308

Cree/RS Components. (s. f.). *Cree XLamp XP-E red LED, 2.1 V, 3535 SMD*. https://uk.rs-online.com/web/p/leds/8091903

Foro Arduino. (s. f.). *DS3231: CR2032 vs LIR2032 – Warning! Is your module killing the battery?* https://forum.arduino.cc/t/ds3231-cr2032-vs-lir2032-warning-is-your-module-killing-the-battery/557346

Hi-Link. (2022). *HLK-5M series datasheet* (V2.8). https://makerhero.com/img/files/download/HLK-5M05-Datasheet.pdf

Mean Well. (s. f.). *HDR-15 series: 15 W DIN rail power supply* [Hoja de datos]. https://www.meanwell.com/catalog/product/files/basic-html/page26.html

Murata. (s. f.). *CR2032 datasheet*. https://www.murata.com/products/productdata/8808561147934/CR2032-DATASHEET.pdf

RS PRO. (s. f.-a). *Red beacon 12 V flashing, steady panel, LED bulb, IP66* (ref. 220-5003). https://sg.rs-online.com/web/p/beacons/2205003

RS PRO. (s. f.-b). *LIR2032 button battery, 3.6 V, 20 mm*. https://uk.rs-online.com/web/p/button-batteries/1834291

Werma. (s. f.). *Kompakt 37 signal tower, 12 V*. RS Components. https://uk.rs-online.com/web/p/signal-towers/2182006

Nota: autores/años de varias fuentes no verificados (s. f.); completar antes de usar en un entregable.
