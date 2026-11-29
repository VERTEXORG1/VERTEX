# 11_04 · Alimentación de los nodos de B: fuente por caja frente a fuente por línea (F01b)

Fecha: 29/11/2026. Rol: especialista en alimentación. Detallo dos variantes dentro de B, sin decidir por el usuario. Los datos de internet van en **negrilla** con (Autor, año); lo no verificado va como "estimado" o [PENDIENTE]. No ejecuté nada contra servidores ni bases. Sin código.

## 1. Alcance

Con las decisiones de F01b, el nodo no tiene vibración y lleva: ESP32, transceptor RS-485 (2 GA500, solo lectura), 2 sondas DS18B20, RTC con memoria de 24 h, módem celular con 2 SIM permanentes y baliza roja. Comparo (1) fuente por caja y (2) fuente por línea (centro de la línea, máx. 40 m a cada lado, 10 cajas), ambas con banco de 2–3 baterías y cambio automático. No toco los tableros de 440 V (los intervienen los electricistas) ni la base de datos.

## 2. Respuesta a los pendientes de mi rol

Mi parte de P4 (un circuito por caja o un controlador para varias): la alimentación no lo decide, pero condiciona. Con fuente por línea, un solo punto de energía por línea favorece (sin imponer) un nodo por caja alimentado en baja tensión; con fuente por caja, el nodo por caja es lo natural. Un controlador único para varias cajas concentraría además la carga en una sola alimentación (mayor alcance de falla).

## 3. Propuesta y variantes dentro de B

### 3.1 Consumo estimado por nodo (todo estimado, a medir con el prototipo)

| Bloque | Media | Pico |
|---|---|---|
| ESP32 con Wi-Fi + RS-485 + 2 DS18B20 + RTC | 0,5–0,8 W | 1,2 W |
| Módem celular registrado (2 SIM, una activa) | 0,3–0,5 W | 7–10 W (ráfagas de transmisión; ver SIMCom [PENDIENTE]) |
| Baliza roja (LED de alta intensidad, solo si hay marcha sin sonda) | 0 W (3 W encendida, estimado) | 3 W |
| Pérdida de convertidores (~15 %) | 0,2–0,3 W | 1–2 W |
| **Total por nodo** | **~1,5–2,5 W** | **~12–15 W** (módem + baliza juntos, poco frecuente) |

Corriente por nodo: a 24 V, ~0,08–0,1 A media y ~0,5–0,6 A pico; a 12 V, ~0,17–0,2 A media y ~1–1,25 A pico. Una línea de 10 cajas: ~20 W medios; pico de diseño (estimado: 3 módems y 3 balizas a la vez) ~60 W; extremo teórico ~140 W.

### 3.2 Tensión, caída y sección para 40 m

Método del informe 04 (ρ del cobre 0,0172 Ω·mm²/m, +15 % a 60 °C). Peor caso: la carga de un lado de la línea (5 cajas) concentrada al extremo de 40 m (lazo de 80 m, resistencias a 20 °C: 1,5 mm² = 0,92 Ω; 2,5 mm² = 0,55 Ω; 4 mm² = 0,34 Ω). Corriente por lado: pico de diseño 24 V ≈ 1,25 A; extremo ≈ 2,3 A; a 12 V el doble.

| Tensión y sección | Caída con pico de diseño | Caída con extremo | Lectura |
|---|---|---|---|
| 24 V, 1,5 mm² | 1,15 V (4,8 %) | 2,1 V (8,8 %) | Aceptable |
| 24 V, 2,5 mm² | 0,69 V (2,9 %) | 1,3 V (5,3 %) | Con margen |
| 12 V, 2,5 mm² | 1,4 V (11,5 %) | 2,6 V (22 %) | Insuficiente |
| 12 V, 4 mm² | 0,86 V (7,2 %) | 1,6 V (13 %) | Justo |

Como las cajas están repartidas, la caída real es de ~la mitad (estimado). Con la fuente por línea propongo 24 V y 2,5 mm² (o 1,5 mm² si se mide un pico menor); 12 V obliga a secciones mayores. Con la fuente por caja el cable DC es de pocos metros y 12 V basta. Convertidor local de entrada amplia (p. ej. 9–36 V) en cada caja absorbe caídas de varios voltios.

