# 09 · Costos y abastecimiento en Colombia (Opción A frente a Opción B)

Fecha: 28/11/2026. Rol: costos y abastecimiento. No recomiendo una opción; comparo costos y señalo en qué condiciones cada una resulta más barata.

## 1. Alcance y método

Evalué el costo total en COP por categorías (inversión inicial, instalación, operación anual y reposición a 3 años) y no por lista de repuestos. Busqué precios en proveedores con presencia en Colombia. La búsqueda web solo devolvió precios verificables en COP para unas pocas piezas; los demás valores de este documento son **estimados** míos y los marco como tal. Antes de decidir propongo pedir cotizaciones formales (ver §7).

Convención: "verificado (fuente, fecha)" = lo vi en una página; "estimado" = rango razonado por mí, sin cotización.

- **TRM de referencia:** **la TRM abrió cerca de 3.215 COP/USD el 5/11/2026** (Noticias RCN, 2026; monitoreo del Banco de la República). Uso 3.200 COP/USD como cifra redonda. No encontré la TRM del 28/11/2026 [PENDIENTE: confirmarla en el Banco de la República].
- Supuestos de cantidad: 70 CEROS, ~40 activos a la vez, 6 líneas, 60 cajas, 120 tomas.

## 2. Precios verificados y su alcance

| Pieza | Precio | Estado |
|---|---|---|
| Placa ESP32 DevKit (genérica) | **89.402 COP con envío incluido (Desertcart Colombia, 2026)**; **79.206–82.641 COP sin envío ni aduana (Ubuy Colombia, 2026)** | verificado (buscador, 28/11/2026); son revendedores con importación, no precio local |
| Acelerómetro ADXL345 | **63.908 COP por una placa Digilent (Mouser Colombia, 2026)** | verificado, pero es una placa de desarrollo de marca; el módulo genérico GY-291 no mostró precio (estimado 15.000–30.000 COP) |
| Sonda DS18B20 sumergible | Existe en uElectronics y Desertcart; **sin precio COP visible** | estimado 15.000–35.000 COP |
| Convertidor TTL a RS-485 | Disponible en uElectronics y Desertcart; sin precio COP visible | estimado 12.000–40.000 COP |
| Módem/ruteador celular industrial con RS-485 | Existen modelos con RS-485 y Modbus (**Teltonika RUT286, USR-G806s**); precios no en COP | estimado 0,45–1,2 M COP por equipo [PENDIENTE: cotizar] |
| Plan de datos M2M por SIM | **No encontré tarifas públicas de Claro** | estimado 25.000–60.000 COP por SIM al mes [PENDIENTE: cotización Claro Empresas] |
| Inversor Yaskawa GA500 | No se compra: ya existe en planta | no aplica (solo cable/conector de RS-485) |

Conclusión del apartado: el costo de componentes electrónicos es pequeño frente a lo que ya estimó el usuario para A; lo que domina es envolvente industrial, instalación, mano de obra y reposición.

## 3. Hallazgos para la Opción A

**Costo unitario.** Los componentes de cada dispositivo (microcontrolador, reloj, sonda, acelerómetro, pinza con conversor, batería externa, caja IP65 con imanes y microSD) los estimo entre 0,35 y 0,6 M COP. El valor de **1,2 M COP por unidad** que dio el usuario es plausible si incluye ensamblaje, caja industrial robusta, calibración y margen de error; lo conservo como cifra base (estimado del usuario) y lo dejo como [PENDIENTE: desglosarlo] para confirmar si hay holgura.

**Costos por categoría (70 dispositivos, estimado):**

| Categoría | Valor (COP) | Notas |
|---|---|---|
| Inversión inicial | 84 M | 70 × 1,2 M |
| Repuesto inicial (10 %) | 8,4 M | unidades de reemplazo para el arranque |
| Instalación y puesta en marcha | ~7 M | emparejar equipo, calibrar pinza, probar envío; 70 × 0,1 M |
| Operación anual | ~25 M | ver abajo |
| Reposición a 3 años | ~13 M extra | baterías externas cada ~2 años (3,5 M/año); el resto va incluido en la operación |

Operación anual de A (estimado): recarga o cambio de baterías de las ~40 unidades activas (~9 M/año de mano de obra); pérdida o daño de equipos por arrastres, lavado y caídas, que supuse en 15 % de las unidades por año (~12,6 M); baterías (3,5 M). No hay plan de datos: usa el Wi-Fi existente.

**TCO a 3 años (A, 70 CEROS):** 84 + 8,4 + 7 + 3 × 25 ≈ **175 M COP** (rango plausible 140–230 M; el factor más sensible es la tasa de daño).

## 4. Hallazgos para la Opción B

**Costos por categoría (estimado):**

