# 11_09b · Costos del escenario por caja (F01b, ajuste)

Fecha: 29/11/2026. Rol: costos. Sustituye al 11_09 en lo que choque. Un nodo ESP32 por caja; una fuente de 5 V independiente por caja; sin banco de baterías, routers ni módems; Wi-Fi de la compañía (costo 0); 2 SIM solo en el piloto. Todo precio sin cotización es **estimado**; los datos de internet van en negrilla con (Autor, año). Cifras en millones de COP (M). Sin IVA, sin firmware ni base de datos, sin tendido de 440 V. TRM de referencia 3.200 COP/USD (**la TRM abrió cerca de 3.215 el 5/11/2026**, Noticias RCN, 2026; la del 29/11 no está verificada [PENDIENTE]).

## 1. Supuestos

Se reutilizan del 11_09: nodo 0,65 M; conector IP67, cable RS-485 y sellado 0,25 M por toma; sonda con cable apantallado y enchufe 0,20 M por CERO; reposición de sondas 25 % anual, conectores 15 %, nodos y fuentes 5 %; repuestos 8 % de nodo, baliza y conectores; logística 10 % de lo importado; imprevistos 15 % (inversión) y 10 % (operación); mano de obra de electricistas **estimada** en 1,4 M por caja; ensayos de banco y piloto 4 M.

Nuevo, según el 11_04b (estimados):

| Variante | Fuente de 5 V | Baliza y LED por toma |
|---|---|---|
| **Alta** | Carril DIN, 15 W: **15 W, 5 V, 2,4 A, montaje TS35** (Mean Well, s. f.): 0,085 M | Baliza roja 12 V IP66 con elevador: **12 V, 180 mA, IP66, sin zumbador** (RS PRO, s. f.-a): 0,185 M + 0,03 M de elevador + 0,02 M de LED por toma = 0,235 M |
| **Baja** | Módulo encapsulado de 5 W: **-25 a +60 °C, 5–95 % HR** (Hi-Link, 2022): 0,03 M | LED de alta intensidad con driver a 5 V y carcasa IP65: 0,065 M + 0,02 M de LED por toma = 0,085 M |

Común a ambas: protección y derivación de CA por caja (fusible, varistor, filtro, TVS y aislamiento) 0,12 M; pila CR2032 del reloj 0,005 M por caja (5 años). La Alta es más holgada en calor y potencia; la Baja, más barata y exige medir la temperatura de la caja. No decido entre ellas.

## 2. Tabla 1 · Costo de UNA caja (2 tomas, 2 CEROS)

| Partida | Alta | Baja |
|---|---|---|
| Nodo ESP32 con RTC, RS-485 aislado y 1-Wire | 0,650 | 0,650 |
| Baliza y 2 LED | 0,235 | 0,085 |
| Fuente de 5 V | 0,085 | 0,030 |
| Protección y derivación de CA | 0,120 | 0,120 |
| Puerto 1-Wire, conector IP67 y cable RS-485 (2 tomas) | 0,500 | 0,500 |
| Pila CR2032 del reloj | 0,005 | 0,005 |
| Sondas apantalladas (2) | 0,400 | 0,400 |
| Repuestos (8 %) | 0,111 | 0,099 |
| Importación y logística (10 %) | 0,137 | 0,117 |
| Mano de obra de electricistas (estimado) | 1,400 | 1,400 |
| **Subtotal** | **3,64** | **3,41** |
| Imprevistos 15 % | 0,55 | 0,51 |
| **Costo por caja** | **4,19** | **3,92** |

Línea aparte, solo prototipo: batería de 9 V recargable (Li-ion) con regulador de bajo consumo, 0,06 M (estimado: 40.000–80.000 COP). La CR2032 cuesta 0,003–0,006 M y **el DS3231 consume 0,84 µA típico y 3 µA máximo en modo batería** (Analog Devices/Maxim, s. f.), así que la CR2032 de **220 mAh** (Murata, s. f.) alcanza años; la batería de 9 V es 10–20 veces más cara y suma regulador y fallas. La decisión es del usuario.

