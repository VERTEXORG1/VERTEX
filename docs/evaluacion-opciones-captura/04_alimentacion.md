# 04 · Alimentación eléctrica de baja tensión (Opciones A y B)

Fecha: 28/11/2026. Rol: especialista en alimentación. Evalúo A y B por igual y no recomiendo una sobre otra. Lo que no verifiqué en una fuente va como "estimado" o [PENDIENTE]; los datos tomados de internet van en **negrilla** con su cita. No ejecuté nada contra servidores ni bases.

## 1. Alcance del rol

Evalué cómo se alimenta cada nodo: autonomía y riesgos del power bank en A; fuente centralizada en el tablero, distribución a 10 cajas por línea, caída de tensión, protecciones, redundancia y derrateo en B. No evalué sensores, protocolo RS-485 ni base de datos (otros roles).

Las cifras de consumo de las secciones 2 y 3 son estimaciones mías a partir de órdenes de magnitud habituales; las debo medir con el prototipo (ver sección 7).

## 2. Hallazgos para la Opción A (power bank en cada dispositivo)

### 2.1 Autonomía (estimada)

Consumo supuesto del dispositivo (ESP32 + DS3231 + DS18B20 + ADXL345 + ADS1115 + microSD), medido en la entrada de 5 V del power bank:

| Perfil | Potencia media (estimado) | Autonomía con banco de 20 000 mAh (≈ 74 Wh nominales; ~80 % utilizable a 5 V ≈ 59 Wh) |
|---|---|---|
| Wi-Fi conectado todo el tiempo | 0,9–1,2 W | 2–2,7 días |
| Wi-Fi solo al enviar el lote de 5 min, con reposo ligero entre lecturas | 0,35–0,5 W | 5–7 días |

Con ~40 CEROS activos a la vez y recarga cada 2–3 días en el perfil de Wi-Fi permanente, serían ~13–20 recargas por día; en el perfil ahorrador, ~6–8 por día [estimado]. El consumo real de Wi-Fi del ESP32 hay que tomarlo de su hoja de datos (sección "RF Current Consumption in Active Mode", Espressif Systems, s. f.) y medirlo con mi firmware.

### 2.2 Apagado automático por bajo consumo (riesgo propio de A)

**Muchos power banks cortan la salida cuando la corriente baja de un umbral que las fuentes sitúan entre ~30 y ~200 mA; Huawei documenta 80 mA, y algunos modelos traen un "modo de baja corriente" que se desactiva solo tras unas horas** (Huawei, s. f.; Pieters, s. f.). Mi dispositivo, si usa reposo ligero entre lotes, bajaría de esos umbrales y el banco cortaría la alimentación en silencio. Mitigación posible: elegir un banco con modo "siempre encendido" verificado en banco de pruebas, o añadir una carga de mantenimiento pulsada (a costa de autonomía). Debo probar el modelo exacto, pues el comportamiento varía por marca.

### 2.3 Ciclos de carga y vida útil

Estimo (valor típico de celdas Li-ion de consumo, a verificar en la hoja del banco elegido) ~500 ciclos hasta el 80 % de capacidad. A ~120 ciclos por año por unidad (recarga cada 3 días), eso da ~4 años a temperatura moderada; el calor lo acorta. Es una cifra de planificación, no un dato medido.

### 2.4 Temperatura, humedad y seguridad

