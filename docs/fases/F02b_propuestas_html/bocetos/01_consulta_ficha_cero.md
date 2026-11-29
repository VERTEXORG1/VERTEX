# F02b · 01 · Consulta: ¿la ficha del CERO va en el panel derecho o en una página aparte? (29/11/2026)

## Lo que pide el usuario
En el Detalle de P6 (`P6_distribucion_detalle.html`: árbol a la izquierda, tabla al centro, panel derecho), al elegir un CERO (p. ej. Línea L3 › CERO-011):
1. **Arriba de esa zona** (no arriba de toda la página): los **datos técnicos editables del CERO**: cambiar la sonda (lista con las sondas libres y las ya incorporadas, con su CERO), referencia del motor y otros datos técnicos del CERO.
2. Debajo, algo **muy parecido al dashboard de los ingenieros** (el dashboard actual para usuarios normales):
   - la **dona** por ciclos entre mantenimientos (Encendido / Apagado / Evento / Mantenimiento);
   - en lugar de la tabla de eventos, el **registro de paquetes que envía el ESP32 en tiempo real** (uno cada 5 min: hora, temperatura, frecuencia, corriente, potencia, estado, falla);
   - debajo, la **tendencia** de la variable elegida (corriente, temperatura…), que se va marcando con cada paquete. "Tiempo real" = con el atraso de 5 min de cada lectura.
3. El usuario duda entre ponerlo ahí mismo o abrir una página aparte ("sería inoficioso"). Quiere la mejor opción.

## Resultado (3 agentes Sonnet 5.5, 29/11/2026)
- **P1 (sala de control):** O2. Da ~880 px a la ficha contra 420 px, el árbol queda a la vista y la edición es de solo lectura hasta pulsar "Editar".
- **P4 (BI):** O2, con su propia URL. La dona y la tendencia necesitan ≥ 600 px; reutiliza los componentes del dashboard sin hacer versiones "mini".
- **P2 (celular):** O3, por tener URL propia (compartir, favoritos, botón "atrás"). En el celular, O2 y O3 se ven igual.
- **Mi conclusión:** O2 con URL propia, que reúne las tres. Es la misma página, sin pantalla extra, y la ficha tiene dirección propia (p. ej. `…/detalle/L3/CERO-011`) para compartirla y volver con "atrás".
  - **Computador:** árbol (220 px) | tabla plegada en una franja (~140 px) | ficha (~880 px).
    - Cabecera: "← Volver a la tabla", ruta y estado.
    - Zona A: datos técnicos (sonda, referencia del motor…), de solo lectura con el botón "Editar". "Cambiar sonda" muestra la lista de sondas libres y ocupadas y pide confirmación.
    - Zona B: dona a la izquierda y registro de paquetes a la derecha, el más nuevo arriba y resaltado.
    - Zona C: tendencia a todo el ancho, con selector de variable.
  - **Tiempo real:** "Último paquete 14:35 · próximo en ~3 min". Al llegar un paquete, la fila y el punto nuevos se resaltan. Si pasan más de 10 min sin dato, banda ámbar "Sin datos hace X min"; si pasan más de 15, roja. El hueco se ve en la tendencia.
  - **Celular:** una columna a pantalla completa, en este orden: barra con ←, CERO y estado (y un acceso a "Cambiar sonda"); último paquete en grande; tendencia; dona; paquetes; datos técnicos plegados al final.

## Datos útiles
- El dashboard actual (desktop) ocupa toda la pantalla: árbol en el menú lateral de 200 px; dona de ~300 px; tendencia SVG con selector de variable y Resumen | Detalle; tabla "Resumen del período". En el teléfono vertical es una sola columna con la ruta del árbol plegada arriba.
- En P6, a 1280 px: menú con árbol ~220 px, tabla al centro ~600 px, panel derecho ~420 px.
- Se usa desde el computador (oficina) y desde el celular caminando por la planta.
- Fuentes permitidas (si citas, en **negrilla** con (Autor, año)): solo las de `docs/fases/F02a_investigacion_bi_ux/01_investigacion_bi_ux.md` (p. ej. Nielsen 2006 "máximo dos niveles"; Schade 2017 tablas; Harley 2019 táctil).
