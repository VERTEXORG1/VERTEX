# 11_09 · Costos y abastecimiento, F01b (Opción B detallada)

Fecha: 29/11/2026. Rol: costos y abastecimiento. La Opción B ya está elegida; comparo variantes dentro de B (módem por línea o por caja; fuente por caja o por línea) sin decidir por el usuario. Todo precio sin cotización es **estimado**; lo que viene de internet va en negrilla con (Autor, año). Sin listas de compras por referencia: agrupo por partida. No ejecuté nada contra servidores ni bases.

## 1. Alcance y método

Costeo B tal como quedó en F01b: solo DS18B20 por CERO (sin vibración); un nodo ESP32 por caja que lee 2 GA500 por Modbus; puerto 1-Wire y conector IP67 por toma; cable apantallado de sonda junto al de potencia (variante V1 del eléctrico); baliza roja por caja y LED por toma; Wi-Fi más 2 SIM permanentes; búfer de 24 h (sin costo de hardware adicional: LittleFS y RTC DS3231 ya van en el nodo).

- **Variantes de comunicación (electrónica):** B1 = un router celular de 2 SIM por línea (6 en planta), al que los nodos se conectan por Wi-Fi; B2 = un módem celular de 2 SIM por caja (60).
- **Variantes de fuente (alimentación):** por caja (fuente, cargador, cambio automático y 3 baterías por caja, en caja anexa ventilada) o por línea (gabinete al centro, 2 fuentes N+1, banco de 3 baterías, ramales de 40 m a 24 V y 2,5 mm², protección por caja).
- **Escalas:** piloto (1 caja, 2 tomas, 2 CEROS con sonda más 1 sonda de reserva); 1 línea (10 cajas, 20 tomas, 12 CEROS más 10 % de reserva); planta (6 líneas, 60 cajas, 120 tomas, 70 CEROS más 10 % de reserva).
- **Moneda y TRM:** COP; cifras en millones (M). **La TRM abrió cerca de 3.215 COP/USD el 5/11/2026** (Noticias RCN, 2026); uso 3.200. No verifiqué la del 29/11 [PENDIENTE].
- **Imprevistos:** 15 % sobre la inversión y 10 % sobre la operación anual.
- **Lo que no incluyo:** IVA (19 %, descontable según contabilidad [PENDIENTE]), desarrollo de firmware, consola y base de datos (F02a/F03), tendido eléctrico de 440 V y tableros (los intervienen los electricistas).
- **Mano de obra de los electricistas:** una sola línea "estimado", sin detalle (instalación de cajas, tendido, conexión de tomas, parametrización y pruebas del GA500).

## 2. Supuestos de precio (estimados, sin cotización)

| Partida | Valor unitario (COP) | Nota |
|---|---|---|
| Nodo por caja (ESP32, RTC, RS-485 aislado, 2 buses 1-Wire con protección, caja sellada, borneras) | 0,65 M | Igual que en el informe 09; **el ESP32 DevKit se vio en 79.206–89.402 COP en revendedores** (Ubuy Colombia, 2026; Desertcart Colombia, 2026), irrelevante frente a la caja y el aislamiento |
| Baliza roja IP65 + 2 LED por toma | 0,18 M por caja | Nuevo en F01b |
| Conector IP67 por toma, cable RS-485 al GA500, prensaestopas, sellado | 0,25 M por toma | El M12 toma-enchufe vale 6–15 USD según el eléctrico; el resto es cableado y sellado |
| Sonda DS18B20 sumergible + cable apantallado 3 m + enchufe M12 + alivio de tracción | 0,20 M por CERO | Sin vibración baja de 0,35 M a 0,20 M; con V2 (cable híbrido) subiría a ~0,3 M |
| Router celular industrial de 2 SIM (B1) | 0,8 M | Rango 0,45–1,2 M del informe 09; **existen modelos como el Teltonika RUT286** (Teltonika Networks, s. f.) |
| Módem celular simple de 2 SIM (B2) | 0,45 M | UART; el ESP32 clásico queda justo en puertos |
| Refuerzo Wi-Fi (punto de acceso industrial) | 0,5 M por línea | En ambas variantes de módem |
| Plan de datos | 40.000 COP por SIM al mes | Rango 25–60 mil; no encontré tarifas públicas de Claro [PENDIENTE]; el tráfico es de pocos MB por nodo |
| Fuente por caja (fuente, cargador/UPS DC, 3 baterías selladas, caja anexa, protección y AC) | 1,23 M por caja | Plomo sellado; en caja caliente vida ~3 años (estimado) |
| Fuente por línea (gabinete, 2 fuentes, UPS DC, 3 baterías) | 4,35 M fijos por línea + 0,53 M por caja (protección, convertidor aislado y cable DC) | 9,7 M por línea de 10 cajas |
| Repuestos iniciales | 8 % de nodos, balizas y conectores | |
| Importación y logística | 10 % de lo importado | **El umbral de exención de IVA para envíos urgentes bajó a US$50 en 2026** (DIAN, 2026; La República, 2025); para lotes grandes conviene importación formal |
| Ensayos de banco y piloto (tabla MEMOBUS, ruido en el 1-Wire, medición de temperatura de caja) | 4 M, solo en el piloto | |