- **Para una celda 18650 comercial, un estudio reporta límites del fabricante de 0 a 45 °C para carga y de -20 a 55 °C para descarga; otra celda del mismo estudio admite -5 a 50 °C para carga** (Oak Ridge/DOE, 2025, tabla 1). Los límites dependen de la celda: la hoja de datos del banco manda.
- **Una patente señala que las celdas Li-ion comerciales suelen ser poco fiables por encima de 60 °C y prácticamente ninguna sobrevive por encima de 100 °C** (USPTO, 2020).
- **Fuera del rango normal una celda puede entrar en fuga térmica (humo, fuego, explosión), y ni un buen sistema de gestión de batería, solo con voltaje y temperatura superficial, basta para impedirlo o impedir su propagación** (NREL, 2021; Jiang et al., 2023).
- Situación de VERTEX: el dispositivo viaja con un CERO que se arrastra cerca de piezas que salen a 120 °C y de vapor, se lava con agua y se voltea al suelo. Una celda Li-ion dentro de una caja IP65 cerrada no disipa calor ni humedad condensada; un golpe puede deformar la celda. Temperatura real dentro de la caja: [PENDIENTE medir con registrador].
- Carga: los bancos se recargarían en un punto de carga (humedad ambiente de la línea), idealmente fuera de la zona húmeda y caliente. Eso añade una tarea humana por unidad y un punto de fallo (que el operario olvide recargar).

### 2.5 Otras observaciones

- Baterías Li-ion y transporte/almacenamiento de ~70 unidades: concentración de energía almacenada en la planta; política de carga segura y extintor adecuado [PENDIENTE: consultar a seguridad industrial].
- La fuente única por dispositivo aísla las fallas: si un banco falla, solo cae un CERO.

## 3. Hallazgos para la Opción B (fuente centralizada y distribución por línea)

### 3.1 Consumo estimado por nodo

Hipótesis de diseño: nodo con ESP32, transceptor RS-485, 2 sondas DS18B20, 2 sensores de vibración y módem celular de respaldo.

| Bloque | Corriente (estimado) | Potencia a la salida del convertidor local |
|---|---|---|
| ESP32 con Wi-Fi (media / pico de transmisión), 3,3 V | 0,12 / 0,35 A | 0,4 / 1,2 W |
| Transceptor RS-485 (por canal de inversor), sondas y vibración | 0,03–0,06 A | 0,1–0,2 W |
| Módem celular en reposo registrado / pico de transmisión, ~3,8 V | 0,02 / ~2 A | 0,08 / ~7,6 W |
| Total, sin transmisión celular | | ~1 W |
| Total, con módem en pico | | ~9 W |

**Los módems LTE de la familia SIM7600 trabajan con una alimentación de 3,4–4,2 V y los fabricantes de tarjetas basadas en ellos recomiendan fuentes de hasta 3 A para evitar caídas y reinicios por el consumo instantáneo** (Waveshare, s. f.; DigiKey, s. f.). El valor de 2 A de pico lo tomo como orden de magnitud y lo contrasto con el documento "Hardware Design" de SIMCom [PENDIENTE: leer la tabla de consumo de la variante elegida].

Aguas arriba, con convertidor DC-DC al 85 % de eficiencia (estimado) sobre 24 V:

- media por nodo: ~1,5 W ⇒ ~0,06 A; con inversores leídos a menudo y margen, planifico 0,1 A;
- pico por nodo con módem: ~11 W ⇒ ~0,46 A; para el cálculo uso 0,5 A.

Por línea de 10 cajas: media 1,0 A, pico simultáneo (caso extremo: los 10 módems transmitiendo a la vez, improbable pues Wi-Fi es el camino principal) 5 A. Para 6 líneas: ~6 A medios, ~30 A en el extremo, es decir, ~150–200 W de fuente según el extremo que se adopte.

### 3.2 Caída de tensión (cálculo)

Método: caída = I × R de ida y vuelta, con R = ρ × (2 × L) / S, ρ del cobre = 0,0172 Ω·mm²/m a 20 °C (constante física estándar), con +15 % a 60 °C de cable caliente (estimado: coeficiente 0,0039/°C). Caso conservador: toda la carga concentrada al final del tramo. Referencia: 24 V, objetivo de caída ≤ 10 % (2,4 V).

Resistencia del lazo (ida y vuelta, a 20 °C):

| Sección | L = 5 m | L = 30 m | L = 60 m |
|---|---|---|---|
| 0,75 mm² (AWG ~19) | 0,23 Ω | 1,38 Ω | 2,75 Ω |
| 1,5 mm² (AWG ~16) | 0,11 Ω | 0,69 Ω | 1,38 Ω |
| 2,5 mm² (AWG ~14) | 0,07 Ω | 0,41 Ω | 0,83 Ω |

