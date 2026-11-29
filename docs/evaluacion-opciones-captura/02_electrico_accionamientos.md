# 02 · Especialista eléctrico y de accionamientos (F01)

Fecha: 28/11/2026. Alcance: Yaskawa GA500 (CIPR-GA50U4004ABA) por RS-485 MEMOBUS/Modbus, inversores no GA500, medición de corriente en A, interferencia electromagnética (EMI), normativa colombiana y seguridad en tableros de 440 V. No modifiqué nada del repositorio ni ejecuté nada contra servidores o bases.

**Limitación de esta evaluación:** no pude abrir el manual técnico del GA500 (el PDF del distribuidor supera el tamaño que mi herramienta puede descargar y la copia de ManualsLib respondió 403). Por eso las direcciones de registros que doy abajo son las que verifiqué en manuales de la misma familia Yaskawa y quedan marcadas "por confirmar en el manual del GA500" hasta contrastarlas. No las doy por verificadas para el GA500.

## 1. Alcance del rol
Evalúo, para A y B por igual, la parte eléctrica: qué se puede medir y con qué fiabilidad, qué ruido enfrentan los sensores y el bus, y qué obliga la norma. No recomiendo una opción; señalo condiciones.

## 2. Hallazgos para la Opción A (pinza SCT-013 + ADS1115 viajando con el CERO)
1. **Dónde medir.** Una pinza en la fase de salida del variador mide corriente PWM del motor. Propongo evaluar la pinza en el cable entre variador y motor (la corriente que interesa) y no en la entrada. La corriente de motor es casi sinusoidal con rizado porque la inductancia del bobinado filtra la portadora: un blog técnico indica que el contenido sobre 3–5 kHz es mínimo en la corriente aunque la tensión conmute a la portadora (Industrial Monitor Direct, s. f.-a). Es una fuente de calidad media: [PENDIENTE] contrastar con ensayo propio.
2. **Precisión.** La SCT-013 es un transformador de corriente de núcleo de hierro; su error depende de la frecuencia y de la carga (burden), y la no linealidad del núcleo aumenta el error en todos los armónicos al subir la carga secundaria (Sensors/MDPI, 2026). Las bobinas Rogowski, sin núcleo, evitan esa no linealidad pero dependen de la posición del conductor y de campos cercanos (Sensors/PMC, 2022). Consecuencia: con el motor a frecuencia variable (p. ej. 20–60 Hz) la lectura de una SCT-013 en el extremo bajo de frecuencia y bajo carga tendrá más error; no encontré datos de precisión de la SCT-013 en salida de variador. [PENDIENTE] banco de pruebas contra un instrumento de referencia (valor RMS verdadero).
3. **Muestreo.** Para obtener RMS de una corriente de variador con un ADS1115 (hasta 860 muestras/s, dato de hoja del fabricante, [PENDIENTE] citar) hay que muestrear varios ciclos; con frecuencias de salida variables el RMS por ventana fija tiene error. Un blog industrial sugiere muestreo de unos 12 kHz o más para capturar hasta el armónico 50 (Industrial Monitor Direct, s. f.-b), cifra que el ADS1115 no alcanza; para VERTEX bastaría un valor RMS aproximado orientado a "encendido/apagado y tendencia", no calidad de energía. Esa diferencia hay que declararla en el informe como estimado.
4. **Frecuencia y RPM.** La pinza no entrega la frecuencia de salida ni la velocidad; la vibración y la corriente quedan sin su "contexto de velocidad" salvo que se estime desde la propia señal.
5. **EMI sobre el dispositivo viajero.** Está junto al motor y al cable de salida del variador, que es la fuente de ruido más fuerte; el RTC, el bus 1-Wire/I2C y el ADS1115 quedan expuestos, aunque con cables cortos (decenas de centímetros) y la caja IP65 el riesgo de acoplamiento por cable es menor que en B. Riesgo residual: el cable de la pinza puede captar ruido por inducción y distorsionar la lectura del ADS1115 (señal en milivoltios).

