# F01b · Aclaraciones y decisiones sobre la Opción B

Fecha: 29/11/2026. En este documento reúno mis aclaraciones y decisiones del 28 y 29/11 y la respuesta de cinco informes por rol: `11_01_electronica_F01b.md`, `11_02_electrico_F01b.md`, `11_04_alimentacion_F01b.md`, `11_08_operario_F01b.md` y `11_09_costos_F01b.md`. El ajuste de la tarde (§1b) se apoya en dos informes más: `11_04b_alimentacion_por_caja_F01b.md` y `11_09b_costos_por_caja_F01b.md`. El segundo ajuste, de la noche (§1c), se apoya en `11_09c_fuente_baliza_costos_F01b.md`. Las cifras marcadas como "estimado" no tienen cotización ni medición en planta. Las fuentes de internet están citadas en cada informe.

## 1. Decisión

Elegí la **Opción B**. Un nodo fijo sobre cada caja de inverters lee los 2 GA500 por Modbus, solo en lectura. En el CERO va **solo la sonda DS18B20**: la vibración queda fuera por los golpes.

## 1c. Segundo ajuste del 29/11 por la noche (prevalece sobre §1b y §6) · informe 09c

| Tema | Decisión |
|---|---|
| Qué se cuesta | Solo lo que se agrega a la caja de inverters, que ya existe: el nodo en su caja, la fuente, la baliza, 2 LED, los conectores y el cable por toma, y 2 sondas. |
| Mano de obra | No se cuenta: la hacen los ~30 electricistas de planta como parte de su trabajo diario. |
| Batería de 9 V | No va. El reloj usa la pila de botón del DS3231. |
| Fuente | **Mean Well HDR-15-5**, de 110 V CA a 5 V y 15 W, con 80 % de eficiencia, menos de 0,3 W en vacío y rango de –30 a +70 °C. La elegí frente a la IRM-10-5 y la HLK-5M05 porque es la que menos calor produce. Va en el carril DIN de la caja de inverters, fuera de la caja sellada del nodo, y llega al nodo por un cable corto de 5 V. |
| Baliza | **RS PRO 220-5003**: 12 V, 180 mA, IP66, sin zumbador, con un elevador de 5 V a 12 V. El nodo queda en ~5 W de pico y la fuente lo cubre. Las candelas no están verificadas: mediré una muestra en planta [PENDIENTE]. |
| P1 · mantenimiento | Si pasan 24 h sin datos de la sonda, la app me avisa como administrador y yo marco a mano "mantenimiento" o "parado". Por ahora no hay un estado automático. |

**Costos con imprevistos, sin electricistas ni batería de 9 V (estimado):**

| Escala | Inversión inicial | Operación anual | 3 años |
|---|---|---|---|
| 1 caja (2 tomas) | 2,58 M COP | — | — |
| Piloto (1 caja, 2 SIM por 6 meses, ensayos) | 7,7 M COP | — | 10,3 M COP |
| 1 línea (10 cajas) | 24,6 M COP | 3,5 M COP | 35,1 M COP |
| Planta (60 cajas, 77 sondas) | 143,9 M COP | 20,2 M COP | 204,5 M COP |

Frente al §1b (planta: 224–241 M de inversión y 283–301 M a 3 años), la diferencia es la mano de obra que ya no se cuenta, ~96,6 M.

## 1b. Ajuste del 29/11 por la tarde (prevalece sobre §2, §4-P4, §5 y §6)

| Tema | Decisión |
|---|---|
| Conectividad | Uso el Wi-Fi de la compañía, que cubre toda la planta con dos proveedores de internet y conmutación automática. No compro routers ni módems, así que las variantes B1 y B2 quedan sin efecto. Las 2 SIM solo se usan en el piloto. |
| Fuente | Una fuente de 5 V independiente por caja, para evitar el efecto dominó. La fuente por línea la estudiaré después con TI. |
| Respaldo | No hay banco de baterías: si se va la energía, también se apaga el CERO y no hay nada que medir. Lo que el nodo tenía guardado se conserva y se envía al volver la energía. |
| Reloj | La pila CR2032 del DS3231 dura ~8 años o más, porque el reloj consume ~1 µA. La batería de 9 V no es necesaria: exige un regulador y su autodescarga la agota en meses. La calculo solo para el prototipo (04b). Cuidado: algunos módulos baratos intentan cargar la pila, y eso daña una CR2032. |
| Baliza | No encontré una baliza de 5 V con IP65 verificada. Quedan dos opciones: una baliza de 12 V con elevador (p. ej. RS PRO 220-5003, IP66, sin zumbador) o un LED rojo de alta intensidad con driver de corriente constante a 5 V, de ~1 W y ~40.000–90.000 COP (estimado) (04b). |