Caída con carga media de la línea (1 A) y con pico extremo (5 A), a 60 m, a 20 °C:

| Sección | 1 A | 5 A | % de 24 V a 5 A |
|---|---|---|---|
| 0,75 mm² | 2,8 V | 13,8 V | 57 % (inviable) |
| 1,5 mm² | 1,4 V | 6,9 V | 29 % |
| 2,5 mm² | 0,8 V | 4,1 V | 17 % |

Lectura: con la carga media (1 A) basta 1,5 mm² hasta 60 m; el pico extremo de 5 A exige 2,5 mm² o más, o repartir la carga. En la práctica las 10 cajas están repartidas a lo largo de la línea, por lo que la caída real es del orden de la mitad (estimado) y los picos de módem no coinciden. Los convertidores locales con entrada amplia (p. ej. 9–36 V, estimado como característica habitual) toleran caídas de varios voltios; lo importante es que el voltaje mínimo en el nodo, con pico y cable caliente, quede por encima del mínimo del convertidor. Alternativa para recortar la caída: distribuir a 48 V (la corriente se reduce a la mitad y la pérdida en el cable a la cuarta parte).

### 3.3 Convertidores locales, protecciones y puesta a tierra

- Convertidor DC-DC aislado en cada caja (24 V → 5 V / 3,3 V) con aislamiento galvánico, para que un fallo de aislamiento en el motor/inversor no llegue al cable de campo; los inversores GA500 inyectan ruido de modo común, por lo que propongo evaluar aislamiento también en la línea RS-485.
- Condensador de reserva local para absorber el pico del módem sin hundir la línea (dimensionado en la sección 7).
- Protecciones: fusible o disyuntor electrónico por línea (que un cortocircuito en una caja no tire las demás); fusible o PTC por caja; diodo TVS en la entrada de cada nodo (picos del inversor y del cable de 60 m).
- Alternativa: fuente aislada por cada línea con limitación de corriente, para que un fallo afecte a una sola línea.

### 3.4 Redundancia y respaldo

- **Las fuentes DIN de Mean Well (serie NDR, 24 V, 120 W, 5 A) operan entre -20 y +70 °C por convección natural, y la línea DRDN de módulos de redundancia admite configuraciones 1+1 y N+1 con protección contra cortocircuito, sobrecarga, sobretensión y sobretemperatura** (Mean Well, s. f.-a; Mean Well, s. f.-b; RS Components, s. f.). Los datos del DRDN40 (-40 a +80 °C, 40 A) provienen de listados de distribuidores; los confirmo en la hoja oficial.
- Opciones: (a) dos fuentes en paralelo con módulo de redundancia (N+1) alimentando todas las líneas; (b) una fuente por línea con una fuente de reserva compartida; (c) DC-UPS en el tablero (baterías de plomo-ácido o Li-FePO4 en la zona del tablero, no en la zona húmeda) para sostener los nodos durante cortes de red.
- Un corte de red de planta apaga también los inversores: un respaldo del nodo solo sirve para registrar que el equipo se detuvo y mantener la hora; no hay medición útil sin motor girando. Por eso la utilidad de UPS depende de los requisitos del usuario [pregunta en sección 7].

### 3.5 Alternativas de fuente

- **Tomar 24 V del tablero de control de la línea o del propio inversor**: la serie GA500 tiene salida de control de baja tensión [PENDIENTE: verificar en el manual de Yaskawa si ofrece 24 V auxiliar y cuánta corriente]. Ventajas: sin fuente nueva; desventajas: acoplamiento con el equipo vigilado (si el inversor cae, el nodo cae) y ruido, y cada caja tiene 2 inversores (¿cuál alimenta?). Lo evalúo como respaldo secundario, no como fuente principal.
- **PoE (IEEE 802.3af/at)** como opción futura: energía y datos por un cable Ethernet (hasta 100 m por tramo, valor del estándar [PENDIENTE: cita]), que encaja con el "cable de datos y energía" que ya planeo a futuro. Exige que el nodo tenga puerto Ethernet y un conmutador PoE en el tablero; ahorra el cableado de energía separado.