## 3. Hallazgos para la Opción B (nodo ESP32 por caja, lectura RS-485 al GA500)
### 3.1 Qué ofrece el GA500
- Los manuales de Yaskawa documentan que los parámetros H5-01, H5-02 y H5-03 son, en la familia GA700/GA800, dirección de nodo (0425H), velocidad (0426H) y paridad (0427H) (Yaskawa, s. f.-a, según manualslib). Con **H5-01 distinto de 0** el variador responde como esclavo (Yaskawa, s. f.-a). Para el GA500 espero la misma numeración H5 pero no la verifiqué: [PENDIENTE] confirmar.
- Velocidad máxima: un documento de Yaskawa indica **115,2 kbps** para el RS-485 del GA500 (Yaskawa, s. f.-b). Terminales S+, S−, R+, R− (nombres habituales de la familia, por confirmar).
- **Máximo de esclavos:** otros manuales de Yaskawa y Omron indican **31 unidades** en RS-485 (Yaskawa, s. f.-c). En B, un nodo por caja con 2 tomas cae muy por debajo de 31; [PENDIENTE] confirmar el valor para el GA500.
- **Terminación:** la familia GA700 usa un interruptor DIP (S2) que se pone en ON en el último esclavo (Yaskawa, s. f.-a); en el GA500 el manual incluye una sección de terminación del MEMOBUS/Modbus (Yaskawa, s. f.-d) pero no pude leerla. [PENDIENTE] interruptor y posición.
- **Topología importante:** cada toma tiene un variador y un bus RS-485 propio solo si hay un nodo por toma; con dos variadores por caja ambos pueden compartir un bus (maestro = ESP32 + transceptor RS-485, esclavos con direcciones distintas). Hay que garantizar direcciones únicas dentro de cada caja, y el emparejamiento CERO–toma (hecho por el puerto) sigue siendo un tema de base de datos/firmware.

### 3.2 Registros de monitoreo (lo que sí pude verificar y lo que no)
| Magnitud | Dirección MEMOBUS | Estado de verificación |
|---|---|---|
| Frecuencia de salida (U1-02) | 0024H | Visto en tablas HV600/GA700; **por confirmar en GA500**; la unidad depende de o1-03 (Yaskawa, s. f.-e) |
| Corriente de salida (U1-03) | 0026H | Visto en tabla GA700 (0,1 A); en MEMOBUS, "8192 = corriente nominal" en otras tablas; **por confirmar en GA500** (Yaskawa, s. f.-e) |
| Voltaje de salida (referencia) | 0025H | GA500: H5-10 elige unidad de 0,1 V o 1 V para el registro 0025H (Yaskawa, s. f.-f) |
| Estado del variador 1 | 0020H | Registro de bits de estado (tabla V1000, Yaskawa, s. f.-g); por confirmar en GA500 |
| Potencia de salida | por confirmar | Un blog no oficial indica 0029H (no usar sin verificar) |
| Código de falla | por confirmar | Rastreo de fallas U2: U2-01 falla actual en 0080H, U2-04 frecuencia de salida en falla en 0083H, U2-05 corriente en falla en 0084H (manual de mantenimiento GA500, Yaskawa, s. f.-h) |
| Velocidad (RPM) | [PENDIENTE] | RPM estimada = 120 · f / polos; 1760 RPM a 60 Hz indica motor de 4 polos; el deslizamiento hace que sea estimada y no medida |
| Horas de operación/energizado | [PENDIENTE] | Monitores U4 del variador (horas de operación); dirección por confirmar |

Aviso: descarté un blog (Industrial Monitor Direct, s. f.-i) cuyas fórmulas de direccionamiento contradicen los manuales oficiales (H5-02 en 0x02BE frente a 0426H).

### 3.3 Solo lectura y efecto sobre el mando
- El código de función 03 (leer registros) es de solo lectura; basta no emitir funciones 06 o 16 (escritura). Hay que ser prudente: en la familia Yaskawa, parámetros de comunicación y de origen del mando están en los grupos b1 (fuente de referencia y de marcha) y H5; **habilitar H5-01 no cambia la fuente de mando**, que sigue en b1-01/b1-02 (por confirmar en GA500). El riesgo real es el contrario: si alguien configura la fuente de mando como "comunicación", un maestro RS-485 podría arrancar o parar el motor. Propongo que el firmware solo emita lecturas (códigos 03/04), que el nodo no tenga lógica de escritura y que se documente b1-01/b1-02 = terminales como requisito de puesta en servicio. [PENDIENTE] verificar con TI/mantenimiento.
- **Cambio de parámetros del variador.** Requiere intervenir H5 en cada GA500 (una vez, con teclado). Es una modificación de configuración de la máquina que necesita autorización de mantenimiento.
- **Tiempo de espera (comunicación).** Si el nodo deja de consultar, el GA500 puede tener una alarma de tiempo de espera (CE) cuando la fuente de mando es comunicación (por confirmar H5-09 y comportamiento cuando no es la fuente).