**Fuente por caja (04b):** el nodo consume ~0,8–1,3 W de media y ~3,5–5 W de pico con la baliza (estimado). Hay dos opciones:
- **Fuente de 5 V y 15 W en carril DIN**, de –30 a +70 °C: ~60.000–110.000 COP.
- **Módulo encapsulado de 5 W**, de –25 a +60 °C: ~20.000–45.000 COP. Queda cerca de su límite si la caja llega a 40–45 °C.

Falta confirmar con los electricistas de qué tensión del tablero se alimenta la fuente [PENDIENTE].

**Costos con imprevistos, todos estimados (09b):**

| Escala | Inversión inicial | Operación anual | 3 años |
|---|---|---|---|
| 1 caja (2 tomas) | 3,9–4,2 M COP | — | — |
| Piloto (1 caja, 2 SIM por 6 meses) | 8,8–9,1 M COP | 1,2 M COP | 11,4–11,7 M COP |
| 1 línea (10 cajas) | 37,6–40,4 M COP | 3,4–3,5 M COP | 47,7–50,8 M COP |
| Planta (60 cajas, 77 sondas) | 224–241 M COP | 19,5–20,2 M COP | 283–301 M COP |

- Frente al cálculo anterior (B1 con fuente por caja: 323 M de inversión y 428 M a 3 años), el costo baja unos 83–99 M en la inversión y unos 127–145 M a 3 años. Se eliminan los bancos de baterías, los routers, el refuerzo del Wi-Fi y los planes de datos.
- La cifra más incierta es la mano de obra de los electricistas: ~84 M (estimado), el 40 % de la inversión.

## 2. Aclaraciones

| Tema | Aclaración |
|---|---|
| Inverter | Es el variador de frecuencia de cada toma. Por ahora solo cuento con el GA500, que es más del 80 % de los inverters y conecta CEROS en todos los casos. |
| Conectividad | No habrá cable de datos. Siempre se usa Wi-Fi, con 2 SIM de respaldo permanente; acepto el costo mensual. |
| Cortes de red | No creo un estado "sin datos". El ESP32 guarda hasta 24 h con su RTC y reenvía los datos cuando vuelve la red. |
| Base de datos | El detalle de cada CERO se guarda ~1 mes o hasta que cierre su ciclo. Después quedan los totales y las gráficas. Se diseñará en F02a. |
| Tableros de 440 V | Los intervienen los electricistas, que también configuran el GA500. |
| Motor apagado | Ya no se envían ceros. |

## 3. Decisiones de diseño

- **Cable de la sonda:** va pegado al cable de potencia del CERO, dentro de la misma coraza.
- **Baliza roja** (visible, no audible) sobre la caja: se enciende cuando un inverter está en marcha y no tiene una sonda válida asociada.
- **Captura desde el arranque:** los datos del inverter se guardan desde que arranca, aunque la sonda se conecte después. Los picos de corriente indican si el CERO está lleno, medio o vacío de esmalte.

## 4. Respuesta a los pendientes P1–P4

| # | Pendiente | Lo que proponen los informes | Por confirmar |
|---|---|---|---|
| P1 | Detectar el mantenimiento sin acción manual | Un estado automático, "mantenimiento probable". Se activa cuando la sonda está fuera, no hay marcha durante T horas (estimado 24–72 h) y la sonda no aparece en otra toma. Una persona lo confirma después. Si solo falta la sonda, el CERO queda APAGADO, no en mantenimiento. Este estado falla en las paradas largas de planta (08). | Si acepto este estado, el valor de T y el calendario de paradas. |
| P2 | Cable definitivo de la sonda | Un cable de 3 hilos en par trenzado, con pantalla a tierra en un solo extremo. Si el ensayo falla, se usará un cable híbrido apantallado o un extensor 1-Wire. Conector M12 IP67 con tapa, de 6–15 USD por toma (estimado). El ruido del variador puede desincronizar el 1-Wire (02). | Ensayo en campo a 20, 40 y 60 Hz. Saber si el cable de potencia ya es apantallado. |
| P3 | Evitar el cruce sonda–inverter | Cada toma tiene su propio puerto 1-Wire. El nodo lee la sonda del puerto de la toma y nunca la de otra, así que el cruce del ejemplo (CERO 2 asociado al inverter 3) no puede ocurrir. Lo refuerzan un conector combinado potencia+sonda y alertas por ROM repetida, por sonda sin marcha y por correlación entre arranque y conexión (01, 08). | Si existe el conector combinado, o un enclavamiento mecánico. |
| P4 | Un circuito por caja o uno para varias cajas | Comparé cuatro variantes. B1: un ESP32 por caja, con un router celular de 2 SIM por línea. B2: un módem por caja. B3: un nodo simple por caja, con pasarela por línea. B4: un controlador central con 1-Wire largo, que se descarta por el ruido. El 1-Wire queda siempre dentro de cada caja (01). | Comparar B1 con B3 en banco. |

