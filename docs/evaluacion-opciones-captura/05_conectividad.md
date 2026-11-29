# 05 · Conectividad industrial: Opción A frente a Opción B

Fecha: 28/11/2026. Rol: conectividad. Lo tomado de internet va en **negrilla** con cita; lo demás es mi cálculo o estimación, marcado como tal. No modifiqué código ni ejecuté nada contra servidores.

## 1. Alcance del rol

Evalué cómo llegan los datos de la planta al backend (`POST /api/captura/lotes`) en ambas opciones: Wi-Fi de 2,4 GHz, módem celular, cableado y alternativas de radio, además del volumen de datos, la seguridad y el comportamiento ante caídas. No evalúo sensores ni base de datos (otros roles).

## 2. Hallazgos para la Opción A (un dispositivo por CERO, móvil)

- **Wi-Fi como único enlace práctico.** El dispositivo viaja con el CERO (arrastre y volteo para lavado), así que cambia de zona de cobertura. Con ~40 activos y hasta 70 equipos, la cifra de clientes por AP es la mayor: 70 dispositivos (estimado del encargo) en una planta con estructuras metálicas. Cada ESP32 mantiene una asociación Wi-Fi permanente o la reabre cada lote.
- **Roaming.** El ESP32 no hace roaming fino entre APs (el cambio ocurre al perder la señal y reasociar). Con `WiFiMulti` hoy elige la mejor red conocida y reintenta cada 30 s. En un equipo móvil, propongo medir cuántos segundos tarda en recuperar el enlace tras moverse; la cola local de 24 h absorbe esos cortes sin pérdida.
- **Caja con antena.** La caja IP65 del dispositivo, si es metálica, funciona como jaula de Faraday. **Para cajas metálicas o enlaces largos se recomienda un módulo con conector U.FL y antena externa, y se desaconseja montar el módulo dentro de una caja metálica sin separación** (NextPCB, 2025). **Una antena no transmite desde el interior de una caja metálica** (Advantech, s. f.). No encontré una cifra medida en dB para un ESP32 dentro de una caja metálica; propongo medir RSSI dentro y fuera de la caja en planta [PENDIENTE]. Si la caja es de plástico (ABS), **la prueba de una cámara RF no midió atenuación apreciable en BLE** (Novel Bits, 2022), aunque el metal cercano puede desintonizar la antena.
- **Celular en A.** Añadir módem a cada unidad (70) multiplica costo y SIM; solo se justificaría para zonas sin Wi-Fi.

## 3. Hallazgos para la Opción B (nodo fijo por caja)

- **Wi-Fi mejor condicionado.** El nodo está fijo: se puede ubicar y orientar la antena una vez, medir RSSI y fijar el AP. 60 nodos (frente a 70 móviles) implican menos clientes por AP y sin roaming. Aun así, 60 clientes permanentes en 2,4 GHz (solo tres canales sin traslape) exigen planificar APs y canales [PENDIENTE: levantamiento de sitio].
- **Caja sellada.** Mismo problema de jaula de Faraday: antena externa (U.FL) con conector estanco, o ventana de plástico/tapa no metálica. Es una decisión de una sola vez por caja.
- **Respaldo celular (propuesta del usuario).** Un módem por nodo en 60 cajas es caro; más racional es un módem celular por línea (6) actuando como enlace de respaldo compartido (puerta de enlace local) si el nodo habla con él por Wi-Fi local o Ethernet. Propongo evaluarlo, no lo he probado.
- **Cableado a futuro.** Cada caja ya recibe energía; un cable de datos permite Ethernet o RS-485 troncal por línea.

## 4. Respuesta a los interrogantes del rol

### 4.1 Módems celulares para ESP32

| Módem | Tecnología | Notas verificadas |
|---|---|---|
| SIMCom SIM7080G | LTE-M / NB-IoT | **Consumo en reposo ~10 mA, sueño 0,6 mA, PSM 3,2 µA; alimentación 2,7–4,8 V; soporta PSM y eDRX** (SIMCom, s. f.-a) |
| SIMCom SIM7600 (familia) | LTE Cat 1 / Cat 4 según variante | Mayor caudal y consumo; no encontré la hoja de datos exacta de la variante Cat 4 y comparación en igualdad de condiciones [PENDIENTE] |
| A7670 (AI-Thinker) | LTE Cat 1 | No verifiqué hoja de datos [PENDIENTE] |

