# 11_09c · Fuente, baliza y costos recalculados (F01b, segundo ajuste)

Fecha: 29/11/2026. Rol: alimentación y costos. Sustituye al 11_04b y al 11_09b en lo que choque. Los datos de internet van en **negrilla** con (Autor, año); "estimado" es precio o cálculo mío sin cotización; lo no verificado va como [PENDIENTE]. Cifras en millones de COP (M), sin IVA, sin firmware ni base de datos.

## 1. Alcance

Elijo una fuente de 110 V CA a 5 V y una baliza, y recalculo los costos con las reglas del segundo ajuste: las cajas de inverters ya existen (solo se cuesta lo que se agrega), sin mano de obra de electricistas, sin batería de 9 V (el reloj usa la pila CR2032 del DS3231), Wi-Fi de la planta (celular = 0 salvo las 2 SIM del piloto).

## 2. Fuente de 5 V

Carga del nodo (11_04b): ~0,8–1,3 W de media, ~3,5–5 W de pico con la baliza. La fuente trabaja entonces a menos del 10 % de su capacidad, donde la eficiencia cae y pesan el consumo en vacío y la pérdida a baja carga.

| Criterio | Mean Well HDR-15-5 (carril DIN) | Mean Well IRM-10-5 (módulo encapsulado) | Hi-Link HLK-5M05 (módulo encapsulado) |
|---|---|---|---|
| Potencia / corriente | **15 W, 5 V, 2,4 A** (Mean Well, s. f.) | **10 W, 5 V, 2 A** (Mean Well, s. f.-b) | **5 W** (Hi-Link, 2022) |
| Eficiencia | **80 %** (Mean Well, s. f.-a) | **77 %** (Mean Well, s. f.-b) | **≥ 69 % a 115 V y ≥ 70 % a 230 V, a plena carga** (Hi-Link, 2022) |
| Consumo en vacío | **< 0,3 W** (Mean Well, s. f.-a) | **< 0,1 W** (Mean Well, s. f.-b) | **< 0,1 W** (Hi-Link, 2022) |
| Temperatura de trabajo | **-30 a +70 °C** (Mean Well, s. f.-a) | **-30 a +70 °C según distribuidores; el catálogo habla de hasta +85 °C** (Mean Well, s. f.-b) [PENDIENTE: confirmar en la hoja] | **-25 a +60 °C, 5–95 % HR** (Hi-Link, 2022) |
| Calor disipado con 1 W de carga (estimado) | ~0,3–0,5 W (vacío + 20 % de pérdida) | ~0,2–0,4 W | ~0,5–0,7 W (a 20 % de carga rinde peor que a plena carga) |
| Calor con pico de ~5 W (estimado) | ~1,3 W | ~1,3 W | ~2 W; trabaja al límite de potencia |
| Montaje y seguridad | Carril TS35, bornes con tapa | Se suelda o se monta en placa; bornes de red al aire | Ídem IRM |

El calor que le importa a la caja es de décimas de vatio en las tres, porque la carga es pequeña; las diferencias entre HDR e IRM (≈ 0,1–0,2 W) son menores que cualquier error de mi estimación. La HLK-5M05 es la que más calor produce y la más cercana a su límite térmico y de potencia con la baliza.

**Elegida: Mean Well HDR-15-5.** Razones: 15 W dejan holgura de 3× sobre el pico (trabaja siempre fría); 70 °C de techo documentado frente a los 60 °C de la HLK; va en carril DIN, con bornes protegidos, sin soldar tensión de red. El IRM-10-5 disipa algo menos en vacío, pero es un módulo de placa con tensión de red expuesta, y la ganancia térmica no justifica ese riesgo.

**Dónde montarla: fuera de la caja sellada del nodo**, en el carril DIN de la caja de inverters (que ya está ahí y es donde llega el 110 V), y llevar solo los 5 V al nodo con un cable corto. Así la única fuente de calor deja de estar dentro de la caja sellada del ESP32. Si la caja de inverters no tiene espacio o ventilación [PENDIENTE: medir], la alternativa es una caja anexa pequeña de fuente. En ambos casos la entrada es una derivación de 110 V con fusible, varistor y filtro (partida de protección), definida por los electricistas.