### 3.3 Química de batería, temperatura y vida

| Aspecto | LiFePO4 | Plomo-ácido sellado (VRLA/AGM) |
|---|---|---|
| Rango de carga/descarga publicado | **Hojas de datos de baterías de 12 V indican carga de 0 a 45 °C y descarga de -20 a 60 °C; otras admiten carga hasta 50–55 °C** (Sonepar France, s. f.; EPEVER, 2024) | Carga con compensación de temperatura del cargador; sin límite duro equivalente [PENDIENTE: hoja del modelo] |
| Efecto del calor en la vida | **Las hojas de datos citan la vida en ciclos a ~23–25 °C; no encontré curvas a 45 °C o más** (fabricantes, s. f.) [PENDIENTE: pedir curva al fabricante] | **Regla práctica: cada +8 °C reduce a la mitad la vida de una batería sellada de plomo; APC/Schneider usa +10 °C sobre 25 °C** (Battery University, s. f.; Schneider Electric, s. f.) |
| Vida a 40–45 °C interior de caja (estimado) | Menor pérdida, pero la carga debe cortarse sobre el límite | De 10 años de diseño a ~3–4 años (por la regla, estimado) |
| Humedad/golpes | Celdas selladas; BMS obligatorio | Sellada; menos riesgo ante golpe, pero pesada |
| Seguridad | Fuga térmica menos violenta que Li-ion de óxidos, no nula | Gases solo en sobrecarga; sin fuego típico |

Nota: el 6 % de diferencia entre las dos reglas (8 °C o 10 °C) y la temperatura real de la caja [PENDIENTE medir] mueven mucho el resultado. El 25 °C de diseño de plomo-ácido casi no se cumple dentro de una caja con vapor.

### 3.4 Variante 1: fuente por caja

Cada caja recibe red (120/220 V CA o salida de 24 V DC local desde un punto cercano) y lleva su fuente, un cargador y 2–3 baterías con cambio automático (diodos ideales o UPS DC), todo o parte dentro de la caja o en una segunda caja anexa.

| Aspecto | Valoración |
|---|---|
| Autonomía (2 W, banco de 2 × 12 V 7 Ah ≈ 168 Wh, 50 % utilizable en plomo) | ~40 h (estimado); LiFePO4 ~80 % utilizable ≈ 60 h. Con 3 baterías, más margen o redundancia |
| Caída de tensión | Despreciable (cable corto) |
| Alcance de una falla | Una caja (2 tomas); 1 de 60 |
| Calor | Fuente y batería en la caja sellada; se descartó la fuente junto al ESP32 por calor. Obliga a caja anexa ventilada o a bajar potencia |
| Cableado | Red CA hasta 60 cajas (tendido y protecciones por caja; el electricista decide) |
| Mantenimiento | 60 fuentes y 120–180 baterías: más inventario, revisión y cambio cada 3–5 años (según química y temperatura) |

### 3.5 Variante 2: fuente por línea con UPS DC

Una fuente 24 V (con segunda en N+1 si se decide) y banco de 2–3 baterías con cambio automático en un gabinete al centro de la línea; dos ramales de máx. 40 m, 5 cajas por ramal; fusible o disyuntor electrónico por ramal y por caja; en cada caja un convertidor aislado y un condensador de reserva para el pico del módem.

| Aspecto | Valoración |
|---|---|
| Autonomía (20 W medios; banco 24 V 20 Ah ≈ 480 Wh, 50–80 % útil) | ~12–19 h (estimado); ajustable con el tamaño del banco |
| Caída de tensión | Ver 3.2: 24 V y 2,5 mm² |
| Alcance de una falla | Fuente/banco: 10 cajas (20 tomas); ramal: 5 cajas; caja: 1 caja con protección propia. 6 puntos de energía en total |
| Calor | Fuente y baterías fuera de las cajas, en gabinete mejor ubicado; en cajas solo convertidores pequeños (~0,3–2 W de pérdidas) |
| Cableado | Red CA solo a 6 gabinetes; DC de seguridad a las cajas, con cable apantallado y lejos de la potencia del inversor |
| Mantenimiento | 6 gabinetes y 12–18 baterías; revisión centralizada; gabinete debe resistir ambiente de planta |