Para VERTEX el caudal es muy bajo (kilobytes por lote), así que el ancho de banda de Cat 1 o Cat 4 no es necesario; la decisión depende de la cobertura disponible, no de la velocidad. Con alimentación desde la red de 440 V (Opción B) el consumo importa poco; en A, con power bank, importa más (otro rol evalúa la energía).

### 4.2 Cobertura y operadores en Colombia

- **Movistar:** **LTE-M figura en servicio, bandas 2, 4, 5 y 28, sin NB-IoT listado** (Onomondo, s. f.-a); **un artículo de 2019 afirma que la red NB-IoT/LTE-M cubría cerca de la mitad del territorio** (eSmartCity, 2019), cifra antigua.
- **Claro:** **presentó soluciones basadas en NB-IoT** (Portafolio, s. f.); estado actual [PENDIENTE: confirmar con el operador].
- **Tigo:** **solo LTE banda 4 en la lista de Onomondo; red adicional con LTE-M "validado"** (Onomondo, s. f.-a). Posible cambio por la integración con Movistar, no confirmada con otra fuente.
- Si el módem es LTE-M/NB-IoT (SIM7080G), la cobertura **dentro de la planta de Cerámicas Italia** es lo crítico (interior, estructuras metálicas): propongo una prueba con SIM prestada de cada operador, midiendo RSRP dentro de planta [PENDIENTE]. Un módem LTE Cat 1 (SIM7600/A7670) usa la red 4G general, de cobertura más amplia que LTE-M, a mayor consumo.
- Planes de datos IoT: no verifiqué tarifas. Estimado: planes de 50–500 MB/mes en el orden de unas pocas decenas de miles de COP por línea [PENDIENTE: cotizar a Claro, Movistar y Tigo].

### 4.3 Dual SIM

| Esquema | Ventaja | Inconveniente |
|---|---|---|
| Doble ranura (dos SIM físicas, p. ej. Claro + otro) | Redundancia de operador real; cambio de operador si cae uno | Pocos módems baratos con doble ranura nativa; la conmutación suele requerir comandos AT y lógica en firmware [PENDIENTE: modelos que la traigan] |
| eSIM / iSIM multi-perfil | Sin cambio físico; perfiles de varios operadores | Soporte en módems de bajo costo no verificado [PENDIENTE]; depende del proveedor |
| SIM multi-red (roaming IoT) | Una sola SIM con varias redes | **Onomondo ofrece SIM multired para Colombia** (Onomondo, s. f.-a); costo y latencia [PENDIENTE] |

Conmutación propuesta: el firmware cambia de operador tras N fallos de envío consecutivos (p. ej. 3 lotes) y vuelve al principal tras un tiempo. Lo evaluaré en la prueba, no lo he implementado.

### 4.4 Volumen de datos (cálculo propio)

Supuestos (estimados, a validar con tráfico real): lectura por minuto, lote cada 5 min = 288 lotes/día = 8.640 lotes/mes; HTTP con cabeceras ~0,5 KB por lote; primer handshake TLS con certificado ≈ 5 KB (estimado; con reanudación o conexión persistente se reduce a ~0).

| Concepto | Opción A (5 variables, 1 CERO) | Opción B (2 tomas: 2 CEROS + 2 inversores, ~16 valores/min) |
|---|---|---|
| Cuerpo JSON por lectura (estimado) | ~220 B | ~450 B |
| Cuerpo por lote de 5 lecturas | ~1,1 KB | ~2,3 KB |
| Con TLS nuevo cada lote (+0,5 KB cabeceras +5 KB handshake) | ~6,6 KB → ~57 MB/mes | ~7,8 KB → ~67 MB/mes |
| Con conexión persistente / reanudación (solo cabeceras) | ~1,6 KB → ~14 MB/mes | ~2,8 KB → ~24 MB/mes |
| Flota total (A: 70 unidades, B: 60 nodos), TLS nuevo | ~4,0 GB/mes | ~4,0 GB/mes |
| Flota total, conexión persistente | ~1,0 GB/mes | ~1,4 GB/mes |

Conclusión: por dispositivo bastan planes de pocas decenas de MB; el mayor costo del volumen es el handshake TLS, no la carga útil. Con celular, propongo lotes más grandes (hasta 120) o enviar cada 15 min para reducir el sobrecosto de TLS; el límite del endpoint ya lo permite.

