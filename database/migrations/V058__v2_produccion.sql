:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V058__v2_produccion.sql   (F07, esquema nuevo, grupo Produccion: 11 tablas en el esquema v2, 1 SEQUENCE y 2 vistas)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V058__v2_produccion.sql
-- Requiere V049 (v2.MapaLlaves), V050 (v2.Plantas), V051 (v2.Equipos, v2.Sistemas, v2.Cajas), V054 (v2.MinadoFila, v2.MinadoChequeo), V056 (dbo.fn_vx_modo_demo_v2),
-- V057 (v2.Intervenciones, para HistorialPlanes), V070 (v2.Catalogos), V071 (v2.Usuarios) y V076 (v2.ResumenDiarioCaja, para la vista).
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente.
--   Etapa A = comprobaciones + DDL + copia + minado, en una transaccion (sin SET XACT_ABORT: el CATCH hace ROLLBACK).
--   Etapa B = vistas y triggers (un lote por objeto; CREATE OR ALTER). Etapa C = conteos origen = destino (solo lectura).
-- NO borra ni altera nada de dbo: copia las tablas viejas a v2. Unicos cambios fuera de las tablas nuevas: traduccion de filas pendiente_dia3 en
-- v2.MinadoFila / v2.MinadoChequeo (UPDATE previsto en la cabecera de V054).
--
-- MAPEO VIEJA -> NUEVA (11 tablas; entre parentesis las filas esperadas)
--   ProduccionProductos (8)  -> v2.ProduccionProductos  producto_id CONSERVADO (IDENTITY). Solo producto_id, nombre, activo (diseno: «solo nombre, activo»):
--        se quitan espesor_mm, esmalte_g_m2, absorcion y creado_en (hoy 1 producto con espesor/esmalte/absorcion; ver dudas).
--   ProduccionFormatos (5)   -> v2.ProduccionFormatos   formato_id CONSERVADO. Igual que la vieja (ancho_cm, largo_cm, codigo, area_m2, creado_en).
--   PreciosProducto (9)      -> v2.PreciosProducto      precio_id CONSERVADO. planta_id guid -> planta_num (las 9 filas tienen planta NULL: toman la unica planta de v2.Plantas);
--        calidad_valor_id -> calidad_catalogo_id (v2.Catalogos conserva los ids: 25 PRIMERA, 26 SEGUNDA, 27 TERCERA). producto_id/formato_id siguen NULL-ables (NULL = todos).
--   CapacidadLineaFormato (10) -> v2.CapacidadFormato   cap_id CONSERVADO. linea_id guid -> sistema_id (MapaLlaves 'Sistema').
--   CalendarioLineas (10)    -> v2.CalendarioSistemas   cal_id CONSERVADO. linea_id guid -> sistema_id. Nombres de los procedimientos: sistema_id, estado, desde, hasta.
--   ProgramasMensuales (6)   -> v2.ProgramasMensuales   programa_id CONSERVADO. planta_id guid -> planta_num.
--   ProduccionLotes (71)     -> v2.ProduccionLotes      lote_id CONSERVADO (es int IDENTITY: NO hace falta llave nueva en MapaLlaves). linea (tinyint) + linea_id (guid) -> sistema_id
--        (las 6 lineas coinciden: linea = sistema_id). Se quita carga_id (guid sin destino: agrupaba las filas de una carga del Excel; programa_id ya enlaza el programa).
--        Nombres que usan los procedimientos: sistema_id, inicio_real, fin_real, cancelado_en, producto_id, formato_id.
--   ProduccionTramos (71) + ProduccionTramoM2 (67) -> v2.CorridasLote   tramo_id CONSERVADO. linea -> sistema_id. Las columnas de ProduccionTramoM2 pasan al mismo registro:
--        m2_primera, m2_segunda, m2_tercera, m2_rotura, m2_nota, m2_guardado_por, m2_guardado_en (NULL en los 4 tramos que no tienen m2 todavia). Se conserva kwh de la corrida.
--   ProduccionLoteCierre (68) -> v2.ProduccionLoteCierre  PK (lote_id, version) igual.
--   ProduccionLoteEquipo (2.455) -> v2.ProduccionLoteEquipo  PK (lote_id, mes, equipo_num): equipo_id guid sale (equipo_num ya estaba en la vieja y se verifica contra MapaLlaves 'Equipo');
--        linea_id guid -> sistema_id.
--   ProduccionLoteFechas (202) + ProgramaMensualHistorial (55) -> v2.HistorialPlanes (257)  PK hist_id bigint IDENTITY, discriminador tipo: 'LOTE' (fechas del lote: campo, antes, despues,
--        origen, fuente), 'PROGRAMA' (antes_json, despues_json, hash_sha256, lote_id opcional), 'ORDEN_MANT' (intervencion_num; sin filas hoy: la orden de mantenimiento se archivara aqui).
--        Las 202 filas de fechas CONSERVAN su fecha_id como hist_id (el minado las referencia); las 55 del programa reciben los ids siguientes, en el orden de su hist_id viejo.
--   ProduccionLoteMes (88)   -> SIN TABLA: vista v2.vw_ProduccionLoteMes (kwh, horas de marcha y arranques por lote x mes, desde v2.ProduccionLoteEquipo). Los datos no se copian: son derivados.
--        Las columnas tarifa_cop_kwh y costo_energia dependen de CostosUnitarios/TarifasEnergia (grupo Energia): NO llevan FK ni se calculan aqui (lo hace V059).
--   ProduccionTramoCajas (0) -> SIN TABLA: vista v2.vw_CorridaCajas (por corrida y caja, sobre v2.ResumenDiarioCaja; granularidad diaria).
--   ProduccionLoteConsecutivo (1 fila, ultimo = 118) -> SEQUENCE v2.ProduccionLoteConsecutivo (int, desde max(ultimo, max(numero)) + 1). La tabla vieja NO era una SEQUENCE: se reemplaza.
--
-- LLAVES NUEVAS EN MapaLlaves: NINGUNA. Todas las tablas de Produccion ya tienen llave numerica (lote_id, tramo_id, programa_id, cal_id, cap_id, precio_id, hist_id/fecha_id);
--   solo cambian guid -> numero las referencias a Sistema (linea_id), Planta (planta_id) y Equipo (equipo_id), que ya estan en MapaLlaves.
--
-- NO SE CREA NINGUN OBJETO DE ENERGIA: no hay FK a CostosUnitarios/TarifasEnergia (las columnas de costo por lote de ProduccionLoteMes no se migran; V059 las calcula).
--
-- MINADO (pendiente_dia3 = 1 -> 0). Hoy 819 OK + 2 CORREGIDA + 13 CANCELADA con pendiente_dia3 = 1; los 3 grupos de chequeos de Produccion tambien.
--   v2.MinadoFila 'ProduccionLotes' (76)        Tabla igual; Clave = lote_id (69). Las 7 claves 'L5|2026-08-14T05:00:00' (CANCELADA, lote que ya no existe) -> 'viejo:<clave>'.
--   v2.MinadoFila 'ProduccionTramos' (69)       -> Tabla 'CorridasLote', Clave = tramo_id.
--   v2.MinadoFila 'ProduccionLoteFechas' (201)  -> Tabla 'HistorialPlanes', Clave = hist_id (= fecha_id conservado).
--   v2.MinadoFila 'ProduccionLoteCierre' (68)   Tabla igual; Clave 'lote|version' igual.
--   v2.MinadoFila 'ProduccionLoteEquipo' (322)  Tabla igual; Clave 'lote|mes|GUID' -> 'lote|mes|equipo_num'.
--   v2.MinadoFila 'ProgramasMensuales' (8)      Tabla igual; Clave = programa_id (6). Las 2 'L5|2026-08' y 'L6|2026-08' (CANCELADA) -> 'viejo:<clave>'.
--   v2.MinadoFila 'CalendarioLineas' (10)       -> Tabla 'CalendarioSistemas', Clave = cal_id.
--   v2.MinadoFila 'ProduccionLoteMes' (80)      SIN TABLA DESTINO (pasa a vista): se dejan con Tabla/Clave iguales, Estado = 'CANCELADA' (historia) y pendiente_dia3 = 0, para que la
--        revision del minado no las marque FILA_ORIGEN_DESAPARECIDA (ver dudas).
--   v2.MinadoChequeo: 'CalendarioLineas' (2) -> 'CalendarioSistemas'; 'ProduccionTramos' (3) -> 'CorridasLote'; 'ProduccionLotes' (3) y 'ProgramasMensuales' (1) conservan el nombre; todos con pendiente_dia3 = 0.
--   Las filas VIVAS (OK, ERROR, CORREGIDA) deben traducirse a una fila que exista en v2: si no, THROW. Las CANCELADA/ELIMINADA sin origen quedan 'viejo:<clave>' (regla de V054).
--
-- TRIGGERS (de pendientes_dia3/triggers_dia3.sql, con el interruptor dbo.fn_vx_modo_demo_v2() y el patron de V056; 8 en total):
--   TR_v2_CalendarioSistemas_no_borrar · TR_v2_HistorialPlanes_inmutable (con interruptor en 1 deja pasar UPDATE y DELETE: reescribe todas las columnas) ·
--   TR_v2_ProduccionLotes_no_borrar · TR_v2_ProduccionLotes_plan_inmutable (linea/linea_id -> sistema_id) · TR_v2_ProduccionLoteEquipo_inalterable ·
--   TR_v2_ProduccionLoteCierre_inmutable · TR_v2_CorridasLote_no_borrar · TR_v2_CorridasLote_inalterable (fusiona TR_ProdTramos_inalterable + TR_ProdTrM2_solo_insertar:
--   una corrida sellada solo admite que se llenen los m2, una sola vez). TR_ProdTrCajas_solo_insertar NO se recrea (la tabla pasa a vista).
--
-- IDEMPOTENTE: si las 11 tablas existen, la etapa A no hace nada; B recrea vistas y triggers (CREATE OR ALTER); C solo verifica. Estado parcial (1 a 10 existentes) = THROW. No inserta
--   en schema_migrations. Sin ONLINE=ON.
--
-- REVERSA (en este orden):
--   DROP VIEW v2.vw_CorridaCajas; DROP VIEW v2.vw_ProduccionLoteMes; DROP SEQUENCE v2.ProduccionLoteConsecutivo;
--   DROP TABLE v2.HistorialPlanes; DROP TABLE v2.ProduccionLoteEquipo; DROP TABLE v2.ProduccionLoteCierre; DROP TABLE v2.CorridasLote; DROP TABLE v2.ProduccionLotes;
--   DROP TABLE v2.ProgramasMensuales; DROP TABLE v2.CalendarioSistemas; DROP TABLE v2.CapacidadFormato; DROP TABLE v2.PreciosProducto; DROP TABLE v2.ProduccionFormatos; DROP TABLE v2.ProduccionProductos;
--   (los triggers caen con sus tablas)
--   Minado: UPDATE v2.MinadoFila SET pendiente_dia3 = 1, Tabla = <nombre viejo> WHERE Tabla IN ('CorridasLote', 'HistorialPlanes', 'CalendarioSistemas') (y las 4 que conservan nombre con pendiente_dia3 = 0 desde
--           la ultima corrida de minado); la Clave original (guid de equipo, claves 'L5|...') se recupera desde dbo.MinadoFila por FilaId; las 80 de ProduccionLoteMes: Estado vuelve de dbo.MinadoFila por FilaId;
--           UPDATE v2.MinadoChequeo SET Tabla = <viejo>, pendiente_dia3 = 1 WHERE Tabla IN ('CorridasLote', 'CalendarioSistemas', 'ProduccionLotes', 'ProgramasMensuales').
-- ============================================================
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V058: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL, copia y minado (una transaccion)
-- ====================================================================
DECLARE @n_exist int, @n int, @m nvarchar(2000), @seq int, @sql nvarchar(400);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Plantas', N'U') IS NULL OR OBJECT_ID(N'v2.Sistemas', N'U') IS NULL OR OBJECT_ID(N'v2.Equipos', N'U') IS NULL
       OR OBJECT_ID(N'v2.Cajas', N'U') IS NULL OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL OR OBJECT_ID(N'v2.Intervenciones', N'U') IS NULL
       OR OBJECT_ID(N'v2.ResumenDiarioCaja', N'U') IS NULL OR OBJECT_ID(N'v2.MinadoFila', N'U') IS NULL OR OBJECT_ID(N'v2.MinadoChequeo', N'U') IS NULL
       OR OBJECT_ID(N'dbo.fn_vx_modo_demo_v2', N'FN') IS NULL
        THROW 58050, N'V058: falta V049-V057/V070/V071/V076 (MapaLlaves, Plantas, Sistemas, Equipos, Cajas, Catalogos, Usuarios, Intervenciones, ResumenDiarioCaja, MinadoFila, MinadoChequeo o dbo.fn_vx_modo_demo_v2 no existen).', 1;

    SELECT @n = COUNT(*) FROM (VALUES (N'ProduccionProductos'), (N'ProduccionFormatos'), (N'PreciosProducto'), (N'CapacidadLineaFormato'), (N'CalendarioLineas'), (N'ProgramasMensuales'),
                                      (N'ProduccionLotes'), (N'ProduccionTramos'), (N'ProduccionTramoM2'), (N'ProduccionLoteCierre'), (N'ProduccionLoteEquipo'), (N'ProduccionLoteFechas'),
                                      (N'ProgramaMensualHistorial'), (N'ProduccionLoteConsecutivo'), (N'Lineas')) t(n)
    WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    IF @n > 0
        THROW 58051, N'V058: faltan tablas viejas en dbo (Produccion*, PreciosProducto, CapacidadLineaFormato, CalendarioLineas, ProgramasMensuales, ProgramaMensualHistorial o Lineas).', 1;

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'ProduccionProductos'), (N'ProduccionFormatos'), (N'PreciosProducto'), (N'CapacidadFormato'), (N'CalendarioSistemas'), (N'ProgramasMensuales'),
                                            (N'ProduccionLotes'), (N'CorridasLote'), (N'ProduccionLoteCierre'), (N'ProduccionLoteEquipo'), (N'HistorialPlanes')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 11)
        THROW 58052, N'V058: estado parcial (existen algunas de las 11 tablas v2 de Produccion pero no todas). Revisar a mano.', 1;

    IF @n_exist = 0
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        -- Sistemas (lineas): toda linea usada tiene llave 'Sistema' y su numero coincide con el campo tinyint linea (linea = sistema_id)
        SELECT @n = COUNT(*) FROM dbo.ProduccionLotes l
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m JOIN dbo.Lineas x ON x.linea_id = m.guid_viejo
                          WHERE m.entidad = N'Sistema' AND m.guid_viejo = l.linea_id AND x.numero = l.linea AND m.num_nuevo = l.linea);
        IF @n > 0 THROW 58053, N'V058: hay lotes cuya linea_id no coincide con MapaLlaves ''Sistema'' (numero de linea = sistema_id).', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id WHERE t.linea <> l.linea;
        IF @n > 0 THROW 58054, N'V058: hay tramos cuya linea difiere de la de su lote.', 1;
        SELECT @n = COUNT(*) FROM dbo.CalendarioLineas c WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Sistema' AND m.guid_viejo = c.linea_id);
        IF @n > 0 THROW 58055, N'V058: hay filas de CalendarioLineas con linea_id sin llave ''Sistema''.', 1;
        SELECT @n = COUNT(*) FROM dbo.CapacidadLineaFormato c WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Sistema' AND m.guid_viejo = c.linea_id);
        IF @n > 0 THROW 58056, N'V058: hay filas de CapacidadLineaFormato con linea_id sin llave ''Sistema''.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteEquipo e
        WHERE e.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Sistema' AND m.guid_viejo = e.linea_id);
        IF @n > 0 THROW 58057, N'V058: hay filas de ProduccionLoteEquipo con linea_id sin llave ''Sistema''.', 1;

        -- Plantas: ProgramasMensuales y PreciosProducto
        SELECT @n = COUNT(*) FROM dbo.ProgramasMensuales p WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = p.planta_id);
        IF @n > 0 THROW 58058, N'V058: hay programas con planta_id sin llave ''Planta''.', 1;
        SELECT @n = COUNT(*) FROM dbo.PreciosProducto p WHERE p.planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Planta' AND m.guid_viejo = p.planta_id);
        IF @n > 0 THROW 58059, N'V058: hay precios con planta_id sin llave ''Planta''.', 1;
        IF EXISTS (SELECT 1 FROM dbo.PreciosProducto WHERE planta_id IS NULL) AND (SELECT COUNT(*) FROM v2.Plantas) <> 1
            THROW 58060, N'V058: hay precios sin planta y v2.Plantas no tiene exactamente una planta a la que asignarlos.', 1;

        -- Equipos: equipo_num de ProduccionLoteEquipo coincide con la llave 'Equipo' de su equipo_id y existe en v2.Equipos
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteEquipo e
        WHERE NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Equipo' AND m.guid_viejo = e.equipo_id AND m.num_nuevo = e.equipo_num)
           OR NOT EXISTS (SELECT 1 FROM v2.Equipos q WHERE q.equipo_num = e.equipo_num);
        IF @n > 0 THROW 58061, N'V058: hay filas de ProduccionLoteEquipo cuyo equipo_num no coincide con MapaLlaves ''Equipo'' o no existe en v2.Equipos.', 1;
        SELECT @n = COUNT(*) FROM (SELECT lote_id, mes, equipo_num FROM dbo.ProduccionLoteEquipo GROUP BY lote_id, mes, equipo_num HAVING COUNT(*) > 1) x;
        IF @n > 0 THROW 58062, N'V058: ProduccionLoteEquipo tiene (lote, mes, equipo_num) repetidos.', 1;

        -- Productos, formatos, catalogo, programa, lotes huerfanos
        SELECT @n = COUNT(*) FROM dbo.ProduccionLotes l
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos p WHERE p.producto_id = l.producto_id) OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos f WHERE f.formato_id = l.formato_id)
           OR (l.programa_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProgramasMensuales g WHERE g.programa_id = l.programa_id));
        IF @n > 0 THROW 58063, N'V058: hay lotes con producto, formato o programa inexistente.', 1;
        SELECT @n = COUNT(*) FROM dbo.PreciosProducto p
        WHERE NOT EXISTS (SELECT 1 FROM v2.Catalogos c WHERE c.catalogo_id = p.calidad_valor_id)
           OR (p.producto_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos x WHERE x.producto_id = p.producto_id))
           OR (p.formato_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos x WHERE x.formato_id = p.formato_id));
        IF @n > 0 THROW 58064, N'V058: hay precios con calidad (v2.Catalogos), producto o formato inexistente.', 1;
        SELECT @n = COUNT(*) FROM dbo.CapacidadLineaFormato c WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos f WHERE f.formato_id = c.formato_id);
        IF @n > 0 THROW 58065, N'V058: hay filas de CapacidadLineaFormato con formato inexistente.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionTramos t WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = t.lote_id) OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos f WHERE f.formato_id = t.formato_id);
        IF @n > 0 THROW 58066, N'V058: hay tramos con lote o formato inexistente.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionTramoM2 m WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramos t WHERE t.tramo_id = m.tramo_id);
        IF @n > 0 THROW 58067, N'V058: hay m2 de tramo (ProduccionTramoM2) sin tramo.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteCierre c WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = c.lote_id);
        IF @n > 0 THROW 58068, N'V058: hay cierres sin lote.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteEquipo e WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = e.lote_id);
        IF @n > 0 THROW 58069, N'V058: hay filas de ProduccionLoteEquipo sin lote.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProduccionLoteFechas h WHERE NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = h.lote_id);
        IF @n > 0 THROW 58070, N'V058: hay fechas de lote (ProduccionLoteFechas) sin lote.', 1;
        SELECT @n = COUNT(*) FROM dbo.ProgramaMensualHistorial h
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ProgramasMensuales p WHERE p.programa_id = h.programa_id)
           OR (h.lote_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = h.lote_id));
        IF @n > 0 THROW 58071, N'V058: hay historial de programa sin programa o con lote inexistente.', 1;

        -- Usuarios (todos los guid de autor deben existir en v2.Usuarios; V071 conservo los guid)
        SELECT @n = (SELECT COUNT(*) FROM dbo.ProduccionLotes x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.creado_por)
                                                                 OR (x.cancelado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cancelado_por)))
                  + (SELECT COUNT(*) FROM dbo.ProduccionTramos x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.inicio_por)
                                                                 OR (x.cierre_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cierre_por)))
                  + (SELECT COUNT(*) FROM dbo.ProduccionTramoM2 x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.guardado_por))
                  + (SELECT COUNT(*) FROM dbo.ProduccionLoteCierre x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cerrado_por))
                  + (SELECT COUNT(*) FROM dbo.ProgramasMensuales x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cargado_por)
                                                                 OR (x.confirmado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.confirmado_por)))
                  + (SELECT COUNT(*) FROM dbo.CalendarioLineas x WHERE x.registrado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.registrado_por))
                  + (SELECT COUNT(*) FROM dbo.ProduccionLoteFechas x WHERE x.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cambiado_por))
                  + (SELECT COUNT(*) FROM dbo.ProgramaMensualHistorial x WHERE NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = x.cambiado_por));
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V058: ', @n, N' referencia(s) a usuarios (creado_por, inicio_por, cerrado_por, cambiado_por...) que no existen en v2.Usuarios.');
            THROW 58072, @m, 1;
        END;

        -- Minado: las filas VIVAS de cada tabla deben tener su origen en la tabla nueva (se comprueba contra las tablas VIEJAS: la copia conserva los ids)
        SELECT @n = COUNT(*) FROM v2.MinadoFila f
        WHERE f.pendiente_dia3 = 1 AND f.Estado IN ('OK', 'ERROR', 'CORREGIDA')
          AND ( (f.Tabla = 'ProduccionLotes'       AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes x WHERE x.lote_id = TRY_CONVERT(int, f.Clave)))
             OR (f.Tabla = 'ProduccionTramos'      AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramos x WHERE x.tramo_id = TRY_CONVERT(int, f.Clave)))
             OR (f.Tabla = 'ProduccionLoteFechas'  AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas x WHERE x.fecha_id = TRY_CONVERT(bigint, f.Clave)))
             OR (f.Tabla = 'ProduccionLoteCierre'  AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre x WHERE CONCAT(x.lote_id, '|', x.version) = f.Clave))
             OR (f.Tabla = 'ProduccionLoteEquipo'  AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo x
                                                                   WHERE x.equipo_id = TRY_CONVERT(uniqueidentifier, RIGHT(f.Clave, 36)) AND CONCAT(x.lote_id, '|', CONVERT(char(10), x.mes, 23), '|') = LEFT(f.Clave, LEN(f.Clave) - 36)))
             OR (f.Tabla = 'ProgramasMensuales'    AND NOT EXISTS (SELECT 1 FROM dbo.ProgramasMensuales x WHERE x.programa_id = TRY_CONVERT(int, f.Clave)))
             OR (f.Tabla = 'CalendarioLineas'      AND NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas x WHERE x.cal_id = TRY_CONVERT(int, f.Clave))) );
        IF @n > 0
        BEGIN
            SET @m = CONCAT(N'V058: ', @n, N' fila(s) viva(s) de MinadoFila (Produccion/Calendario/Programas) sin origen en la tabla vieja; no se pueden traducir.');
            THROW 58073, @m, 1;
        END;

        BEGIN TRANSACTION;

        -- ---------- DDL ----------
        -- 1) ProduccionProductos (solo nombre y activo)
        CREATE TABLE v2.ProduccionProductos (
            producto_id int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_ProdProductos PRIMARY KEY,
            nombre      nvarchar(200) NOT NULL CONSTRAINT UQ_v2_ProdProductos_nombre UNIQUE,
            activo      bit           NOT NULL CONSTRAINT DF_v2_ProdProductos_activo DEFAULT 1
        );

        -- 2) ProduccionFormatos
        CREATE TABLE v2.ProduccionFormatos (
            formato_id int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_ProdFormatos PRIMARY KEY,
            ancho_cm   smallint     NOT NULL,
            largo_cm   smallint     NOT NULL,
            codigo     nvarchar(24) NULL,
            area_m2    decimal(9, 4) NULL,
            creado_en  datetime2(3) NOT NULL CONSTRAINT DF_v2_ProdFormatos_creado DEFAULT SYSUTCDATETIME(),
            CONSTRAINT CK_v2_ProdFormatos_medidas CHECK (ancho_cm BETWEEN 1 AND 999 AND largo_cm BETWEEN 1 AND 999),
            CONSTRAINT UQ_v2_ProdFormatos_medidas UNIQUE (ancho_cm, largo_cm)
        );

        -- 3) PreciosProducto (precio por m2 y calidad; vigencia por fechas)
        CREATE TABLE v2.PreciosProducto (
            precio_id           int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_PreciosProducto PRIMARY KEY,
            planta_num          tinyint       NOT NULL CONSTRAINT FK_v2_PreciosProducto_planta REFERENCES v2.Plantas (planta_num),
            producto_id         int           NULL CONSTRAINT FK_v2_PreciosProducto_producto REFERENCES v2.ProduccionProductos (producto_id),
            formato_id          int           NULL CONSTRAINT FK_v2_PreciosProducto_formato REFERENCES v2.ProduccionFormatos (formato_id),
            calidad_catalogo_id smallint      NOT NULL CONSTRAINT FK_v2_PreciosProducto_calidad REFERENCES v2.Catalogos (catalogo_id),
            desde               date          NOT NULL,
            hasta               date          NULL,
            cop_m2              decimal(12, 2) NOT NULL CONSTRAINT CK_v2_PreciosProducto_cop CHECK (cop_m2 >= 0),
            fuente              nvarchar(600) NOT NULL,
            es_estimado         bit           NOT NULL CONSTRAINT DF_v2_PreciosProducto_est DEFAULT 1,
            CONSTRAINT CK_v2_PreciosProducto_fechas CHECK (hasta IS NULL OR hasta >= desde)
        );
        CREATE UNIQUE INDEX UX_v2_PreciosProducto_vigente ON v2.PreciosProducto (planta_num, producto_id, formato_id, calidad_catalogo_id) WHERE hasta IS NULL;

        -- 4) CapacidadFormato (antes CapacidadLineaFormato): piezas por minuto de un sistema (linea) con un formato
        CREATE TABLE v2.CapacidadFormato (
            cap_id        int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_CapacidadFormato PRIMARY KEY,
            sistema_id    smallint      NOT NULL CONSTRAINT FK_v2_CapacidadFormato_sistema REFERENCES v2.Sistemas (sistema_id),
            formato_id    int           NOT NULL CONSTRAINT FK_v2_CapacidadFormato_formato REFERENCES v2.ProduccionFormatos (formato_id),
            piezas_min    decimal(7, 2) NOT NULL CONSTRAINT CK_v2_CapacidadFormato_piezas CHECK (piezas_min > 0),
            vigente_desde date          NOT NULL,
            vigente_hasta date          NULL,
            CONSTRAINT CK_v2_CapacidadFormato_fechas CHECK (vigente_hasta IS NULL OR vigente_hasta >= vigente_desde)
        );
        CREATE UNIQUE INDEX UX_v2_CapacidadFormato_vigente ON v2.CapacidadFormato (sistema_id, formato_id) WHERE vigente_hasta IS NULL;

        -- 5) CalendarioSistemas (antes CalendarioLineas)
        CREATE TABLE v2.CalendarioSistemas (
            cal_id         int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_CalendarioSistemas PRIMARY KEY,
            sistema_id     smallint      NOT NULL CONSTRAINT FK_v2_CalendarioSistemas_sistema REFERENCES v2.Sistemas (sistema_id),
            desde          datetime2(0)  NOT NULL,
            hasta          datetime2(0)  NULL,
            estado         varchar(16)   NOT NULL CONSTRAINT CK_v2_CalendarioSistemas_estado CHECK (estado IN ('PARO_PROGRAMADO', 'APAGADA_PROGRAMA', 'ACTIVA')),
            motivo         nvarchar(600) NULL,
            registrado_por uniqueidentifier NULL CONSTRAINT FK_v2_CalendarioSistemas_usuario REFERENCES v2.Usuarios (usuario_id),
            origen         varchar(10)   NOT NULL CONSTRAINT DF_v2_CalendarioSistemas_origen DEFAULT 'MANUAL',
            CONSTRAINT CK_v2_CalendarioSistemas_fechas CHECK (hasta IS NULL OR hasta > desde)
        );
        CREATE UNIQUE INDEX UX_v2_CalendarioSistemas_vigente ON v2.CalendarioSistemas (sistema_id) WHERE hasta IS NULL;

        -- 6) ProgramasMensuales
        CREATE TABLE v2.ProgramasMensuales (
            programa_id       int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_ProgramasMensuales PRIMARY KEY,
            planta_num        tinyint        NOT NULL CONSTRAINT FK_v2_ProgramasMensuales_planta REFERENCES v2.Plantas (planta_num),
            mes               date           NOT NULL CONSTRAINT CK_v2_ProgramasMensuales_dia1 CHECK (DATEPART(DAY, mes) = 1),
            estado            varchar(10)    NOT NULL CONSTRAINT DF_v2_ProgramasMensuales_estado DEFAULT 'BORRADOR'
                              CONSTRAINT CK_v2_ProgramasMensuales_estado CHECK (estado IN ('BORRADOR', 'CONFIRMADO')),
            filas             int            NOT NULL,
            m2_total          decimal(14, 2) NULL,
            archivo_hash      varbinary(32)  NULL,
            cargado_por       uniqueidentifier NOT NULL CONSTRAINT FK_v2_ProgramasMensuales_cargado REFERENCES v2.Usuarios (usuario_id),
            cargado_en        datetime2(3)   NOT NULL CONSTRAINT DF_v2_ProgramasMensuales_cargado DEFAULT SYSUTCDATETIME(),
            confirmado_por    uniqueidentifier NULL CONSTRAINT FK_v2_ProgramasMensuales_confirmado REFERENCES v2.Usuarios (usuario_id),
            confirmado_en     datetime2(3)   NULL,
            fecha_lanzamiento date           NULL,
            turnos_dia        tinyint        NULL,
            horas_turno       tinyint        NULL,
            rendimiento_pct   decimal(5, 2)  NULL,
            CONSTRAINT CK_v2_ProgramasMensuales_conf CHECK (estado = 'BORRADOR' OR (confirmado_en IS NOT NULL AND archivo_hash IS NOT NULL))
        );
        CREATE UNIQUE INDEX UX_v2_ProgramasMensuales_confirmado ON v2.ProgramasMensuales (planta_num, mes) WHERE estado = 'CONFIRMADO';

        -- 7) ProduccionLotes
        CREATE TABLE v2.ProduccionLotes (
            lote_id            int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_ProduccionLotes PRIMARY KEY,
            numero             int           NOT NULL CONSTRAINT UQ_v2_ProduccionLotes_numero UNIQUE,
            codigo             varchar(20)   NOT NULL CONSTRAINT UQ_v2_ProduccionLotes_codigo UNIQUE,
            producto_id        int           NOT NULL CONSTRAINT FK_v2_ProduccionLotes_producto REFERENCES v2.ProduccionProductos (producto_id),
            formato_id         int           NOT NULL CONSTRAINT FK_v2_ProduccionLotes_formato REFERENCES v2.ProduccionFormatos (formato_id),
            sistema_id         smallint      NOT NULL CONSTRAINT FK_v2_ProduccionLotes_sistema REFERENCES v2.Sistemas (sistema_id),
            programa_id        int           NULL CONSTRAINT FK_v2_ProduccionLotes_programa REFERENCES v2.ProgramasMensuales (programa_id),
            origen_lote        varchar(14)   NOT NULL CONSTRAINT DF_v2_ProduccionLotes_origen DEFAULT 'PROGRAMA'
                               CONSTRAINT CK_v2_ProduccionLotes_origen CHECK (origen_lote IN ('PROGRAMA', 'FUERA_PROGRAMA')),
            inicio_prog        datetime2(0)  NOT NULL,
            fin_prog           datetime2(0)  NOT NULL,
            inicio_vigente     datetime2(0)  NULL,
            fin_vigente        datetime2(0)  NULL,
            fin_tentativo      datetime2(0)  NULL,
            inicio_real        datetime2(3)  NULL,
            fin_real           datetime2(3)  NULL,
            fin_abierto_en     datetime2(3)  NULL,
            duracion_estimada_h decimal(8, 2) NULL,
            m2_programados     decimal(12, 2) NOT NULL CONSTRAINT CK_v2_ProduccionLotes_m2 CHECK (m2_programados > 0),
            m2_necesidad       decimal(12, 2) NULL CONSTRAINT CK_v2_ProduccionLotes_m2nec CHECK (m2_necesidad >= 0),
            m2_stock           decimal(12, 2) NOT NULL CONSTRAINT DF_v2_ProduccionLotes_stock DEFAULT 0 CONSTRAINT CK_v2_ProduccionLotes_m2stock CHECK (m2_stock >= 0),
            m2_esperados       decimal(12, 2) NULL,
            umbral_pct         decimal(5, 2)  NOT NULL CONSTRAINT DF_v2_ProduccionLotes_umbral DEFAULT 10 CONSTRAINT CK_v2_ProduccionLotes_umbral CHECK (umbral_pct BETWEEN 0 AND 100),
            estado             varchar(12)   NOT NULL CONSTRAINT DF_v2_ProduccionLotes_estado DEFAULT 'PROGRAMADO'
                               CONSTRAINT CK_v2_ProduccionLotes_estado CHECK (estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO', 'TERMINADO', 'CANCELADO')),
            adelantado         bit           NOT NULL CONSTRAINT DF_v2_ProduccionLotes_adelantado DEFAULT 0,
            creado_por         uniqueidentifier NOT NULL CONSTRAINT FK_v2_ProduccionLotes_creado REFERENCES v2.Usuarios (usuario_id),
            creado_en          datetime2(3)  NOT NULL CONSTRAINT DF_v2_ProduccionLotes_creado DEFAULT SYSUTCDATETIME(),
            cancelado_por      uniqueidentifier NULL CONSTRAINT FK_v2_ProduccionLotes_cancelado REFERENCES v2.Usuarios (usuario_id),
            cancelado_en       datetime2(3)  NULL,
            cancelado_nota     nvarchar(1000) NULL,
            CONSTRAINT CK_v2_ProduccionLotes_fechas  CHECK (fin_prog > inicio_prog),
            CONSTRAINT CK_v2_ProduccionLotes_vigente CHECK (fin_vigente IS NULL OR fin_vigente > COALESCE(inicio_vigente, inicio_prog)),
            CONSTRAINT CK_v2_ProduccionLotes_real    CHECK (fin_real IS NULL OR (inicio_real IS NOT NULL AND fin_real > inicio_real))
        );
        CREATE INDEX IX_v2_ProduccionLotes_sistema_estado ON v2.ProduccionLotes (sistema_id, estado, inicio_prog);
        CREATE INDEX IX_v2_ProduccionLotes_sistema_real ON v2.ProduccionLotes (sistema_id, inicio_real);
        CREATE UNIQUE INDEX UX_v2_ProduccionLotes_en_proceso ON v2.ProduccionLotes (sistema_id) WHERE estado = 'EN_PROCESO';

        -- 8) CorridasLote (antes ProduccionTramos + ProduccionTramoM2)
        CREATE TABLE v2.CorridasLote (
            tramo_id        int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_CorridasLote PRIMARY KEY,
            lote_id         int           NOT NULL CONSTRAINT FK_v2_CorridasLote_lote REFERENCES v2.ProduccionLotes (lote_id),
            numero          smallint      NOT NULL,
            sistema_id      smallint      NOT NULL CONSTRAINT FK_v2_CorridasLote_sistema REFERENCES v2.Sistemas (sistema_id),
            formato_id      int           NOT NULL CONSTRAINT FK_v2_CorridasLote_formato REFERENCES v2.ProduccionFormatos (formato_id),
            area_m2         decimal(9, 4) NOT NULL,
            inicio_clic     datetime2(3)  NOT NULL,
            inicio_por      uniqueidentifier NOT NULL CONSTRAINT FK_v2_CorridasLote_inicio_por REFERENCES v2.Usuarios (usuario_id),
            inicio_nota     nvarchar(1000) NOT NULL CONSTRAINT CK_v2_CorridasLote_inicio_nota CHECK (LEN(inicio_nota) >= 10),
            inicio_real     datetime2(3)  NULL,
            inicio_fuente   varchar(7)    NULL,
            cierre_tipo     varchar(9)    NULL CONSTRAINT CK_v2_CorridasLote_cierre_tipo CHECK (cierre_tipo IN ('CANCELAR', 'FINALIZAR', 'DETENER')),
            cierre_clic     datetime2(3)  NULL,
            cierre_por      uniqueidentifier NULL CONSTRAINT FK_v2_CorridasLote_cierre_por REFERENCES v2.Usuarios (usuario_id),
            cierre_nota     nvarchar(1000) NULL CONSTRAINT CK_v2_CorridasLote_cierre_nota CHECK (LEN(cierre_nota) >= 10),
            fin_real        datetime2(3)  NULL,
            fin_fuente      varchar(7)    NULL,
            piezas_prom     decimal(14, 2) NULL,
            m2_prom         decimal(14, 4) NULL,
            perdida         decimal(14, 2) NULL,
            obstruido_s     decimal(12, 4) NULL,
            horas           decimal(12, 4) NULL,
            ah              decimal(14, 4) NULL,
            kwh             decimal(12, 3) NULL,
            sellado_en      datetime2(3)  NULL,
            hash            varbinary(32) NULL,
            -- m2 por calidad (antes ProduccionTramoM2): se llenan una sola vez, todos juntos
            m2_primera      decimal(12, 2) NULL,
            m2_segunda      decimal(12, 2) NULL,
            m2_tercera      decimal(12, 2) NULL,
            m2_rotura       decimal(12, 2) NULL,
            m2_nota         nvarchar(1000) NULL,
            m2_guardado_por uniqueidentifier NULL CONSTRAINT FK_v2_CorridasLote_m2_por REFERENCES v2.Usuarios (usuario_id),
            m2_guardado_en  datetime2(3)  NULL,
            CONSTRAINT UQ_v2_CorridasLote_lote_numero UNIQUE (lote_id, numero),
            CONSTRAINT CK_v2_CorridasLote_cierre CHECK ((cierre_clic IS NULL AND cierre_tipo IS NULL AND cierre_por IS NULL AND cierre_nota IS NULL)
                                                     OR (cierre_clic IS NOT NULL AND cierre_tipo IS NOT NULL AND cierre_por IS NOT NULL AND cierre_nota IS NOT NULL)),
            CONSTRAINT CK_v2_CorridasLote_fin CHECK (fin_real IS NULL OR (cierre_clic IS NOT NULL AND inicio_real IS NOT NULL AND fin_real >= inicio_real)),
            CONSTRAINT CK_v2_CorridasLote_sello CHECK (sellado_en IS NULL OR (fin_real IS NOT NULL AND hash IS NOT NULL)),
            CONSTRAINT CK_v2_CorridasLote_fuentes CHECK ((inicio_fuente IS NULL OR inicio_fuente IN ('CIERRE', 'CLIC', 'PAQUETE')) AND (fin_fuente IS NULL OR fin_fuente IN ('CIERRE', 'CLIC', 'PAQUETE'))),
            CONSTRAINT CK_v2_CorridasLote_m2_valores CHECK ((m2_primera IS NULL OR m2_primera >= 0) AND (m2_segunda IS NULL OR m2_segunda >= 0)
                                                         AND (m2_tercera IS NULL OR m2_tercera >= 0) AND (m2_rotura IS NULL OR m2_rotura >= 0)),
            CONSTRAINT CK_v2_CorridasLote_m2_nota CHECK (m2_nota IS NULL OR LEN(m2_nota) >= 10),
            CONSTRAINT CK_v2_CorridasLote_m2_juntos CHECK ((m2_primera IS NULL AND m2_segunda IS NULL AND m2_rotura IS NULL AND m2_nota IS NULL AND m2_guardado_por IS NULL AND m2_guardado_en IS NULL)
                                                        OR (m2_primera IS NOT NULL AND m2_segunda IS NOT NULL AND m2_rotura IS NOT NULL AND m2_nota IS NOT NULL AND m2_guardado_por IS NOT NULL AND m2_guardado_en IS NOT NULL))
        );
        CREATE UNIQUE INDEX UX_v2_CorridasLote_abierto ON v2.CorridasLote (lote_id) WHERE cierre_clic IS NULL;
        CREATE INDEX IX_v2_CorridasLote_sin_sellar ON v2.CorridasLote (tramo_id) WHERE sellado_en IS NULL;
        CREATE INDEX IX_v2_CorridasLote_sistema_real ON v2.CorridasLote (sistema_id, inicio_real);

        -- 9) ProduccionLoteCierre (version 1 = cierre; 2 en adelante = correccion con motivo)
        CREATE TABLE v2.ProduccionLoteCierre (
            lote_id             int           NOT NULL CONSTRAINT FK_v2_ProduccionLoteCierre_lote REFERENCES v2.ProduccionLotes (lote_id),
            version             tinyint       NOT NULL CONSTRAINT DF_v2_ProduccionLoteCierre_version DEFAULT 1 CONSTRAINT CK_v2_ProduccionLoteCierre_version CHECK (version > 0),
            corrige_motivo      nvarchar(600) NULL,
            m2_censado_primera  decimal(12, 2) NOT NULL,
            m2_censado_segunda  decimal(12, 2) NOT NULL,
            m2_censado_tercera  decimal(12, 2) NULL,
            m2_censado_rotura   decimal(12, 2) NOT NULL,
            m2_digitado_primera decimal(12, 2) NOT NULL,
            m2_digitado_segunda decimal(12, 2) NOT NULL,
            m2_digitado_tercera decimal(12, 2) NULL,
            m2_digitado_rotura  decimal(12, 2) NOT NULL,
            kwh_ceros           decimal(12, 3) NULL,
            horas_marcha_ceros  decimal(10, 2) NULL,
            ceros_usados        smallint      NULL,
            nota                nvarchar(1000) NULL,
            cerrado_por         uniqueidentifier NOT NULL CONSTRAINT FK_v2_ProduccionLoteCierre_por REFERENCES v2.Usuarios (usuario_id),
            cerrado_en          datetime2(3)  NOT NULL CONSTRAINT DF_v2_ProduccionLoteCierre_en DEFAULT SYSUTCDATETIME(),
            CONSTRAINT PK_v2_ProduccionLoteCierre PRIMARY KEY (lote_id, version),
            CONSTRAINT CK_v2_ProduccionLoteCierre_correccion CHECK (version = 1 OR corrige_motivo IS NOT NULL)
        );

        -- 10) ProduccionLoteEquipo (sello lote x mes x equipo: kwh, marcha, arranques)
        CREATE TABLE v2.ProduccionLoteEquipo (
            lote_id    int          NOT NULL CONSTRAINT FK_v2_ProduccionLoteEquipo_lote REFERENCES v2.ProduccionLotes (lote_id),
            mes        date         NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_dia1 CHECK (DATEPART(DAY, mes) = 1),
            equipo_num smallint     NOT NULL CONSTRAINT FK_v2_ProduccionLoteEquipo_equipo REFERENCES v2.Equipos (equipo_num),
            sistema_id smallint     NULL CONSTRAINT FK_v2_ProduccionLoteEquipo_sistema REFERENCES v2.Sistemas (sistema_id),
            kwh        decimal(12, 3) NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_kwh CHECK (kwh >= 0),
            seg_marcha int          NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_seg CHECK (seg_marcha >= 0),
            arranques  int          NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_arr CHECK (arranques >= 0),
            ventanas   int          NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_vent CHECK (ventanas > 0),
            origen     varchar(11)  NOT NULL CONSTRAINT CK_v2_ProduccionLoteEquipo_origen CHECK (origen IN ('CORTE_MES', 'CIERRE_MES', 'CIERRE_LOTE')),
            sellado_en datetime2(3) NOT NULL,
            hash       varbinary(32) NOT NULL,
            CONSTRAINT PK_v2_ProduccionLoteEquipo PRIMARY KEY (lote_id, mes, equipo_num)
        );
        CREATE INDEX IX_v2_ProduccionLoteEquipo_equipo ON v2.ProduccionLoteEquipo (equipo_num, mes);

        -- 11) HistorialPlanes (antes ProduccionLoteFechas + ProgramaMensualHistorial; tambien guardara las ordenes de mantenimiento)
        CREATE TABLE v2.HistorialPlanes (
            hist_id         bigint IDENTITY(1, 1) NOT NULL CONSTRAINT PK_v2_HistorialPlanes PRIMARY KEY,
            tipo            varchar(10)   NOT NULL CONSTRAINT CK_v2_HistorialPlanes_tipo CHECK (tipo IN ('LOTE', 'PROGRAMA', 'ORDEN_MANT')),
            lote_id         int           NULL CONSTRAINT FK_v2_HistorialPlanes_lote REFERENCES v2.ProduccionLotes (lote_id),
            programa_id     int           NULL CONSTRAINT FK_v2_HistorialPlanes_programa REFERENCES v2.ProgramasMensuales (programa_id),
            intervencion_num int          NULL CONSTRAINT FK_v2_HistorialPlanes_intervencion REFERENCES v2.Intervenciones (intervencion_num),
            campo           varchar(14)   NULL CONSTRAINT CK_v2_HistorialPlanes_campo CHECK (campo IN ('INICIO_VIGENTE', 'FIN_VIGENTE', 'INICIO_REAL', 'FIN_REAL', 'FIN_ABIERTO')),
            antes           datetime2(3)  NULL,
            despues         datetime2(3)  NULL,
            origen          varchar(7)    NULL CONSTRAINT CK_v2_HistorialPlanes_origen CHECK (origen IN ('MINADO', 'PERSONA', 'SISTEMA')),
            fuente          varchar(9)    NULL CONSTRAINT CK_v2_HistorialPlanes_fuente CHECK (fuente IN ('DETECTADO', 'DIGITADO')),
            cambiado_por    uniqueidentifier NULL CONSTRAINT FK_v2_HistorialPlanes_usuario REFERENCES v2.Usuarios (usuario_id),
            motivo          nvarchar(600) NULL,
            cambiado_en     datetime2(3)  NOT NULL CONSTRAINT DF_v2_HistorialPlanes_en DEFAULT SYSUTCDATETIME(),
            antes_json      nvarchar(max) NULL,
            despues_json    nvarchar(max) NULL,
            hash_sha256     char(64)      NULL,
            CONSTRAINT CK_v2_HistorialPlanes_forma CHECK (
                   (tipo = 'LOTE' AND lote_id IS NOT NULL AND campo IS NOT NULL AND origen IS NOT NULL AND (origen = 'SISTEMA' OR cambiado_por IS NOT NULL)
                                  AND (fuente IS NULL OR campo = 'FIN_REAL'))
                OR (tipo = 'PROGRAMA' AND programa_id IS NOT NULL AND cambiado_por IS NOT NULL AND motivo IS NOT NULL
                                      AND antes_json IS NOT NULL AND despues_json IS NOT NULL AND hash_sha256 IS NOT NULL)
                OR (tipo = 'ORDEN_MANT' AND intervencion_num IS NOT NULL))
        );
        CREATE INDEX IX_v2_HistorialPlanes_lote ON v2.HistorialPlanes (lote_id, campo, cambiado_en) WHERE lote_id IS NOT NULL;
        CREATE INDEX IX_v2_HistorialPlanes_programa ON v2.HistorialPlanes (programa_id, cambiado_en) WHERE programa_id IS NOT NULL;

        -- ---------- Copia (los ids se CONSERVAN con IDENTITY_INSERT, de a una tabla) ----------
        SET IDENTITY_INSERT v2.ProduccionProductos ON;
        INSERT v2.ProduccionProductos (producto_id, nombre, activo) SELECT producto_id, nombre, activo FROM dbo.ProduccionProductos ORDER BY producto_id;
        SET IDENTITY_INSERT v2.ProduccionProductos OFF;

        SET IDENTITY_INSERT v2.ProduccionFormatos ON;
        INSERT v2.ProduccionFormatos (formato_id, ancho_cm, largo_cm, codigo, area_m2, creado_en)
        SELECT formato_id, ancho_cm, largo_cm, codigo, area_m2, creado_en FROM dbo.ProduccionFormatos ORDER BY formato_id;
        SET IDENTITY_INSERT v2.ProduccionFormatos OFF;

        SET IDENTITY_INSERT v2.PreciosProducto ON;
        INSERT v2.PreciosProducto (precio_id, planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado)
        SELECT p.precio_id, CAST(COALESCE(m.num_nuevo, (SELECT TOP (1) planta_num FROM v2.Plantas)) AS tinyint), p.producto_id, p.formato_id, p.calidad_valor_id, p.desde, p.hasta, p.cop_m2, p.fuente, p.es_estimado
        FROM dbo.PreciosProducto p LEFT JOIN v2.MapaLlaves m ON m.entidad = N'Planta' AND m.guid_viejo = p.planta_id
        ORDER BY p.precio_id;
        SET IDENTITY_INSERT v2.PreciosProducto OFF;

        SET IDENTITY_INSERT v2.CapacidadFormato ON;
        INSERT v2.CapacidadFormato (cap_id, sistema_id, formato_id, piezas_min, vigente_desde, vigente_hasta)
        SELECT c.cap_id, CAST(m.num_nuevo AS smallint), c.formato_id, c.piezas_min, c.vigente_desde, c.vigente_hasta
        FROM dbo.CapacidadLineaFormato c JOIN v2.MapaLlaves m ON m.entidad = N'Sistema' AND m.guid_viejo = c.linea_id
        ORDER BY c.cap_id;
        SET IDENTITY_INSERT v2.CapacidadFormato OFF;

        SET IDENTITY_INSERT v2.CalendarioSistemas ON;
        INSERT v2.CalendarioSistemas (cal_id, sistema_id, desde, hasta, estado, motivo, registrado_por, origen)
        SELECT c.cal_id, CAST(m.num_nuevo AS smallint), c.desde, c.hasta, c.estado, c.motivo, c.registrado_por, c.origen
        FROM dbo.CalendarioLineas c JOIN v2.MapaLlaves m ON m.entidad = N'Sistema' AND m.guid_viejo = c.linea_id
        ORDER BY c.cal_id;
        SET IDENTITY_INSERT v2.CalendarioSistemas OFF;

        SET IDENTITY_INSERT v2.ProgramasMensuales ON;
        INSERT v2.ProgramasMensuales (programa_id, planta_num, mes, estado, filas, m2_total, archivo_hash, cargado_por, cargado_en, confirmado_por, confirmado_en,
                                      fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct)
        SELECT g.programa_id, CAST(m.num_nuevo AS tinyint), g.mes, g.estado, g.filas, g.m2_total, g.archivo_hash, g.cargado_por, g.cargado_en, g.confirmado_por, g.confirmado_en,
               g.fecha_lanzamiento, g.turnos_dia, g.horas_turno, g.rendimiento_pct
        FROM dbo.ProgramasMensuales g JOIN v2.MapaLlaves m ON m.entidad = N'Planta' AND m.guid_viejo = g.planta_id
        ORDER BY g.programa_id;
        SET IDENTITY_INSERT v2.ProgramasMensuales OFF;

        SET IDENTITY_INSERT v2.ProduccionLotes ON;
        INSERT v2.ProduccionLotes (lote_id, numero, codigo, producto_id, formato_id, sistema_id, programa_id, origen_lote, inicio_prog, fin_prog, inicio_vigente, fin_vigente, fin_tentativo,
                                   inicio_real, fin_real, fin_abierto_en, duracion_estimada_h, m2_programados, m2_necesidad, m2_stock, m2_esperados, umbral_pct, estado, adelantado,
                                   creado_por, creado_en, cancelado_por, cancelado_en, cancelado_nota)
        SELECT l.lote_id, l.numero, l.codigo, l.producto_id, l.formato_id, CAST(m.num_nuevo AS smallint), l.programa_id, l.origen_lote, l.inicio_prog, l.fin_prog, l.inicio_vigente, l.fin_vigente, l.fin_tentativo,
               l.inicio_real, l.fin_real, l.fin_abierto_en, l.duracion_estimada_h, l.m2_programados, l.m2_necesidad, l.m2_stock, l.m2_esperados, l.umbral_pct, l.estado, l.adelantado,
               l.creado_por, l.creado_en, l.cancelado_por, l.cancelado_en, l.cancelado_nota
        FROM dbo.ProduccionLotes l JOIN v2.MapaLlaves m ON m.entidad = N'Sistema' AND m.guid_viejo = l.linea_id
        ORDER BY l.lote_id;
        SET IDENTITY_INSERT v2.ProduccionLotes OFF;

        SET IDENTITY_INSERT v2.CorridasLote ON;
        INSERT v2.CorridasLote (tramo_id, lote_id, numero, sistema_id, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente, cierre_tipo, cierre_clic, cierre_por,
                                cierre_nota, fin_real, fin_fuente, piezas_prom, m2_prom, perdida, obstruido_s, horas, ah, kwh, sellado_en, hash,
                                m2_primera, m2_segunda, m2_tercera, m2_rotura, m2_nota, m2_guardado_por, m2_guardado_en)
        SELECT t.tramo_id, t.lote_id, t.numero, l.sistema_id, t.formato_id, t.area_m2, t.inicio_clic, t.inicio_por, t.inicio_nota, t.inicio_real, t.inicio_fuente, t.cierre_tipo, t.cierre_clic, t.cierre_por,
               t.cierre_nota, t.fin_real, t.fin_fuente, t.piezas_prom, t.m2_prom, t.perdida, t.obstruido_s, t.horas, t.ah, t.kwh, t.sellado_en, t.hash,
               x.m2_primera, x.m2_segunda, x.m2_tercera, x.m2_rotura, x.nota, x.guardado_por, x.guardado_en
        FROM dbo.ProduccionTramos t
        JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id
        LEFT JOIN dbo.ProduccionTramoM2 x ON x.tramo_id = t.tramo_id
        ORDER BY t.tramo_id;
        SET IDENTITY_INSERT v2.CorridasLote OFF;

        INSERT v2.ProduccionLoteCierre (lote_id, version, corrige_motivo, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
                                        m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura, kwh_ceros, horas_marcha_ceros, ceros_usados, nota, cerrado_por, cerrado_en)
        SELECT lote_id, version, corrige_motivo, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
               m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura, kwh_ceros, horas_marcha_ceros, ceros_usados, nota, cerrado_por, cerrado_en
        FROM dbo.ProduccionLoteCierre ORDER BY lote_id, version;

        INSERT v2.ProduccionLoteEquipo (lote_id, mes, equipo_num, sistema_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
        SELECT e.lote_id, e.mes, e.equipo_num, CAST(m.num_nuevo AS smallint), e.kwh, e.seg_marcha, e.arranques, e.ventanas, e.origen, e.sellado_en, e.hash
        FROM dbo.ProduccionLoteEquipo e LEFT JOIN v2.MapaLlaves m ON m.entidad = N'Sistema' AND m.guid_viejo = e.linea_id
        ORDER BY e.lote_id, e.mes, e.equipo_num;

        -- HistorialPlanes: primero las fechas de lote con su fecha_id como hist_id; luego el historial de programa (ids nuevos a continuacion)
        SET IDENTITY_INSERT v2.HistorialPlanes ON;
        INSERT v2.HistorialPlanes (hist_id, tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
        SELECT fecha_id, 'LOTE', lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en FROM dbo.ProduccionLoteFechas ORDER BY fecha_id;
        SET IDENTITY_INSERT v2.HistorialPlanes OFF;
        INSERT v2.HistorialPlanes (tipo, lote_id, programa_id, cambiado_en, cambiado_por, motivo, antes_json, despues_json, hash_sha256)
        SELECT 'PROGRAMA', lote_id, programa_id, cambiado_en, cambiado_por, motivo, antes_json, despues_json, hash_sha256 FROM dbo.ProgramaMensualHistorial ORDER BY hist_id;

        -- ---------- Consecutivo de lote: SEQUENCE (reemplaza a la tabla de una fila) ----------
        SELECT @seq = 1 + (SELECT MAX(v) FROM (VALUES ((SELECT ultimo FROM dbo.ProduccionLoteConsecutivo WHERE id = 1)), ((SELECT MAX(numero) FROM dbo.ProduccionLotes))) t(v));
        IF @seq IS NULL SET @seq = 1;
        IF NOT EXISTS (SELECT 1 FROM sys.sequences WHERE name = N'ProduccionLoteConsecutivo' AND schema_id = SCHEMA_ID(N'v2'))
        BEGIN
            SET @sql = CONCAT(N'CREATE SEQUENCE v2.ProduccionLoteConsecutivo AS int START WITH ', @seq, N' INCREMENT BY 1 NO CACHE;');
            EXEC (@sql);
        END;

        -- ---------- Minado: traduccion de las filas pendiente_dia3 = 1 (Tabla/Clave a nombre y llave v2) ----------
        -- ProduccionLotes: Tabla igual, Clave = lote_id; las que ya no existen (CANCELADA 'L5|2026-08-14T05:00:00') -> 'viejo:<clave>'
        UPDATE f SET Clave = CONVERT(varchar(100), CASE WHEN l.lote_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.ProduccionLotes l ON l.lote_id = TRY_CONVERT(int, f.Clave)
        WHERE f.Tabla = 'ProduccionLotes' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionLotes traducidas.');

        UPDATE f SET Tabla = 'CorridasLote', Clave = CONVERT(varchar(100), CASE WHEN t.tramo_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.CorridasLote t ON t.tramo_id = TRY_CONVERT(int, f.Clave)
        WHERE f.Tabla = 'ProduccionTramos' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionTramos -> CorridasLote.');

        UPDATE f SET Tabla = 'HistorialPlanes', Clave = CONVERT(varchar(100), CASE WHEN h.hist_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.HistorialPlanes h ON h.tipo = 'LOTE' AND h.hist_id = TRY_CONVERT(bigint, f.Clave)
        WHERE f.Tabla = 'ProduccionLoteFechas' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionLoteFechas -> HistorialPlanes.');

        UPDATE f SET Clave = CONVERT(varchar(100), CASE WHEN c.lote_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.ProduccionLoteCierre c ON CONCAT(c.lote_id, '|', c.version) = f.Clave
        WHERE f.Tabla = 'ProduccionLoteCierre' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionLoteCierre traducidas.');

        -- ProduccionLoteEquipo: Clave 'lote|mes|GUID' -> 'lote|mes|equipo_num' (los ultimos 36 caracteres son el guid)
        UPDATE f SET Clave = CONVERT(varchar(100), CASE WHEN e.lote_id IS NOT NULL THEN CONCAT(LEFT(f.Clave, LEN(f.Clave) - 36), e.equipo_num) ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f
        LEFT JOIN v2.MapaLlaves k ON k.entidad = N'Equipo' AND k.guid_viejo = TRY_CONVERT(uniqueidentifier, RIGHT(f.Clave, 36))
        LEFT JOIN v2.ProduccionLoteEquipo e ON e.equipo_num = k.num_nuevo AND CONCAT(e.lote_id, '|', CONVERT(char(10), e.mes, 23), '|') = LEFT(f.Clave, LEN(f.Clave) - 36)
        WHERE f.Tabla = 'ProduccionLoteEquipo' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionLoteEquipo traducidas (guid -> equipo_num).');

        UPDATE f SET Clave = CONVERT(varchar(100), CASE WHEN g.programa_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.ProgramasMensuales g ON g.programa_id = TRY_CONVERT(int, f.Clave)
        WHERE f.Tabla = 'ProgramasMensuales' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProgramasMensuales traducidas.');

        UPDATE f SET Tabla = 'CalendarioSistemas', Clave = CONVERT(varchar(100), CASE WHEN c.cal_id IS NOT NULL THEN f.Clave ELSE LEFT(CONCAT('viejo:', f.Clave), 94) END), pendiente_dia3 = 0
        FROM v2.MinadoFila f LEFT JOIN v2.CalendarioSistemas c ON c.cal_id = TRY_CONVERT(int, f.Clave)
        WHERE f.Tabla = 'CalendarioLineas' AND f.pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila CalendarioLineas -> CalendarioSistemas.');

        -- ProduccionLoteMes pasa a vista: sin tabla, sus filas del registro quedan como historia
        UPDATE v2.MinadoFila SET Estado = 'CANCELADA', pendiente_dia3 = 0 WHERE Tabla = 'ProduccionLoteMes' AND pendiente_dia3 = 1;
        SET @n = @@ROWCOUNT;
        PRINT CONCAT(N'V058 A: ', @n, N' fila(s) de MinadoFila ProduccionLoteMes dejadas como CANCELADA (la tabla pasa a vista).');

        UPDATE v2.MinadoChequeo SET Tabla = 'CalendarioSistemas', pendiente_dia3 = 0 WHERE Tabla = 'CalendarioLineas' AND pendiente_dia3 = 1;
        UPDATE v2.MinadoChequeo SET Tabla = 'CorridasLote', pendiente_dia3 = 0 WHERE Tabla = 'ProduccionTramos' AND pendiente_dia3 = 1;
        UPDATE v2.MinadoChequeo SET pendiente_dia3 = 0 WHERE Tabla IN ('ProduccionLotes', 'ProgramasMensuales', 'ProduccionLoteCierre', 'ProduccionLoteEquipo') AND pendiente_dia3 = 1;
        UPDATE v2.MinadoChequeo SET Tabla = 'HistorialPlanes', pendiente_dia3 = 0 WHERE Tabla = 'ProduccionLoteFechas' AND pendiente_dia3 = 1;
        UPDATE v2.MinadoChequeo SET pendiente_dia3 = 0 WHERE Tabla = 'ProduccionLoteMes' AND pendiente_dia3 = 1;

        COMMIT TRANSACTION;
        PRINT N'V058 etapa A: 11 tablas v2 de Produccion creadas y copiadas; SEQUENCE creada; minado traducido.';
    END
    ELSE PRINT N'V058 etapa A: las 11 tablas v2 de Produccion ya existen; solo se verifica.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
GO

-- ====================================================================
-- ETAPA B: vistas y triggers (un lote por objeto)
-- ====================================================================
-- Vista (consulta) que reemplaza a la tabla ProduccionLoteMes: sello por lote x mes. El costo de energia (tarifa x kwh) lo agrega V059 (CostosUnitarios).
CREATE OR ALTER VIEW v2.vw_ProduccionLoteMes AS
SELECT e.lote_id, e.mes,
       COUNT(*)                              AS equipos,
       SUM(e.kwh)                            AS kwh,
       SUM(e.seg_marcha)                     AS seg_marcha,
       CAST(SUM(e.seg_marcha) / 3600.0 AS decimal(12, 2)) AS horas_marcha,
       SUM(e.arranques)                      AS arranques,
       MAX(e.sellado_en)                     AS calculado_en,
       l.estado                              AS estado_lote
FROM v2.ProduccionLoteEquipo e
JOIN v2.ProduccionLotes l ON l.lote_id = e.lote_id
GROUP BY e.lote_id, e.mes, l.estado;
GO

-- Vista (consulta) que reemplaza a ProduccionTramoCajas: por corrida y caja, sumando el resumen diario (dia local = UTC-5) de los dias que toca la corrida.
CREATE OR ALTER VIEW v2.vw_CorridaCajas AS
SELECT t.tramo_id, c.caja_num, c.posicion,
       SUM(r.piezas)      AS piezas,
       SUM(r.m2)          AS m2,
       SUM(r.perdida)     AS perdida,
       SUM(r.obstruido_s) AS obstruido_s,
       COUNT(*)           AS dias
FROM v2.CorridasLote t
JOIN v2.Cajas c ON c.sistema_id = t.sistema_id
JOIN v2.ResumenDiarioCaja r ON r.caja_num = c.caja_num
                           AND r.fecha >= CAST(DATEADD(HOUR, -5, t.inicio_real) AS date)
                           AND r.fecha <= CAST(DATEADD(HOUR, -5, ISNULL(t.fin_real, SYSUTCDATETIME())) AS date)
WHERE t.inicio_real IS NOT NULL
GROUP BY t.tramo_id, c.caja_num, c.posicion;
GO

-- 1) CalendarioSistemas (antes TR_CalLin_no_borrar)
CREATE OR ALTER TRIGGER v2.TR_v2_CalendarioSistemas_no_borrar ON v2.CalendarioSistemas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.CalendarioSistemas x JOIN deleted d ON x.cal_id = d.cal_id;
        RETURN;
    END;
    THROW 50400, N'El calendario de sistemas no se borra.', 1;
END;
GO

-- 2) HistorialPlanes (antes TR_ProdLoteFechas_inmutable + TR_ProgMesHist_inmutable): con el interruptor en 1 deja pasar UPDATE y DELETE
CREATE OR ALTER TRIGGER v2.TR_v2_HistorialPlanes_inmutable ON v2.HistorialPlanes INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET tipo = i.tipo, lote_id = i.lote_id, programa_id = i.programa_id, intervencion_num = i.intervencion_num, campo = i.campo,
                         antes = i.antes, despues = i.despues, origen = i.origen, fuente = i.fuente, cambiado_por = i.cambiado_por, motivo = i.motivo,
                         cambiado_en = i.cambiado_en, antes_json = i.antes_json, despues_json = i.despues_json, hash_sha256 = i.hash_sha256
            FROM v2.HistorialPlanes x JOIN inserted i ON x.hist_id = i.hist_id;
        ELSE
            DELETE x FROM v2.HistorialPlanes x JOIN deleted d ON x.hist_id = d.hist_id;
        RETURN;
    END;
    THROW 50400, N'La bitacora de fechas y ediciones del plan no se cambia ni se borra.', 1;
END;
GO

-- 3) ProduccionLotes
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLotes_no_borrar ON v2.ProduccionLotes INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.ProduccionLotes x JOIN deleted d ON x.lote_id = d.lote_id;
        RETURN;
    END;
    THROW 50400, N'Los lotes de produccion no se borran: se cancelan.', 1;
END;
GO
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLotes_plan_inmutable ON v2.ProduccionLotes AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF NOT (UPDATE(producto_id) OR UPDATE(formato_id) OR UPDATE(inicio_prog) OR UPDATE(m2_necesidad) OR UPDATE(m2_stock) OR UPDATE(umbral_pct) OR UPDATE(sistema_id)) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.lote_id = i.lote_id
        JOIN v2.ProgramasMensuales p ON p.programa_id = d.programa_id AND p.estado = 'CONFIRMADO'
        WHERE EXISTS (SELECT i.producto_id, i.formato_id, i.inicio_prog, i.m2_necesidad, i.m2_stock, i.umbral_pct, i.sistema_id
                      EXCEPT SELECT d.producto_id, d.formato_id, d.inicio_prog, d.m2_necesidad, d.m2_stock, d.umbral_pct, d.sistema_id)
          AND NOT (CAST(ISNULL(SESSION_CONTEXT(N'vx_programa_modificar'), 0) AS INT) = 1
                   AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteCierre c WHERE c.lote_id = d.lote_id))
    )
        THROW 50400, N'El programa del mes esta confirmado: producto, formato, sistema, inicio, necesidad, stock y umbral solo se cambian con la edicion reautenticada.', 1;
END;
GO

-- 4) ProduccionLoteEquipo: sello inalterable (con el interruptor en 1 deja pasar UPDATE y DELETE)
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLoteEquipo_inalterable ON v2.ProduccionLoteEquipo INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET sistema_id = i.sistema_id, kwh = i.kwh, seg_marcha = i.seg_marcha, arranques = i.arranques, ventanas = i.ventanas,
                         origen = i.origen, sellado_en = i.sellado_en, hash = i.hash
            FROM v2.ProduccionLoteEquipo x JOIN inserted i ON x.lote_id = i.lote_id AND x.mes = i.mes AND x.equipo_num = i.equipo_num;
        ELSE
            DELETE x FROM v2.ProduccionLoteEquipo x JOIN deleted d ON x.lote_id = d.lote_id AND x.mes = d.mes AND x.equipo_num = d.equipo_num;
        RETURN;
    END;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50400, N'El sello lote x equipo es inalterable: cada fila se escribe una sola vez.', 1;
END;
GO

-- 5) ProduccionLoteCierre: inmutable (una correccion es una version nueva con su motivo)
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLoteCierre_inmutable ON v2.ProduccionLoteCierre INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET corrige_motivo = i.corrige_motivo,
                m2_censado_primera = i.m2_censado_primera, m2_censado_segunda = i.m2_censado_segunda, m2_censado_tercera = i.m2_censado_tercera, m2_censado_rotura = i.m2_censado_rotura,
                m2_digitado_primera = i.m2_digitado_primera, m2_digitado_segunda = i.m2_digitado_segunda, m2_digitado_tercera = i.m2_digitado_tercera, m2_digitado_rotura = i.m2_digitado_rotura,
                kwh_ceros = i.kwh_ceros, horas_marcha_ceros = i.horas_marcha_ceros, ceros_usados = i.ceros_usados, nota = i.nota, cerrado_por = i.cerrado_por, cerrado_en = i.cerrado_en
            FROM v2.ProduccionLoteCierre x JOIN inserted i ON x.lote_id = i.lote_id AND x.version = i.version;
        ELSE
            DELETE x FROM v2.ProduccionLoteCierre x JOIN deleted d ON x.lote_id = d.lote_id AND x.version = d.version;
        RETURN;
    END;
    THROW 50400, N'El cierre del lote es inmutable: una correccion es una version nueva con su motivo.', 1;
END;
GO

-- 6) CorridasLote (antes ProduccionTramos + ProduccionTramoM2)
CREATE OR ALTER TRIGGER v2.TR_v2_CorridasLote_no_borrar ON v2.CorridasLote INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.CorridasLote x JOIN deleted d ON x.tramo_id = d.tramo_id;
        RETURN;
    END;
    THROW 50400, N'Las corridas del lote son inalterables: no se borran.', 1;
