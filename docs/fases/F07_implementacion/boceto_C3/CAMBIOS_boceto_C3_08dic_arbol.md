# Boceto C3 · cambios del 08/12/2026 · árbol único y selección global

Archivo: `boceto_C3_trabajo.html` (455.899 → 465.073 bytes). Se ve con `boceto-c3` del `.claude/launch.json`
(`http://localhost:5191/boceto_C3_trabajo.html`).

## Qué cambió
1. **Un solo árbol en todas las pestañas** (menos Administración): Todas las líneas · Línea 1…6 · Fuera de línea (Banco 1,
   Banco 2, Disponibles). No cambia al pasar de pestaña; solo con una selección nueva.
2. **Casillas al elegir una línea:** CERO (solo los de esa línea) y Tramo (20 para todas; los que la línea no tiene salen
   «inactivo»). Se completan entre sí por el nodo (grupo «En el nodo de…» primero), sin depender una de la otra.
   En Banco 1, Banco 2 y Disponibles solo aparece la casilla CERO.
3. **Etiqueta de selección** encima del árbol («Línea 1 › CERO-011 › Tramo 3 ✕»); la ✕ limpia.
4. **Aviso al cambiar de línea** con un CERO o tramo elegido: «¿Pasar a Línea 2? Se borrará la selección actual.»
   [Aceptar] [Cancelar]. Sin nada elegido cambia directo.
5. **Planta:** con un CERO elegido muestra su línea (o su banco) y la caja parpadea 3 s y queda resaltada; también al entrar
   a Planta desde otra pestaña. El árbol ya no despliega toma, inversor y sonda.
6. **Cada pestaña toma la selección:** Dashboard y Equipos el CERO (sin CERO: «Elige un CERO en el árbol»); Bandeja filtra
   por la línea; Mantenimiento resalta el CERO; Red resalta la caja del CERO; Energía muestra todo con la línea resaltada.
7. **Energía y costos · panel de equipos:** casillas por tipo (CEROS, Tramos de correa) que se despliegan para marcar uno por
   uno; el total y el dibujo suman solo lo marcado, dentro de la línea elegida o de todas. La lista sale de un catálogo
   (`CAT_EN`, en la app: `TiposEquipo` con motor e inversor), así que un tipo o un equipo nuevo aparece solo. Los tramos se
   dibujan bajo cada línea (activos e inactivos), sin lecturas todavía.
8. **Entrada:** siempre Planta, Todas las líneas, sin selección (no se recuerda nada entre sesiones).
9. **Teclado, sin leyenda:** 1–9 cambian de pestaña; Esc limpia la selección.

## Supuestos del boceto (para la base, V031 en papel)
- Tramos activos por línea: L1 20, L2 18, L3 16, L4 20, L5 14, L6 18.
- Cada tramo lo escucha el nodo de la caja más cercana (en la base: `Inversores.nodo_id` con vigencia).
- Producción todavía no se filtra por la línea elegida.

## Cabecera y Dashboard (08/12, segunda tanda)
- Logo y título VERTEX 10 % más chicos; la línea de cabecera de cada pestaña sube igual (72 → 59 px).
- Dashboard sin «Resumen operativo»: las fechas (Desde → Hasta) y los botones de variables suben a la cabecera; «Actualizado HH:MM» queda arriba a la derecha como marca de agua.
- Dona centrada en su tarjeta (columnas laterales iguales); textos de los lados en 12–13 px con etiquetas en gris.
- Señales al pie del árbol en todas las pestañas (salvo Administración), según la selección global.
- Árbol en letra mínima (12 px; notas 10,5 px) y filas de 23 px: cabe sin desplazamiento a 1600×900 y 1366×768 con una línea desplegada.

## Correcciones (08/12, tercera tanda)
- Árbol: un segundo clic en cualquier parte de la línea (o banco) elegida la repliega o la vuelve a abrir; el CERO y el tramo elegidos se conservan.
- Se quitó la franja inferior de ruta (LÁMINA · FUENTES · Cómo se enlazan · REV · rol) en todas las pestañas; ese espacio pasa a los contenedores.
- Dona con las medidas del DonutPanel de producción (GitHub, origin/main): etiquetas de 11 px seminegrita en gris con «:» y chevrón; valores de 13 px en negrita; información de 146 px de alto; dona de 200 px; Unidad de 11 px y opciones de 13 px con filas de 32 px; leyenda de 13 px en una fila. El producto puede partirse en dos renglones.
- El chip de selección del árbol perdía el borde izquierdo porque compartía la clase `.gchip` con Gráficas; ahora es `.selchip`.