### 4.5 Red de la empresa frente a red dedicada

Red corporativa: sin costo de infraestructura propia, pero depende de TI (reglas de firewall, VLAN, claves, políticas de salida a internet hacia `vertex.sinerbyte.com`). Red dedicada (APs propios en una VLAN o SSID aislado): control de canales y de clientes por AP, a costo de equipos y gestión. Para 60–70 clientes recomiendo evaluar, en el sentido de criterio, un SSID dedicado y aislado con VLAN, coordinado con TI [PENDIENTE: política de TI de Cerámicas Italia]. Aplica igual a A y B; en A el roaming entre APs de la misma red corporativa es más relevante.

### 4.6 Ethernet / PoE / RS-485 troncal (futuro, principalmente B)

- Ethernet con PoE da datos y energía por un solo cable hasta ~100 m, y elimina el Wi-Fi dentro de la caja metálica; requiere un ESP32 con PHY Ethernet o un módulo adicional [PENDIENTE: modelo]. Resuelve también la fuente junto al ESP32 (calor) si el PoE viene de un switch en el tablero.
- RS-485 troncal por línea: un maestro por línea que recoge de los 10 nodos por Modbus y sube por una sola salida. Reduce clientes de red de 60 a 6, pero añade un punto único de falla por línea y firmware nuevo. Distancias y velocidad: [PENDIENTE: verificar con norma TIA/EIA-485].
- En A no aplica: el dispositivo viaja con el CERO.

### 4.7 Alternativas de radio hacia un gateway

| Alternativa | Comentario |
|---|---|
| ESP-NOW (ESP32 a ESP32, 2,4 GHz) | Mismo espectro y misma atenuación que el Wi-Fi; sirve para nodos a un gateway por línea, sin AP. Alcance en planta metálica no verificado [PENDIENTE] |
| LoRa a un gateway | Mejor penetración (sub-GHz) y alcance; caudal muy bajo y requiere gateway y módulo por nodo. Viable para B (nodos fijos, datos pequeños); menos adecuado para vibración en bruto. Regulación y bandas en Colombia [PENDIENTE] |

No las propongo como sustitutas; las dejo como opciones si el levantamiento de Wi-Fi resulta insuficiente.

### 4.8 Seguridad

- **Hoy:** HTTPS con el paquete de certificados raíz del ESP32, `X-Dispositivo` + clave Bearer por dispositivo, comparación de SHA-256 contra `Dispositivos.clave_hash`, 401 uniforme. Es una clave por dispositivo, correcta para A.
- **Opción B:** una clave por nodo, no por CERO ni por sonda: el nodo se autentica, y la sonda (código ROM) y el puerto identifican al CERO en el cuerpo; así cambiar de toma no cambia credenciales. El backend debe validar que el `equipo` enviado corresponda a la asignación vigente (hoy lo valida contra `Dispositivos.equipo_id`; en B cambiará, rol de base de datos).
- Mejoras a considerar: rotación de claves por dispositivo, límite de frecuencia (rate limit) por dispositivo, fijar el certificado (pinning) o la CA del servidor en lugar del paquete completo, y revocación inmediata desde la consola. Con celular, el APN privado reduce la exposición pero no es necesario con TLS.
- Una flota de 60–70 claves reclama un procedimiento de aprovisionamiento (generar clave y hash, cargarla en el firmware sin que quede en git); hoy es manual (`07_registrar_dispositivo.sql`).

### 4.9 Caída de red

- **Hoy:** cola circular de 1.440 lecturas (24 h a 1/min); solo borra un lote con 2xx; reintento cada 30 s. Si la cola se llena, descarta la más antigua. Los duplicados se descartan en el servidor, así que reenviar es seguro.
- **A:** la cola local cubre cortes de Wi-Fi mientras el CERO se mueve. Con variables adicionales (vibración, corriente) la RAM podría no alcanzar para 24 h; la microSD de A resuelve eso [PENDIENTE: probar].
- **B:** igual cola por nodo, con el doble de lecturas por minuto (2 tomas); 24 h exigiría ~2× memoria o respaldo en flash/SD. El RTC mantiene el `event_time` correcto.
- Con respaldo celular, el nodo dejaría de acumular al conmutar de enlace; la métrica a medir es el tiempo hasta recuperación.