Reposición: sondas y cables, 25 % anual (golpes y lavado); conectores, 15 %; nodos y fuentes, 5 %; baterías en caja cada 3 años y en gabinete cada 4 años. **La regla práctica de la industria es que cada +8 °C reduce a la mitad la vida de una batería sellada de plomo** (Battery University, s. f.), por eso la vida en caja caliente es menor [PENDIENTE: medir temperatura].

## 3. Inversión inicial por partida (M COP)

**Planta (60 cajas, 120 tomas, 70 CEROS)**

| Partida | B1 + fuente por caja | B1 + fuente por línea | B2 + fuente por caja | B2 + fuente por línea |
|---|---|---|---|---|
| Nodos | 39,0 | 39,0 | 39,0 | 39,0 |
| Baliza y LED | 10,8 | 10,8 | 10,8 | 10,8 |
| Conectores y cableado a GA500 | 30,0 | 30,0 | 30,0 | 30,0 |
| Sondas con cable (77 con reserva) | 15,4 | 15,4 | 15,4 | 15,4 |
| Refuerzo Wi-Fi | 3,0 | 3,0 | 3,0 | 3,0 |
| Módems/routers celulares | 4,8 | 4,8 | 27,0 | 27,0 |
| Fuentes y baterías | 73,8 | 57,9 | 73,8 | 57,9 |
| Repuestos y logística | 20,4 | 19,6 | 22,6 | 21,8 |
| Mano de obra electricistas (estimado) | 84,0 | 84,0 | 84,0 | 84,0 |
| **Subtotal** | **281,2** | **264,5** | **305,6** | **288,9** |
| Imprevistos 15 % | 42,2 | 39,7 | 45,8 | 43,3 |
| **Inversión inicial** | **323,4** | **304,2** | **351,4** | **332,2** |

**1 línea (10 cajas, 20 tomas, 12 CEROS)**

| Partida | B1 + caja | B1 + línea | B2 + caja | B2 + línea |
|---|---|---|---|---|
| Nodos, baliza y LED | 8,3 | 8,3 | 8,3 | 8,3 |
| Conectores | 5,0 | 5,0 | 5,0 | 5,0 |
| Sondas (14 con reserva) | 2,8 | 2,8 | 2,8 | 2,8 |
| Wi-Fi y módem/router | 1,3 | 1,3 | 5,0 | 5,0 |
| Fuentes y baterías | 12,3 | 9,7 | 12,3 | 9,7 |
| Repuestos y logística | 3,4 | 3,3 | 3,8 | 3,7 |
| Mano de obra (estimado) | 14,0 | 14,0 | 14,0 | 14,0 |
| **Subtotal** | **47,1** | **44,3** | **51,2** | **48,4** |
| Imprevistos 15 % | 7,1 | 6,7 | 7,7 | 7,3 |
| **Inversión inicial** | **54,2** | **51,0** | **58,9** | **55,7** |

**Piloto (1 caja, 2 tomas, 2 CEROS)**