### 3.4 Inversores que no son GA500
- La familia Yaskawa comparte MEMOBUS/Modbus RTU, pero el **mapa de registros cambia entre modelos** (V1000, J1000, A1000, GA700, GA800): los manuales de cada serie tienen su propia tabla de datos (Yaskawa, s. f.-g; s. f.-j). Algunos registros de estado (p. ej. 0020H) se repiten, otros no; no encontré una tabla común verificada.
- Otras marcas (ABB, Siemens, Danfoss, Schneider) usan mapas distintos, a veces propietarios (Modbus con registros de parámetros distintos). [PENDIENTE] inventariar marcas y modelos reales (<20 % del total).
- **Propuesta para evaluar:** mapa configurable por perfil de inversor (tabla de perfiles: dirección, factor de escala, tipo de dato, código de función) y selección del perfil por toma; una toma sin perfil usaría solo un respaldo de corriente por pinza. Cada perfil nuevo exige prueba con el equipo real.
- Los parámetros de comunicación (velocidad, paridad, dirección) del variador deben coincidir con el nodo; con 30–40 variadores activos es un trabajo de puesta en servicio por variador.

### 3.5 EMI en B
- El nodo está en la caja junto a variadores, que son la mayor fuente de ruido del entorno. Un sistema con cableado RS-485 de par trenzado apantallado de 100–120 Ω es el estándar (Industrial Monitor Direct, s. f.-k), con una sola conexión de pantalla a tierra para evitar bucles (AutomationDirect Community, s. f.; IEWC, s. f.). Las distancias de separación citadas varían (300 mm para motores <10 kW, 600 mm entre 10 y 100 kW, cruces a 90°; Industrial Monitor Direct, s. f.-l); como son fuentes secundarias, las trataría como orientación y no como valor de diseño.
- El cable motor-variador debe ser apantallado tipo VFD (Automation.com, s. f.). Filtros, aislamiento en el convertidor RS-485 y ferritas ayudan contra ruido de modo común (Industrial Monitor Direct, s. f.-m).
- **El sensor 1-Wire (DS18B20) y el de vibración viajan 2–3 m** desde el CERO hasta el nodo, por un cable que además se arrastra y recibe golpes. 1-Wire es sensible al ruido y a la longitud; con 2–3 m es viable pero requiere cable apantallado, y se puede acortar/proteger con un adaptador local. [PENDIENTE] ensayo de campo.

## 4. Respuesta a los interrogantes de mi rol
| Interrogante | A | B |
|---|---|---|
| Magnitudes disponibles | Corriente aproximada por pinza; sin frecuencia/RPM | Frecuencia, corriente, voltaje, potencia, estado, fallas y horas del propio variador (direcciones por confirmar) |
| Precisión de corriente | Limitada por SCT-013 y armónicos; [PENDIENTE] ensayo | Valor interno del variador (precisión [PENDIENTE] según manual) |
| Dependencia del inversor | Ninguna | Alta (mapa por modelo y marca; >80 % GA500) |
| Intervención en el tablero | Ninguna (la pinza abraza un cable) | Sí: variador (H5) y cableado RS-485 en cada toma |
| EMI | Cable de pinza corto; dispositivo junto al motor | Bus RS-485 y cables de sensores cerca de variadores |
| Interferencia sobre el equipo | Ninguna | Debe mantenerse en solo lectura |

