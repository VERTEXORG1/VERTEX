# F02a · 01 · Investigación BI/UX para la sección de administrador

Fecha: 29/11/2026. La sección de administrador es parte de la web ya publicada (vertex.sinerbyte.com). Se usa desde el celular y desde el computador; en la planta no hay pantallas ni displays. Me apoyé en un agente investigador (A1, Sonnet 5.5), que leyó directamente las páginas de Nielsen Norman Group, W3C y Martin Fowler. Las normas ISA-18.2 (alarmas) e ISA-101 (interfaces HMI) son de pago y no las consulté: solo las menciono como referencia, sin sacar cifras de ellas.

## 1. Avisos

| Hallazgo | Cómo lo aplico en VERTEX |
|---|---|
| **Un mensaje de estado debe llegar al usuario sin mover el foco de la pantalla** (W3C, 2023c). | Los avisos nuevos y el "guardado" aparecen como mensaje discreto, sin ventanas emergentes. |
| **Hay que mostrar siempre el estado del sistema, con retroalimentación oportuna** (Nielsen, 2024). | Cada aviso dice desde cuándo está abierto: "CERO-011 · 26 h sin sonda". |
| Un aviso solo tiene sentido si alguien debe hacer algo. Esta es la idea de ISA-18.2, que no verifiqué. | Solo 3 tipos de aviso con acción: 24 h sin sonda, sesión huérfana y baliza encendida. Lo demás se ve como estado en las listas, sin aviso. |

Prioridad que propongo: 1) baliza encendida, porque hay marcha sin sonda ahora; 2) sesión huérfana; 3) 24 h sin sonda. El aviso de 24 h lleva color y texto según lo que pasó antes: rojo "Para mantenimiento", amarillo "Algo pasó" o gris "Sin eventos" (`02_migraciones_propuestas.md` §4), y se puede exportar la lista para buscar los CEROS en la planta. Cuando marco "mantenimiento" o "apagado", el aviso se cierra con mi nombre, la fecha y el motivo, y vuelve si el CERO sigue sin datos al terminar ese estado.

## 2. Asignaciones con historial y confirmaciones

| Hallazgo | Cómo lo aplico en VERTEX |
|---|---|
| **El patrón más usado para algo que cambia en el tiempo es la vigencia: un "desde" y un "hasta" por fila** (Fowler, 2005). | Cada asignación sonda → CERO es una fila con desde y hasta. Un cambio cierra la fila anterior y abre otra; nada se sobrescribe. |
| **Conviene separar cuándo ocurrió un cambio y cuándo se registró, aunque hacerlo completo agrega complejidad** (Fowler, 2021). | Guardo la fecha real del cambio (puede ser anterior, p. ej. "la moví el martes") y la fecha en que lo registré, en la auditoría. |
| **Las confirmaciones solo sirven si son pocas y nombran qué va a pasar; los botones dicen la acción, no "Sí/No"** (Nielsen, 2018). | Solo pido confirmación al trasladar una sonda que ya tiene CERO: "La sonda 28-…A1 deja CERO-011 y pasa a CERO-012. CERO-011 queda sin sonda." Botones: "Trasladar sonda" y "Cancelar". |
| **Prevenir errores y dar control para deshacer** (Nielsen, 2024). | Una asignación equivocada se corrige con otra con fecha, nunca borrando. El motivo es obligatorio solo en traslados, bajas y marcas de estado. |

## 3. Listas en celular y en computador

| Hallazgo | Cómo lo aplico en VERTEX |
|---|---|
| **Una tabla se diseña primero para pantalla grande y luego se adapta; en el celular caben unas dos columnas** (Schade, 2017). | En el computador, tablas con filtros arriba y un panel de detalle a la derecha. En el celular, cada fila pasa a ser una tarjeta corta (nombre, estado, último dato). Lo de las tarjetas es idea mía, no de la fuente. |
| **Mostrar primero lo esencial y el resto bajo demanda, con un máximo de dos niveles** (Nielsen, 2006). | Lista → detalle. No hay un tercer nivel. |
| **En el celular, los filtros van en un panel que se superpone a la lista y muestra cuántos resultados quedan** (Whitenton, 2015). | Un botón "Filtrar" abre el panel sin salir de la lista. |
| **Los botones táctiles deben medir ~1 cm** (Harley, 2019), **y WCAG 2.2 exige al menos 24 × 24 px** (W3C, 2023b). | Uso 44 px para los botones principales, porque en planta se puede usar con guantes o caminando. |

## 4. Estados y colores