| Partida | B1 + caja | B1 + línea | B2 + caja | B2 + línea |
|---|---|---|---|---|
| Nodo, baliza, LED y conectores | 1,3 | 1,3 | 1,3 | 1,3 |
| Sondas (3 con reserva) | 0,6 | 0,6 | 0,6 | 0,6 |
| Wi-Fi y módem/router | 1,3 | 1,3 | 1,0 | 1,0 |
| Fuente y baterías (sin N+1 en piloto) | 1,2 | 4,4 | 1,2 | 4,4 |
| Repuestos y logística | 0,5 | 0,7 | 0,5 | 0,6 |
| Mano de obra (estimado) | 1,4 | 2,8 | 1,4 | 2,8 |
| Ensayos de banco y piloto | 4,0 | 4,0 | 4,0 | 4,0 |
| **Subtotal** | **10,4** | **15,0** | **10,0** | **14,6** |
| Imprevistos 15 % | 1,6 | 2,3 | 1,5 | 2,2 |
| **Inversión inicial** | **11,9** | **17,3** | **11,5** | **16,8** |

En el piloto, la fuente por línea sale más cara porque el gabinete es un costo fijo que una sola caja no reparte.

## 4. Operación anual (M COP por año, sin imprevistos)

| Concepto | Planta B1 caja | Planta B1 línea | Planta B2 caja | Planta B2 línea | 1 línea B1/B2 caja | 1 línea B1/B2 línea | Piloto |
|---|---|---|---|---|---|---|---|
| Planes de datos (2 SIM) | 5,8 | 5,8 | 57,6 | 57,6 | 1,0 / 9,6 | 1,0 / 9,6 | 1,0 |
| Reposición de sondas y cables | 3,5 | 3,5 | 3,5 | 3,5 | 0,6 | 0,6 | 0,1 |
| Reposición de conectores | 4,5 | 4,5 | 4,5 | 4,5 | 0,8 | 0,8 | 0,1 |
| Fallas de nodos, módems y fuentes | 3,8 | 3,2 | 5,0 | 4,3 | 0,6 / 0,8 | 0,5 / 0,7 | 0,1 |
| Reposición de baterías | 4,2 | 1,1 | 4,2 | 1,1 | 0,7 | 0,2 | 0,1–0,2 |
| Mantenimiento (mano de obra, estimado) | 10,0 | 8,0 | 10,0 | 8,0 | 1,7 | 1,3 | 0,4 |
| **Total anual** | **31,8** | **26,1** | **84,8** | **79,1** | **5,3 / 14,1** | **4,4 / 13,2** | **1,7–1,9** |
| Con imprevistos 10 % | 35,0 | 28,7 | 93,2 | 87,0 | 5,8 / 15,6 | 4,8 / 14,5 | 1,9–2,1 |

La partida que domina la diferencia entre B1 y B2 es el plan de datos: 120 SIM permanentes en B2 frente a 12 en B1. Con una SIM de respaldo a 25.000 COP/mes, B2 bajaría a ~54 M/año en planta (estimado); aun así, es la variante más cara.

## 5. Costo a 3 años (M COP)

Inversión inicial con imprevistos más 3 años de operación con imprevistos.

| Escala | B1 + caja | B1 + línea | B2 + caja | B2 + línea |
|---|---|---|---|---|
| Piloto | 17,5 | 23,5 | 17,0 | 23,0 |
| 1 línea | 71,7 | 65,4 | 105,5 | 99,2 |
| **Planta** | **428** | **390** | **631** | **593** |

Sin imprevistos, la planta daría 377 (B1 caja), 343 (B1 línea), 560 (B2 caja) y 526 M (B2 línea).

## 6. Comparación con el B original del informe 09

| Concepto (planta) | B original (09) | B1 + fuente por línea (F01b) | B2 + fuente por caja (F01b) |
|---|---|---|---|
| Inversión inicial sin imprevistos | ~183 M | ~265 M | ~306 M |
| Con imprevistos | ~210 M | ~304 M | ~351 M |
| Operación anual | ~26 M | ~26 M | ~85 M |
| Costo a 3 años sin imprevistos | ~261 M | ~343 M | ~560 M |
| Con imprevistos | ~290 M | ~390 M | ~631 M |

Por qué sube la inversión (B1 + línea frente al original, ~+82 M): fuentes con banco de baterías y cambio automático (+22 M sobre las fuentes centralizadas sin baterías de 09); baliza y LED por toma (+11 M); mano de obra del electricista con tendido de potencia, parametrización y pruebas (+34 M respecto de las dos partidas de 09); refuerzo Wi-Fi y repuestos (+10 M); sin vibración las sondas bajan (−9 M). La operación de B1 queda igual que en 09 porque la baja en sondas compensa las baterías. En B2 la operación se multiplica por los 120 SIM.

