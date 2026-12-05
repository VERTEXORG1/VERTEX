# F02b · Encargo común para los 5 agentes de bocetos (29/11/2026)

## Qué es VERTEX y dónde se usa
- Cerámicas Italia, línea de esmaltado. VERTEX monitorea los motores de los **CEROS** (unos 70): horas encendido, apagado, evento y mantenimiento.
- Captura (Opción B): una **caja de inversores** por cada 2 CEROS (unas 35 cajas, códigos tipo `L3-C07`). Cada caja tiene un **nodo** (ESP32) que envía por el Wi-Fi de planta cada 5 min, y 2 **tomas** (puerto 1 y 2), cada una con un **inverter** Yaskawa GA500. El CERO lleva solo una **sonda** de temperatura (DS18B20, se identifica por su ROM, p. ej. `28-3C01…A1`). Al conectar un CERO a una toma, el nodo ve la sonda y sabe qué CERO es.
- **Baliza**: luz en la toma que se enciende si el motor marcha y el nodo no ve ninguna sonda.
- **Sesión huérfana**: una marcha registrada en una toma sin sonda reconocida; hay que decir a mano a qué CERO o sonda pertenece.
- Quien usa la sección de administrador: el ingeniero o técnico de mantenimiento. Desde el **celular** caminando por la planta (a veces con guantes) y desde el **computador** en la oficina. **No hay pantallas en la planta.**
- La sección de administrador es parte de la web publicada (la misma del dashboard), solo para el rol ADMINISTRADOR / ING_MANTENIMIENTO.

## Lo que el boceto debe mostrar (mínimo)
1. **Pendientes** (pantalla de inicio), en orden de prioridad: baliza encendida → sesiones huérfanas → avisos de 24 h sin señal.
   - Aviso de 24 h con color **y** texto: rojo "Para mantenimiento" (ciclo con ≥ 30 % de eventos), amarillo "Algo pasó" (eventos < 30 %), gris "Sin eventos". Cada uno con los botones **Mantenimiento** y **Apagado**, y desde cuándo está abierto ("CERO-011 · 26 h sin señal").
   - Botón **Exportar lista** (CERO, color, último dato, caja y toma donde se vio por última vez).
2. **Sonda → CERO**: asignar una sonda a un CERO, ver su historial (desde, hasta, quién, motivo) y la **confirmación del traslado**: "La sonda 28-…A1 deja CERO-011 y pasa a CERO-012. CERO-011 queda sin sonda." Botones "Trasladar sonda" y "Cancelar". Motivo obligatorio.
3. **Cajas → tomas → inverters**, con el último contacto del nodo: En línea / Retrasado (10 min) / Sin contacto (60 min), siempre con texto e ícono.
4. **Indicador de espacio**: p. ej. "62 % de 10 GB · última purga 12/10/2026" [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026] (la purga empieza al 80 % y baja al 50 %).
- Las 6 secciones existen en el menú aunque no se dibujen todas: Pendientes, CEROS, Sondas, Cajas, Sesiones huérfanas, Auditoría.

## Formato del boceto (es un modelo de distribución, NO una página que funcione)
- Un solo archivo HTML estático, sin JavaScript, sin recursos externos (nada de CDN, fuentes ni imágenes de internet). CSS dentro del archivo. Íconos como SVG inline sencillos o caracteres (●, ▲, ■).
- Arriba: una ficha corta (3–5 líneas, en primera persona y en español) con el nombre de la propuesta, la idea, para quién está pensada y en qué se diferencia.
- Luego **4 cuadros** con un título encima cada uno:
  - A · Pantalla principal en el **computador** (marco de 1280 × 800 px).
  - B · Qué se abre en el computador al hacer clic en un aviso o un CERO (el traslado de la sonda con su confirmación, o el detalle, según la propuesta). Marco 1280 × 800.
  - C · Pantalla principal en el **celular** (marco de 375 × 760 px, con borde redondeado de teléfono).
  - D · Qué se abre en el celular al tocar un elemento. Marco 375 × 760.
  - Si un cuadro no cabe a lo ancho, que los marcos se vean uno debajo del otro; no escalar con transform.
  - Flechas o notas cortas en los márgenes ("clic aquí → cuadro B") para explicar el recorrido.
- Datos de ejemplo inventados y pocos (3–6 filas por lista). Nada de contraseñas, IP ni valores de `.env`.
- Estilo VERTEX (obligatorio): fondo `#F5F5F5`, barra/menú `#1F3864` (primary), `#2E75B6` (secondary), resaltado `#D6E4F0` (accent), ok `#2E7D32`, peligro `#E53935`, advertencia `#FF9800`, texto `#1A1A1A`, texto tenue `#757575`, borde `#E0E0E0`, radio 8 px, sombra `0 1px 3px rgba(0,0,0,.08)`, letra `-apple-system, 'Segoe UI', Roboto, Arial, sans-serif`. Botones táctiles de 44 px. Gris del aviso "Sin eventos": `#9E9E9E`. El color nunca va solo: siempre con texto o ícono. Interfaz en español; `<html lang="es">`.
- Logo: un recuadro azul de 40 px con "VX" y la palabra VERTEX al lado (no hay imagen).
- Sin investigar en internet. Si justificas algo con una fuente, usa solo las que ya están en `docs/fases/F02a_investigacion_bi_ux/01_investigacion_bi_ux.md` (en **negrilla** con (Autor, año)).
- Máximo unas 700 líneas.