## 5. Normativa colombiana y seguridad
- **RETIE:** rige la Resolución 40117 de 2024 del Ministerio de Minas y Energía, en vigor desde el 3 de abril de 2024, con un periodo de transición de 15 meses que la Resolución 40304 de 2025 amplió (Ministerio de Minas y Energía, 2024; Resolución 40304, 2025). Observé también una Resolución 40284 de 2026 cuyo Libro 2 incluye un artículo 2.3.31 sobre tableros y celdas (Ministerio de Minas y Energía, 2026); no leí su contenido: [PENDIENTE] confirmar vigencia y requisitos aplicables a cajas de instrumentación dentro de tableros de 440 V.
- **NTC 2050** (Código Eléctrico Colombiano, basado en el NEC): [PENDIENTE] verificar artículos aplicables (conductores, protecciones, puesta a tierra y canalizaciones en tableros).
- **Opción A** no abre tableros ni toca el circuito de potencia (la pinza abraza un cable), de modo que el riesgo normativo se limita al equipo móvil. Aun así, la caja con imanes y power bank debe revisarse (batería de litio dentro de un ambiente con humedad y calor) [PENDIENTE] norma aplicable.
- **Opción B** instala cajas y cableado dentro o junto a tableros de 440 V: requiere trabajo con personal competente, procedimiento de bloqueo y etiquetado (LOTO), medición de ausencia de tensión y cajas con grado de protección adecuado (IP65 o superior, según ambiente). Habría que obtener la dictaminación del trabajo según el RETIE [PENDIENTE]. Con variadores, además, hay que esperar la descarga del bus de CC antes de abrir (tiempo indicado en el manual del variador, [PENDIENTE]).
- **Seguridad:** solo personal autorizado interviene tableros; los parámetros H5 se cambian con el motor detenido y con permiso de mantenimiento.

## 6. Riesgos y mitigaciones
| Opción | Riesgo | Mitigación |
|---|---|---|
| A | Pinza imprecisa con PWM y frecuencia variable | Ensayo contra referencia; usar corriente solo para "encendido" y tendencia; evaluar Rogowski |
| A | Ruido en la señal de la pinza | Cable corto, apantallado, filtro RC |
| B | Mapa de registros distinto en inversores no GA500 | Perfiles configurables; respaldo por pinza |
| B | Comando de escritura accidental | Firmware solo lectura; fuente de mando en terminales |
| B | Ruido RS-485 y 1-Wire | Par trenzado apantallado, una sola tierra, separación, aislamiento |
| B | Cableado dentro de tableros 440 V | Personal competente, LOTO, verificar RETIE/NTC 2050 |
| B | Configuración H5 en 40+ variadores | Plantilla de puesta en servicio y lista de verificación |

## 7. Criterios medibles propuestos
| Criterio | Cómo medirlo | A | B |
|---|---|---|---|
| Error de corriente RMS | Banco con instrumento de referencia, 20–60 Hz, 25–100 % de carga | [PENDIENTE] | [PENDIENTE] (valor del variador) |
| Tasa de lecturas válidas | % de consultas/muestras sin error en 7 días | [PENDIENTE] | [PENDIENTE] |
| Errores de CRC/tiempo de espera RS-485 | Contador por hora cerca de variador | no aplica | [PENDIENTE] |
| Variables obtenidas por CERO | Cuenta | corriente + temperatura + vibración | además frecuencia, voltaje, potencia, estado, falla |
| Cobertura de inversores | % de tomas con perfil de registros | 100 % (sin depender) | ≥80 % GA500 estimado, resto [PENDIENTE] |
| Intervenciones en tableros | Número de cajas y variadores intervenidos | 0 | 60 cajas × variadores (estimado) |
| Cumplimiento normativo | Lista de verificación RETIE/NTC 2050 | [PENDIENTE] | [PENDIENTE] |

## 8. [PENDIENTE] / preguntas para el usuario
1. ¿Cuántos inversores no GA500 y de qué marcas/modelos hay (V1000, J1000, otras)?
2. ¿Autoriza mantenimiento configurar H5 en los GA500 y cuál es hoy la fuente de mando (b1-01/b1-02)?
3. ¿Puedo disponer de un GA500 para leer su tabla MEMOBUS completa y confirmar direcciones, terminación y máximo de esclavos?
4. ¿Qué distancia real hay entre variador, caja y CERO y qué frecuencia portadora usan los variadores?
5. ¿Quién tramita la dictaminación RETIE de cableados nuevos en tableros?