| Categoría | Valor (COP) | Notas |
|---|---|---|
| 60 nodos (ESP32, conversor RS-485 aislado, protección, caja sellada, borneras, indicador luminoso) | ~39 M | ~0,65 M c/u (0,45–0,9 M) |
| 120 juegos de conector por toma (conector industrial, cable de datos al inversor, prensaestopas, sellado) | ~30 M | ~0,25 M c/u (0,15–0,35 M) |
| 70 juegos sonda + vibración + cable de 2–3 m por CERO | ~24,5 M | ~0,35 M c/u (0,25–0,6 M; el sensor de vibración robusto es lo más caro) |
| Fuentes centralizadas y cableado por línea desde el tablero | ~36 M | 6 líneas × ~6 M (4–10 M) |
| Módems celulares (1 por línea, dos SIM) | ~3 M | 6 × 0,5 M [PENDIENTE: ¿por línea o por caja?] |
| Mano de obra de instalación (tendido, cajas, pruebas) | ~40 M | estimado; 60 cajas × ~0,6 M más tendidos |
| Parametrización, puesta en marcha y pruebas | ~10 M | |
| **Inversión inicial total** | **~183 M** | más imprevistos 15 %: ~210 M |

**Operación anual de B (estimado, ~26 M):** SIM (12 SIM × 45.000 × 12 = 6,5 M); reposición de sondas y cables por golpes (~20 %/año: ~4,9 M); desgaste de conectores (~15 %/año: ~4,5 M); fallas de nodos (~5 %/año: ~2 M); mano de obra de mantenimiento (~8 M).

**Reposición a 3 años:** ya incluida en la operación (sondas, cables y conectores se reponen cada año); fuentes centralizadas podrían necesitar cambio en 5 años, fuera del horizonte.

**TCO a 3 años (B, 70 CEROS):** 183 + 3 × 26 ≈ **261 M COP** (con imprevistos ~290 M; rango plausible 200–320 M).

Observación: la inversión de B es principalmente fija (infraestructura por caja y línea), mientras que la de A crece linealmente con el número de CEROS.

## 5. Importación, impuestos y abastecimiento

**Impuestos.** **El umbral de exención de IVA para envíos urgentes bajó a US$50 en 2026 (Decreto 1474 de 2025 y oficio DIAN 0407 de 2026, citados por DIAN, 2026 y La República, 2025); por encima se causa IVA de 19 %**, calculado sobre el valor total con envío y seguro (Valora Analitik, 2025). Para compras de cientos de unidades (lote de 70 sensores o nodos) conviene importar por vía formal (declaración de importación con agente de aduana) y no por casillero; el arancel de estos componentes depende de la subpartida [PENDIENTE: partida arancelaria de módulos electrónicos y sensores]. Regla práctica para mi presupuesto: sumar 19 % de IVA más 5–15 % de logística y agente de aduana sobre lo importado (estimado). El IVA es descontable si la empresa lo puede llevar como tal [PENDIENTE: confirmar con contabilidad].

**Tiempos de entrega (estimado):**

| Origen | Tiempo |
|---|---|
| Tiendas locales (uElectronics, Vistronica, Electronilab, MercadoLibre) | 1–5 días con stock; revisar cantidad (70 unidades puede agotar existencias) |
| Mouser/DigiKey con envío a Colombia | 5–10 días hábiles |
| AliExpress y similares | 3–6 semanas; sin garantía |
| Módem industrial (Teltonika, otros) vía distribuidor | 2–6 semanas |

**Riesgos de abastecimiento.**
- **Sondas DS18B20 falsificadas:** **un estudio con 1.000 sondas de más de 70 vendedores concluyó que todas las compradas en eBay y AliExpress contenían sensores falsos, con ruido, deriva y sin EEPROM** (Petrich et al., 2020; CNX Software, 2020). Si el código ROM identifica al CERO, una falsificación con ROM duplicado o irregular rompería la identificación de B. Mitigación propuesta: comprar a distribuidores autorizados y comprobar los ROM únicos en recepción. En A el riesgo es de exactitud, no de identidad.
- **Proveedor único:** el módulo celular industrial y el sensor de vibración robusto (B), y la pinza y su conversor (A), tienen pocos proveedores locales.
- **Obsolescencia:** la placa ESP32 de 30 pines y el ADXL345 son componentes ubicuos; el riesgo es bajo, pero las placas genéricas varían entre lotes.
- **Soporte local:** los módulos genéricos no tienen garantía técnica formal; los módems de marca sí, pero con plazos de entrega mayores.

## 6. Sensibilidad (estimada)