## 7. Abastecimiento y riesgos de costo

- **Sondas DS18B20 falsificadas:** **un estudio con 1.000 sondas de más de 70 vendedores encontró que todas las comprados en eBay y AliExpress eran falsas** (Petrich et al., 2020). Como el código ROM identifica al CERO en B, compro a distribuidores autorizados y verifico ROM únicos en recepción; el costo de esa verificación va en la mano de obra.
- **Plazos (estimado):** local 1–5 días; Mouser/DigiKey 5–10 días hábiles; router celular industrial 2–6 semanas. Los conectores IP67/IP69K y el cable apantallado son lo más lento; el cable híbrido (V2) no lo verifiqué en catálogo.
- **Sensibilidad (planta, B1 + línea, 3 años con imprevistos):** dólar +15 % → ~+3 a +6 % (estimado); tasa de daño de sondas al doble (50 %) → ~+11 M; IVA no descontable → ~+30 a +40 M sobre la parte importada (estimado); solo 40 CEROS con sonda → ~−9 M (la infraestructura por caja no baja).
- **Batería:** si la temperatura dentro de la caja pasa de 45 °C, la fuente por caja con plomo sellado sube ~+3 M/año (vida de 2 años en lugar de 3, estimado) y la de LiFePO4 exige cortar la carga; la línea tolera mejor porque el gabinete queda fuera del vapor.

## 8. [PENDIENTE] / preguntas al usuario

1. Cotizar con Claro y otro operador: plan por SIM de respaldo permanente (define B1 frente a B2 más que cualquier otro precio).
2. ¿Hay red CA cerca de cada caja? Si no, la fuente por caja pierde su ventaja de tendido y el costo sube.
3. Cotizar con electricistas la línea de mano de obra (hoy es mi estimado, 84 M en planta) y si lo asume personal interno.
4. Cotizar conector M12 IP67/IP69K con tapa, cable apantallado (V1 y V2), router celular de 2 SIM y banco de baterías.
5. Medir temperatura interna de las cajas y consumo real del prototipo (el consumo estimado puede cambiar el banco).
6. IVA descontable, partida arancelaria y vía de importación (agente de aduana); TRM de compra.
7. ¿Se ejecuta primero el piloto de 1 caja (11,5–23,5 M a 3 años según variante) para medir tasa de daño y ruido antes de comprar las 60?

## 9. Referencias (APA 7)

Battery University. (s. f.). *How heat and harsh loading reduces battery life*. https://batteryuniversity.com/article/how-heat-and-harsh-loading-reduces-battery-life

Desertcart Colombia. (2026). *ESP32-DevKitC-VE development board* [Listado de producto]. https://www.desertcart.co/products/211745514-esp32-devkitc-ve-development-board.md

Dirección de Impuestos y Aduanas Nacionales. (2026). *Oficio DIAN 0407 de 2026*. https://normograma.dian.gov.co/dian/compilacion/docs/oficio_dian_0407_2026.htm

La República. (2025). *Con decreto de emergencia económica se pagará IVA por compras de US$50 en Shein y Temu*. https://www.larepublica.co/economia/con-decreto-de-emergencia-economica-se-pagara-iva-por-compras-de-us-50-en-shein-y-temu-4300943

Noticias RCN. (2026, 5 de noviembre). *Nuevo cambio importante en el precio del dólar: así abrió hoy 5 de noviembre de 2026*. https://www.noticiasrcn.com/economia/precio-del-dolar-en-colombia-hoy-5-de-noviembre-de-2026-1078820

Petrich, C., et al. (2020). *A note on remote temperature measurements with DS18B20 digital sensors*. SINTEF / IAHR. https://sintef.brage.unit.no/sintef-xmlui/bitstream/handle/11250/2716073/IAHR_2020_CP_A+Note+on+Remote+Temperature+Measurements+with+DS18B20_Digital+Sensorsfinal.pdf

Teltonika Networks. (s. f.). *RUT286*. https://www.teltonika-networks.com/es/products/routers/rut286

Ubuy Colombia. (2026). *ESP32-DevKitC-32E* [Listado de producto]. https://www.ubuy.com.co/sp/product/PYPQ8WO2A-esp32-devkitc-32ue-development-board
