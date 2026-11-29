# 11_08 · Experiencia del operario, F01b (Opción B detallada)

Fecha: 29/11/2026. Rol: experiencia del operario. Sin código y sin vibración (en el CERO solo va la sonda DS18B20). Dentro de B comparo variantes, sin decidir por el usuario.

## 1. Alcance

Detallo cuatro temas: la baliza roja, cómo lograr que el operario siempre conecte la sonda, el pendiente P1 (detectar el mantenimiento sin acción manual) y la tabla de escenarios de error. Parto de mi informe 08 (luces, conectores, lavado) y de las decisiones del encargo F01b. Los datos con respaldo externo vienen en **negrilla**; lo demás es propuesta mía o estimado sin medición. No probé nada en planta.

## 2. Respuesta a los pendientes de mi rol

### 2.1 Baliza roja visible (no audible)

| Aspecto | Propuesta |
|---|---|
| Ubicación | Una baliza por caja sobre la tapa, en lo alto, visible desde todo el pasillo; más un LED rojo por toma, junto al conector de esa toma, que dice cuál de las dos falla. La baliza llama la atención; el LED de toma indica dónde. |
| Visibilidad en planta | Lente translúcido IP65 o superior, resistente a salpicadura y vapor; luz LED de alto brillo y destello (no fija) para distinguirla de otras luces de la planta [PENDIENTE: revisar qué luces ya existen en la línea y su color]. |
| Qué entiende el operario | Un solo mensaje: "hay un CERO girando sin sonda; conecta o revisa el cable". Un cartel plastificado junto a la caja con tres líneas (rojo = falta sonda; apagado = todo bien; ámbar = avisar). El código de colores sigue la lógica de IEC 60073, que asigna significados a los colores de los indicadores (IEC, 2002); las fuentes secundarias discrepan en detalles, por lo que el cartel local manda sobre la norma. |
| Cuándo se enciende | Cuando el inverter de esa toma reporta marcha (frecuencia de salida mayor que cero o corriente sobre un umbral) y no hay sonda válida asociada a esa toma durante más de N segundos (gracia de 30 a 60 s estimada, para dejar conectar tras arrancar). |
| Cuándo se apaga | Solo por una causa real: (a) aparece una sonda válida en esa toma, o (b) el inverter deja de reportar marcha. Nunca por silenciado manual ni por tiempo, para que no se ignore. |
| Qué no hace | No suena y no vibra. No se enciende con el motor apagado (ya no hay ceros que enviar y no hay nada que corregir). |

Variante de señal (dentro de B): (i) solo baliza por caja más LED por toma, como arriba; (ii) solo LED por toma, más barato y sin visibilidad a distancia. La baliza evita que el operario tenga que acercarse; el LED por toma evita la confusión entre las dos tomas.

La regla de mi informe 08 se mantiene: el rojo se enciende solo cuando el operario puede resolver el problema en el momento, para evitar falsas alarmas que se aprenden a ignorar.

### 2.2 Lograr que el operario siempre conecte la sonda

El olvido (lapso) es el error más probable porque el CERO funciona igual sin sonda. Propongo capas, de la más fuerte a la más débil:

| Capa | Medida | Variante dentro de B | Efecto |
|---|---|---|---|
| 1. Física | Conector híbrido: la sonda y la potencia terminan en un solo conector o en dos conectores que se trabaron entre sí (el de la sonda no se puede soltar si el de potencia está puesto) | Híbrido único / dos conectores con enclavamiento mecánico | Si no hay potencia sin sonda, el olvido desaparece. Un conector que solo encaja de una forma exige menos capacitación y es más confiable (Machine Design, s. f.). |
| 2. Cable solidario | Sonda y potencia en la misma coraza (decisión ya tomada), así que el cable de sonda llega con el de potencia | Cable fijo al CERO | Un solo cable que manipular; el operario no "recuerda" otro. |
| 3. Posición | El conector de la sonda al lado del de potencia en la toma, con la misma marca de color y número de toma | Rótulo e ícono | Reduce el cruce entre tomas. |
| 4. Indicador | Baliza roja y LED de toma (2.1) | Obligatoria | Si las capas anteriores fallan, el olvido se ve en segundos. |
| 5. Procedimiento | Tres pasos de arranque: conecta sonda, conecta potencia, verifica que el LED esté apagado o verde | Cartel | Respaldo; no se debe depender solo de esta capa. |
| 6. Indicadores de gestión | Registro de minutos con baliza roja por toma y por turno; informe semanal | Consola | Detecta hábitos de olvido repetidos. |