### 3.6 Comparación sintética

| Criterio | Fuente por caja | Fuente por línea |
|---|---|---|
| Nº de fuentes / bancos | 60 / 60 (120–180 baterías) | 6 / 6 (12–18 baterías) |
| Alcance de la falla de energía | 1 caja (2 tomas) | 1 línea (20 tomas), mitigable con ramales y N+1 |
| Calor y humedad sobre baterías | Dentro de la caja: peor | En gabinete: mejor, no libre de riesgo |
| Tendido | AC a cada caja | AC al gabinete + DC por línea |
| Mantenimiento | Disperso | Concentrado |
| Costo | [estimado, sin cotización; no calculado] | [estimado, sin cotización; no calculado] |

## 4. Riesgos y mitigaciones

| Riesgo | Variante | Mitigación propuesta |
|---|---|---|
| Baterías sobre su límite de carga en caja con vapor | 1 | Banco en caja anexa ventilada; corte de carga por temperatura; medir primero |
| Una falla de fuente apaga 10 cajas | 2 | Dos fuentes en paralelo (N+1) o fuente de reserva compartida; alarma de fuente; ramales independientes |
| Cortocircuito en una caja tira el ramal | 2 | Disyuntor electrónico o fusible por caja |
| Caída de tensión en pico con cable caliente | 2 | 24 V, 2,5 mm², convertidor de entrada amplia, condensador local |
| Ruido del GA500 sobre el cable DC y la sonda | 1 y 2 | Aislamiento galvánico, TVS, separación y apantallado |
| Envejecimiento prematuro de baterías (calor) | 1 y 2 | Elegir química y ubicación según temperatura medida; cambiar por calendario, no por falla |
| Corte de red que también apaga los GA500 | 1 y 2 | El banco solo sostiene el registro del apagón y el reloj; los 24 h de memoria del ESP32 cubren el envío |
| Transporte y almacenamiento de baterías | 1 y 2 | Política con seguridad industrial [PENDIENTE] |

## 5. [PENDIENTE] / preguntas al usuario

1. ¿Qué debe registrar el nodo cuando se va la red (solo el apagón y la hora, o seguir transmitiendo)? Define el tamaño del banco; ¿2 o 3 baterías son para redundancia o para autonomía?
2. ¿Hay red CA disponible cerca de cada caja, o solo en el tablero de la línea?
3. Medir: temperatura dentro de la caja con vapor y en el posible gabinete; consumo real del prototipo con módem y baliza.
4. ¿Dónde puede ir un gabinete "al centro de la línea" (ambiente, lavado, acceso)?
5. Confirmar con el fabricante del módem el pico de corriente y con el de baterías la curva de vida a 40–45 °C.
6. Las secciones y protecciones definitivas las confirma el electricista según la norma aplicable [PENDIENTE: norma colombiana].

## 6. Referencias (APA 7)

Battery University. (s. f.). *How heat and harsh loading reduces battery life*. https://batteryuniversity.com/article/how-heat-and-harsh-loading-reduces-battery-life

EPEVER. (2024). *LFP 2.56 kWh 25.6 V P65L2EV50* [Hoja de datos]. https://www.epever.com/wp-content/uploads/2024/10/LFP2.56KWH25.6V-P65L2EV50（EN.pdf

Schneider Electric. (s. f.). *Preguntas frecuentes FA330874: vida de la batería y temperatura*. https://www.se.com/nl/en/faqs/FA330874

Sonepar France. (s. f.). *AML9156 UK* [Hoja de datos de batería]. https://res.cloudinary.com/sonepar-fr/raw/upload/s--q_WRraeK--/v1/documents/399/AML9156_UK.pdf

Nota: autor y año de varias fuentes no los verifiqué; completar antes de usar en un entregable. El resultado de búsqueda sobre el rango de 0–45 °C proviene de hojas de datos de fabricantes distintos; confirmo el modelo exacto cuando se elija.