END;
GO
-- Una corrida sellada solo admite llenar los m2 (una vez, todos juntos); una no sellada escribe cada dato una sola vez. m2 ya guardados no cambian (solo el administrador, en modo demo).
CREATE OR ALTER TRIGGER v2.TR_v2_CorridasLote_inalterable ON v2.CorridasLote AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.tramo_id = d.tramo_id
        WHERE (d.sellado_en IS NOT NULL
               AND EXISTS (SELECT i.lote_id, i.numero, i.sistema_id, i.formato_id, i.area_m2, i.inicio_clic, i.inicio_por, i.inicio_nota, i.inicio_real, i.inicio_fuente,
                                  i.cierre_tipo, i.cierre_clic, i.cierre_por, i.cierre_nota, i.fin_real, i.fin_fuente, i.piezas_prom, i.m2_prom, i.perdida, i.obstruido_s,
                                  i.horas, i.ah, i.kwh, i.sellado_en, i.hash
                           EXCEPT SELECT d.lote_id, d.numero, d.sistema_id, d.formato_id, d.area_m2, d.inicio_clic, d.inicio_por, d.inicio_nota, d.inicio_real, d.inicio_fuente,
                                  d.cierre_tipo, d.cierre_clic, d.cierre_por, d.cierre_nota, d.fin_real, d.fin_fuente, d.piezas_prom, d.m2_prom, d.perdida, d.obstruido_s,
                                  d.horas, d.ah, d.kwh, d.sellado_en, d.hash))
           OR i.lote_id <> d.lote_id OR i.numero <> d.numero OR i.sistema_id <> d.sistema_id
           OR i.formato_id <> d.formato_id OR i.area_m2 <> d.area_m2
           OR i.inicio_clic <> d.inicio_clic OR i.inicio_por <> d.inicio_por OR i.inicio_nota <> d.inicio_nota
           OR (d.inicio_real   IS NOT NULL AND (i.inicio_real   IS NULL OR i.inicio_real   <> d.inicio_real))
           OR (d.inicio_fuente IS NOT NULL AND (i.inicio_fuente IS NULL OR i.inicio_fuente <> d.inicio_fuente))
           OR (d.cierre_tipo   IS NOT NULL AND (i.cierre_tipo   IS NULL OR i.cierre_tipo   <> d.cierre_tipo))
           OR (d.cierre_clic   IS NOT NULL AND (i.cierre_clic   IS NULL OR i.cierre_clic   <> d.cierre_clic))
           OR (d.cierre_por    IS NOT NULL AND (i.cierre_por    IS NULL OR i.cierre_por    <> d.cierre_por))
           OR (d.cierre_nota   IS NOT NULL AND (i.cierre_nota   IS NULL OR i.cierre_nota   <> d.cierre_nota))
           OR (d.fin_real      IS NOT NULL AND (i.fin_real      IS NULL OR i.fin_real      <> d.fin_real))
           OR (d.fin_fuente    IS NOT NULL AND (i.fin_fuente    IS NULL OR i.fin_fuente    <> d.fin_fuente))
           OR (d.piezas_prom   IS NOT NULL AND (i.piezas_prom   IS NULL OR i.piezas_prom   <> d.piezas_prom))
           OR (d.m2_prom       IS NOT NULL AND (i.m2_prom       IS NULL OR i.m2_prom       <> d.m2_prom))
           OR (d.perdida       IS NOT NULL AND (i.perdida       IS NULL OR i.perdida       <> d.perdida))
           OR (d.obstruido_s   IS NOT NULL AND (i.obstruido_s   IS NULL OR i.obstruido_s   <> d.obstruido_s))
           OR (d.horas         IS NOT NULL AND (i.horas         IS NULL OR i.horas         <> d.horas))
           OR (d.ah            IS NOT NULL AND (i.ah            IS NULL OR i.ah            <> d.ah))
           OR (d.kwh           IS NOT NULL AND (i.kwh           IS NULL OR i.kwh           <> d.kwh))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
           OR (d.m2_primera IS NOT NULL
               AND EXISTS (SELECT i.m2_primera, i.m2_segunda, i.m2_tercera, i.m2_rotura, i.m2_nota, i.m2_guardado_por, i.m2_guardado_en
                           EXCEPT SELECT d.m2_primera, d.m2_segunda, d.m2_tercera, d.m2_rotura, d.m2_nota, d.m2_guardado_por, d.m2_guardado_en))
    )
        THROW 50400, N'Las corridas del lote son inalterables: cada dato se escribe una sola vez (los m2 solo los corrige el administrador).', 1;