## 3. Baliza

Criterio principal: visibilidad en planta iluminada (es lo que evita dejar la sonda sin conectar). Luego IP65+, consumo y calor; sin zumbador.

| Criterio | A · Baliza LED roja de 12 V con elevador 5→12 V (RS PRO 220-5003) | B · LED rojo de alta intensidad con driver a 5 V |
|---|---|---|
| Datos verificados | **12 V, 180 mA, IP66, fija o intermitente, base de 75 mm, policarbonato, -30 a +50 °C** (RS PRO, s. f.) | **LED Cree XP-E, 2,1–2,3 V, hasta 700 mA, 67,2 lm** (Cree/RS Components, s. f.) |
| Intensidad visible | Lente de baliza diseñada para señalización de peligro; candelas [PENDIENTE: la hoja no las muestra en las fuentes que hallé] | 67 lm de un LED sin óptica son poco para planta iluminada; exigiría varios LED, reflector y lente (diseño propio, no verificado) |
| Modo | Intermitente, que se nota mucho más que la luz fija | Intermitente por firmware (el nodo lo hace) |
| Ángulo de visión | 360° (baliza de domo) [estimado, tipo de producto] | Direccional salvo que se agregue óptica |
| Consumo | ~2,2 W; con elevador ~2,6 W (~0,5 A a 5 V), solo en alarma | ~0,8–1 W |
| Calor | Despreciable (solo en alarma, afuera de la caja) | Menor |
| Precio (estimado) | Baliza 0,185 M + elevador 0,03 M | 0,065 M con driver y carcasa IP65 |

**Elegida: la baliza RS PRO 220-5003 con elevador de 5 a 12 V.** Es la única con IP66, óptica de señalización y 360° ya resueltos, y la prioridad es la visibilidad, no los 1–2 W. El LED con driver es más barato y frío, pero su visibilidad en planta iluminada dependería de un diseño óptico propio sin verificar. Aprovecha que el 12 V puede ser el del propio elevador del nodo (módulo pequeño, ~0,5 A de entrada a 5 V).

Ajuste de la fuente: el pico sube a ~4,5–5 W (0,9–1 A), que el HDR-15-5 cubre con 2,4 A, sin cambiar de modelo. La RS PRO tiene techo de 50 °C: va en el exterior de la caja, no adentro. [PENDIENTE: medir las candelas en una muestra, a 5–15 m y con la luz de la planta, antes de comprar 60.]

## 4. Supuestos de costos

Se reutilizan los del 11_09b (nodo 0,65 M; conector IP67 y cable por 2 tomas 0,50 M; sondas 0,20 M c/u; repuestos 8 %, logística 10 %; imprevistos 15 % en inversión y 10 % en operación). Cambios: sin mano de obra, sin batería de 9 V, fuente HDR-15-5 0,085 M, baliza con elevador y 2 LED 0,235 M (estimados).

## 5. Tabla 1 · Una caja (2 tomas, 2 CEROS), solo lo que se agrega

| Partida | M |
|---|---|
| Nodo ESP32 con RTC, RS-485 aislado y 1-Wire | 0,650 |
| Baliza RS PRO con elevador y 2 LED | 0,235 |
| Fuente HDR-15-5 | 0,085 |
| Protección y derivación de 110 V | 0,120 |
| Conector IP67, cable y 1-Wire (2 tomas) | 0,500 |
| Pila CR2032 | 0,005 |
| Sondas apantalladas (2) | 0,400 |
| Repuestos (8 %) | 0,111 |
| Importación y logística (10 %) | 0,137 |
| Subtotal | 2,24 |
| Imprevistos 15 % | 0,34 |
| **Costo por caja** | **2,58** |

## 6. Tablas 2 a 4 · Por escala