| Escenario | A | B |
|---|---|---|
| Base: 70 CEROS, 60 cajas | 175 M (3 años) | 261 M (3 años) |
| Solo 40 CEROS activos instrumentados | ~110 M (40 × 1,2 M = 48 M + operación proporcional) | ~230 M (solo bajan sondas/vibración: −10,5 M; la infraestructura por caja no baja) |
| 30 cajas en lugar de 60 (la mitad de tomas) | sin cambio | ~170 M (nodos, conectores y tendido casi a la mitad) |
| 80 cajas | sin cambio | ~320 M |
| Tasa de daño de A al doble (30 %/año) | ~215 M | sin cambio (pero sube el reemplazo de sondas, ~+5 M) |
| Dólar +15 % (TRM ~3.700) | +4 a +8 % (componentes pequeños frente a mano de obra) | +3 a +6 % |
| Uso de módem solo en caso de falla Wi-Fi (sin SIM activa) | sin cambio | −6 M/año en datos si el plan solo se activa cuando se necesita |

Punto de cruce aproximado (con mis estimados): el costo fijo de B (~158 M entre nodos, conectores, fuentes, módems y mano de obra) frente al costo variable de A (~1,2 M por CERO) implica que, a 3 años, B solo igualaría a A si hubiera más de ~130 CEROS o si la tasa de daño de A fuera muy superior a la supuesta. Si el número de CEROS instrumentados es pequeño, o el daño de A es alto, el resultado cambia; por eso la tasa de daño y el número de cajas son las dos incógnitas que más conviene medir.

## 7. [PENDIENTE] y preguntas para el usuario

1. ¿Qué incluye exactamente el 1,2 M COP por unidad de A (ensamblaje, caja, margen)? Pido el desglose.
2. ¿Cuántas SIM y módems en B (uno por línea, por caja o solo respaldo)? Cotizar con Claro y otro operador.
3. Tasa real de daño de dispositivos por arrastre y lavado (se puede medir con 5–10 unidades piloto).
4. Costo real de mano de obra interna frente a contratista, y si hay paradas programadas para tender cable.
5. Partida arancelaria, IVA descontable y vía de importación (agente de aduana).
6. Cotizaciones de: sensor de vibración robusto, conector industrial, módem celular, fuentes y canaletas para el tendido por línea.
7. TRM de la fecha de compra.

## 8. Referencias (APA 7)

- Banco de la República. (s. f.). *Tasa de cambio representativa del mercado (TRM)*. https://www.banrep.gov.co/es/glosario/tasa-cambio-trm
- CNX Software. (2020, 13 de julio). *Report: Most DS18B20 temperature sensors sold online are fakes or counterfeit parts*. https://www.cnx-software.com/2020/07/13/fake-ds18b20-temperature-sensors-counterfeit-clones/
- Desertcart Colombia. (2026). *ESP32-DevKitC-VE development board* [Listado de producto]. https://www.desertcart.co/products/211745514-esp32-devkitc-ve-development-board.md
- Dirección de Impuestos y Aduanas Nacionales. (2026). *Oficio DIAN 0407 de 2026*. https://normograma.dian.gov.co/dian/compilacion/docs/oficio_dian_0407_2026.htm
- La República. (2025). *Con decreto de emergencia económica se pagará IVA por compras de US$50 en Shein y Temu*. https://www.larepublica.co/economia/con-decreto-de-emergencia-economica-se-pagara-iva-por-compras-de-us-50-en-shein-y-temu-4300943
- Mouser Colombia. (2026). *Acceleration sensor development tools (Digilent)*. https://co.mouser.com/en/c/embedded-solutions/engineering-tools/sensor-development-tools/acceleration-sensor-development-tools/?m=Digilent
- Noticias RCN. (2026, 5 de noviembre). *Nuevo cambio importante en el precio del dólar: así abrió hoy 5 de noviembre de 2026*. https://www.noticiasrcn.com/economia/precio-del-dolar-en-colombia-hoy-5-de-noviembre-de-2026-1078820
- Petrich, C., et al. (2020). *A note on remote temperature measurements with DS18B20 digital sensors*. SINTEF / IAHR. https://sintef.brage.unit.no/sintef-xmlui/bitstream/handle/11250/2716073/IAHR_2020_CP_A+Note+on+Remote+Temperature+Measurements+with+DS18B20_Digital+Sensorsfinal.pdf
- Teltonika Networks. (s. f.). *RUT286*. https://www.teltonika-networks.com/es/products/routers/rut286
- Ubuy Colombia. (2026). *ESP32-DevKitC-32E* [Listado de producto]. https://www.ubuy.com.co/sp/product/PYPQ8WO2A-esp32-devkitc-32ue-development-board
- Valora Analitik. (2025). *Estos son los cambios en Colombia para el tráfico postal y envíos urgentes*. https://www.valoraanalitik.com/cambios-colombia-para-el-trafico-postal-envios-urgentes/