## 3. Tablas 2 a 4 · Por escala

Inversión con imprevistos del 15 %; operación con imprevistos del 10 %; 3 años = inversión + 3 × operación.

**Tabla 2 · Piloto (1 caja, 2 tomas, 2 CEROS + 1 sonda de reserva, 6 meses con 2 SIM)**

| Concepto | Alta | Baja |
|---|---|---|
| Caja (sin sondas ni mano de obra) | 2,09 | 1,85 |
| Sondas (3) y su logística | 0,66 | 0,66 |
| Mano de obra (estimado) | 1,40 | 1,40 |
| Ensayos de banco y piloto | 4,00 | 4,00 |
| Batería de 9 V con regulador (prototipo) | 0,06 | 0,06 |
| Logística adicional (nodo, baliza) | 0,16 | 0,14 |
| Subtotal | 7,92 | 7,69 |
| **Inversión inicial (con imprevistos)** | **9,1** | **8,8** |
| Plan de datos: 2 SIM × 40.000 COP × 6 meses (estimado; no hallé tarifas públicas de Claro [PENDIENTE]) | 0,48 | 0,48 |
| Reposición de sondas, conectores, nodo/fuente y mantenimiento (anual, sin SIM) | 0,63 | 0,61 |
| **Operación año 1, con 10 %** | **1,2** | **1,2** |
| **3 años** | **11,7** | **11,4** |

**Tabla 3 · Una línea (10 cajas, 20 tomas, 14 sondas con reserva)**

| Concepto | Alta | Baja |
|---|---|---|
| Cajas (sin sondas ni mano de obra), repuestos y logística | 18,3 | 15,9 |
| Sondas (14) y su logística | 3,1 | 3,1 |
| Mano de obra (estimado) | 14,0 | 14,0 |
| Subtotal | 35,1 | 32,7 |
| **Inversión inicial (15 %)** | **40,4** | **37,6** |
| Reposición de sondas (25 %) | 0,70 | 0,70 |
| Reposición de conectores (15 %) | 0,75 | 0,75 |
| Fallas de nodos, fuentes y balizas (5 %) | 0,49 | 0,38 |
| Pilas del reloj | 0,01 | 0,01 |
| Mantenimiento (estimado) | 1,20 | 1,20 |
| **Operación anual (con 10 %)** | **3,5** | **3,4** |
| **3 años** | **50,8** | **47,7** |

**Tabla 4 · Planta (60 cajas, 120 tomas, 70 CEROS + 10 % = 77 sondas)**

| Concepto | Alta | Baja |
|---|---|---|
| Nodos | 39,0 | 39,0 |
| Balizas y LED | 14,1 | 5,1 |
| Fuentes y protección de CA | 12,3 | 9,0 |
| Conectores y cableado (120 tomas) | 30,0 | 30,0 |
| Sondas con cable (77) | 15,4 | 15,4 |
| Pilas del reloj | 0,3 | 0,3 |
| Repuestos y logística | 14,0 | 12,1 |
| Mano de obra de electricistas (estimado) | 84,0 | 84,0 |
| Subtotal | 209,1 | 194,9 |
| **Inversión inicial (15 %)** | **240,5** | **224,1** |
| Reposición de sondas (25 %) | 3,85 | 3,85 |
| Reposición de conectores (15 %) | 4,50 | 4,50 |
| Fallas de nodos, fuentes y balizas (5 %) | 2,91 | 2,30 |
| Pilas del reloj | 0,06 | 0,06 |
| Mantenimiento (estimado) | 7,00 | 7,00 |
| **Operación anual (con 10 %)** | **20,2** | **19,5** |
| **3 años** | **301** | **282,5** |

