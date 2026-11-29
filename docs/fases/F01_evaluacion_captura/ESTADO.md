# F01 · Evaluación paralela de dos formas de captura (A frente a B)

- **Estado:** aprobada por el usuario (28/11/2026). La elección entre A y B queda en manos del usuario.
- **Entregables:** `docs/evaluacion-opciones-captura/01_electronica_embebidos.md`, `02_electrico_accionamientos.md`, `03_vibraciones.md`, `04_alimentacion.md`, `05_conectividad.md`, `06_mantenimiento_confiabilidad.md`, `07_base_datos_backend.md`, `08_experiencia_operario.md`, `09_costos_abastecimiento.md` (subagentes Sonnet) y `10_comparacion_A_vs_B.md` (orquestador), sin recomendar ninguna opción.
- **Archivos tocados:** solo esos documentos y este `ESTADO.md`. Sin cambios en código, base ni dashboard.
- **Pruebas:** `git status` (solo documentos en `docs/`); grep de IP, claves, `.env` y hashes (sin resultados); grep de frases de recomendación (sin resultados); cada informe tiene sección de referencias.
- **Pendientes que pueden cambiar la comparación:** §6 de `10_…` (manual del GA500, inversores no GA500, cotizaciones, Wi-Fi en planta, límite de SQL Server Express, piloto).
- **Encargo común de los subagentes:** carpeta de notas de la sesión (`F01_encargo_comun.md`), fuera del repositorio.
- **Conversación:** "Fases 0–1: diagnóstico y evaluación captura A vs B".
- **Qué se entregará:** 9 informes, uno por rol (`docs/evaluacion-opciones-captura/01_…` a `09_…`, subagentes Sonnet en paralelo con búsqueda web), y la comparación `10_comparacion_A_vs_B.md`, sin recomendar ninguna opción (la decisión es del usuario).
- **Opción A:** un dispositivo por CERO. **Opción B:** un nodo ESP32 por caja de inversores, con lectura Modbus de los Yaskawa GA500 e identificación del CERO por el código de 64 bits de su sonda DS18B20. El detalle está en el encargo de la conversación.

## Reglas de la fase
- Sin commit ni push hasta "aprobado"; solo documentos en `docs/`.
- Sin contraseñas ni valores de `.env`; lo que falte va como [PENDIENTE].
- Lo tomado de internet en **negrilla**, citas (Autor, año) y APA 7 al final; primera persona; lo no hecho, en futuro.

## Para corregir esta fase
Leer este archivo, la comparación `10_…` y solo el informe del rol afectado.

## F01b · Aclaraciones y decisiones del usuario (28–29/11/2026) — aprobada (29/11/2026)
Plan aprobado el 29/11/2026. El usuario eligió la **Opción B**. Conversación en Opus; cinco agentes en Sonnet.
- Entregables en `docs/evaluacion-opciones-captura/`: `11_01_electronica_F01b.md`, `11_02_electrico_F01b.md`, `11_04_alimentacion_F01b.md`, `11_08_operario_F01b.md`, `11_09_costos_F01b.md` y la síntesis `11_aclaraciones_y_decisiones.md`.
- Ajuste del 29/11 por la tarde: se usa el Wi-Fi de la compañía (sin routers ni módems; SIM solo en el piloto). Una fuente de 5 V por caja, sin baterías. La batería de 9 V es solo para el reloj del prototipo. Se busca una baliza LED. Informes `11_04b_alimentacion_por_caja_F01b.md` y `11_09b_costos_por_caja_F01b.md`; resumen en el §1b de la síntesis. Planta: ~224–241 M COP de inversión y ~283–301 M a 3 años (estimado).
- Segundo ajuste, de la noche: sin mano de obra de electricistas y sin batería de 9 V. Fuente Mean Well HDR-15-5 desde 110 V, en el carril de la caja de inverters. Baliza RS PRO 220-5003 con elevador a 12 V. P1: a las 24 h sin sonda, el administrador marca "mantenimiento" o "parado". Informe `11_09c_fuente_baliza_costos_F01b.md`; resumen en el §1c de la síntesis. Planta: ~144 M COP de inversión y ~205 M a 3 años (estimado).
- Regla del modelo añadida a `CLAUDE.md` (29/11, aprobada por el usuario).
- Corregido: nota F01b al inicio de `10_comparacion_A_vs_B.md`.
- Encargo común: se añadió la sección F01b a `F01_encargo_comun.md` (notas de la sesión anterior).
- Sin código, sin commit ni push.
- Lo que queda por decidir: §7 de `11_aclaraciones_y_decisiones.md` (B1 o B2, fuente por caja o por línea, "mantenimiento probable", ventana de asociación, conector, registros del GA500, ensayo de ruido, cotizaciones).
- Para corregir F01b: leer este archivo, `11_aclaraciones_y_decisiones.md` y solo el informe `11_…` del rol afectado.