| Hallazgo | Cómo lo aplico en VERTEX |
|---|---|
| **El color nunca puede ser la única forma de mostrar un estado** (W3C, 2023a). | Cada estado lleva texto e ícono: "● Baliza encendida · marcha sin sonda desde 10:42". |
| **Visibilidad del estado** (Nielsen, 2024). | El nodo de cada caja muestra "último contacto hace X" y una etiqueta: En línea, Retrasado o Sin contacto. Los minutos de cada etiqueta los fijo yo (estimado: Retrasado a los 10 min, Sin contacto a los 60 min). No encontré una norma que los dé. |

## 5. Organización de la sección

**La arquitectura de la información (qué cosas hay y cómo se relacionan) se define antes que el menú** (Cardello, 2014). Por eso organizo la sección por objetos de la planta y no por acciones:

| Sección | Qué muestra | Celular | Computador |
|---|---|---|---|
| **Pendientes** (inicio) | Los 3 tipos de aviso con contador, ordenados por prioridad y antigüedad, con sus botones ("Mantenimiento", "Apagado", "Asociar", "Exportar lista") | Tarjetas apiladas | Tabla con detalle lateral |
| **CEROS** | Sonda vigente, estado, último dato e historial de asignaciones (desde, hasta, quién, motivo) | Tarjeta → detalle | Tabla + panel |
| **Sondas** | ROM, CERO actual, estado (activa, por asignar, baja). Desde aquí también se asigna "otro CERO para esta sonda", con el mismo historial | Igual | Igual |
| **Cajas** | Caja → 2 tomas → inverter. Último contacto del nodo, baliza por toma, altas y bajas con fecha | Acordeón por caja | Árbol + panel |
| **Sesiones huérfanas** | Toma, inicio, duración; elegir sonda o CERO y confirmar | Pantalla completa | Panel lateral |
| **Auditoría** | Línea de tiempo de solo lectura, filtrable por CERO, sonda o usuario | Lista | Tabla |

Las bajas nunca borran: dejan el elemento "dado de baja" con fecha, para no perder el historial.

## 6. Cómo explicar la retención

No encontré una fuente de UX sobre este caso. Propongo lo siguiente, sin fuente:
- La purga es por capacidad: al 80 % de espacio ocupado se borra lo más antiguo hasta bajar al 50 % (`02_migraciones_propuestas.md` §5). Al elegir un período ya purgado aparece un aviso fijo: "Detalle disponible desde el DD/MM. Antes de esa fecha solo hay totales y gráficas".
- En la sección de administrador, un indicador muestra el espacio ocupado (p. ej. "62 % de 10 GB" [corregido en S0 (05/12/2026): límite operativo de 10 GB por base]) y la fecha de la última purga.
- En la tendencia, una línea vertical marca dónde empieza el detalle.

## Referencias

Cardello, J. (2014, 22 de junio). *Information architecture vs. navigation*. Nielsen Norman Group. https://www.nngroup.com/articles/ia-vs-navigation/

Fowler, M. (2005, 16 de febrero). *Things that vary over time*. martinfowler.com. https://martinfowler.com/eaaDev/timeNarrative.html

Fowler, M. (2021, 7 de abril). *Bitemporal history*. martinfowler.com. https://martinfowler.com/articles/bitemporal-history.html

Harley, A. (2019, 5 de mayo). *Touch targets on touchscreens*. Nielsen Norman Group. https://www.nngroup.com/articles/touch-target-size/

Nielsen, J. (2006, 3 de diciembre). *Progressive disclosure*. Nielsen Norman Group. https://www.nngroup.com/articles/progressive-disclosure/

Nielsen, J. (2018). *Confirmation dialogs can prevent user errors (if not overused)*. Nielsen Norman Group. https://www.nngroup.com/articles/confirmation-dialog/ (año por confirmar)

Nielsen, J. (2024). *10 usability heuristics for user interface design* (publicado originalmente en 1994). Nielsen Norman Group. https://www.nngroup.com/articles/ten-usability-heuristics/

Schade, A. (2017, 17 de septiembre). *Mobile tables: Comparisons and other data*. Nielsen Norman Group. https://www.nngroup.com/articles/mobile-tables/

W3C. (2023a). *Understanding SC 1.4.1: Use of color (WCAG 2.2)*. https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html

W3C. (2023b). *Understanding SC 2.5.8: Target size (minimum) (WCAG 2.2)*. https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html

W3C. (2023c). *Understanding SC 4.1.3: Status messages (WCAG 2.2)*. https://www.w3.org/WAI/WCAG22/Understanding/status-messages.html

Whitenton, K. (2015, 26 de julio). *Mobile faceted search with a tray*. Nielsen Norman Group. https://www.nngroup.com/articles/mobile-faceted-search/
