# 08 · Experiencia del operario y factores humanos (Opción A frente a Opción B)

Fecha: 28/11/2026. Rol: experiencia del operario en planta. No evalué la interfaz de software (otra fase); solo el flujo del operario y las señales en campo. No recomiendo una opción sobre otra; la decisión es mía y la dejo para después de reunir los informes de los demás roles.

## 1. Alcance del rol

Evalué qué hace físicamente el operario con cada opción, qué errores son previsibles, cómo evitarlos con diseño (poka-yoke) y qué señales luminosas necesita para saber, sin computador, si la captura funciona. Incluí la carga de trabajo del administrador al asignar o cambiar sondas.

Marco conceptual: Reason (1990) distingue deslices y olvidos (la intención era correcta, la ejecución falló) de equivocaciones (la intención era errónea); Norman (2013) propone restricciones físicas, forzar funciones y retroalimentación visible. Los cito por conocimiento previo de los autores; no los verifiqué en línea en esta sesión [PENDIENTE: verificar páginas y ediciones]. El poka-yoke, introducido por Shingo en 1986, busca que el error **no llegue a convertirse en defecto** mediante alertas o controles físicos (Berkeley P2SL, s. f.); **los productos que encajan de una sola forma exigen menos capacitación y son más confiables** (Machine Design, s. f.).

## 2. Hallazgos para la Opción A (dispositivo que viaja con el CERO)

Flujo del operario por CERO:

| Paso | Acción | Error previsible | Efecto en el dato |
|---|---|---|---|
| 1 | Cargar o cambiar el power bank (periodicidad [PENDIENTE], depende del consumo y la capacidad) | Olvido (lapso): no cargar; dejar el power bank sin cargar en el cajón | Hueco de datos, que el cálculo de estados interpreta como mantenimiento si dura más de 30 min |
| 2 | Montar la caja con imanes sobre el CERO | Montaje en sitio erróneo (vibración distinta), imán flojo o suciedad metálica bajo el imán | Vibración contaminada o caja que cae al arrastrar |
| 3 | Verificar que transmite | Omitir la verificación; no entender la señal | Dato perdido sin que nadie lo note hasta el dashboard |
| 4 | Lavado y volteo del CERO | Dejar la caja montada al voltear; golpe a la caja; agua a presión sobre la caja | Daño físico, golpes en la vibración |

Puntos propios de A:
- **Identidad:** el CERO y el dispositivo viajan juntos, así que el operario no necesita emparejar nada; el riesgo es el contrario: que el dispositivo de un CERO acabe montado en otro (cajas intercambiables sin marca visible). Mitigación: rótulo grande con el código del CERO en la caja y en el equipo.
- **Carga de trabajo distribuida:** hay tantas tareas de carga como dispositivos activos (hasta ~40 simultáneos según el encargo, ~70 en total); es la tarea recurrente que más depende de la disciplina humana.
- **Sin conectores de campo:** el cable de sonda y vibración es interno al dispositivo, de modo que desaparece el error de "toma equivocada", pero el montaje/desmontaje con imanes es más frecuente (en cada volteo y lavado).
- **Autonomía de diagnóstico:** el ESP32 tiene el único indicador; si la caja está cerrada IP65, la luz debe verse a través de la tapa (lente o tapa translúcida) para no abrirla.

## 3. Hallazgos para la Opción B (nodo fijo por caja de inversores)

Flujo del operario por CERO: llevar el CERO a una toma libre, conectar el cable (sonda DS18B20 + vibración, 2–3 m) al nodo de esa caja, conectar la potencia trifásica y arrancar. Al terminar, desconectar el cable.

| Situación | Qué ocurre | Cómo lo debe manejar el sistema |
|---|---|---|
| Cable a la toma de datos correcta, potencia en la toma correcta | Caso normal | Luz verde; el nodo asocia sonda (ROM) con el CERO y el puerto con el inversor |
| Potencia en una toma y cable de sonda en otro nodo/toma | Las variables eléctricas del puerto A se asocian a un CERO cuya sonda está en el puerto B | Dato cruzado entre CEROS si la asociación se hace por puerto y por ROM por separado. Es el error de mayor consecuencia de B [PENDIENTE: confirmar con el rol de arquitectura cómo se enlaza sonda con puerto] |
| Corriente en el inversor y ninguna sonda detectada (cable olvidado) | Hay datos eléctricos sin identidad térmica ni de vibración | Luz roja (requisito del usuario) |
| Cable conectado, sin potencia | Motor apagado | Luz de "sonda presente, sin corriente" (verde fijo bajo o azul, ver §4) |
| Cable desconectado a la fuerza (arrastre) | Conector estirado, cable dañado | Conector con traba y tirón limitado (ver §4.3); cable con alivio de tracción |