| Concepto | Piloto (1 caja, 3 sondas, 6 meses con 2 SIM) | 1 línea (10 cajas, 14 sondas) | Planta (60 cajas, 77 sondas) |
|---|---|---|---|
| Cajas, repuestos y logística (sin sondas) | 1,84 | 18,3 | 125,1 − 15,4 = 109,7 |
| Sondas y su logística | 0,66 | 3,1 | 15,4 |
| Ensayos de banco y piloto, logística adicional | 4,16 | - | - |
| Subtotal | 6,66 | 21,4 | 125,1 |
| **Inversión (con 15 %)** | **7,7** | **24,6** | **143,9** |
| Plan de datos (2 SIM × 40.000 × 6 meses, estimado) | 0,48 | 0 | 0 |
| Reposición (sondas 25 %, conectores 15 %, nodo/fuente/baliza 5 %), pilas y mantenimiento | 0,63 | 3,2 (antes de 10 %) | 18,4 (antes de 10 %) |
| **Operación anual (con 10 %)** | **1,2** (año 1); 0,7 después | **3,5** | **20,2** |
| **3 años** | **10,3** | **35,1** | **204,5** |

Sin imprevistos, la planta da 125,1 M de inversión y 125,1 + 3 × 18,4 = 180 M a 3 años. El mantenimiento (7,0 M anuales en planta) es mi estimado de gestión y repuestos menores; si los electricistas lo asumen sin costo, la operación baja unos 7,7 M al año.

## 7. Comparación con el 11_09b (planta)

| Concepto | 11_09b Alta | 11_09b Baja | Ahora |
|---|---|---|---|
| Inversión con imprevistos | 240,5 | 224,1 | **143,9** |
| Operación anual | 20,2 | 19,5 | 20,2 |
| 3 años | 301 | 282,5 | **204,5** |

La baja de ≈ 96,6 M frente a la Alta (84 M × 1,15) es exactamente la mano de obra; la batería de 9 V solo afectaba al piloto (0,06 M). La fuente y la baliza elegidas coinciden con la variante Alta, por lo que la operación no cambia. Con la variante Baja y sin mano de obra, la planta sería ≈ 127,5 M de inversión y 186 M a 3 años; la diferencia (≈ 16–18 M) es el precio de la holgura térmica y de la visibilidad de la baliza.

## 8. Riesgos y [PENDIENTE]

- Candelas de la baliza no verificadas: medir una muestra antes de comprar (decide el 0,185 M × 60).
- Temperatura real en la caja de inverters y en la del nodo (la baliza y el elevador, fuera).
- Tensión de 110 V disponible en cada caja y punto de derivación (electricistas, sin costo).
- Sondas DS18B20: comprar a distribuidor autorizado y verificar ROM únicos, porque **un estudio halló falsas todas las compradas en eBay y AliExpress** (Petrich et al., 2020).
- Cotizar fuente, elevador, baliza, conectores M12 y plan de 2 SIM del piloto.

## 9. Referencias (APA 7)

Cree/RS Components. (s. f.). *Cree XLamp XP-E red LED, 2.1 V, 3535 SMD*. https://uk.rs-online.com/web/p/leds/8091903

Hi-Link. (2022). *HLK-5M series datasheet* (V2.8). https://makerhero.com/img/files/download/HLK-5M05-Datasheet.pdf

Mean Well. (s. f.-a). *HDR-15 series: 15 W DIN rail power supply* [Hoja de datos]. https://www.meanwell.com/catalog/product/files/basic-html/page26.html

Mean Well. (s. f.-b). *IRM-10 series* [Hoja de datos]. https://www.meanwell.com/Upload/PDF/IRM-10/IRM-10-SPEC.PDF

Petrich, C., et al. (2020). *A note on remote temperature measurements with DS18B20 digital sensors*. SINTEF / IAHR. https://sintef.brage.unit.no/sintef-xmlui/bitstream/handle/11250/2716073/IAHR_2020_CP_A+Note+on+Remote+Temperature+Measurements+with+DS18B20_Digital+Sensorsfinal.pdf

RS PRO. (s. f.). *Red beacon 12 V flashing, steady panel, LED bulb, IP66* (ref. 220-5003). https://ie.rs-online.com/web/p/beacons/2205003

Nota: los años de varias fuentes no están verificados (s. f.); completar antes de usar en un entregable. Las cifras del HDR-15-5 y del IRM-10-5 vienen de catálogos y distribuidores, no leí el PDF oficial completo.