**Datos desde el arranque (01):** el nodo abre una "sesión de marcha" por toma. La sesión se asocia a la sonda solo si esta aparece en el mismo puerto mientras la sesión sigue abierta (ventana de ~30 min, estimada). Si no aparece, queda como sesión huérfana para revisión manual.

**Baliza (01, 08):** una baliza por caja y un LED rojo por toma. Hay un tiempo de gracia de 30–120 s (estimado) antes de encenderse. Se apaga sola cuando aparece la sonda o cuando para la marcha, y no se puede silenciar.

**Registros del GA500 (02):** el estado (0020H), la referencia de frecuencia (0024H) y la corriente (0026H) los verifiqué solo en manuales de otros modelos de Yaskawa. Las direcciones de la frecuencia de salida, la potencia y las fallas quedan [PENDIENTE] hasta confirmarlas en el manual del GA500 o en un banco de pruebas. La carga del CERO (vacío, medio, lleno) se calibra por CERO y por frecuencia, y se muestra como "estimado".

## 5. Alimentación: fuente por caja frente a fuente por línea (04)

| | Fuente por caja | Fuente por línea (centro, ≤ 40 m por lado) |
|---|---|---|
| Consumo por nodo (estimado) | ~1,5–2,5 W de media; ~12–15 W en pico (módem y baliza) | El mismo; ~20 W de media y ~60 W de pico de diseño por línea |
| Tensión y cable | Local | 24 V con 2,5 mm²: caída de ~3–5 % a 40 m. A 12 V no alcanza ni con 4 mm² |
| Alcance de una falla | 1 caja | 10 cajas. Se mitiga con ramales, un fusible por caja y una fuente de respaldo (N+1) |
| Baterías | 120–180 baterías dentro de cajas con vapor; el calor acorta su vida | 12–18 baterías en un lugar controlado |

El calor dentro de la caja acorta la vida de las baterías: en plomo-ácido sellado, la vida cae a la mitad por cada 8–10 °C más. La carga del LiFePO4 suele limitarse a 45 °C.

## 6. Costos (09, todo estimado)

| Escala | Inversión inicial con imprevistos | Costo a 3 años |
|---|---|---|
| Piloto (1 caja, 2 tomas) | 11,5–17 M COP | 17–23,5 M COP (incluye ~4 M de ensayos) |
| 1 línea (10 cajas) | 51–59 M COP | 65–106 M COP |
| Planta · B1 + fuente por línea | 304 M COP | ~390 M COP |
| Planta · B1 + fuente por caja | 323 M COP | ~428 M COP |
| Planta · B2 + fuente por línea | 332 M COP | ~593 M COP |
| Planta · B2 + fuente por caja | 351 M COP | ~631 M COP |

- La operación anual de B1 cuesta 26–32 M COP y la de B2, 79–85 M: B2 usa 120 SIM permanentes y B1, 12.
- Frente al B original (183 M de inversión y 261 M a 3 años, sin imprevistos), B1 con fuente por línea sube a ~265 M y ~343 M sin imprevistos. La subida viene de las fuentes con baterías, las balizas y los LED, la mano de obra de los electricistas (~84 M, estimado) y el refuerzo del Wi-Fi. Sin vibración, las sondas cuestan menos.

## 7. Lo que debo decidir o confirmar

1. ~~B1 o B2~~: lo resolví con el Wi-Fi de la compañía (§1b).
2. ~~Fuente~~: Mean Well HDR-15-5 desde 110 V (§1c). Falta medir la temperatura real de la caja y confirmar los 110 V disponibles.
2b. ~~Baliza~~: RS PRO 220-5003 (§1c). Falta medir su visibilidad con una muestra.
3. ~~"Mantenimiento probable"~~: lo resolví en el §1c; a las 24 h decide el administrador.
4. La ventana de asociación de la sesión de marcha, qué hacer con las sesiones huérfanas y el tiempo de gracia de la baliza.
5. Si se usa un conector combinado potencia+sonda o un enclavamiento mecánico.
6. Las direcciones de registro del GA500, con su manual o en un banco de pruebas.
7. El ensayo de ruido del cable de la sonda junto al de potencia.
8. Cotizar la mano de obra de los electricistas, el conector IP67 y el cable apantallado.
9. Los colores de las luces que ya hay en la planta.

## Referencias

Informes internos de F01b (29/11/2026), en `docs/evaluacion-opciones-captura/`: 11_01 Electrónica; 11_02 Eléctrico; 11_04 Alimentación; 11_08 Operario; 11_09 Costos. Las fuentes externas de cada cifra están en las referencias APA 7 de cada informe.