Sin imprevistos, la planta daría 209,1 + 3 × 18,3 = 264 M (Alta) y 195 + 3 × 17,7 = 248 M (Baja). Los planes de datos de la planta valen 0.

## 4. Tabla 5 · Comparación con el cálculo anterior (B1 + fuente por caja, planta)

| Concepto | Anterior (11_09) | Ahora, Alta | Ahora, Baja |
|---|---|---|---|
| Inversión con imprevistos | 323,4 | 240,5 | 224,1 |
| Operación anual con imprevistos | 35,0 | 20,2 | 19,5 |
| 3 años | 428 | 301 | 282,5 |

Qué explica la baja de inversión (unos 83 M con la Alta, 99 M con la Baja, ya con imprevistos): se eliminan el banco de 3 baterías, el cargador y el cambio automático, que con su caja anexa sumaban 73,8 M, y quedan 12,3 M de fuente y protección (−61,5 M); salen los 6 routers celulares (4,8 M) y el refuerzo Wi-Fi (3,0 M); el repuesto y la logística bajan de 20,4 a 14,0 M; la baliza sube de 10,8 a 14,1 M (Alta) o baja a 5,1 M (Baja). La mano de obra (84 M), los nodos, conectores y sondas no cambian. En operación desaparecen los planes de datos (5,8 M), la reposición de baterías (4,2 M) y parte del mantenimiento (−3 M, estimado). El piloto sí conserva sus SIM, y la batería de 9 V es solo del prototipo.

## 5. Riesgos de costo y [PENDIENTE]

- La mano de obra es el 40 % de la inversión y es mi estimado: cotizarla con los electricistas es lo que más mueve el total (±20 % en ella = ±17 M en la inversión de planta).
- Si la caja pasa de 45 °C, la fuente Baja puede acortar su vida; la diferencia con la Alta (≈ 3 M en 60 cajas) es pequeña frente al riesgo de una caja detenida. Medir la temperatura en el piloto.
- Sondas DS18B20: **un estudio con 1.000 sondas de más de 70 vendedores halló falsas todas las compradas en eBay y AliExpress** (Petrich et al., 2020); comprar a distribuidor autorizado y verificar ROM únicos.
- Cotizar: plan de 2 SIM del piloto, conector M12 IP67, cable apantallado, baliza y driver LED, tensión de entrada de la fuente (electricistas), IVA descontable.

## 6. Referencias (APA 7)

Analog Devices/Maxim. (s. f.). *DS3231 extremely accurate I²C-integrated RTC/TCXO/crystal* [Hoja de datos]. https://www.analog.com/en/products/DS3231.html

Hi-Link. (2022). *HLK-5M series datasheet* (V2.8). https://makerhero.com/img/files/download/HLK-5M05-Datasheet.pdf

Mean Well. (s. f.). *HDR-15 series: 15 W DIN rail power supply* [Hoja de datos]. https://www.meanwell.com/catalog/product/files/basic-html/page26.html

Murata. (s. f.). *CR2032 datasheet*. https://www.murata.com/products/productdata/8808561147934/CR2032-DATASHEET.pdf

Noticias RCN. (2026, 5 de noviembre). *Nuevo cambio importante en el precio del dólar: así abrió hoy 5 de noviembre de 2026*. https://www.noticiasrcn.com/economia/precio-del-dolar-en-colombia-hoy-5-de-noviembre-de-2026-1078820

Petrich, C., et al. (2020). *A note on remote temperature measurements with DS18B20 digital sensors*. SINTEF / IAHR. https://sintef.brage.unit.no/sintef-xmlui/bitstream/handle/11250/2716073/IAHR_2020_CP_A+Note+on+Remote+Temperature+Measurements+with+DS18B20_Digital+Sensorsfinal.pdf

RS PRO. (s. f.-a). *Red beacon 12 V flashing, steady panel, LED bulb, IP66* (ref. 220-5003). https://sg.rs-online.com/web/p/beacons/2205003
