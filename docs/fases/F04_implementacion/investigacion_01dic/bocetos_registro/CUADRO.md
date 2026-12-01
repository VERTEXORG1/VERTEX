# Cuadro comparativo: bocetos R1 a R5 (pantalla "Registro de cambios")

Lo que cada boceto declara en su panel de decisiones (sin abrirlos en navegador).

| Tema | R1 | R2 | R3 | R4 | R5 |
|---|---|---|---|---|---|
| Áreas | 5: Mantenimiento, Producción, Planta, Acceso, Sistema | 5: Seguridad, Planta, Mantenimiento, Producción, Ajustes | 7: Todo, Accesos y seguridad, Planta y equipos, Mantenimiento, Producción, Umbrales y ajustes, Cambios de estado | 5 + Todas: Mantenimiento, Producción, Planta, Ajustes, Accesos | 6 + Todo: Mantenimiento, Producción, Planta y captura, Parámetros, Accesos y usuarios, Sistema |
| Lista única o páginas | Lista única con scroll; bloques de 200 al llegar al final | Única; 25 filas y botón "Mostrar 25 más" | Única; ~500 filas y cursor al final | Única; botón "Mostrar 40 más" por cursor | Única; 500 recientes y "Cargar 500 más" |
| Filtros comunes | Días, texto, acción, quién, cómo, resultado, CERO, línea | Fechas, quién, manual/automático, resultado, buscador | Fechas con atajos, texto, usuario, tipo de acción, manual/automático, resultado | Área, fechas con atajos, usuario, origen, resultado, texto | Fechas con atajos, quién, tipo de acción, manual/automático, resultado |
| Filtros por área | Planta: caja, sonda. Mantenimiento: variable, motivo. Producción: producto, mes | Segunda franja con los filtros de cada área | Mantenimiento: tipo de intervención. Producción: línea, producto. Planta: caja, sonda | Mantenimiento: CERO, sonda, tipo, motivo. Producción: línea, producto. Planta: línea, caja, CERO, tipo. Ajustes: CERO, línea, tipo. Accesos: tipo | "Producto" solo en Producción, "Motivo" solo en Mantenimiento; CERO, sonda, caja, línea donde aplican |
| Ingresos y claves fallidas | Visibles, con interruptor para ocultar | Visibles, con casilla; fallidas en rojo | Visibles, con casilla; fallos rojos y denegados ámbar | Área propia, más interruptor "Ocultar ingresos y claves fallidas" | Visibles, con casilla |
| Manual/Automático | Etiqueta con color; en manual la nota; en automático "Calculado por el sistema"; manual sin nota = "falta nota" | Etiqueta; detalle con nota o con la regla | Etiqueta; nota bajo la descripción; manual sin nota queda "Denegado" | Etiqueta; "Por qué" = nota o "El sistema lo calculó" | Etiqueta naranja/azul; nota en recuadro amarillo; regla si es automático |
| Antes → después | Panel lateral con una tarjeta por campo (rojo tachado, verde); campos sin cambio tenues | Tabla campo por campo, solo lo que cambió | Tabla de 3 columnas (dato, antes, después); lo igual con "=" | Tarjetas por campo con flecha; "(vacío)" en gris | Tabla de 3 columnas en la misma fila (varias abiertas a la vez); resumen en la fila |
| Columnas de cada fila | Hora, acción, quién, cómo, resultado, por qué (según el boceto) | Hora, acción, quién, dónde (CERO · caja · sonda unidos), manual/automático, resultado | Hora, acción, quién, manual/automático, resultado, nota bajo la descripción | Hora, acción, quién, origen, resultado, por qué | Hora, acción, quién, origen, resultado, resumen "5,00 → 4,85 A" |
| Detalle | Panel lateral (celular: pantalla completa) con ficha y código de categoría | Detalle con recuadro de nota | Panel lateral; en celular baja bajo la lista | Panel al lado, lista se estrecha; flechas y Esc | Se abre en la misma fila |
| Fuentes unidas | Auditoria, CambiosEstado y programa de producción | Auditoria + CambiosEstado | Auditoria + CambiosEstado (+ producción después) | Auditoria + CambiosEstado (UNION ALL) | Auditoria + CambiosEstado |
| Campos SQL propuestos | fuente, id_origen, fecha_utc, dia_local, area, categoria, accion_texto, origen, usuario, rol, resultado, cero_codigo, sonda_codigo, caja_codigo, linea_numero, variable, producto_id, nota, regla_auto, valor_anterior/nuevo_json, num_anterior/nuevo | evento_id, origen_tabla, fecha_utc, area, accion_codigo, accion_texto, usuario_id/nombre, origen, resultado, equipo_id/cero, caja_id, linea, sonda_id, entidad, nota, detalle, valor_anterior/nuevo | id, origen_tabla, fecha_utc, area, categoria, accion_texto, usuario, origen, resultado, cero, caja, linea, sonda, producto, nota, resumen, valor_anterior/nuevo | registro_id, fuente, fecha_utc, area, categoria, accion_texto, usuario, origen, resultado, cero, sonda, caja, linea, nota, variable, valor_anterior_num/nuevo_num, unidad, JSON, total_filtrado | id, fecha_utc, area, accion_codigo/texto, origen, usuario, rol, cero, sonda, caja, linea, producto_id, variable, motivo, resultado, nota, valor_anterior/nuevo, regla, total |
| Gráficas | @agrupar (día, área, usuario, categoría) | Mismos campos estables | Salida agregada y dos índices | Misma dimensión que los filtros | @agrupar (día/semana, área, acción, usuario, origen, resultado) |

## Coincidencias (5 de 5)
- Lista única sin páginas, con encabezado fijo y separadores por día; se carga más por cursor.
- Área como primer filtro con contador; al elegirla aparecen solo sus filtros propios.
- Ingresos y contraseñas fallidas visibles por defecto, con opción de ocultarlos.
- Acciones en palabras simples y en pasado; el código estable queda aparte para gráficas.
- Etiqueta Manual/Automático en cada fila; nota obligatoria visible en las manuales.
- Antes → después legible (anterior tachado en rojo, nuevo en verde), sin JSON crudo.
- Se une Auditoria con las clasificaciones de CambiosEstado (SISTEMA = automático).
- Horas guardadas en UTC y mostradas en Colombia (UTC-5); el filtro por día usa el día local.
- El procedimiento devuelve área, categoría/acción estable, origen, resultado, CERO, sonda, caja, línea, nota y valores antes/después.

## Diferencias
- **Nombre y número de áreas:** 5 a 7; "Seguridad", "Accesos", "Acceso", "Accesos y usuarios" para lo mismo; solo R1 y R5 tienen "Sistema"; solo R3 separa "Cambios de estado" como área; R2 y R4 tienen "Ajustes" y R5 "Parámetros".
- **Tamaño de bloque:** 25 (R2), 40 (R4), 200 (R1), 500 (R3, R5).
- **Detalle:** panel lateral (R1, R3, R4) frente a fila desplegable (R5).
- **Manual sin nota:** R1 la marca "falta nota"; R3 la deja en "Denegado".
- **Dónde:** solo R2 junta CERO, caja y sonda en una columna.
- **Cambios numéricos:** R1 y R4 piden columnas numéricas (anterior/nuevo) para graficar sin leer JSON; R5 trae un resumen en la fila.
- **Fuente de producción:** solo R1 la incluye ya como tercera fuente; R3 la deja para la fase siguiente.
- **Pendiente señalado por R2:** Auditoria no guarda hoy origen ni nota como columnas (coincide con el estudio de producción E1 a E5).