Condición: el enclavamiento mecánico (capa 1) exige un conector de potencia y de sonda diseñados juntos; hoy no verifiqué que exista comercialmente [PENDIENTE: consultar con electricistas y proveedores si se puede enclavar mecánicamente o si es un conector híbrido a medida]. Si no existe, la baliza (capa 4) pasa a ser la protección principal.

### 2.3 P1: detectar el mantenimiento sin acción manual

Premisa: la sonda ausente significa APAGADO, no mantenimiento. El sistema solo ve: estado y marcha del inverter, si la sonda (código ROM) está presente y en qué toma, la temperatura de la sonda y el tiempo.

| Regla | Condición | Aciertos | Fallos |
|---|---|---|---|
| R1. Apagado | Inverter sin marcha, con o sin sonda | Cubre el caso normal; coincide con la decisión de que sonda ausente = APAGADO | No distingue apagado de mantenimiento |
| R2. Sonda sale de la toma y no vuelve | Sonda desaparece del nodo y reaparece en ninguna toma durante X horas | Cubre un CERO retirado a taller o guardado | Sirve también para un CERO que simplemente se desconectó al fin de turno |
| R3. Sonda reaparece en otra toma | Misma ROM detectada en otro puerto o nodo | Detecta traslado de CERO, no mantenimiento | No explica por qué se trasladó |
| R4. Tiempo largo apagado | Inverter sin marcha más de T horas (T estimado entre 24 y 72 h, parámetro) | Sin acción del operario; separa paradas cortas de largas | Un fin de semana o festivo parece mantenimiento; un CERO en mantenimiento corto parece apagado |
| R5. Patrón de lavado | Sonda desconectada de 30 a 120 min, temperatura de la sonda en caída fría antes de desconectar, y reaparece | Detecta lavado como evento esperado, no falla | La duración varía; no es confiable sola |
| R6. Falla del inverter | Código de falla del GA500 | Mantenimiento correctivo probable (el inverter reporta fallas; el encargo lo prevé) | No cubre el mantenimiento preventivo ni el del motor |
| R7. Corriente sin sonda con marcha | Es la baliza roja | Define "falta sonda", no mantenimiento | No es mantenimiento: es un olvido |

Propuesta: un estado "apagado" por defecto y un estado automático "mantenimiento probable" que se asigna solo si se cumplen juntas R2 (sonda fuera) y R4 (sin marcha por T horas) y la sonda no reapareció en ninguna toma (no R3 ni R5). Se muestra con la etiqueta "probable" y se confirma o corrige después desde la consola, sin que el operario tenga que hacer nada. Si la sonda vuelve, el sistema retira la etiqueta y conserva el historial. Falla conocida: se confundirá un apagado largo (cierre de planta) con mantenimiento; se mitiga con un calendario de paradas de la planta [PENDIENTE: pedirlo al usuario] y con T configurable. No encontré fuentes externas verificadas para estos umbrales; son estimados y se calibran con datos reales.

## 3. Propuesta y variantes dentro de B

Propuesta: (1) enclavamiento o conector híbrido si es viable, o en su defecto sonda junto a la potencia con baliza roja y LED por toma; (2) asociación sonda-toma por puerto de entrada (la sonda se lee por el canal de su propia toma), no por coincidencia de tiempos; (3) "mantenimiento probable" automático por R2 más R4, con confirmación posterior.

Cruce sonda-inverter (P3), con el ejemplo del encargo: CERO 1 en toma 3 y CERO 2 en toma 4, ambos encendidos, y se conecta primero la sonda del CERO 2. Si cada toma lee solo su propio canal de sonda, esa sonda llega a la toma 4 (donde está su potencia) y nunca se asocia al inverter 3; la toma 3 queda con baliza roja hasta que se conecte la sonda del CERO 1. El cruce solo puede ocurrir si el operario enchufa la sonda en la toma equivocada; el conector enclavado o híbrido lo evita físicamente. Variante sin enclavamiento: contraste de verificación en el arranque (la corriente del inverter sube cuando arranca el CERO y la sonda de esa toma empieza a subir de temperatura) para marcar "asociación no confirmada" si no coinciden en minutos; es débil porque la temperatura responde lentamente [PENDIENTE: validar en planta].

