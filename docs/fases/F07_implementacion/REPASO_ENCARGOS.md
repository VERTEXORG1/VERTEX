# Repaso de pestañas contra el boceto · encargos (11/12/2026)

Planta y Equipos: YA APLICADOS (se conservan como registro).

# Encargo corrector 07 · Planta (tras el corrector común)
Archivos: c3/PlantaC3.tsx, c3/planta/{plantaSvg.ts,datosPlanta.ts,planta.css}. B = BOCETO_C3/boceto_C3_aprobado.html.
1. Obs. usuario: clic en caja/toma SIN CERO no lleva a ningún lado (desvío pedido sobre B). plantaSvg.ts:316 cajaLineaSVG: si !cj.tomas.some(t=>CEROS[t.cero]) emitir <g class="cj sinCero"> sin data-caja/role/tabindex; :414 fila de vistaLinea sin CERO sin class="ck" ni data-caja; PlantaC3.tsx:121 guarda: no setCaja si la caja no tiene CERO; planta.css: .cj.sinCero{cursor:default} y sin resplandor en hover/focus.
2. CSS .plin (B:399-402) adaptado al contenedor de la app: vista de línea cabe en pantalla, tabla con scroll propio y thead sticky.
3. .es y .ed literales de B:224-229 (grid 1fr 1fr; .in b var(--pow), .out b var(--dat); .ed color #fcd34d, borde dashed #7a5a07, :focus #2a2410).
4. .plDrawer: absolute dentro del área de contenido, bottom:30px como B:202 (no fixed sobre la barra).
5. Quitar añadidos: «PZAS» (plantaSvg.ts:319), «· sensor de piezas» (:437); .plToast con estilo de #toast de B (~390).
6. Cabeceras de línea con ${L.fmt} si hay dato (B:1304, 2392).
7. «Cajas con nodo» = total de nodos (B:1289).
Pendiente anotado (sin dato): huérfanas (huerf:false fijo), paquetes recibidos hoy «—».

# Encargo corrector 07 · Equipos
Archivos: c3/EquiposC3.tsx, c3/equipos/{equiposSvg.ts,datosEquipos.ts,equipos.css}. B vistaEquipos ~1486-1563, CSS B:450-467, ajustarEqHd B:3232-3245.
1. Obs. usuario: Componentes, Motores y sondas, Toma/rol/lugar y pieza SIN scroll (solo Resumen). Clase fit en raíz .vxEquipos cuando pieza||sub!=='resumen': .vxEquipos.fit{height:100%;overflow:hidden;display:flex;flex-direction:column}, div hijo flex:1;min-height:0;column; .eqgrid.fit{flex:1 1 auto;min-height:0;margin-bottom:0} (B:457-458); padding 14px 20px 24px.
2. #eqcard{flex:1;display:flex;flex-direction:column;min-height:0} (B:454); .eqgrid.fit #eqcard overflow:hidden (B:460); .eqgrid.fit #eqcard>.pl{flex:1;min-height:0;margin:0;box-sizing:border-box} (B:466); .eqsen .mini svg{flex:1;height:auto!important;min-height:44px} (B:467).
3. Portar ajustarEqHd en useEffect + resize: zoom #eqcard 1→0,62 paso 0,03 hasta que no desborde; ancho del hilo; subs alineadas a .eqder; top de .eqclic según [data-pz=motorImp].
4. maxh calc(100vh - 178px): recalcular con la cabecera dentro (o que el SVG llene .marco con max-height:100%).
5. Contenido: Componentes con nombre en negrita + clave en <small> (B:1455); Motores «— (una sonda por CERO)» en motor 2; historial de Toma con columna Rol (B:1465) y «Cúcuta · » en Lugar vigente; sparklines de Resumen con las 6 señales de B (incluye Índice de anomalía), color y umbral, si hay datos; si no, «—».
6. Banner .mes (oculto salvo archivo) y bloque REVISAR «Confirmar revisión» deshabilitado con title «Pendiente: sin ruta en el backend» si no hay dato.
7. Quitar restos de planta.css copiados en equipos.css:1-22 sin uso.

# Encargo corrector 07 · Bandeja (PENDIENTE; 2 evaluadores coinciden)
Archivos: c3/BandejaC3.tsx, c3/bandeja/{bandejaSvg.ts,datosBandeja.ts,bandeja.css}. B vistaBandeja ~1564-1620, ajustarBandeja B:3265-3277.
1. Alturas: subpestañas «Por revisar / Resueltos / Pareto» (hoy «Pendientes/Historial») y filtro de tipo (Todos los tipos / Advertencias / Paros con contador) van en B en la cabecera #hd y en el árbol lateral; en la app están dentro de la vista (~76 px de más). Decidir con el usuario si se mueven a .hd/árbol (C3Page; la barra de pestañas no se toca) o se deja como desvío.
2. Quitar bloque .ref «Refuerzos cumplidos» (B no lo pinta), clase .fijo del hilo (bandeja.css:202) y la leyenda «Sin dibujo para este caso» (B siempre llama escena).
3. .cad1.cmp .es1 / i / small y .selc.elegida, .cad1 .es1.causa con prefijo .vxBandeja (hoy pierden contra la base y filtran a otras pestañas).
4. .plano padding 22px 10px 10px + ::before «BORRADOR · por pulir» y [data-pend]:hover::before (B:678-681).
5. Padding 14px 20px 24px y overflow-x:hidden; portar ajustarBandeja (useLayoutEffect + resize: columnas .casog a W px, gráfica H al alto del marco).
6. Textos de B en costo: «$ —» con candado «(VER_COSTOS)», «sin paro → 0 m² · $ 0»; title de m² vacío si faltan datos. Pareto «minutos de paro de <mes>».
7. Recortar CSS muerto copiado de otras pestañas (bandeja.css:1-133).
8. Lentitud ~15 s: ver informe del agente 08 (si no quedó en ESTADO, repetir la medición).

# Lentitud de Bandeja · informe del agente 08 (11/12/2026, solo medición, nada aplicado)
- Causa: `GET /api/bandeja` (`apps/backend/src/domains/bandeja/bandeja.repository.ts#listarCasos`, 4 SELECT en paralelo) hace
  `OUTER APPLY dbo.fn_vx_conexion_en(<instante del caso>)` por cada fila (N+1). Cada llamada calcula la foto de los 190 equipos:
  1581 ms y 55.160 lecturas en LecturasInversor5min. CAMBIO_ESTADO (54 filas) midió 167 s; 94 filas en total. Índices existen.
- Mismo cuerpo filtrando `eq.equipo_id = @eq`: 1 ms y 6 lecturas.
- Propuesta: (09) nueva `dbo.fn_vx_conexion_en_equipo(@instante, @equipo_id)` en `database/procedures/R__fn_vx_conexion_en_equipo.sql`
  (copia de `R__fn_vx_conexion_en.sql` con el filtro por equipo; la original no se toca). (08) usarla en CAMBIO_ESTADO y PARO;
  EVENTO_INVERSOR une Equipos por equipo_num (sin equipo_num, ruta actual). Verificar salida idéntica antes/después. Meta < 1 s.
  Va por el ciclo del marco (09 escribe, Opus revisa, «sí» del usuario, aplicar en VERTEX_PRUEBA).