END;
GO
SET NOEXEC OFF;
GO

-- ====================================================================
-- ETAPA C: conteos origen = destino y comprobaciones finales (solo lectura)
-- ====================================================================
DECLARE @n int, @m nvarchar(2000);
BEGIN TRY
    DECLARE @c TABLE (tabla nvarchar(80), origen decimal(18, 3), destino decimal(18, 3));
    INSERT @c (tabla, origen, destino)
    SELECT v.tabla, v.origen, v.destino FROM (VALUES
        (N'ProduccionProductos',  (SELECT COUNT(*) FROM dbo.ProduccionProductos),  (SELECT COUNT(*) FROM v2.ProduccionProductos)),
        (N'ProduccionFormatos',   (SELECT COUNT(*) FROM dbo.ProduccionFormatos),   (SELECT COUNT(*) FROM v2.ProduccionFormatos)),
        (N'PreciosProducto',      (SELECT COUNT(*) FROM dbo.PreciosProducto),      (SELECT COUNT(*) FROM v2.PreciosProducto)),
        (N'CapacidadFormato',     (SELECT COUNT(*) FROM dbo.CapacidadLineaFormato),(SELECT COUNT(*) FROM v2.CapacidadFormato)),
        (N'CalendarioSistemas',   (SELECT COUNT(*) FROM dbo.CalendarioLineas),     (SELECT COUNT(*) FROM v2.CalendarioSistemas)),
        (N'ProgramasMensuales',   (SELECT COUNT(*) FROM dbo.ProgramasMensuales),   (SELECT COUNT(*) FROM v2.ProgramasMensuales)),
        (N'ProduccionLotes',      (SELECT COUNT(*) FROM dbo.ProduccionLotes),      (SELECT COUNT(*) FROM v2.ProduccionLotes)),
        (N'CorridasLote (= ProduccionTramos)', (SELECT COUNT(*) FROM dbo.ProduccionTramos), (SELECT COUNT(*) FROM v2.CorridasLote)),
        (N'CorridasLote con m2 (= ProduccionTramoM2)', (SELECT COUNT(*) FROM dbo.ProduccionTramoM2), (SELECT COUNT(*) FROM v2.CorridasLote WHERE m2_primera IS NOT NULL)),
        (N'ProduccionLoteCierre', (SELECT COUNT(*) FROM dbo.ProduccionLoteCierre), (SELECT COUNT(*) FROM v2.ProduccionLoteCierre)),
        (N'ProduccionLoteEquipo', (SELECT COUNT(*) FROM dbo.ProduccionLoteEquipo), (SELECT COUNT(*) FROM v2.ProduccionLoteEquipo)),
        (N'HistorialPlanes (= Fechas + HistorialPrograma)', (SELECT COUNT(*) FROM dbo.ProduccionLoteFechas) + (SELECT COUNT(*) FROM dbo.ProgramaMensualHistorial), (SELECT COUNT(*) FROM v2.HistorialPlanes)),
        (N'HistorialPlanes tipo LOTE', (SELECT COUNT(*) FROM dbo.ProduccionLoteFechas), (SELECT COUNT(*) FROM v2.HistorialPlanes WHERE tipo = 'LOTE')),
        (N'HistorialPlanes tipo PROGRAMA', (SELECT COUNT(*) FROM dbo.ProgramaMensualHistorial), (SELECT COUNT(*) FROM v2.HistorialPlanes WHERE tipo = 'PROGRAMA')),
        (N'Suma m2_programados',  (SELECT ISNULL(SUM(m2_programados), 0) FROM dbo.ProduccionLotes), (SELECT ISNULL(SUM(m2_programados), 0) FROM v2.ProduccionLotes)),
        (N'Suma m2 primera+segunda+rotura de corridas', (SELECT ISNULL(SUM(m2_primera + m2_segunda + m2_rotura), 0) FROM dbo.ProduccionTramoM2), (SELECT ISNULL(SUM(m2_primera + m2_segunda + m2_rotura), 0) FROM v2.CorridasLote)),
        (N'Suma kwh de corridas', (SELECT ISNULL(SUM(kwh), 0) FROM dbo.ProduccionTramos), (SELECT ISNULL(SUM(kwh), 0) FROM v2.CorridasLote)),
        (N'Suma kwh de ProduccionLoteEquipo', (SELECT ISNULL(SUM(kwh), 0) FROM dbo.ProduccionLoteEquipo), (SELECT ISNULL(SUM(kwh), 0) FROM v2.ProduccionLoteEquipo)),
        (N'Suma m2 censados de cierres', (SELECT ISNULL(SUM(m2_censado_primera), 0) FROM dbo.ProduccionLoteCierre), (SELECT ISNULL(SUM(m2_censado_primera), 0) FROM v2.ProduccionLoteCierre)),
        (N'Suma cop_m2 de precios', (SELECT ISNULL(SUM(cop_m2), 0) FROM dbo.PreciosProducto), (SELECT ISNULL(SUM(cop_m2), 0) FROM v2.PreciosProducto)),
        (N'Vista vw_ProduccionLoteMes: kwh = sellos', (SELECT ISNULL(SUM(kwh), 0) FROM v2.ProduccionLoteEquipo), (SELECT ISNULL(SUM(kwh), 0) FROM v2.vw_ProduccionLoteMes)),
        (N'Consecutivo: siguiente > ultimo y > max(numero)', 1, (SELECT CASE WHEN CAST(current_value AS int) >= (SELECT MAX(numero) FROM v2.ProduccionLotes) AND CAST(current_value AS int) >= (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo WHERE id = 1) - 1
                                                                          THEN 1 ELSE 0 END FROM sys.sequences WHERE name = N'ProduccionLoteConsecutivo' AND schema_id = SCHEMA_ID(N'v2'))),
        (N'Triggers de Produccion creados', 8, (SELECT COUNT(*) FROM sys.triggers WHERE name IN (N'TR_v2_CalendarioSistemas_no_borrar', N'TR_v2_HistorialPlanes_inmutable', N'TR_v2_ProduccionLotes_no_borrar', N'TR_v2_ProduccionLotes_plan_inmutable',
                                                N'TR_v2_ProduccionLoteEquipo_inalterable', N'TR_v2_ProduccionLoteCierre_inmutable', N'TR_v2_CorridasLote_no_borrar', N'TR_v2_CorridasLote_inalterable') AND is_disabled = 0)),
        (N'Vistas creadas', 2, (SELECT COUNT(*) FROM sys.views WHERE schema_id = SCHEMA_ID(N'v2') AND name IN (N'vw_ProduccionLoteMes', N'vw_CorridaCajas'))),
        (N'Minado: filas de Lotes', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'ProduccionLotes'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'ProduccionLotes')),
        (N'Minado: filas de CorridasLote', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'ProduccionTramos'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'CorridasLote')),
        (N'Minado: filas de HistorialPlanes', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'ProduccionLoteFechas'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'HistorialPlanes')),
        (N'Minado: filas de ProduccionLoteEquipo', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'ProduccionLoteEquipo'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'ProduccionLoteEquipo')),
        (N'Minado: filas de CalendarioSistemas', (SELECT COUNT(*) FROM dbo.MinadoFila WHERE Tabla = N'CalendarioLineas'), (SELECT COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'CalendarioSistemas')),
        (N'Minado: chequeos traducidos', (SELECT COUNT(*) FROM dbo.MinadoChequeo WHERE Tabla IN (N'CalendarioLineas', N'ProduccionLotes', N'ProduccionTramos', N'ProgramasMensuales')),
                                         (SELECT COUNT(*) FROM v2.MinadoChequeo WHERE Tabla IN ('CalendarioSistemas', 'ProduccionLotes', 'CorridasLote', 'ProgramasMensuales') AND pendiente_dia3 = 0)),
        (N'Minado: pendientes de Produccion que quedan', 0, (SELECT COUNT(*) FROM v2.MinadoFila WHERE pendiente_dia3 = 1 AND Tabla IN ('ProduccionLotes', 'ProduccionTramos', 'ProduccionLoteFechas', 'ProduccionLoteCierre', 'ProduccionLoteMes',
                                                                 'ProduccionLoteEquipo', 'ProgramasMensuales', 'CalendarioLineas'))
                                                        + (SELECT COUNT(*) FROM v2.MinadoChequeo WHERE pendiente_dia3 = 1 AND Tabla IN ('ProduccionLotes', 'ProduccionTramos', 'ProgramasMensuales', 'CalendarioLineas'))),
        (N'Minado: filas vivas sin origen en v2', 0,
            (SELECT COUNT(*) FROM v2.MinadoFila f WHERE f.Estado IN ('OK', 'ERROR', 'CORREGIDA')
                AND ((f.Tabla = 'ProduccionLotes' AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLotes x WHERE CONVERT(varchar(100), x.lote_id) = f.Clave))
                  OR (f.Tabla = 'CorridasLote' AND NOT EXISTS (SELECT 1 FROM v2.CorridasLote x WHERE CONVERT(varchar(100), x.tramo_id) = f.Clave))
                  OR (f.Tabla = 'HistorialPlanes' AND NOT EXISTS (SELECT 1 FROM v2.HistorialPlanes x WHERE CONVERT(varchar(100), x.hist_id) = f.Clave))
                  OR (f.Tabla = 'ProduccionLoteCierre' AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteCierre x WHERE CONCAT(x.lote_id, '|', x.version) = f.Clave))
                  OR (f.Tabla = 'ProduccionLoteEquipo' AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteEquipo x WHERE CONCAT(x.lote_id, '|', CONVERT(char(10), x.mes, 23), '|', x.equipo_num) = f.Clave))
                  OR (f.Tabla = 'ProgramasMensuales' AND NOT EXISTS (SELECT 1 FROM v2.ProgramasMensuales x WHERE CONVERT(varchar(100), x.programa_id) = f.Clave))
                  OR (f.Tabla = 'CalendarioSistemas' AND NOT EXISTS (SELECT 1 FROM v2.CalendarioSistemas x WHERE CONVERT(varchar(100), x.cal_id) = f.Clave)))))
    ) v (tabla, origen, destino);

    SELECT @n = COUNT(*) FROM @c WHERE origen <> destino;
    IF @n > 0
    BEGIN
        SET @m = (SELECT TOP (1) CONCAT(N'V058 C: ', tabla, N': origen ', origen, N' <> destino ', destino) FROM @c WHERE origen <> destino ORDER BY tabla);
        SET @m = CONCAT(@m, N' (', @n, N' conteo(s) distinto(s)).');
        THROW 58080, @m, 1;
    END;

    -- Mismos datos propios por lote (llave lote_id conservada) y por corrida
    SELECT @n = COUNT(*)
    FROM dbo.ProduccionLotes o JOIN v2.ProduccionLotes d ON d.lote_id = o.lote_id
    WHERE d.numero <> o.numero OR d.codigo <> o.codigo OR d.estado <> o.estado OR d.producto_id <> o.producto_id OR d.formato_id <> o.formato_id OR d.sistema_id <> o.linea
       OR d.inicio_prog <> o.inicio_prog OR d.fin_prog <> o.fin_prog OR ISNULL(d.inicio_real, '1900-01-01') <> ISNULL(o.inicio_real, '1900-01-01')
       OR ISNULL(d.fin_real, '1900-01-01') <> ISNULL(o.fin_real, '1900-01-01') OR ISNULL(d.cancelado_en, '1900-01-01') <> ISNULL(o.cancelado_en, '1900-01-01')
       OR d.m2_programados <> o.m2_programados OR ISNULL(d.programa_id, 0) <> ISNULL(o.programa_id, 0);
    IF @n > 0 THROW 58081, N'V058 C: hay lotes con numero, estado, producto, formato, sistema, fechas, m2 o programa distintos del origen.', 1;
    SELECT @n = COUNT(*)
    FROM dbo.ProduccionTramos o JOIN v2.CorridasLote d ON d.tramo_id = o.tramo_id
    WHERE d.lote_id <> o.lote_id OR d.numero <> o.numero OR d.sistema_id <> o.linea OR ISNULL(d.inicio_real, '1900-01-01') <> ISNULL(o.inicio_real, '1900-01-01')
       OR ISNULL(d.fin_real, '1900-01-01') <> ISNULL(o.fin_real, '1900-01-01') OR ISNULL(d.hash, 0x) <> ISNULL(o.hash, 0x) OR ISNULL(d.sellado_en, '1900-01-01') <> ISNULL(o.sellado_en, '1900-01-01');
    IF @n > 0 THROW 58082, N'V058 C: hay corridas con lote, numero, sistema, fechas, sello o huella distintos del origen.', 1;
    SELECT @n = COUNT(*)
    FROM dbo.ProduccionLoteFechas o JOIN v2.HistorialPlanes d ON d.hist_id = o.fecha_id
    WHERE d.tipo <> 'LOTE' OR d.lote_id <> o.lote_id OR d.campo <> o.campo OR ISNULL(d.antes, '1900-01-01') <> ISNULL(o.antes, '1900-01-01')
       OR ISNULL(d.despues, '1900-01-01') <> ISNULL(o.despues, '1900-01-01') OR d.origen <> o.origen OR d.cambiado_en <> o.cambiado_en;
    IF @n > 0 THROW 58083, N'V058 C: hay fechas de lote en HistorialPlanes distintas del origen.', 1;

    -- Informe (no detiene): m2 sin guardar, corridas sin sellar, lotes sin cierre
    SELECT @n = COUNT(*) FROM v2.CorridasLote WHERE m2_primera IS NULL;
    PRINT CONCAT(N'V058 C: ', @n, N' corrida(s) sin m2 guardados todavia (los 4 tramos sin ProduccionTramoM2).');
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE Clave LIKE 'viejo:%' AND Tabla IN ('ProduccionLotes', 'CorridasLote', 'HistorialPlanes', 'ProduccionLoteCierre', 'ProduccionLoteEquipo', 'ProgramasMensuales', 'CalendarioSistemas');
    PRINT CONCAT(N'V058 C: ', @n, N' fila(s) historicas de MinadoFila con Clave ''viejo:<clave>'' (origen inexistente; esperadas 9: 7 lotes + 2 programas).');
    SELECT @n = COUNT(*) FROM v2.MinadoFila WHERE Tabla = 'ProduccionLoteMes';
    PRINT CONCAT(N'V058 C: ', @n, N' fila(s) de ProduccionLoteMes en MinadoFila como CANCELADA (la tabla pasa a vista).');
    SET @m = CONCAT(N'V058 C: ', (SELECT COUNT(*) FROM v2.ProduccionLotes), N' lotes, ', (SELECT COUNT(*) FROM v2.CorridasLote), N' corridas, ', (SELECT COUNT(*) FROM v2.ProduccionLoteEquipo),
                    N' sellos lote x equipo, ', (SELECT COUNT(*) FROM v2.HistorialPlanes), N' del historial de planes, ', (SELECT COUNT(*) FROM v2.ProgramasMensuales), N' programas.');
    PRINT @m;
    PRINT N'V058 C: conteos origen = destino y comprobaciones OK.';
END TRY
BEGIN CATCH
    THROW;
END CATCH
GO
SET NOEXEC OFF;
GO