## 4. Escenarios de error

| Escenario | Qué ve el sistema | Qué ve el operario | Resultado esperado |
|---|---|---|---|
| Sonda en toma equivocada | Sonda aparece en toma sin marcha; la toma con marcha no tiene sonda | Baliza roja en una toma y LED apagado en la otra | Se corrige moviendo el conector; el enclavamiento lo impide; datos del inverter conservados desde el arranque |
| Sonda dañada | ROM ausente o lecturas inválidas con marcha | Baliza roja | Se cambia la sonda; la consola asigna la nueva ROM al CERO con historial |
| CERO trasladado | Misma ROM en otro puerto o nodo | Ninguna acción | Se registra traslado (R3); la asociación sigue a la ROM, el inverter al puerto |
| Lavado | Sonda desaparece 30 a 120 min, sin marcha | Ninguna (inverter sin marcha: sin baliza) | Estado apagado o lavado probable; sin alarma |
| Sonda conectada tarde | Marcha desde el arranque sin sonda; sonda aparece después | Baliza roja tras la gracia, luego se apaga | Datos del inverter desde el arranque se conservan y se unen al CERO al aparecer la sonda; sin hueco de corriente |
| Dos CEROS arrancando a la vez (ejemplo del encargo) | Dos marchas simultáneas; sondas llegan en distinto orden | Baliza roja en la toma sin sonda | La asociación por puerto evita cruzar la sonda del CERO 2 con el inverter 3 |
| Corte de red | Nodo con RTC guarda hasta 24 h | LED ámbar de "sin conexión" | Reenvío al volver, sin pérdida; no cambia el estado a "sin datos" |
| Corte de energía | Nodo apagado; inverter también sin tensión | Todo apagado | Al volver, el nodo reinicia, retoma la lectura y el RTC conserva la hora; los CEROS que seguían en marcha se leen otra vez desde el arranque del inverter |

## 5. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Baliza ignorada por costumbre o por exceso de alarmas | Solo se enciende si hay acción posible; sin silenciado; revisión semanal del tiempo en rojo |
| Cable de sonda cortado o arrastrado al mover el CERO | Alivio de tracción, desconexión limpia, sonda de repuesto lista |
| Enclavamiento imposible de conseguir | Baliza y LED por toma como protección principal |
| "Mantenimiento probable" mal clasificado en paradas largas | Calendario de paradas y T configurable; etiqueta "probable" corregible |
| Cruce de sonda en tomas contiguas | Asociación por puerto; rótulo y color por toma; conector enclavado si es viable |
| Guantes gruesos dificultan el conector | Probar conectores con tuerca grande [PENDIENTE: guantes reales] |

## 6. [PENDIENTE] / preguntas al usuario

1. ¿Existen luces de color rojo en la línea que se confundan con la baliza? ¿Qué color usan hoy?
2. ¿Quién conecta y lava los CEROS (mismo operario)?
3. ¿Aceptas el estado "mantenimiento probable" automático con etiqueta y corrección posterior, o prefieres solo "apagado" hasta que el administrador confirme?
4. ¿Hay calendario de paradas de planta (festivos, cierres) para calibrar T?
5. ¿Los electricistas pueden consultar a un proveedor un conector híbrido o con enclavamiento potencia-sonda?
6. Prueba piloto con operarios para medir tiempos, errores y comprensión de la baliza.

## 7. Referencias

International Electrotechnical Commission. (2002). *IEC 60073:2002 Basic and safety principles for man-machine interface, marking and identification: Coding principles for indicators and actuators*. https://webstore.iec.ch/publication/587

Machine Design. (s. f.). *Poka-yoke designs make assemblies mistakeproof*. https://www.machinedesign.com/archive/poka-yoke-designs-make-assemblies-mistakeproof