## 9. Referencias (APA 7)
- AutomationDirect Community. (s. f.). *Is it the noise from VFD?* https://community.automationdirect.com/s/question/0D53u00002AhhxPCAR/is-it-the-noise-from-vfd
- Automation.com. (s. f.). *Factors to consider in cabling a reliable VFD system.* https://www.automation.com/article/factors-to-consider-in-cabling-a-reliable-vfd-syst
- IEWC. (s. f.). *Managing control cable in high EMI environments.* https://www.iewc.com/resources/technical-guide/managing-control-cable-in-high-emi-environments
- Industrial Monitor Direct. (s. f.-a). *Standard CTs with VFDs: High-frequency current measurement accuracy.* https://industrialmonitordirect.com/blogs/knowledgebase/standard-cts-with-vfds-high-frequency-current-measurement-accuracy
- Industrial Monitor Direct. (s. f.-b). *Standard CTs with VFDs: High-frequency current measurement accuracy.* (mismo documento que -a; recomendación de muestreo.)
- Industrial Monitor Direct. (s. f.-i). *Yaskawa V1000 MEMOBUS parameter address calculation for Modbus.* https://industrialmonitordirect.com/blogs/knowledgebase/yaskawa-v1000-memobus-parameter-address-calculation-for-modbus (descartada por inconsistente)
- Industrial Monitor Direct. (s. f.-k). *RS-485 cable selection: Why twisted shielded pair is required.* https://industrialmonitordirect.com/blogs/knowledgebase/rs-485-cable-selection-why-twisted-shielded-pair-is-required
- Industrial Monitor Direct. (s. f.-l). *Resolving RS-485 Modbus network noise from VFD interference.* https://industrialmonitordirect.com/blogs/knowledgebase/resolving-rs-485-modbus-network-noise-from-vfd-interference
- Industrial Monitor Direct. (s. f.-m). *Resolving Modbus RTU RS-485 noise from 440V cable routing.* https://industrialmonitordirect.com/blogs/knowledgebase/resolving-modbus-rtu-rs-485-noise-from-440v-cable-routing
- Ministerio de Minas y Energía. (2024). *Resolución 40117 de 2024 (RETIE).* https://cancilleria.gov.co/normograma/compilacion/docs/resolucion_minminas_40117_2024.htm
- Ministerio de Minas y Energía. (2025). *Resolución 40304 de 2025.* https://normograma.dian.gov.co/dian/compilacion/docs/resolucion_minminas_40304_2025.htm
- Ministerio de Minas y Energía. (2026). *Libro 2, Resolución 40284 de 2026.* https://www.minenergia.gov.co/documents/15920/Libro-2-Resolucion-40284-23-06-2026.pdf
- Sensors/PMC. (2022). *Rogowski coils with distorted signals* [artículo]. https://pmc.ncbi.nlm.nih.gov/articles/PMC8749648
- Sensors/MDPI. (2026). *Inductive current transformers and harmonics* [artículo]. https://www.mdpi.com/1424-8220/26/11/3546/xml
- Yaskawa. (s. f.-a). *GA700/GA800 Technical Manual: H terminal functions, H5 parameters.* https://www.manualslib.com/manual/1342671/Yaskawa-Ga700.html?page=462
- Yaskawa. (s. f.-b). *GA500 communication specifications* (documento hallado por búsqueda; [PENDIENTE] URL exacta de la fuente de 115,2 kbps).
- Yaskawa. (s. f.-c). *V7 y otros: MEMOBUS/Modbus control.* https://www.manualslib.com/manual/1391408/Yaskawa-V7.html?page=68
- Yaskawa. (s. f.-d). *GA500 Technical Reference.* https://assets.acdcdrives.co.uk/uploads/pdfs/ga500/ga500_technical-manual.pdf
- Yaskawa. (s. f.-e). *GA700 y HV600: MEMOBUS/Modbus Communications.* https://www.manualslib.com/manual/1342671/Yaskawa-Ga700.html?page=244
- Yaskawa. (s. f.-f). *GA500: H5-10, registro 0025H.* https://www.manualslib.com/manual/3372202/Yaskawa-Ga500.html?page=141
- Yaskawa. (s. f.-g). *V1000: MEMOBUS/Modbus Data Table.* https://www.manualslib.com/manual/1376585/Yaskawa-V1000.html?page=373
- Yaskawa. (s. f.-h). *GA500: U Monitors.* https://www.manualslib.com/manual/3372202/Yaskawa-Ga500.html?page=174
- Yaskawa. (s. f.-j). *J1000: MEMOBUS/Modbus Data Table.* https://www.manualslib.com/manual/1188409/Yaskawa-J1000.html?page=224