Puntos propios de B:
- **No hay batería que cargar** (el nodo está en la caja, con alimentación propia), lo que elimina la tarea recurrente de A.
- **Nueva tarea en cada arranque:** el operario debe acordarse de conectar el cable en cada puesta en marcha; es un olvido previsible (el CERO funciona igual sin la sonda).
- **El cable de 2–3 m está expuesto** a arrastre, pisadas, agua y vapor de piezas a 120 °C; es el elemento que más falla en campo en estas condiciones.
- **Relación toma-cable:** con 120 tomas y cualquier CERO en cualquier toma, la probabilidad de conectar al nodo vecino aumenta con la densidad de tomas por caja.

## 4. Respuestas a los interrogantes de mi rol

### 4.1 Conectores industriales aptos para lavado y arrastre

El conector circular M12 de codificación A, de 5 polos, con bloqueo roscado, es el estándar usual para sensores. Encontré referencias comerciales con **clasificación IP65/IP67/IP69K y bloqueo por tornillo (Phoenix Contact, s. f.; Belden, s. f.)**, y **otras solo IP67**, de modo que la clasificación debe confirmarse por número de parte. **Un fabricante advierte que los conectores IP67/IP68 no son aptos bajo el agua y que el usuario debe evitar su desconexión accidental (hoja de datos tipo Bosch Rexroth citada en la búsqueda)** [PENDIENTE: URL directa a esa hoja de datos].