### 3.6 Derrateo, grado IP y condensación

- Las fuentes DIN van dentro del tablero (ambiente más fresco que la zona de lavado); aun así hay que aplicar la curva de derrateo del fabricante a la temperatura real del tablero [PENDIENTE: medir temperatura del tablero].
- Los convertidores locales van dentro de las cajas selladas: el calor propio es bajo (~1 W medio, pérdidas ~0,2 W; ~1,5 W con módem en pico), por lo que el problema de calor que descartó la fuente junto al ESP32 no se repite con convertidores pequeños, aunque aumenta con la radiación del vapor. [PENDIENTE: medir ambiente interno de caja.]
- Caja IP65 mínima por salpicaduras; IP66/67 si hay chorro directo al lavar. Prensaestopas con grado IP del conjunto, y respiradero o desecante contra condensación al enfriarse después de vapor. Los conectores de la toma de sonda/vibración también deben ser IP.

## 4. Respuestas a los interrogantes de mi rol

| Interrogante | A (power bank) | B (fuente centralizada) |
|---|---|---|
| Alimentación y redundancia | Sin red de distribución; cada unidad es independiente, la falla es local. Sin redundancia por unidad | Un punto de falla central, mitigable con N+1, fuente por línea y DC-UPS |
| Mantenimiento | ~6–20 recargas por día (estimado), lógica de puestos de carga y control de ciclos | Cableado instalado una vez; mantenimiento de fuentes, fusibles y revisión de terminales |
| Efecto del calor/vapor | Batería Li-ion en la zona caliente: límite de ~45 °C para cargar y ~55–60 °C para descargar según celda | Sin batería en planta; solo convertidores pequeños en caja |
| Riesgo de seguridad | Fuga térmica por golpe o calor, 70 baterías en circulación | Riesgo eléctrico en cableado y corrientes de falla; ruido de inversores |
| Autonomía | 2–7 días (estimado) | Continua mientras haya red; con DC-UPS, minutos u horas [PENDIENTE: requisito] |

## 5. Riesgos y mitigaciones

| Riesgo | Opción | Mitigación propuesta |
|---|---|---|
| Corte de salida por bajo consumo del banco | A | Elegir banco con modo siempre encendido, probado; carga pulsada |
| Calor y golpe sobre la celda Li-ion | A | Banco con protecciones certificadas, aislamiento térmico, alojamiento amortiguado, límite de temperatura de carga, medir ambiente real |
| Olvido de recarga (autonomía) | A | Alerta de nivel (variable `NIVEL_BATERIA` ya prevista), calendario de recarga |
| Caída de tensión al final de la línea | B | Calibre calculado (≥ 1,5–2,5 mm² a 60 m), 48 V si hace falta, convertidor de entrada amplia |
| Falla de fuente que apaga una o varias líneas | B | N+1 con módulo de redundancia, fuente por línea, alarma de fuente |
| Cortocircuito en una caja que afecta la línea | B | Fusible o disyuntor electrónico por caja y por línea |
| Picos y ruido del inversor, tierra | B | TVS, aislamiento galvánico, filtros, separación de cables de potencia y de señal |
| Pico del módem que hunde el nodo | B | Condensador de reserva local y convertidor dimensionado a ≥ 2–3 A |
| Condensación en cajas | A y B | Respiradero, desecante, juntas en buen estado |

## 6. Criterios medibles propuestos