**Aclaraciones**
- "Inversor" = inverter (variador de frecuencia de cada toma). Solo GA500 por ahora (>80 % de los inverters; todos conectan CEROS).
- El prototipo nunca tendrá cable de datos: siempre Wi-Fi + 2 SIM de respaldo permanente (costo mensual aceptado).
- No se crea un estado "sin datos": el ESP32 guarda hasta 24 h con su RTC y reenvía al volver la red.
- Base de datos: el detalle por CERO se guarda ~1 mes o hasta cerrar su ciclo; luego se borra y quedan totales y gráficas (cambia la regla actual "nunca se borran mediciones"; se diseña en F02a).
- Los tableros de 440 V los intervienen los electricistas (también configuran el GA500); el usuario entrega los cables. Sin profundizar por ahora.

**Decisiones**
- En el CERO va **solo la sonda DS18B20** (sin sensor de vibración por los golpes). Implica la Opción B: nodo sobre la caja de inverters que lee los 2 GA500 [confirmar con el usuario que elige B].
- Cable de la sonda: va pegado al cable de potencia del CERO (4 hilos, encauchetado grueso), dentro de la misma coraza; puede requerir blindaje propio contra ruido del variador.
- Baliza roja (visible, no audible) sobre la caja: se enciende si un inverter reporta marcha (corriente/voltaje) sin sonda asociada (sonda no conectada, dañada o sin lectura).
- Se capturan los datos del inverter desde el arranque (picos de corriente: CERO lleno, medio o vacío de esmalte), aunque la sonda se conecte después.
- Ganancia frente al esquema anterior: ya no se envían ceros cuando el motor está apagado.

**Pendientes para la decisión final**
- P1: detectar el mantenimiento sin acción manual (sonda ausente = APAGADO, no mantenimiento).
- P2: cable definitivo de la sonda.
- P3: evitar el cruce sonda–inverter. Ejemplo: CERO 1 en inverter 3 y CERO 2 en inverter 4, ambos encendidos; si se conecta primero la sonda del CERO 2, no debe asociarse al inverter 3.
- P4: arquitectura: un ESP32 (u otro circuito) por caja, o un controlador para varias cajas.

**Plan propuesto (presentarlo y esperar aprobación)**
- Modelo de la conversación: Opus (orquesta y redacta); agentes en Sonnet, uno por rol, informes nuevos `11_…` en `docs/evaluacion-opciones-captura/`:
  1. Electrónica (01): arquitectura P4, anti-cruce P3 (p. ej. puerto 1-Wire por toma), búfer desde el arranque y asociación retroactiva, lógica de la baliza, longitud del 1-Wire.
  2. Eléctrico (02): ruido del cable de la sonda junto a la salida del variador en la misma coraza; blindaje o coraza y su costo.
  3. Alimentación (04): fuente por caja frente a fuente por línea (en el centro, máx. 40 m a cada lado), cada una con banco de 2–3 baterías y cambio automático.
  4. Operario (08): baliza, cómo obligar a conectar la sonda, escenarios de error.
  5. Costos (09), después de los anteriores: B para 1 caja (piloto), 1 línea (10 cajas) y planta, con las dos opciones de fuente; sin vibración; "estimado" si no hay cotización.
- Luego: `11_aclaraciones_y_decisiones.md`, corrección de `10_…` y de este ESTADO. Sin código ni push.
- Regla nueva por aprobar en `CLAUDE.md`: el primer mensaje de cada conversación indica también qué modelo usar.

**Para retomar:** leer solo este archivo y `docs/evaluacion-opciones-captura/10_comparacion_A_vs_B.md`; los informes 01–09 solo si el agente del rol los necesita. Encargo común de los agentes: `F01_encargo_comun.md` en la carpeta de notas de la sesión (actualizarlo con estas decisiones).