Consecuencias de diseño que propongo evaluar:
- IP69K (lavado a alta presión y temperatura) para el conector de campo, no solo IP67, porque el lavado y el vapor de 120 °C son condiciones del encargo.
- **Rosca (tuerca de unión) con agarre grande o con muescas** para uso con guantes; los conectores M12 estándar son pequeños y difíciles con guantes gruesos. Considerar el tamaño M12 con tuerca de agarre ampliado o, si no, un conector de mayor diámetro (M16, 7/8"). [PENDIENTE: probar con los guantes reales de la planta.]
- **Codificación única** (código A, B o D, o un número de polos diferente al de potencia) para que el cable de sonda no entre en ninguna otra toma (potencia, RS-485, Ethernet).
- Tapones con cadena (cap) en tomas libres, para que el agua no entre cuando no se usa.
- Alivio de tracción y acople de ruptura controlada [PENDIENTE: no verifiqué si existe un M12 con desconexión por tracción apta IP69K].

### 4.2 Código de señales luminosas

Estándar de base: IEC 60073 asigna significados a los colores de indicadores (rojo = peligro o emergencia, amarillo/ámbar = precaución, verde = normal o seguro, azul = acción obligatoria) según fuentes secundarias; **las fuentes que consulté discrepan en algunos detalles y no son normativas** (Industrial Monitor Direct, s. f.). La norma IEC 60073:2002 se titula **"Principios de codificación para indicadores y actuadores"** (IEC, 2002). ISA-18.2 gestiona alarmas de proceso y no encontré fuente verificable en esta sesión [PENDIENTE: citar ISA-18.2 (2016) tras verificarla]; uso solo su idea general: pocas alarmas, claras y accionables.

Propuesta (para validar, no es norma):

| Color y patrón | Significado | Acción del operario |
|---|---|---|
| Verde fijo | Captura normal: sonda presente, dato enviado | Ninguna |
| Verde parpadeo lento (1 s) | Sonda presente, motor sin corriente (apagado) | Ninguna |
| Ámbar fijo | Sonda presente pero sin conexión al servidor (los datos se guardan, se enviarán después) | Avisar si dura más de un turno |
| Ámbar parpadeo | (A) batería baja; (B) falla de comunicación con el inversor | Cargar o cambiar power bank; avisar a mantenimiento |
| Rojo fijo | **Hay corriente en la toma pero no hay sonda** (B), o dispositivo sin reloj/sin sensor (A) | Conectar o revisar el cable |
| Rojo parpadeo rápido | Falla del nodo o sonda en cortocircuito/defecto | Avisar a mantenimiento |
| Apagado | Sin alimentación | Revisar fuente/power bank |

Reglas: máximo cuatro estados distintos por persona sin consultar un cartel; no depender solo del color (los patrones de parpadeo ayudan a daltónicos; ~8 % de los hombres con deficiencia de color es una cifra de conocimiento general sin verificar aquí [PENDIENTE]); un cartel plastificado de una cara junto a la caja con la tabla; la luz solo se enciende en rojo cuando hay algo que el operario puede resolver en el momento (evitar alarmas que no requieren acción, principio de gestión de alarmas).

### 4.3 Ubicación visible

- **B:** una luz por toma (no solo por caja), a la altura de los ojos y visible desde el puesto del CERO; en cajas selladas, lente de luz sobre la tapa o un LED en el conector. Una luz por caja no basta: no dice cuál de las dos tomas falla.
- **A:** la luz va en la cara superior o lateral de la caja que mira al pasillo; verificar que no quede tapada al montar sobre el CERO ni se vea dañada al voltear.

### 4.4 Errores humanos previsibles y cómo evitarlos

| Error (clasificación) | A | B | Poka-yoke / mitigación |
|---|---|---|---|
| Olvido de conectar o cargar (lapso) | Cargar | Conectar el cable | A: cargador fijo en la caseta del CERO y luz ámbar; B: luz roja si hay corriente sin sonda (ya prevista) |
| Conectar a la toma equivocada (desliz) | No aplica | Sí | Un solo tipo de conector por toma, codificación única; **conector que solo encaje de una forma (clave física)** (Machine Design, s. f.) |
| Equivocación sobre qué CERO es cuál (equivocación) | Dispositivo en otro CERO | Cable de otro CERO | Rótulo igual en el cable y en el CERO; la ROM de la sonda ya identifica al CERO; la consola alerta de dos CEROS con la misma sonda |
| Golpe o arrastre (fallo físico) | Caja o imán | Cable y conector | A: imanes de buen margen, cordón de seguridad; B: cable con soporte y guía fija, alivio de tracción |
| Lavar con la caja o el conector abiertos | Tapa mal cerrada | Tapón del conector faltante | Tapón con cadena; lista de verificación de dos pasos |
| Dejar un conector sucio de esmalte | Menos | Más | Conector con tapa; limpieza semanal [PENDIENTE: frecuencia] |

Principio de Norman (2013): hacer visible el estado (la luz), usar restricciones físicas (claves del conector) y evitar que el correcto dependa de la memoria. La mejor mitigación en ambas opciones es que el error sea visible al instante, en vez de un manual.

### 4.5 Lavado y volteo del CERO

- Ambas opciones: el volteo al suelo para lavarlo golpea lo que esté montado en el equipo. En A, la caja debe retirarse o fijarse con protección antes del volteo (más pasos y más riesgo de olvido). En B, el cable debe desconectarse antes de mover el CERO (si no, se arranca o se daña). Propongo, en ambas, que el procedimiento de lavado empiece con "desconectar y guardar" y termine con "reconectar y verificar luz verde".
- Golpes y vibración: el operario no controla la contaminación de la vibración; el software debe descartar picos de manipulación (otro rol). Aquí solo señalo que **volteo y arrastre** son eventos normales, no fallas.

### 4.6 Capacitación mínima

| Tema | A | B |
|---|---|---|
| Reconocer las luces (tabla de §4.2) | 10 min | 10 min |
| Cargar/cambiar power bank | 10 min | No aplica |
| Montar la caja y verificar | 10 min | No aplica |
| Conectar el cable a la toma y verificar | No aplica | 10 min |
| Qué hacer antes de lavar o voltear | 5 min | 5 min |
| Cuándo avisar a mantenimiento | 5 min | 5 min |

Totales estimados (a verificar con ensayo): A ~40 min, B ~30 min. Son estimados míos, sin medición.

### 4.7 Carga para el administrador (asignar o cambiar sondas en la consola)

La asignación sonda-CERO es igual en las dos opciones (la ROM es la identidad); lo que cambia es la frecuencia y el contexto:

| Evento | A | B |
|---|---|---|
| Alta de sonda nueva | Una por dispositivo; se registra al armarlo | Una por CERO; al cambiarse con frecuencia por daño del cable |
| Sonda dañada: reemplazo | El dispositivo se abre para cambiarla (más trabajo físico) | Se cambia en el extremo del cable, sin tocar el nodo |
| CERO sin sonda a la mano: prestar una | Igual | Igual |
| Puerto/toma | No existe | La asociación por puerto es automática y no se administra; solo las cajas y tomas del inventario (120 tomas) |
| Cambios por turno | Pocos | Pocos, pero con más errores posibles (cruce de cables) |

Carga estimada: baja en ambas si cada cambio es una acción de dos pasos (elegir CERO, elegir sonda detectada) y si la consola lista las sondas "vistas recientemente sin asignar", sin escribir los 16 caracteres hexadecimales de la ROM a mano. Es un requisito de diseño que propongo para la fase de interfaz.

## 5. Riesgos y mitigaciones

| Opción | Mayor riesgo humano | Mitigación |
|---|---|---|
| A | Que el power bank se agote por olvido y haya huecos; que la caja se pierda o dañe en el lavado | Luz ámbar de batería, cargadores fijos, rótulo y retiro obligatorio antes del lavado |
| B | Cable olvidado o en la toma equivocada; cable dañado por arrastre | Luz roja por toma, conector con clave física, cable corto con guía, tapones con cadena |
| Ambas | Luces ignoradas por exceso de falsas alarmas | Pocos estados, solo accionables; cartel; revisión semanal del porcentaje de luces rojas resueltas |

## 6. Criterios medibles propuestos

| Criterio | Cómo medirlo | A | B |
|---|---|---|---|
| Tiempo de la tarea de conexión/montaje por turno | Cronómetro en prueba con operarios reales | [PENDIENTE] (carga + montaje) | [PENDIENTE] (conexión) |
| Tasa de errores en prueba (n operarios × n repeticiones) | Observación | [PENDIENTE] | [PENDIENTE] |
| Tiempo desde el error hasta que el operario lo corrige (luz roja a verde) | Prueba | [PENDIENTE] | [PENDIENTE] |
| Operarios que comprenden las luces sin ayuda tras 10 min | Encuesta | [PENDIENTE] | [PENDIENTE] |
| Conectores o cajas dañados por mes | Registro de mantenimiento | [PENDIENTE] | [PENDIENTE] |
| Huecos de datos por olvido (min/mes) | Dashboard (huecos mayores a 30 min) | [PENDIENTE] | [PENDIENTE] |
| Minutos de capacitación | Estimado §4.6 | ~40 | ~30 |

## 7. [PENDIENTE] y preguntas para el usuario

1. ¿Qué guantes usan los operarios del esmaltado y qué tan grueso es el agarre real? (determina el tamaño del conector.)
2. ¿Es viable una luz por toma en las cajas existentes, o solo una por caja?
3. ¿Quién lava y voltea los CEROS (el mismo operario que los conecta)? Define a quién capacitar.
4. ¿Hay un lugar fijo y protegido para guardar el cable o el power bank cuando el CERO está en lavado?
5. ¿Cómo se enlaza en B la sonda con el puerto de la toma? (define el riesgo de cruce de datos; consulta al rol de arquitectura.)
6. Verificar ISA-18.2, Reason (1990) y Norman (2013), y la hoja de datos de un M12 IP69K con bloqueo y desconexión por tracción.
7. Prueba piloto con operarios reales para sustituir los estimados de §4.6 y §6.

## 8. Referencias (APA 7)

Belden. (s. f.). *RSFM 5 M, receptáculo M12 de 5 polos* [Ficha de producto]. https://belden.com/products/connectors/industrial-connectors/power-connectors/g-series/rsfm-5-m

Industrial Monitor Direct. (s. f.). *Industrial indicator lamp color standards: IEC 60073 & ISO conventions*. https://industrialmonitordirect.com/blogs/knowledgebase/industrial-indicator-lamp-color-standards-iec-60073-iso-conventions

International Electrotechnical Commission. (2002). *IEC 60073:2002 Basic and safety principles for man-machine interface, marking and identification: Coding principles for indicators and actuators*. https://webstore.iec.ch/publication/587

Machine Design. (s. f.). *Poka-yoke designs make assemblies mistakeproof*. https://www.machinedesign.com/archive/poka-yoke-designs-make-assemblies-mistakeproof

Norman, D. A. (2013). *The design of everyday things* (ed. revisada). Basic Books. [Sin verificar en línea.]

Phoenix Contact. (s. f.). *SACC-E-M12MS-5CON-M16 PSCUP* [Ficha de producto]. https://www.phoenixcontact.com/en-de/products/device-connector-front-mounting-sacc-e-m12ms-5con-m16-pscup-1436398

Reason, J. (1990). *Human error*. Cambridge University Press. [Sin verificar en línea.]

University of California, Berkeley, P2SL. (s. f.). *Mistakeproofing*. https://p2sl.berkeley.edu/mistakeproofing/