| Criterio | A | B |
|---|---|---|
| Autonomía/continuidad | 2–7 días (estimado, a medir) | Continua con red; con DC-UPS [PENDIENTE] |
| Consumo medio por nodo | 0,35–1,2 W (estimado) | ~1,5 W medio a 24 V; ~11 W en pico con módem (estimado) |
| Caída de tensión máxima a 60 m, pico | No aplica | ≤ 10 % (2,4 V), calibre mínimo según sección 3.2 |
| Tiempo de intervención humana por unidad/semana | 2–3 recargas por unidad (estimado) | ~0 en operación; revisión periódica |
| Temperatura interior de caja bajo vapor | Medir; límite de carga ~45 °C según celda | Medir; convertidor dentro de su rango |
| Número de puntos únicos de falla | 1 por CERO | 1 central por línea o fuente, reducible con N+1 |
| Eventos de corte de alimentación en 30 días de prueba | Medir | Medir |

## 7. [PENDIENTE] / preguntas para el usuario

1. ¿Cuánto tiempo mínimo debe seguir registrando el nodo B si se va la red de planta (segundos, minutos, horas)? Define si hace falta DC-UPS.
2. ¿Hay espacio y tomas de 120/220 V en el tablero de cada línea para instalar fuentes DIN? ¿Quién autoriza la instalación (electricidad de planta)?
3. ¿Recorrido real del cable de energía desde el tablero hasta cada caja (longitud por tramo, canaletas, ambientes)? Usé 5–60 m como supuesto.
4. Medir en planta: temperatura del tablero y del interior de la caja durante el vapor; consumo real del prototipo ESP32 (con Wi-Fi y sin Wi-Fi) y pico del módem celular elegido.
5. Verificar en el manual del GA500 si tiene 24 V auxiliar útiles para alimentar el nodo.
6. Confirmar con seguridad industrial la política para baterías Li-ion en la zona de lavado y carga.
7. Confirmar el marco normativo eléctrico aplicable al cableado de baja tensión en la planta (no investigué la norma colombiana aplicable) [PENDIENTE].

## 8. Referencias (APA 7)

DigiKey. (s. f.). *SIM7600SA* [Ficha de producto]. https://www.digikey.com/en/products/detail/simcom-wireless-solutions-limited/SIM7600SA/15841464

Espressif Systems. (s. f.). *ESP32 series datasheet*. https://www.espressif.com/sites/default/files/documentation/esp32_datasheet_en.pdf

Huawei. (s. f.). *The automatic power-off protection mechanism of HUAWEI power banks*. https://consumer.huawei.com/ca/support/content/en-us00748031/

Jiang, F., et al. (2023). A critical review of lithium-ion battery safety testing and standards. *Applied Thermal Engineering, 231*, 121014. https://ui.adsabs.harvard.edu/abs/2023AppTE.23121014J

Mean Well. (s. f.-a). *Industrial power supply catalog* [Catálogo]. https://www.meanwell.com/catalog/product/files/basic-html/page29.html

Mean Well. (s. f.-b). *DRDN20/40 and ERDN20/40 redundancy modules*. https://www.mouser.in/en/new/meanwell/meanwell-drdn2040-erdn2040-modules/

National Renewable Energy Laboratory. (2021). *Li-ion battery safety* (NREL/TP). https://nrel.gov/docs/fy21osti/78128.pdf

Oak Ridge National Laboratory/U.S. Department of Energy. (2025). *Informe técnico OSTI 2585618* [Tabla 1, límites de operación de celdas 18650]. https://www.osti.gov/servlets/purl/2585618

Pieters, [nombre sin verificar]. (s. f.). *Powering low current electronics projects with power banks*. https://0110.be/posts/Powering_low_current_electronics_projects_with_power_banks

RS Components. (s. f.). *MEAN WELL redundancy module, DRDN40 series*. https://uk.rs-online.com/web/p/power-supply-accessories/1925307

U.S. Patent and Trademark Office. (2020). *High temperature Li-ion battery cells utilizing boron nitride aerogels and boron nitride nanotubes* (Patente US 10686227). https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/10686227

Waveshare. (s. f.). *SIM7600X-H 4G module*. https://www.waveshare.com/wiki/SIM7600X-H_4G_Module

Nota: autoría y año de varias fuentes no los pude verificar en el resultado de búsqueda; las marco con "s. f." o entre corchetes y debo completarlas antes de usar el informe en un entregable.
