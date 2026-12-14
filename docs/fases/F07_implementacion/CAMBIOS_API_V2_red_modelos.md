# Cambios de API v2: red y admin-modelos

## GET /api/red/c3
Tablas: `v2.Cajas` + `v2.Sistemas`, `v2.LecturasNodo5min` (por `caja_num`), `v2.PuntosAcceso`, `v2.EventosRed` (tipo ENERGIA).
El nodo ESP32 es la caja: `nodoNum` = `caja_num`. Sin `AsignacionNodoCaja`: las ventanas esperadas cuentan desde `Cajas.instalada_en` (sin fecha = desde siempre) y sin fecha de baja.
- `nodos[].nodoNum`: ahora es `caja_num` (mismo nombre, otro origen).
- `nodos[].nombre`: antes `Nodos.nombre ?? 'ND-n'`; ahora `NODO <código de caja>` (ej. `NODO L2-C03`).
- `nodos[].tipo`: siempre `CAJA` (ya no existe `RECEPTOR_BANCO` ni `Nodos.tipo`).
- `nodos[].linea`: sigue siendo `Sistemas.numero`. `caja` = `Cajas.codigo`, `cajaPosicion` = `Cajas.posicion`.
- `nodos[]` ya no incluye el receptor de banco; `resumen.nodos` cuenta solo cajas.
- `aps[].lado`: antes el nombre del valor de catálogo; ahora el código guardado en `PuntosAcceso.lado` (código de LADO_PLANTA).
- `receptores`: siempre `[]` (el nodo receptor del banco no se migró, V050 decisión 1). La ruta no pierde sentido, solo queda vacía hasta que se cree.
- `interrupciones[].nodosAfectados` → `cajasAfectadas` (`EventosRed.cajas_afectadas`). `clase` pasa tal cual la guarda `EventosRed.clase` (valores del CHECK v2: SIN_DATOS, FALLA_NODO, ENERGIA_PLANTA, ENERGIA_CAJA, RED_TOTAL, RED_LOCAL; los viejos CORTE_ENERGIA/FALTA_RED/BAJON_TENSION ya no los emite la base). `linea` = `Sistemas.numero` del `sistema_id` del evento.
- Sin llaves guid en esta ruta.

## GET /api/admin/modelos
Tablas: `v2.ModelosInversor`, `v2.MapaRegistrosInversor`, `v2.Variables`, `v2.Inversores`.
- Forma del JSON sin cambios (`modeloInversorId`, `registros[].mapaId`, …).
- Internamente el mapa se une a la variable por `variable_num` (smallint) en lugar de `variable_id` (guid); no se expone en el JSON.