## 5. Riesgos y mitigaciones

| Riesgo | A | B | Mitigación |
|---|---|---|---|
| Atenuación por caja metálica | Alto (caja IP65 móvil) | Alto, pero se corrige una vez por caja | Antena externa U.FL, ventana no metálica, medir RSSI |
| Saturación de 2,4 GHz | 70 clientes móviles | 60 clientes fijos | SSID dedicado, planificación de canales 1/6/11, APs adicionales |
| Pérdida de enlace al mover el CERO | Alto | No aplica | Cola de 24 h; medir tiempo de reasociación |
| Dependencia de TI para la red | Sí | Sí | Acordar VLAN/SSID y reglas de salida |
| Cobertura celular en interior | Costoso por unidad | Un módem por línea posible | Prueba de RSRP con las SIM de cada operador |
| Costo de datos celulares | Bajo por unidad, alto por 70 SIM | Bajo si se comparte | Lotes mayores, conexión persistente |
| Exposición de claves | 70 claves en campo | 60 claves en campo | Rotación, revocación, rate limit |

## 6. Criterios medibles propuestos

| Criterio | A | B |
|---|---|---|
| RSSI en el punto de uso (dBm) tras la caja | [PENDIENTE: medir en la caja IP65] | [PENDIENTE: medir en la caja sellada] |
| Clientes por AP | 70 (estimado del encargo) | 60 (estimado del encargo) |
| Tiempo de reconexión tras perder el enlace (s) | [PENDIENTE: medir al mover el CERO] | [PENDIENTE: prueba de reinicio del AP] |
| Datos por dispositivo por mes, TLS nuevo por lote | ~57 MB (estimado) | ~67 MB (estimado) |
| Datos por dispositivo por mes, conexión persistente | ~14 MB (estimado) | ~24 MB (estimado) |
| Tolerancia a corte | 24 h a 1 lectura/min (hoy) | 24 h hoy; con 2 tomas necesita memoria adicional |
| Módem celular | Uno por unidad (70) si se requiere | Uno por línea (6) o por caja (60), a definir |
| % de lotes entregados sin pérdida en una semana | [PENDIENTE] | [PENDIENTE] |

## 7. Pendientes y preguntas para el usuario

1. ¿La caja del dispositivo A es metálica o de plástico? ¿Se acepta antena externa?
2. ¿TI permite un SSID dedicado para VERTEX y salida a internet hacia el servidor? ¿Hay un levantamiento de cobertura (site survey) de la línea de esmaltado?
3. Cotizar planes IoT a Claro, Movistar y Tigo y probar cobertura interior de cada operador.
4. ¿El respaldo celular en B es por nodo o por línea?
5. ¿El cable de datos futuro será Ethernet/PoE o RS-485? Definir longitudes por línea.
6. Confirmar en hoja de datos las variantes SIM7600 (Cat 1 o Cat 4) y A7670.
7. Verificar la frecuencia real de lectura de B (si la vibración se envía en bruto, el volumen cambia mucho).

## 8. Referencias (APA 7)

eSmartCity. (2019, 23 de septiembre). *Mitad del territorio de Colombia dispone de una red única IoT sobre LTE desplegada por Telefónica*. https://www.esmartcity.es/2019/09/23/mitad-territorio-colombia-dispone-red-unica-iot-sobre-lte-desplegada-telefonica

NextPCB. (2025). *ESP32 antenna design guide*. https://www.nextpcb.com/blog/esp32-antenna-design-guide

Novel Bits. (2022). *RF chamber, episode 1: Material attenuation*. https://novelbits.io/rf-chamber-episode-1-material-attenuation-public/

Onomondo. (s. f.-a). *Multi-network M2M and IoT SIM cards for Colombia and beyond*. https://onomondo.com/iot-sim/the-best-iot-sim-cards-for-colombia

Advantech. (s. f.). *White paper sobre antenas inalámbricas industriales*. https://www.advantech.com/en/resources/white-papers/d3088606-77df-4460-878a-634dae19e8ec

Portafolio. (s. f.). *Millonaria inversión de Claro a soluciones IoT en servicios públicos*. https://www.portafolio.co/negocios/millonaria-inversion-de-claro-a-soluciones-iot-en-servicios-publicos-531053

SIMCom. (s. f.-a). *SIM7080G*. https://en.simcom.com/product/SIM7080G.html
