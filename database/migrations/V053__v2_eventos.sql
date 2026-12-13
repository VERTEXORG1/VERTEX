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
-- V053__v2_eventos.sql   (F07, esquema nuevo de 66 tablas, grupo Eventos: 8 tablas en el esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V053__v2_eventos.sql
-- Requiere V049 (esquema v2 y v2.MapaLlaves), V050 (v2.Cajas, v2.Inversores, v2.Plantas, v2.Sistemas, v2.Tramos), V051 (v2.Equipos,
-- v2.Motores, v2.Sondas, v2.MovimientosEquipo), V070 (v2.Catalogos, v2.CodigosFalla) y V052 (v2.LecturasInversor5min, para la semilla).
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente (3 etapas A, B, C).
-- NO borra ni altera nada de dbo: copia los datos de las tablas viejas a las nuevas (esquema v2).
--
-- MAPEO VIEJA -> NUEVA (llaves: toma -> inversor_num, linea -> sistema_id, nodo -> caja_num, guid -> numero por v2.MapaLlaves)
--   SesionesMarcha (1.393)            -> v2.SesionesMarcha   sesion_id bigint CONSERVADO. toma_num -> inversor_num (el inversor_num FISICO viejo
--                                        no se migra). sonda_id/motor_id guid -> smallint por MapaLlaves 'Sonda'/'Motor'. equipo_num se conserva.
--   EventosInversor (34.333) + EventosPostura (5) -> v2.Eventos   evento_id bigint: los de inversor CONSERVAN su id (CambiosEstado.evento_id lo
--                                        referencia); las posturas reciben ids nuevos a continuacion. tipo 'POSTURA' (+ postura, angulo_max_gr; inicio -> instante).
--                                        Dos formas excluyentes por CHECK: inversor (inversor_num NOT NULL) o postura (equipo_num NOT NULL).
--   InterrupcionesEnergiaRed (2) + EventosTension (0) + Wi-Fi -> v2.EventosRed   evento_red_id bigint; tipo ENERGIA | TENSION | WIFI (dueña unica,
--                                        decision 49). Las interrupciones CONSERVAN su id (Paros.interrupcion_id). nodo_num -> caja_num por MapaLlaves 'Nodo'.
--                                        nodos_afectados -> cajas_afectadas, tomas_en_marcha -> inversores_en_marcha, tomas_afectadas -> inversores_afectados.
--                                        WIFI: no hay origen viejo (0 filas); la tabla queda lista (caja_num, bssid, rssi_min_dbm, reconexiones).
--   Paros (1.138)                     -> v2.Paros            paro_id bigint CONSERVADO. planta/linea/caja/toma/equipo -> planta_num/sistema_id/caja_num/
--                                        inversor_num/equipo_num; tramo_id int -> smallint (hoy ninguna fila lo usa: si apareciera una, THROW);
--                                        cambio_id guid -> cambio_num int (MapaLlaves 'CambioEstado'); intervencion_id guid -> intervencion_num int
--                                        (MapaLlaves 'Intervencion'). Valores de alcance traducidos al cargar: TOMA -> INVERSOR, LINEA -> SISTEMA; detiene_linea -> detiene_sistema.
--   CausasParo (20)                   -> v2.CausasParo       causa_id smallint CONSERVADO (lo usan Paros, SesionesMarcha, EventosRed y la Bandeja).
--   CambiosEstado (204) + AvisosLecturasSinIdentificar (0) -> v2.CambiosEstado (= la Bandeja)   cambio_num int NUEVO (MapaLlaves 'CambioEstado').
--                                        toma_id -> inversor_num, historial_id -> movimiento_num (MapaLlaves 'MovimientoEquipo'). Campos nuevos: caja_num,
--                                        inversor2_num (segundo inversor del par de un CERO doble), desde, hasta, ventanas, resuelto_en, modo_detectado.
--                                        Tipos nuevos: 'LECT_SIN_IDENT' (lecturas sin identificar / sin sonda) y 'CONTROL_RESUMEN' (aviso del control nocturno del
--                                        resumen diario, ver R__sp_vx_resumen_diario_control_v2.sql; la tabla queda lista, el procedimiento NO se toca).
--                                        Avisos viejos: ACTIVO -> PENDIENTE, RESUELTO -> CERRADO (cerrado_por SISTEMA, cerrado_en = resuelto_en), prioridad ALTA.
--                                        modo_detectado (solo LECT_SIN_IDENT): AUXILIAR = solo agitador, DESOCUPANDO = solo bomba, OPERACION = ambos (CERO doble sin sonda,
--                                        por corriente contra la nominal del motor). Solo sonda (sin senal del inversor) = CERO parado: NO es aviso (V013: apagado sin aviso).
--   EstadoRegistros (1.554.704) + EstadoTramos (398) -> v2.BloquesEstado   PK (equipo_num, clase, inicio); clase 'R' = registro (reg_enc, reg_enc_marca,
--                                        marca, sin_dato) y clase 'T' = tramo/bloque (fin, bloque, segmento, regla, registros, marcas); ciclo en ambas.
--   EstadoCiclos (111) + ContadoresCicloMotor (24) -> v2.CiclosMotor   ciclo_id int NUEVO; clase 'E' = ciclo del calculo de estados (ultimo_registro,
--                                        evento_desde, primera_marca) y clase 'C' = contador de ciclo del motor (motor_id, horas_acumuladas, motivo_inicio,
--                                        intervencion_num [era reiniciado_por, FK a IntervencionesMantenimiento], activo, creado_en).
--   EstadoCalculo (116)               -> YA ABSORBIDA en v2.Equipos (calculo_ultimo, calculo_pendiente_desde, calculo_version) por V051: la etapa C
--                                        comprueba 116 = 116 sin diferencias. No se migran primer_registro, ultimo_segmento, parametros ni actualizado_en (el diseno
--                                        deja calculo = ultimo, pendiente_desde, version; el calculo los regenera).
--   IntervalosFuncionamiento y CortesEnergia_V013 (0 filas) -> ELIMINADAS (no se copian).
--
-- LLAVES NUEVAS en v2.MapaLlaves: 'CambioEstado' (guid cambio_id -> cambio_num) e 'Intervencion' (guid intervencion_id -> num, ordenado por fecha_inicio) SOLO si
--   no existia (la migracion de Mantenimiento debe REUSARLA, no regenerarla; v2.Intervenciones aun no existe, por eso Paros.intervencion_num y
--   CiclosMotor.intervencion_num quedan sin FK hasta esa migracion).
--
-- CARGA (decision): tres etapas separadas por GO.
--   A  (una transaccion) DDL de las 8 tablas, MapaLlaves y todas las tablas pequenas + BloquesEstado clase T. Comprobaciones previas con THROW.
--   B  (sin transaccion global) BloquesEstado clase R (1,55 M) por LOTES de 10 dias de inicio, cada uno con su BEGIN TRAN y TRY/CATCH, reanudable (un lote
--      completo con el conteo igual se salta; uno parcial se borra y se repite). Compresion PAGE.
--   C  FK WITH CHECK (con deteccion de huerfanos), indices filtrados de BloquesEstado, SEMILLA demo de la Bandeja y conteos origen = destino.
--
-- SEMILLA DEMO (etapa C): avisos LECT_SIN_IDENT RESUELTOS de los CEROS dobles que en octubre estuvieron conectados sin motor (TomaInversorHistorial con
--   motor_id y equipo_id NULL), una fila por CERO x par de inversores, con ventana = primera y ultima lectura real del par (no horas fijas), resuelto_en = fin del
--   tramo del historial. Solo se siembran los pares con marcha en AMBOS inversores (modo OPERACION): hoy 205 (tomas 27-28) y 155 (tomas 107-108). Los 6 pares
--   restantes (161, 168, 204, 206, 211, 222: seg_marcha = 0, solo llega la sonda) son CERO parado en el banco: NO son aviso de sin sonda (la sonda SI identifica
--   al equipo) ni de «solo sonda» (V013 lo trata como apagado sin aviso); sembrarlos contradiria esa regla, por eso no se siembran (se informan en el PRINT).
--
-- TRIGGERS: NO se crean aqui (van en un encargo aparte). Necesitaran no-borrar/inalterable: v2.SesionesMarcha, v2.Eventos, v2.EventosRed, v2.Paros,
--   v2.CambiosEstado (los viejos: TR_SesMar_no_borrar, TR_EvInv_no_borrar, TR_EvTens_no_borrar, TR_Interr_no_borrar, TR_CortesVista_*, TR_Paros_no_borrar,
--   TR_CambEst_no_borrar). BloquesEstado y CiclosMotor se recalculan (sin trigger). Todos con el interruptor de modo demo (dec. 115).
--
-- IDEMPOTENTE: si las 8 tablas existen, la etapa A no hace nada y B y C solo completan/verifican (la semilla solo corre si no hay LECT_SIN_IDENT).
-- Estado parcial (existen algunas de las 8) = THROW. No inserta en schema_migrations (lo decide A al cerrar el bloque v2). Sin ONLINE=ON.
--
-- REVERSA (en este orden):
--   ALTER TABLE v2.SesionesMarcha DROP CONSTRAINT FK_v2_SesMar_paro; ALTER TABLE v2.CambiosEstado DROP CONSTRAINT FK_v2_CambEst_paro;
--   DROP TABLE v2.Paros; DROP TABLE v2.SesionesMarcha; DROP TABLE v2.CambiosEstado; DROP TABLE v2.EventosRed; DROP TABLE v2.Eventos;
--   DROP TABLE v2.BloquesEstado; DROP TABLE v2.CiclosMotor; DROP TABLE v2.CausasParo;
--   DELETE v2.MapaLlaves WHERE entidad = N'CambioEstado';  (e 'Intervencion' solo si la creo V053: tabla_vieja = N'IntervencionesMantenimiento' y V054+ no la usa aun)
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V053: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx053_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: la base es Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS (ver V051).
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V053 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

-- Ayudante FK: cuenta huerfanos (THROW con el numero) y crea la FK WITH CHECK si no existe.
CREATE PROCEDURE #vx053_fk @t sysname, @c sysname, @r sysname, @rc sysname, @n sysname
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = @n) RETURN;
    DECLARE @sql nvarchar(max), @h int, @m nvarchar(1000);
    SET @sql = CONCAT(N'SELECT @x = COUNT(*) FROM v2.', QUOTENAME(@t), N' a WHERE a.', QUOTENAME(@c), N' IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.',
                      QUOTENAME(@r), N' b WHERE b.', QUOTENAME(@rc), N' = a.', QUOTENAME(@c), N')');
    EXEC sp_executesql @sql, N'@x int OUTPUT', @x = @h OUTPUT;
    IF @h > 0
    BEGIN
        SET @m = CONCAT(N'V053 FK ', @n, N': ', @h, N' fila(s) de v2.', @t, N'.', @c, N' sin padre en v2.', @r, N'.', @rc);
        THROW 53074, @m, 1;
    END;
    SET @sql = CONCAT(N'ALTER TABLE v2.', QUOTENAME(@t), N' WITH CHECK ADD CONSTRAINT ', QUOTENAME(@n), N' FOREIGN KEY (', QUOTENAME(@c),
                      N') REFERENCES v2.', QUOTENAME(@r), N' (', QUOTENAME(@rc), N')');
    EXEC sp_executesql @sql;
END;
GO

-- Traducciones guid -> numero (solo numeros y guids; tempdb tiene otra intercalacion)
IF OBJECT_ID(N'tempdb..#mEq') IS NOT NULL DROP TABLE #mEq;
IF OBJECT_ID(N'tempdb..#mSis') IS NOT NULL DROP TABLE #mSis;
IF OBJECT_ID(N'tempdb..#mCaja') IS NOT NULL DROP TABLE #mCaja;
IF OBJECT_ID(N'tempdb..#mPlanta') IS NOT NULL DROP TABLE #mPlanta;
IF OBJECT_ID(N'tempdb..#mSonda') IS NOT NULL DROP TABLE #mSonda;
IF OBJECT_ID(N'tempdb..#mMotor') IS NOT NULL DROP TABLE #mMotor;
IF OBJECT_ID(N'tempdb..#mToma') IS NOT NULL DROP TABLE #mToma;
IF OBJECT_ID(N'tempdb..#mNodo') IS NOT NULL DROP TABLE #mNodo;
SELECT guid_viejo AS g, num_nuevo AS n INTO #mEq FROM v2.MapaLlaves WHERE entidad = N'Equipo';
SELECT guid_viejo AS g, num_nuevo AS n INTO #mSis FROM v2.MapaLlaves WHERE entidad = N'Sistema';
SELECT guid_viejo AS g, num_nuevo AS n INTO #mCaja FROM v2.MapaLlaves WHERE entidad = N'Caja';
SELECT guid_viejo AS g, num_nuevo AS n INTO #mPlanta FROM v2.MapaLlaves WHERE entidad = N'Planta';
SELECT guid_viejo AS g, num_nuevo AS n INTO #mSonda FROM v2.MapaLlaves WHERE entidad = N'Sonda';
SELECT guid_viejo AS g, num_nuevo AS n INTO #mMotor FROM v2.MapaLlaves WHERE entidad = N'Motor';
SELECT t.toma_id, t.toma_num, m.num_nuevo AS inversor_num INTO #mToma
FROM dbo.Tomas t JOIN v2.MapaLlaves m ON m.entidad = N'Toma' AND m.guid_viejo = t.toma_id;
SELECT n.nodo_num, m.num_nuevo AS caja_num INTO #mNodo
FROM dbo.Nodos n JOIN v2.MapaLlaves m ON m.entidad = N'Nodo' AND m.guid_viejo = n.nodo_id;
CREATE UNIQUE CLUSTERED INDEX ix_mEq ON #mEq (g);
CREATE UNIQUE CLUSTERED INDEX ix_mSis ON #mSis (g);
CREATE UNIQUE CLUSTERED INDEX ix_mCaja ON #mCaja (g);
CREATE UNIQUE CLUSTERED INDEX ix_mPlanta ON #mPlanta (g);
CREATE UNIQUE CLUSTERED INDEX ix_mSonda ON #mSonda (g);
CREATE UNIQUE CLUSTERED INDEX ix_mMotor ON #mMotor (g);
CREATE UNIQUE CLUSTERED INDEX ix_mToma ON #mToma (toma_num);
CREATE UNIQUE NONCLUSTERED INDEX ix_mToma_id ON #mToma (toma_id);
CREATE UNIQUE CLUSTERED INDEX ix_mNodo ON #mNodo (nodo_num);
GO

-- ====================================================================
-- ETAPA A: comprobaciones, DDL, MapaLlaves y tablas pequenas (una transaccion)
-- ====================================================================
DECLARE @ya bit, @n_exist int, @n int;

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Cajas', N'U') IS NULL OR OBJECT_ID(N'v2.Inversores', N'U') IS NULL
       OR OBJECT_ID(N'v2.Equipos', N'U') IS NULL OR OBJECT_ID(N'v2.Sondas', N'U') IS NULL OR OBJECT_ID(N'v2.Motores', N'U') IS NULL
       OR OBJECT_ID(N'v2.Sistemas', N'U') IS NULL OR OBJECT_ID(N'v2.Plantas', N'U') IS NULL OR OBJECT_ID(N'v2.Tramos', N'U') IS NULL
       OR OBJECT_ID(N'v2.Catalogos', N'U') IS NULL OR OBJECT_ID(N'v2.CodigosFalla', N'U') IS NULL OR OBJECT_ID(N'v2.MovimientosEquipo', N'U') IS NULL
       OR OBJECT_ID(N'v2.LecturasInversor5min', N'U') IS NULL
        THROW 53050, N'V053: falta V049-V052/V070 (MapaLlaves, Cajas, Inversores, Equipos, Sondas, Motores, Sistemas, Plantas, Tramos, Catalogos, CodigosFalla, MovimientosEquipo o LecturasInversor5min no existen).', 1;

    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N' no existe en dbo')
    FROM (VALUES (N'SesionesMarcha'), (N'EventosInversor'), (N'EventosPostura'), (N'InterrupcionesEnergiaRed'), (N'EventosTension'), (N'Paros'),
                 (N'CausasParo'), (N'CambiosEstado'), (N'AvisosLecturasSinIdentificar'), (N'EstadoRegistros'), (N'EstadoTramos'), (N'EstadoCiclos'),
                 (N'ContadoresCicloMotor'), (N'EstadoCalculo'), (N'IntervencionesMantenimiento'), (N'TomaInversorHistorial'), (N'Tomas'), (N'Nodos')) x(t)
    WHERE OBJECT_ID(N'dbo.' + x.t, N'U') IS NULL;
    EXEC #vx053_chk 53051, N'faltan tablas viejas en dbo';

    SELECT @n_exist = COUNT(*) FROM (VALUES (N'SesionesMarcha'), (N'Eventos'), (N'EventosRed'), (N'Paros'), (N'CausasParo'), (N'CambiosEstado'),
                                            (N'BloquesEstado'), (N'CiclosMotor')) t(n)
    WHERE OBJECT_ID(N'v2.' + n, N'U') IS NOT NULL;
    IF @n_exist NOT IN (0, 8)
        THROW 53052, N'V053: estado parcial (existen algunas de las 8 tablas v2 de Eventos pero no todas). Revisar a mano.', 1;
    SET @ya = CASE WHEN @n_exist = 8 THEN 1 ELSE 0 END;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas sobre los datos viejos (no se corrige nada) ----------
        DELETE #det;
        INSERT #det
        SELECT CONCAT(N'sesion ', s.sesion_id, N' toma_num ', s.toma_num, N' sin inversor') FROM dbo.SesionesMarcha s
        WHERE NOT EXISTS (SELECT 1 FROM #mToma t WHERE t.toma_num = s.toma_num)
        UNION ALL SELECT TOP (8) CONCAT(N'evento inversor ', e.evento_id, N' toma_num ', e.toma_num, N' sin inversor') FROM dbo.EventosInversor e
        WHERE NOT EXISTS (SELECT 1 FROM #mToma t WHERE t.toma_num = e.toma_num)
        UNION ALL SELECT TOP (8) CONCAT(N'sesion ', s.sesion_id, N' sonda sin MapaLlaves') FROM dbo.SesionesMarcha s
        WHERE s.sonda_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mSonda m WHERE m.g = s.sonda_id)
        UNION ALL SELECT TOP (8) CONCAT(N'sesion ', s.sesion_id, N' motor sin MapaLlaves') FROM dbo.SesionesMarcha s
        WHERE s.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mMotor m WHERE m.g = s.motor_id)
        UNION ALL SELECT TOP (8) CONCAT(N'postura ', p.postura_id, N' equipo sin MapaLlaves') FROM dbo.EventosPostura p
        WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = p.equipo_id);
        EXEC #vx053_chk 53053, N'sesiones/eventos con llave sin traduccion';

        DELETE #det;
        INSERT #det
        SELECT TOP (8) CONCAT(N'paro ', p.paro_id, N' planta/linea/caja/toma/equipo sin MapaLlaves') FROM dbo.Paros p
        WHERE NOT EXISTS (SELECT 1 FROM #mPlanta m WHERE m.g = p.planta_id)
           OR (p.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mSis m WHERE m.g = p.linea_id))
           OR (p.caja_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mCaja m WHERE m.g = p.caja_id))
           OR (p.toma_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mToma m WHERE m.toma_id = p.toma_id))
           OR (p.equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = p.equipo_id))
        UNION ALL SELECT TOP (8) CONCAT(N'paro ', p.paro_id, N' tramo_id ', p.tramo_id, N' (sin regla de traduccion a v2.Tramos)') FROM dbo.Paros p WHERE p.tramo_id IS NOT NULL
        UNION ALL SELECT TOP (8) CONCAT(N'paro ', p.paro_id, N' intervencion sin fila en IntervencionesMantenimiento') FROM dbo.Paros p
        WHERE p.intervencion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.intervencion_id = p.intervencion_id)
        UNION ALL SELECT TOP (8) CONCAT(N'paro ', p.paro_id, N' cambio_id sin fila en CambiosEstado') FROM dbo.Paros p
        WHERE p.cambio_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.cambio_id = p.cambio_id);
        EXEC #vx053_chk 53054, N'paros con llave sin traduccion';

        DELETE #det;
        INSERT #det
        SELECT TOP (8) CONCAT(N'interrupcion ', i.interrupcion_id, N' planta/linea/caja/nodo sin traduccion') FROM dbo.InterrupcionesEnergiaRed i
        WHERE NOT EXISTS (SELECT 1 FROM #mPlanta m WHERE m.g = i.planta_id)
           OR (i.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mSis m WHERE m.g = i.linea_id))
           OR (i.caja_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mCaja m WHERE m.g = i.caja_id))
           OR (i.nodo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mNodo m WHERE m.nodo_num = i.nodo_num))
        UNION ALL SELECT TOP (8) CONCAT(N'tension ', e.evento_id, N' planta/linea/caja/toma sin traduccion') FROM dbo.EventosTension e
        WHERE NOT EXISTS (SELECT 1 FROM #mPlanta m WHERE m.g = e.planta_id)
           OR (e.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mSis m WHERE m.g = e.linea_id))
           OR (e.caja_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mCaja m WHERE m.g = e.caja_id))
           OR (e.toma_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mToma m WHERE m.toma_num = e.toma_num))
        UNION ALL SELECT TOP (8) CONCAT(N'interrupcion ', i.interrupcion_id, N' alcance ', i.alcance, N' sin caja ni nodo') FROM dbo.InterrupcionesEnergiaRed i
        WHERE i.alcance IN (N'CAJA', N'NODO') AND i.caja_id IS NULL AND i.nodo_num IS NULL;
        EXEC #vx053_chk 53055, N'interrupciones/tensiones con llave sin traduccion';

        DELETE #det;
        INSERT #det
        SELECT TOP (8) CONCAT(N'cambio ', c.cambio_id, N' equipo/toma/historial sin traduccion') FROM dbo.CambiosEstado c
        WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = c.equipo_id)
           OR (c.toma_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #mToma m WHERE m.toma_id = c.toma_id))
           OR (c.historial_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'MovimientoEquipo' AND m.guid_viejo = c.historial_id))
        UNION ALL SELECT TOP (8) CONCAT(N'aviso ', a.aviso_id, N' caja/toma sin traduccion') FROM dbo.AvisosLecturasSinIdentificar a
        WHERE NOT EXISTS (SELECT 1 FROM #mCaja m WHERE m.g = a.caja_id) OR NOT EXISTS (SELECT 1 FROM #mToma m WHERE m.toma_num = a.toma_num)
        UNION ALL SELECT TOP (8) CONCAT(N'contador ', c.contador_id, N' equipo/motor/intervencion sin traduccion') FROM dbo.ContadoresCicloMotor c
        WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = c.equipo_id) OR NOT EXISTS (SELECT 1 FROM #mMotor m WHERE m.g = c.motor_id)
           OR (c.reiniciado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.intervencion_id = c.reiniciado_por))
        UNION ALL SELECT TOP (8) CONCAT(N'ciclo de estado equipo ', c.equipo_id, N' sin traduccion') FROM dbo.EstadoCiclos c WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = c.equipo_id)
        UNION ALL SELECT TOP (8) CONCAT(N'tramo de estado equipo ', c.equipo_id, N' sin traduccion') FROM dbo.EstadoTramos c WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = c.equipo_id)
        UNION ALL SELECT CONCAT(N'EstadoRegistros: ', COUNT(*), N' filas con equipo sin traduccion') FROM dbo.EstadoRegistros r
        WHERE NOT EXISTS (SELECT 1 FROM #mEq m WHERE m.g = r.equipo_id) HAVING COUNT(*) > 0;
        EXEC #vx053_chk 53056, N'Bandeja/ciclos/bloques con llave sin traduccion';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'inversor ', t.inversor_num, N' ', CONVERT(varchar(23), e.instante, 121), N' ', e.tipo) FROM dbo.EventosInversor e
        JOIN #mToma t ON t.toma_num = e.toma_num GROUP BY t.inversor_num, e.instante, e.tipo HAVING COUNT(*) > 1
        UNION ALL SELECT CONCAT(N'inversor ', t.inversor_num, N' con ', COUNT(*), N' sesiones abiertas') FROM dbo.SesionesMarcha s
        JOIN #mToma t ON t.toma_num = s.toma_num WHERE s.fin IS NULL GROUP BY t.inversor_num HAVING COUNT(*) > 1
        UNION ALL SELECT CONCAT(N'caja ', ISNULL(c.n, n.caja_num), N' inicio ', CONVERT(varchar(23), i.inicio, 121), N' repetido') FROM dbo.InterrupcionesEnergiaRed i
        LEFT JOIN #mCaja c ON c.g = i.caja_id LEFT JOIN #mNodo n ON n.nodo_num = i.nodo_num WHERE i.alcance = N'NODO'
        GROUP BY ISNULL(c.n, n.caja_num), i.inicio HAVING COUNT(*) > 1;
        EXEC #vx053_chk 53057, N'duplicados que chocan con los UNIQUE nuevos al cambiar toma/nodo por inversor/caja';

        DELETE #det;
        INSERT #det SELECT CONCAT(N'MapaLlaves ya trae ', entidad, N' (', COUNT(*), N' filas) pero las tablas v2 no existen') FROM v2.MapaLlaves
        WHERE entidad = N'CambioEstado' GROUP BY entidad;
        EXEC #vx053_chk 53058, N'MapaLlaves ya trae CambioEstado';

        BEGIN TRAN;

        -- ---------- Tablas (sin FK ni indices filtrados de BloquesEstado: se crean en la etapa C tras cargar) ----------
        CREATE TABLE v2.CausasParo (
            causa_id    smallint     NOT NULL IDENTITY(1, 1),
            codigo      varchar(30)  NOT NULL,
            nombre      nvarchar(100) NOT NULL,
            grupo       varchar(14)  NOT NULL,
            planificado bit          NOT NULL,
            es_falla    bit          NOT NULL,
            firma       nvarchar(300) NULL,
            activo      bit          NOT NULL CONSTRAINT DF_v2_CausasParo_activo DEFAULT (1),
            CONSTRAINT PK_v2_CausasParo PRIMARY KEY CLUSTERED (causa_id),
            CONSTRAINT UQ_v2_CausasParo_codigo UNIQUE (codigo),
            CONSTRAINT CK_v2_CausasParo_grupo CHECK (grupo IN (N'PENDIENTE', N'PROGRAMA', N'ENERGIA', N'OPERACION', N'FALLA', N'MANTENIMIENTO', N'CALIDAD', N'PRODUCCION'))
        );
        CREATE TABLE v2.SesionesMarcha (
            sesion_id         bigint       NOT NULL IDENTITY(1, 1),
            inversor_num      smallint     NOT NULL,
            equipo_num        smallint     NULL,
            sonda_id          smallint     NULL,
            motor_id          smallint     NULL,
            inicio            datetime2(0) NOT NULL,
            fin               datetime2(0) NULL,
            ultima_lectura    datetime2(0) NOT NULL,
            estado            varchar(16)  NOT NULL,
            seg_marcha        int          NOT NULL CONSTRAINT DF_v2_SesMar_seg DEFAULT (0),
            kwh               decimal(10,3) NOT NULL CONSTRAINT DF_v2_SesMar_kwh DEFAULT (0),
            arranques         smallint     NOT NULL CONSTRAINT DF_v2_SesMar_arr DEFAULT (0),
            arranque_pico_ca  smallint     NULL,
            frec_prom_chz     smallint     NULL,
            frec_cambios      smallint     NOT NULL CONSTRAINT DF_v2_SesMar_fc DEFAULT (0),
            temp_motor_max_dc smallint     NULL,
            rol_cero          varchar(9)   NULL,
            fin_motivo        varchar(12)  NULL,
            paro_id           bigint       NULL,
            asociada_por      uniqueidentifier NULL,
            asociada_nota     nvarchar(300) NULL,
            origen            varchar(10)  NOT NULL CONSTRAINT DF_v2_SesMar_origen DEFAULT ('CAPTURA'),
            causa_id          smallint     NULL,
            resuelto_por      uniqueidentifier NULL,
            resuelto_en       datetime2(0) NULL,
            CONSTRAINT PK_v2_SesMar PRIMARY KEY CLUSTERED (sesion_id),
            CONSTRAINT CK_v2_SesMar_estado    CHECK (estado IN (N'DESCARTADA', N'ASOCIADA_A_MANO', N'HUERFANA', N'ASIGNADA', N'ABIERTA')),
            CONSTRAINT CK_v2_SesMar_finmotivo CHECK (fin_motivo IS NULL OR fin_motivo IN (N'DESCONEXION', N'SIN_SENAL', N'CORTE', N'FALLA', N'PARADA')),
            CONSTRAINT CK_v2_SesMar_dueno     CHECK (estado NOT IN (N'ASOCIADA_A_MANO', N'ASIGNADA') OR equipo_num IS NOT NULL),
            CONSTRAINT CK_v2_SesMar_fin       CHECK (fin IS NULL OR fin >= inicio)
        );
        CREATE TABLE v2.Eventos (
            evento_id         bigint       NOT NULL IDENTITY(1, 1),
            tipo              varchar(17)  NOT NULL,
            inversor_num      smallint     NULL,
            equipo_num        smallint     NULL,
            instante          datetime2(1) NOT NULL,
            valor_antes       int          NULL,
            valor_despues     int          NULL,
            codigo_falla_id   smallint     NULL,
            fin               datetime2(0) NULL,
            motivo_valor_id   smallint     NULL,
            origen_frecuencia varchar(16)  NOT NULL CONSTRAINT DF_v2_Ev_origfrec DEFAULT ('DESCONOCIDO'),
            caudal_lh         decimal(7,2) NULL,
            origen            tinyint      NULL,
            postura           varchar(9)   NULL,
            angulo_max_gr     tinyint      NULL,
            CONSTRAINT PK_v2_Eventos PRIMARY KEY CLUSTERED (evento_id) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_v2_Ev_tipo     CHECK (tipo IN (N'SOBRECARGA', N'REARME', N'ALARMA', N'FALLA', N'ARRANQUE', N'CAMBIO_FRECUENCIA', N'POSTURA')),
            CONSTRAINT CK_v2_Ev_origfrec CHECK (origen_frecuencia IN (N'DESCONOCIDO', N'PLC_POSTDATA', N'TECLADO_INVERSOR')),
            CONSTRAINT CK_v2_Ev_origen   CHECK (origen IS NULL OR origen IN (1, 2)),
            CONSTRAINT CK_v2_Ev_postura  CHECK (postura IS NULL OR postura IN (N'INCLINADO', N'ACOSTADO')),
            CONSTRAINT CK_v2_Ev_forma    CHECK ((tipo = N'POSTURA' AND postura IS NOT NULL AND angulo_max_gr IS NOT NULL AND equipo_num IS NOT NULL AND inversor_num IS NULL)
                                             OR (tipo <> N'POSTURA' AND inversor_num IS NOT NULL AND origen IS NOT NULL AND postura IS NULL AND angulo_max_gr IS NULL)),
            CONSTRAINT CK_v2_Ev_fin      CHECK (tipo <> N'POSTURA' OR fin IS NULL OR fin >= instante)
        );
        CREATE TABLE v2.EventosRed (
            evento_red_id        bigint        NOT NULL IDENTITY(1, 1),
            tipo                 varchar(7)    NOT NULL,
            alcance              varchar(8)    NOT NULL,
            clase                varchar(14)   NULL,
            planta_num           tinyint       NOT NULL,
            sistema_id           smallint      NULL,
            caja_num             smallint      NULL,
            inversor_num         smallint      NULL,
            inicio               datetime2(3)  NOT NULL,
            fin                  datetime2(3)  NULL,
            duracion_min         decimal(10,1) NULL,
            cajas_afectadas      int           NOT NULL CONSTRAINT DF_v2_EvRed_cajas DEFAULT (1),
            inversores_en_marcha int           NOT NULL CONSTRAINT DF_v2_EvRed_inv DEFAULT (0),
            inversores_afectados int           NULL,
            lecturas_recuperadas int           NOT NULL CONSTRAINT DF_v2_EvRed_lect DEFAULT (0),
            causa_reinicio       tinyint       NULL,
            causa                varchar(16)   NULL,
            clasificado_por      uniqueidentifier NULL,
            clasificado_en       datetime2(3)  NULL,
            nota                 nvarchar(500) NULL,
            origen               varchar(10)   NOT NULL CONSTRAINT DF_v2_EvRed_origen DEFAULT ('SISTEMA'),
            causa_id             smallint      NULL,
            resuelto_por         uniqueidentifier NULL,
            resuelto_en          datetime2(0)  NULL,
            bus_dc_min_v         smallint      NULL,
            bus_dc_tipico_v      smallint      NULL,
            origen_deteccion     varchar(16)   NULL,
            reconexiones         smallint      NULL,
            rssi_min_dbm         smallint      NULL,
            bssid                binary(6)     NULL,
            CONSTRAINT PK_v2_EventosRed PRIMARY KEY CLUSTERED (evento_red_id),
            CONSTRAINT CK_v2_EvRed_tipo     CHECK (tipo IN (N'ENERGIA', N'TENSION', N'WIFI')),
            CONSTRAINT CK_v2_EvRed_alcance  CHECK (alcance IN (N'PLANTA', N'SISTEMA', N'CAJA', N'NODO', N'INVERSOR')),
            CONSTRAINT CK_v2_EvRed_clase    CHECK (clase IS NULL OR clase IN (N'SIN_DATOS', N'FALLA_NODO', N'ENERGIA_PLANTA', N'ENERGIA_CAJA', N'RED_TOTAL', N'RED_LOCAL')),
            CONSTRAINT CK_v2_EvRed_causa    CHECK (causa IS NULL OR causa IN (N'DESCONOCIDA', N'PROGRAMADA', N'WIFI_PLANTA', N'GUARDAMOTOR_CAJA', N'GUARDAMOTOR_RIEL', N'INTERNA', N'RED_EXTERNA')),
            CONSTRAINT CK_v2_EvRed_origen   CHECK (origen IN (N'MINADO', N'MANUAL', N'SISTEMA')),
            CONSTRAINT CK_v2_EvRed_deteccion CHECK (origen_deteccion IS NULL OR origen_deteccion IN (N'BROWNOUT_NODO', N'BUS_DC_BAJO', N'ALARMA_UV')),
            CONSTRAINT CK_v2_EvRed_fin      CHECK (fin IS NULL OR fin >= inicio),
            CONSTRAINT CK_v2_EvRed_forma    CHECK ((tipo = N'ENERGIA' AND clase IS NOT NULL AND alcance IN (N'PLANTA', N'SISTEMA', N'CAJA', N'NODO'))
                                                OR (tipo = N'TENSION' AND alcance IN (N'PLANTA', N'SISTEMA', N'CAJA', N'INVERSOR') AND bus_dc_min_v IS NOT NULL
                                                    AND bus_dc_tipico_v IS NOT NULL AND origen_deteccion IS NOT NULL)
                                                OR (tipo = N'WIFI' AND alcance = N'CAJA')),
            CONSTRAINT CK_v2_EvRed_dueno    CHECK (alcance = N'PLANTA' OR (alcance = N'SISTEMA' AND sistema_id IS NOT NULL) OR (alcance IN (N'CAJA', N'NODO') AND caja_num IS NOT NULL)
                                                OR (alcance = N'INVERSOR' AND inversor_num IS NOT NULL))
        );
        CREATE TABLE v2.CambiosEstado (
            cambio_num             int           NOT NULL IDENTITY(1, 1),
            equipo_num             smallint      NULL,
            inversor_num           smallint      NULL,
            inversor2_num          smallint      NULL,
            caja_num               smallint      NULL,
            tipo                   varchar(16)   NOT NULL,
            detectado_en           datetime2(3)  NOT NULL,
            ultima_lectura         datetime2(3)  NULL,
            prioridad              varchar(6)    NOT NULL,
            estado                 varchar(12)   NOT NULL CONSTRAINT DF_v2_CambEst_estado DEFAULT ('PENDIENTE'),
            motivo                 varchar(15)   NULL,
            nota                   nvarchar(500) NULL,
            detalle                nvarchar(300) NULL,
            clasificado_por        varchar(8)    NULL,
            clasificado_usuario_id uniqueidentifier NULL,
            clasificado_en         datetime2(3)  NULL,
            cerrado_por            varchar(8)    NULL,
            cerrado_en             datetime2(3)  NULL,
            movimiento_num         int           NULL,
            registrado_en          datetime2(3)  NOT NULL CONSTRAINT DF_v2_CambEst_reg DEFAULT (SYSUTCDATETIME()),
            causa_id               smallint      NULL,
            paro_id                bigint        NULL,
            advertencia_valor_id   smallint      NULL,
            refuerzos              tinyint       NULL,
            evento_id              bigint        NULL,
            desde                  datetime2(0)  NULL,
            hasta                  datetime2(0)  NULL,
            ventanas               int           NULL,
            resuelto_en            datetime2(0)  NULL,
            modo_detectado         varchar(11)   NULL,
            CONSTRAINT PK_v2_CambiosEstado PRIMARY KEY CLUSTERED (cambio_num),
            CONSTRAINT CK_v2_CambEst_tipo      CHECK (tipo IN (N'CRUCE_SAP', N'ADVERTENCIA', N'REEMPLAZADO', N'SONDA', N'SIN_DATOS', N'LECT_SIN_IDENT', N'CONTROL_RESUMEN')),
            CONSTRAINT CK_v2_CambEst_prioridad CHECK (prioridad IN (N'NORMAL', N'ALTA')),
            CONSTRAINT CK_v2_CambEst_estado    CHECK (estado IN (N'CERRADO', N'CLASIFICADO', N'PENDIENTE')),
            CONSTRAINT CK_v2_CambEst_motivo    CHECK (motivo IS NULL OR motivo IN (N'OTRO', N'APAGADO', N'MANTENIMIENTO', N'SONDA_DANADA', N'RETIRADO')),
            CONSTRAINT CK_v2_CambEst_clasif    CHECK (clasificado_por IS NULL OR clasificado_por IN (N'USUARIO', N'SISTEMA')),
            CONSTRAINT CK_v2_CambEst_cierre    CHECK (cerrado_por IS NULL OR cerrado_por IN (N'USUARIO', N'SISTEMA')),
            CONSTRAINT CK_v2_CambEst_refuerzos CHECK (refuerzos IS NULL OR refuerzos <= 3),
            CONSTRAINT CK_v2_CambEst_modo      CHECK (modo_detectado IS NULL OR (tipo = N'LECT_SIN_IDENT' AND modo_detectado IN (N'AUXILIAR', N'DESOCUPANDO', N'OPERACION'))),
            CONSTRAINT CK_v2_CambEst_ventana   CHECK (desde IS NULL OR hasta IS NULL OR hasta >= desde),
            CONSTRAINT CK_v2_CambEst_par       CHECK (inversor2_num IS NULL OR (tipo = N'LECT_SIN_IDENT' AND inversor_num IS NOT NULL AND inversor2_num <> inversor_num)),
            CONSTRAINT CK_v2_CambEst_resuelto  CHECK ((resuelto_en IS NULL AND (tipo <> N'LECT_SIN_IDENT' OR estado <> N'CERRADO'))
                                                   OR (resuelto_en IS NOT NULL AND tipo = N'LECT_SIN_IDENT' AND estado = N'CERRADO')),
            CONSTRAINT CK_v2_CambEst_forma     CHECK ((tipo IN (N'CRUCE_SAP', N'ADVERTENCIA', N'REEMPLAZADO', N'SONDA', N'SIN_DATOS') AND equipo_num IS NOT NULL)
                                                   OR (tipo = N'LECT_SIN_IDENT' AND caja_num IS NOT NULL AND inversor_num IS NOT NULL AND desde IS NOT NULL
                                                       AND hasta IS NOT NULL AND ventanas IS NOT NULL)
                                                   OR (tipo = N'CONTROL_RESUMEN' AND (equipo_num IS NOT NULL OR caja_num IS NOT NULL) AND desde IS NOT NULL))
        );
        CREATE TABLE v2.Paros (
            paro_id              bigint        NOT NULL IDENTITY(1, 1),
            alcance              varchar(8)    NOT NULL,
            planta_num           tinyint       NOT NULL,
            sistema_id           smallint      NULL,
            caja_num             smallint      NULL,
            tramo_id             smallint      NULL,
            inversor_num         smallint      NULL,
            equipo_num           smallint      NULL,
            inicio               datetime2(0)  NOT NULL,
            fin                  datetime2(0)  NULL,
            conectado            bit           NOT NULL CONSTRAINT DF_v2_Paros_conectado DEFAULT (0),
            rol_cero             varchar(9)    NULL,
            detiene_sistema       bit           NOT NULL CONSTRAINT DF_v2_Paros_detiene DEFAULT (0),
            estado               varchar(10)   NOT NULL CONSTRAINT DF_v2_Paros_estado DEFAULT ('PROPUESTO'),
            causa_sugerida_id    smallint      NULL,
            puntaje_firma        tinyint       NULL,
            causa_id             smallint      NULL,
            desenlace_defecto    char(1)       NULL,
            sesion_id            bigint        NULL,
            interrupcion_id      bigint        NULL,
            intervencion_num     int           NULL,
            cambio_num           int           NULL,
            nota                 nvarchar(500) NULL,
            clasificado_por      uniqueidentifier NULL,
            clasificado_en       datetime2(3)  NULL,
            origen               varchar(10)   NOT NULL CONSTRAINT DF_v2_Paros_origen DEFAULT ('SISTEMA'),
            nota_descarte        nvarchar(300) NULL,
            CONSTRAINT PK_v2_Paros PRIMARY KEY CLUSTERED (paro_id),
            CONSTRAINT CK_v2_Paros_alcance_val CHECK (alcance IN (N'PLANTA', N'SISTEMA', N'TRAMO', N'CAJA', N'INVERSOR', N'EQUIPO')),
            CONSTRAINT CK_v2_Paros_estado      CHECK (estado IN (N'DESCARTADO', N'CONFIRMADO', N'PROPUESTO')),
            CONSTRAINT CK_v2_Paros_puntaje     CHECK (puntaje_firma IS NULL OR puntaje_firma <= 100),
            CONSTRAINT CK_v2_Paros_desenlace   CHECK (desenlace_defecto IS NULL OR desenlace_defecto IN ('A', 'B', 'C')),
            CONSTRAINT CK_v2_Paros_origen      CHECK (origen IN (N'MINADO', N'MANUAL', N'SISTEMA')),
            CONSTRAINT CK_v2_Paros_alcance     CHECK ((alcance = N'EQUIPO' AND equipo_num IS NOT NULL) OR (alcance = N'TRAMO' AND tramo_id IS NOT NULL)
                                                   OR (alcance = N'INVERSOR' AND inversor_num IS NOT NULL) OR (alcance = N'CAJA' AND caja_num IS NOT NULL)
                                                   OR (alcance = N'SISTEMA' AND sistema_id IS NOT NULL) OR alcance = N'PLANTA'),
            CONSTRAINT CK_v2_Paros_conf        CHECK (estado <> N'CONFIRMADO' OR causa_id IS NOT NULL),
            CONSTRAINT CK_v2_Paros_fin         CHECK (fin IS NULL OR fin >= inicio)
        );
        CREATE TABLE v2.BloquesEstado (
            equipo_num    smallint     NOT NULL,
            clase         char(1)      NOT NULL,
            inicio        datetime2(3) NOT NULL,
            ciclo         int          NOT NULL,
            reg_enc       int          NULL,
            reg_enc_marca int          NULL,
            marca         bit          NULL,
            sin_dato      bit          NULL,
            fin           datetime2(3) NULL,
            bloque        int          NULL,
            segmento      varchar(15)  NULL,
            regla         varchar(60)  NULL,
            registros     int          NULL,
            marcas        int          NULL,
            CONSTRAINT PK_v2_Bloques PRIMARY KEY CLUSTERED (equipo_num, clase, inicio) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_v2_Bloques_forma CHECK ((clase = 'R' AND reg_enc IS NOT NULL AND reg_enc_marca IS NOT NULL AND marca IS NOT NULL AND sin_dato IS NOT NULL
                                                   AND fin IS NULL AND bloque IS NULL AND segmento IS NULL AND regla IS NULL AND registros IS NULL AND marcas IS NULL)
                                               OR (clase = 'T' AND fin IS NOT NULL AND bloque IS NOT NULL AND segmento IS NOT NULL AND regla IS NOT NULL
                                                   AND registros IS NOT NULL AND marcas IS NOT NULL AND reg_enc IS NULL AND reg_enc_marca IS NULL
                                                   AND marca IS NULL AND sin_dato IS NULL))
        );
        CREATE TABLE v2.CiclosMotor (
            ciclo_id         int          NOT NULL IDENTITY(1, 1),
            clase            char(1)      NOT NULL,
            equipo_num       smallint     NOT NULL,
            motor_id         smallint     NULL,
            ciclo            int          NOT NULL,
            inicio           datetime2(3) NOT NULL,
            fin              datetime2(3) NULL,
            ultimo_registro  datetime2(3) NULL,
            evento_desde     datetime2(3) NULL,
            primera_marca    datetime2(3) NULL,
            horas_acumuladas decimal(12,4) NULL,
            motivo_inicio    nvarchar(200) NULL,
            intervencion_num int          NULL,
            activo           bit          NULL,
            creado_en        datetime2(3) NULL,
            CONSTRAINT PK_v2_CiclosMotor PRIMARY KEY CLUSTERED (ciclo_id),
            CONSTRAINT CK_v2_Ciclos_horas CHECK (horas_acumuladas IS NULL OR horas_acumuladas >= 0),
            CONSTRAINT CK_v2_Ciclos_forma CHECK ((clase = 'E' AND ultimo_registro IS NOT NULL AND motor_id IS NULL AND fin IS NULL AND horas_acumuladas IS NULL AND activo IS NULL AND creado_en IS NULL)
                                              OR (clase = 'C' AND motor_id IS NOT NULL AND horas_acumuladas IS NOT NULL AND activo IS NOT NULL AND creado_en IS NOT NULL
                                                  AND ultimo_registro IS NULL AND evento_desde IS NULL AND primera_marca IS NULL))
        );

        -- ---------- MapaLlaves: CambioEstado (siempre) e Intervencion (solo si no existia) ----------
        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'CambioEstado', c.cambio_id, ROW_NUMBER() OVER (ORDER BY c.registrado_en, c.cambio_id), N'CambiosEstado', NULL
        FROM dbo.CambiosEstado c;

        IF NOT EXISTS (SELECT 1 FROM v2.MapaLlaves WHERE entidad = N'Intervencion')
            INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
            SELECT N'Intervencion', i.intervencion_id, ROW_NUMBER() OVER (ORDER BY i.fecha_inicio, i.creado_en, i.intervencion_id), N'IntervencionesMantenimiento', NULL
            FROM dbo.IntervencionesMantenimiento i;

        -- ---------- CausasParo ----------
        SET IDENTITY_INSERT v2.CausasParo ON;
        INSERT v2.CausasParo (causa_id, codigo, nombre, grupo, planificado, es_falla, firma, activo)
        SELECT causa_id, codigo, nombre, grupo, planificado, es_falla, firma, activo FROM dbo.CausasParo;
        SET IDENTITY_INSERT v2.CausasParo OFF;

        -- ---------- SesionesMarcha ----------
        SET IDENTITY_INSERT v2.SesionesMarcha ON;
        INSERT v2.SesionesMarcha (sesion_id, inversor_num, equipo_num, sonda_id, motor_id, inicio, fin, ultima_lectura, estado, seg_marcha, kwh, arranques,
            arranque_pico_ca, frec_prom_chz, frec_cambios, temp_motor_max_dc, rol_cero, fin_motivo, paro_id, asociada_por, asociada_nota, origen, causa_id,
            resuelto_por, resuelto_en)
        SELECT s.sesion_id, t.inversor_num, s.equipo_num, sn.n, mo.n, s.inicio, s.fin, s.ultima_lectura, s.estado, s.seg_marcha, s.kwh, s.arranques,
            s.arranque_pico_ca, s.frec_prom_chz, s.frec_cambios, s.temp_motor_max_dc, s.rol_cero, s.fin_motivo, s.paro_id, s.asociada_por, s.asociada_nota, s.origen,
            s.causa_id, s.resuelto_por, s.resuelto_en
        FROM dbo.SesionesMarcha s
        JOIN #mToma t ON t.toma_num = s.toma_num
        LEFT JOIN #mSonda sn ON sn.g = s.sonda_id
        LEFT JOIN #mMotor mo ON mo.g = s.motor_id;
        SET IDENTITY_INSERT v2.SesionesMarcha OFF;

        -- ---------- Eventos: inversor (ids conservados) y luego postura (ids nuevos) ----------
        SET IDENTITY_INSERT v2.Eventos ON;
        INSERT v2.Eventos (evento_id, tipo, inversor_num, equipo_num, instante, valor_antes, valor_despues, codigo_falla_id, fin, motivo_valor_id,
            origen_frecuencia, caudal_lh, origen)
        SELECT e.evento_id, e.tipo, t.inversor_num, e.equipo_num, e.instante, e.valor_antes, e.valor_despues, e.codigo_falla_id, e.fin, e.motivo_valor_id,
            e.origen_frecuencia, e.caudal_lh, e.origen
        FROM dbo.EventosInversor e JOIN #mToma t ON t.toma_num = e.toma_num;
        SET IDENTITY_INSERT v2.Eventos OFF;
        INSERT v2.Eventos (tipo, inversor_num, equipo_num, instante, fin, postura, angulo_max_gr)
        SELECT N'POSTURA', NULL, q.n, p.inicio, p.fin, p.postura, p.angulo_max_gr
        FROM dbo.EventosPostura p JOIN #mEq q ON q.g = p.equipo_id ORDER BY p.postura_id;

        -- ---------- EventosRed: interrupciones (ids conservados) y luego tension ----------
        SET IDENTITY_INSERT v2.EventosRed ON;
        INSERT v2.EventosRed (evento_red_id, tipo, alcance, clase, planta_num, sistema_id, caja_num, inicio, fin, duracion_min, cajas_afectadas,
            inversores_en_marcha, lecturas_recuperadas, causa_reinicio, causa, clasificado_por, clasificado_en, nota, origen, causa_id, resuelto_por, resuelto_en)
        SELECT i.interrupcion_id, N'ENERGIA', CASE i.alcance WHEN N'LINEA' THEN N'SISTEMA' ELSE i.alcance END, i.clase, pl.n, sis.n, COALESCE(cj.n, nd.caja_num), i.inicio, i.fin, i.duracion_min, i.nodos_afectados,
            i.tomas_en_marcha, i.lecturas_recuperadas, i.causa_reinicio, i.causa, i.clasificado_por, i.clasificado_en, i.nota, i.origen, i.causa_id, i.resuelto_por, i.resuelto_en
        FROM dbo.InterrupcionesEnergiaRed i
        JOIN #mPlanta pl ON pl.g = i.planta_id
        LEFT JOIN #mSis sis ON sis.g = i.linea_id
        LEFT JOIN #mCaja cj ON cj.g = i.caja_id
        LEFT JOIN #mNodo nd ON nd.nodo_num = i.nodo_num;
        SET IDENTITY_INSERT v2.EventosRed OFF;
        INSERT v2.EventosRed (tipo, alcance, planta_num, sistema_id, caja_num, inversor_num, inicio, fin, inversores_afectados, origen, causa_id, resuelto_por,
            resuelto_en, bus_dc_min_v, bus_dc_tipico_v, origen_deteccion)
        SELECT N'TENSION', CASE e.alcance WHEN N'LINEA' THEN N'SISTEMA' WHEN N'TOMA' THEN N'INVERSOR' ELSE e.alcance END, pl.n, sis.n, cj.n, tm.inversor_num, e.inicio, e.fin, e.tomas_afectadas, e.origen, e.causa_id, e.resuelto_por, e.resuelto_en,
            e.bus_dc_min_v, e.bus_dc_tipico_v, e.origen_deteccion
        FROM dbo.EventosTension e
        JOIN #mPlanta pl ON pl.g = e.planta_id
        LEFT JOIN #mSis sis ON sis.g = e.linea_id
        LEFT JOIN #mCaja cj ON cj.g = e.caja_id
        LEFT JOIN #mToma tm ON tm.toma_num = e.toma_num
        ORDER BY e.evento_id;

        -- ---------- CambiosEstado (Bandeja): cambios viejos con cambio_num de MapaLlaves, luego los avisos viejos ----------
        SET IDENTITY_INSERT v2.CambiosEstado ON;
        INSERT v2.CambiosEstado (cambio_num, equipo_num, inversor_num, tipo, detectado_en, ultima_lectura, prioridad, estado, motivo, nota, detalle,
            clasificado_por, clasificado_usuario_id, clasificado_en, cerrado_por, cerrado_en, movimiento_num, registrado_en, causa_id, paro_id,
            advertencia_valor_id, refuerzos, evento_id)
        SELECT mc.num_nuevo, eq.n, tm.inversor_num, c.tipo, c.detectado_en, c.ultima_lectura, c.prioridad, c.estado, c.motivo, c.nota, c.detalle,
            c.clasificado_por, c.clasificado_usuario_id, c.clasificado_en, c.cerrado_por, c.cerrado_en, mh.num_nuevo, c.registrado_en, c.causa_id, c.paro_id,
            c.advertencia_valor_id, c.refuerzos, c.evento_id
        FROM dbo.CambiosEstado c
        JOIN v2.MapaLlaves mc ON mc.entidad = N'CambioEstado' AND mc.guid_viejo = c.cambio_id
        JOIN #mEq eq ON eq.g = c.equipo_id
        LEFT JOIN #mToma tm ON tm.toma_id = c.toma_id
        LEFT JOIN v2.MapaLlaves mh ON mh.entidad = N'MovimientoEquipo' AND mh.guid_viejo = c.historial_id;
        SET IDENTITY_INSERT v2.CambiosEstado OFF;
        INSERT v2.CambiosEstado (equipo_num, inversor_num, caja_num, tipo, detectado_en, ultima_lectura, prioridad, estado, cerrado_por, cerrado_en,
            registrado_en, desde, hasta, ventanas, resuelto_en)
        SELECT a.equipo_num, tm.inversor_num, cj.n, N'LECT_SIN_IDENT', CAST(a.creado_en AS datetime2(3)), CAST(a.hasta AS datetime2(3)), N'ALTA',
            CASE a.estado WHEN N'RESUELTO' THEN N'CERRADO' ELSE N'PENDIENTE' END,
            CASE a.estado WHEN N'RESUELTO' THEN N'SISTEMA' END, CASE a.estado WHEN N'RESUELTO' THEN CAST(a.resuelto_en AS datetime2(3)) END,
            CAST(a.creado_en AS datetime2(3)), a.desde, a.hasta, a.ventanas, a.resuelto_en
        FROM dbo.AvisosLecturasSinIdentificar a
        JOIN #mCaja cj ON cj.g = a.caja_id
        JOIN #mToma tm ON tm.toma_num = a.toma_num
        ORDER BY a.aviso_id;

        -- ---------- Paros (ids conservados) ----------
        SET IDENTITY_INSERT v2.Paros ON;
        INSERT v2.Paros (paro_id, alcance, planta_num, sistema_id, caja_num, tramo_id, inversor_num, equipo_num, inicio, fin, conectado, rol_cero, detiene_sistema,
            estado, causa_sugerida_id, puntaje_firma, causa_id, desenlace_defecto, sesion_id, interrupcion_id, intervencion_num, cambio_num, nota,
            clasificado_por, clasificado_en, origen, nota_descarte)
        SELECT p.paro_id, CASE p.alcance WHEN N'LINEA' THEN N'SISTEMA' WHEN N'TOMA' THEN N'INVERSOR' ELSE p.alcance END, pl.n, sis.n, cj.n, NULL, tm.inversor_num, eq.n, p.inicio, p.fin, p.conectado, p.rol_cero, p.detiene_linea,
            p.estado, p.causa_sugerida_id, p.puntaje_firma, p.causa_id, p.desenlace_defecto, p.sesion_id, p.interrupcion_id, mi.num_nuevo, mc.num_nuevo, p.nota,
            p.clasificado_por, p.clasificado_en, p.origen, p.nota_descarte
        FROM dbo.Paros p
        JOIN #mPlanta pl ON pl.g = p.planta_id
        LEFT JOIN #mSis sis ON sis.g = p.linea_id
        LEFT JOIN #mCaja cj ON cj.g = p.caja_id
        LEFT JOIN #mToma tm ON tm.toma_id = p.toma_id
        LEFT JOIN #mEq eq ON eq.g = p.equipo_id
        LEFT JOIN v2.MapaLlaves mi ON mi.entidad = N'Intervencion' AND mi.guid_viejo = p.intervencion_id
        LEFT JOIN v2.MapaLlaves mc ON mc.entidad = N'CambioEstado' AND mc.guid_viejo = p.cambio_id;
        SET IDENTITY_INSERT v2.Paros OFF;

        -- ---------- BloquesEstado clase T (los 398 tramos; los registros R van por lotes en la etapa B) ----------
        INSERT v2.BloquesEstado (equipo_num, clase, inicio, ciclo, fin, bloque, segmento, regla, registros, marcas)
        SELECT eq.n, 'T', t.inicio, t.ciclo, t.fin, t.bloque, t.segmento, t.regla, t.registros, t.marcas
        FROM dbo.EstadoTramos t JOIN #mEq eq ON eq.g = t.equipo_id
        ORDER BY eq.n, t.inicio;

        -- ---------- CiclosMotor: E (ciclos del calculo) y C (contadores del motor) ----------
        INSERT v2.CiclosMotor (clase, equipo_num, motor_id, ciclo, inicio, ultimo_registro, evento_desde, primera_marca)
        SELECT 'E', eq.n, NULL, c.ciclo, c.inicio, c.ultimo_registro, c.evento_desde, c.primera_marca
        FROM dbo.EstadoCiclos c JOIN #mEq eq ON eq.g = c.equipo_id
        ORDER BY eq.n, c.ciclo;
        INSERT v2.CiclosMotor (clase, equipo_num, motor_id, ciclo, inicio, fin, horas_acumuladas, motivo_inicio, intervencion_num, activo, creado_en)
        SELECT 'C', eq.n, mo.n, c.ciclo_numero, c.inicio_ciclo, c.fin_ciclo, c.horas_acumuladas, c.motivo_inicio, mi.num_nuevo, c.activo, c.creado_en
        FROM dbo.ContadoresCicloMotor c
        JOIN #mEq eq ON eq.g = c.equipo_id
        JOIN #mMotor mo ON mo.g = c.motor_id
        LEFT JOIN v2.MapaLlaves mi ON mi.entidad = N'Intervencion' AND mi.guid_viejo = c.reiniciado_por
        ORDER BY c.inicio_ciclo, c.contador_id;

        -- ---------- Indices de las tablas pequenas (despues de cargar: un duplicado falla aqui con el nombre del indice) ----------
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_SesMar_inversor_abierta ON v2.SesionesMarcha (inversor_num) WHERE fin IS NULL;
        CREATE NONCLUSTERED INDEX IX_v2_SesMar_estado ON v2.SesionesMarcha (estado, inicio DESC);
        CREATE NONCLUSTERED INDEX IX_v2_SesMar_equipo ON v2.SesionesMarcha (equipo_num, inicio) WHERE equipo_num IS NOT NULL;
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_Ev_inversor_instante_tipo ON v2.Eventos (inversor_num, instante, tipo) WHERE inversor_num IS NOT NULL WITH (DATA_COMPRESSION = PAGE);
        CREATE NONCLUSTERED INDEX IX_v2_Ev_equipo ON v2.Eventos (equipo_num, instante) WHERE equipo_num IS NOT NULL WITH (DATA_COMPRESSION = PAGE);
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_EvRed_energia_caja ON v2.EventosRed (caja_num, inicio) WHERE tipo = 'ENERGIA' AND alcance = 'NODO';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_EvRed_energia_planta ON v2.EventosRed (planta_num, inicio) WHERE tipo = 'ENERGIA' AND alcance = 'PLANTA';
        CREATE NONCLUSTERED INDEX IX_v2_EvRed_inicio ON v2.EventosRed (inicio, fin);
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_CambEst_abierto ON v2.CambiosEstado (equipo_num, tipo, advertencia_valor_id)
            WHERE estado <> 'CERRADO' AND tipo <> 'CONTROL_RESUMEN' AND tipo <> 'LECT_SIN_IDENT';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_CambEst_ident_activo ON v2.CambiosEstado (caja_num, inversor_num) WHERE tipo = 'LECT_SIN_IDENT' AND estado <> 'CERRADO';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_CambEst_control ON v2.CambiosEstado (equipo_num, caja_num, desde) WHERE tipo = 'CONTROL_RESUMEN' AND estado <> 'CERRADO';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_CambEst_movimiento ON v2.CambiosEstado (movimiento_num) WHERE movimiento_num IS NOT NULL;
        CREATE NONCLUSTERED INDEX IX_v2_CambEst_estado ON v2.CambiosEstado (estado, detectado_en DESC);
        CREATE NONCLUSTERED INDEX IX_v2_Paros_equipo ON v2.Paros (equipo_num, inicio) WHERE equipo_num IS NOT NULL;
        CREATE NONCLUSTERED INDEX IX_v2_Paros_pendientes ON v2.Paros (estado, inicio DESC) WHERE estado = 'PROPUESTO';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_Ciclos_estado ON v2.CiclosMotor (equipo_num, ciclo) WHERE clase = 'E';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_Ciclos_estado_inicio ON v2.CiclosMotor (equipo_num, inicio) WHERE clase = 'E';
        CREATE UNIQUE NONCLUSTERED INDEX UX_v2_Ciclos_activo ON v2.CiclosMotor (motor_id) WHERE clase = 'C' AND activo = 1;
        CREATE NONCLUSTERED INDEX IX_v2_Ciclos_motor ON v2.CiclosMotor (motor_id, ciclo) WHERE clase = 'C';

        -- ---------- Conteos de las tablas pequenas ----------
        DELETE #det;
        INSERT #det
        SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
        FROM (VALUES
            (N'CausasParo',      (SELECT COUNT(*) FROM dbo.CausasParo),      (SELECT COUNT(*) FROM v2.CausasParo)),
            (N'SesionesMarcha',  (SELECT COUNT(*) FROM dbo.SesionesMarcha),  (SELECT COUNT(*) FROM v2.SesionesMarcha)),
            (N'Eventos',         (SELECT COUNT(*) FROM dbo.EventosInversor) + (SELECT COUNT(*) FROM dbo.EventosPostura), (SELECT COUNT(*) FROM v2.Eventos)),
            (N'EventosRed',      (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed) + (SELECT COUNT(*) FROM dbo.EventosTension), (SELECT COUNT(*) FROM v2.EventosRed)),
            (N'CambiosEstado',   (SELECT COUNT(*) FROM dbo.CambiosEstado) + (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar), (SELECT COUNT(*) FROM v2.CambiosEstado)),
            (N'Paros',           (SELECT COUNT(*) FROM dbo.Paros),           (SELECT COUNT(*) FROM v2.Paros)),
            (N'BloquesEstado T', (SELECT COUNT(*) FROM dbo.EstadoTramos),    (SELECT COUNT(*) FROM v2.BloquesEstado WHERE clase = 'T')),
            (N'CiclosMotor',     (SELECT COUNT(*) FROM dbo.EstadoCiclos) + (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor), (SELECT COUNT(*) FROM v2.CiclosMotor)),
            (N'MapaLlaves CambioEstado', (SELECT COUNT(*) FROM dbo.CambiosEstado), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'CambioEstado'))
        ) x(t, v, n) WHERE x.v <> x.n;
        EXEC #vx053_chk 53060, N'conteos de las tablas pequenas distintos';

        COMMIT;
        RAISERROR(N'V053 etapa A OK: 8 tablas creadas y cargadas (menos BloquesEstado clase R, etapa B).', 0, 1) WITH NOWAIT;
    END
    ELSE
        RAISERROR(N'V053 etapa A: las 8 tablas ya existen, se salta.', 0, 1) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

-- ====================================================================
-- ETAPA B: BloquesEstado clase R por lotes (cada lote con su transaccion y su TRY/CATCH; reanudable)
-- ====================================================================
DECLARE @a datetime2(3), @b datetime2(3), @ex int, @ya_n int, @rc int, @n_lotes int, @i int, @msg nvarchar(2000), @err nvarchar(2000);

IF OBJECT_ID(N'v2.BloquesEstado', N'U') IS NULL
    THROW 53061, N'V053: la etapa B necesita las tablas de la etapa A (no existen).', 1;

SELECT @a = CAST(CAST(MIN(event_time) AS date) AS datetime2(3)), @b = DATEADD(DAY, 1, CAST(CAST(MAX(event_time) AS date) AS datetime2(3))) FROM dbo.EstadoRegistros;
IF @a IS NULL THROW 53062, N'V053: no hay EstadoRegistros en el origen.', 1;

CREATE TABLE #lote (n int NOT NULL PRIMARY KEY, ini datetime2(3) NOT NULL, fin datetime2(3) NOT NULL);
;WITH k AS (SELECT 0 AS i UNION ALL SELECT i + 1 FROM k WHERE DATEADD(DAY, (i + 1) * 10, @a) < @b)
INSERT #lote SELECT i + 1, DATEADD(DAY, i * 10, @a), CASE WHEN DATEADD(DAY, (i + 1) * 10, @a) > @b THEN @b ELSE DATEADD(DAY, (i + 1) * 10, @a) END
FROM k OPTION (MAXRECURSION 1000);
SELECT @n_lotes = COUNT(*) FROM #lote;

SET @i = 1;
WHILE @i <= @n_lotes
BEGIN
    SELECT @a = ini, @b = fin FROM #lote WHERE n = @i;
    BEGIN TRY
        SELECT @ex = COUNT(*) FROM dbo.EstadoRegistros r JOIN #mEq e ON e.g = r.equipo_id WHERE r.event_time >= @a AND r.event_time < @b;
        SELECT @ya_n = COUNT(*) FROM v2.BloquesEstado WHERE clase = 'R' AND inicio >= @a AND inicio < @b;
        IF @ya_n <> @ex
        BEGIN
            BEGIN TRAN;
            DELETE v2.BloquesEstado WHERE clase = 'R' AND inicio >= @a AND inicio < @b;
            INSERT v2.BloquesEstado (equipo_num, clase, inicio, ciclo, reg_enc, reg_enc_marca, marca, sin_dato)
            SELECT e.n, 'R', r.event_time, r.ciclo, r.reg_enc, r.reg_enc_marca, r.marca, r.sin_dato
            FROM dbo.EstadoRegistros r JOIN #mEq e ON e.g = r.equipo_id
            WHERE r.event_time >= @a AND r.event_time < @b
            ORDER BY e.n, r.event_time;
            SET @rc = @@ROWCOUNT;
            IF @rc <> @ex THROW 53063, N'V053: lote de BloquesEstado con filas distintas del origen.', 1;
            COMMIT;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @err = CONCAT(N'V053 lote BloquesEstado ', CONVERT(varchar(19), @a, 120), N' a ', CONVERT(varchar(19), @b, 120), N': ', ERROR_MESSAGE());
        THROW 53064, @err, 1;
    END CATCH;
    SET @msg = CONCAT(N'V053 etapa B: lote ', @i, N' de ', @n_lotes, N' (', CONVERT(varchar(10), @a, 120), N' a ', CONVERT(varchar(10), @b, 120), N') listo.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    SET @i = @i + 1;
END;
DROP TABLE #lote;
GO

-- ====================================================================
-- ETAPA C: FK, indices de BloquesEstado, semilla demo de la Bandeja y conteos finales
-- ====================================================================
DECLARE @msg nvarchar(2000), @sem int = 0, @banco int = 0, @mixtos int = 0, @calc int, @orig_camb int;

BEGIN TRY
    IF OBJECT_ID(N'v2.Paros', N'U') IS NULL OR OBJECT_ID(N'v2.BloquesEstado', N'U') IS NULL
        THROW 53073, N'V053: la etapa C necesita las tablas de las etapas A y B.', 1;

    -- ---------- FK WITH CHECK (cada una cuenta huerfanos antes; ver #vx053_fk) ----------
    EXEC #vx053_fk N'SesionesMarcha', N'inversor_num', N'Inversores', N'inversor_num', N'FK_v2_SesMar_inversor';
    EXEC #vx053_fk N'SesionesMarcha', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_SesMar_equipo';
    EXEC #vx053_fk N'SesionesMarcha', N'sonda_id', N'Sondas', N'sonda_id', N'FK_v2_SesMar_sonda';
    EXEC #vx053_fk N'SesionesMarcha', N'motor_id', N'Motores', N'motor_id', N'FK_v2_SesMar_motor';
    EXEC #vx053_fk N'SesionesMarcha', N'causa_id', N'CausasParo', N'causa_id', N'FK_v2_SesMar_causa';
    EXEC #vx053_fk N'Eventos', N'inversor_num', N'Inversores', N'inversor_num', N'FK_v2_Ev_inversor';
    EXEC #vx053_fk N'Eventos', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_Ev_equipo';
    EXEC #vx053_fk N'Eventos', N'codigo_falla_id', N'CodigosFalla', N'codigo_falla_id', N'FK_v2_Ev_falla';
    EXEC #vx053_fk N'Eventos', N'motivo_valor_id', N'Catalogos', N'catalogo_id', N'FK_v2_Ev_motivo';
    EXEC #vx053_fk N'EventosRed', N'planta_num', N'Plantas', N'planta_num', N'FK_v2_EvRed_planta';
    EXEC #vx053_fk N'EventosRed', N'sistema_id', N'Sistemas', N'sistema_id', N'FK_v2_EvRed_sistema';
    EXEC #vx053_fk N'EventosRed', N'caja_num', N'Cajas', N'caja_num', N'FK_v2_EvRed_caja';
    EXEC #vx053_fk N'EventosRed', N'inversor_num', N'Inversores', N'inversor_num', N'FK_v2_EvRed_inversor';
    EXEC #vx053_fk N'EventosRed', N'causa_id', N'CausasParo', N'causa_id', N'FK_v2_EvRed_causa';
    EXEC #vx053_fk N'Paros', N'planta_num', N'Plantas', N'planta_num', N'FK_v2_Paros_planta';
    EXEC #vx053_fk N'Paros', N'sistema_id', N'Sistemas', N'sistema_id', N'FK_v2_Paros_sistema';
    EXEC #vx053_fk N'Paros', N'caja_num', N'Cajas', N'caja_num', N'FK_v2_Paros_caja';
    EXEC #vx053_fk N'Paros', N'tramo_id', N'Tramos', N'tramo_id', N'FK_v2_Paros_tramo';
    EXEC #vx053_fk N'Paros', N'inversor_num', N'Inversores', N'inversor_num', N'FK_v2_Paros_inversor';
    EXEC #vx053_fk N'Paros', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_Paros_equipo';
    EXEC #vx053_fk N'Paros', N'causa_sugerida_id', N'CausasParo', N'causa_id', N'FK_v2_Paros_causa_sug';
    EXEC #vx053_fk N'Paros', N'causa_id', N'CausasParo', N'causa_id', N'FK_v2_Paros_causa';
    EXEC #vx053_fk N'Paros', N'sesion_id', N'SesionesMarcha', N'sesion_id', N'FK_v2_Paros_sesion';
    EXEC #vx053_fk N'Paros', N'interrupcion_id', N'EventosRed', N'evento_red_id', N'FK_v2_Paros_interrupcion';
    EXEC #vx053_fk N'Paros', N'cambio_num', N'CambiosEstado', N'cambio_num', N'FK_v2_Paros_cambio';
    EXEC #vx053_fk N'SesionesMarcha', N'paro_id', N'Paros', N'paro_id', N'FK_v2_SesMar_paro';
    EXEC #vx053_fk N'CambiosEstado', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_CambEst_equipo';
    EXEC #vx053_fk N'CambiosEstado', N'inversor_num', N'Inversores', N'inversor_num', N'FK_v2_CambEst_inversor';
    EXEC #vx053_fk N'CambiosEstado', N'inversor2_num', N'Inversores', N'inversor_num', N'FK_v2_CambEst_inversor2';
    EXEC #vx053_fk N'CambiosEstado', N'caja_num', N'Cajas', N'caja_num', N'FK_v2_CambEst_caja';
    EXEC #vx053_fk N'CambiosEstado', N'causa_id', N'CausasParo', N'causa_id', N'FK_v2_CambEst_causa';
    EXEC #vx053_fk N'CambiosEstado', N'paro_id', N'Paros', N'paro_id', N'FK_v2_CambEst_paro';
    EXEC #vx053_fk N'CambiosEstado', N'advertencia_valor_id', N'Catalogos', N'catalogo_id', N'FK_v2_CambEst_advert';
    EXEC #vx053_fk N'CambiosEstado', N'movimiento_num', N'MovimientosEquipo', N'movimiento_num', N'FK_v2_CambEst_movimiento';
    EXEC #vx053_fk N'CambiosEstado', N'evento_id', N'Eventos', N'evento_id', N'FK_v2_CambEst_evento';
    EXEC #vx053_fk N'BloquesEstado', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_Bloques_equipo';
    EXEC #vx053_fk N'CiclosMotor', N'equipo_num', N'Equipos', N'equipo_num', N'FK_v2_Ciclos_equipo';
    EXEC #vx053_fk N'CiclosMotor', N'motor_id', N'Motores', N'motor_id', N'FK_v2_Ciclos_motor';
    -- Pendientes de la migracion de Mantenimiento: Paros.intervencion_num y CiclosMotor.intervencion_num -> v2.Intervenciones.

    -- ---------- Indices de BloquesEstado (filtrados, con PAGE, despues de cargar) ----------
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.BloquesEstado') AND name = N'IX_v2_Bloques_marca')
        CREATE NONCLUSTERED INDEX IX_v2_Bloques_marca ON v2.BloquesEstado (equipo_num, inicio) WHERE clase = 'R' AND marca = 1 WITH (DATA_COMPRESSION = PAGE);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.BloquesEstado') AND name = N'IX_v2_Bloques_sindato')
        CREATE NONCLUSTERED INDEX IX_v2_Bloques_sindato ON v2.BloquesEstado (equipo_num, inicio) WHERE clase = 'R' AND sin_dato = 1 WITH (DATA_COMPRESSION = PAGE);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.BloquesEstado') AND name = N'IX_v2_Bloques_ciclo')
        CREATE NONCLUSTERED INDEX IX_v2_Bloques_ciclo ON v2.BloquesEstado (equipo_num, ciclo) WHERE clase = 'T' WITH (DATA_COMPRESSION = PAGE);

    -- ---------- SEMILLA demo: avisos de lecturas sin identificar RESUELTOS (CERO doble conectado sin motor, con marcha en ambos inversores) ----------
    IF NOT EXISTS (SELECT 1 FROM v2.CambiosEstado WHERE tipo = N'LECT_SIN_IDENT')
    BEGIN
        -- Un renglon por inversor y tramo sin motor (historial con motor_id y equipo_id NULL), solo equipos de 2 funciones (CERO doble).
        -- La marca (SUM seg_marcha) se calcula aqui, en la agrupacion, y no dentro de un APPLY.
        SELECT tm.inversor_num AS inv, i.caja_num, h.desde AS hd, h.hasta AS hh, l.equipo_num, COUNT(*) AS vent,
               SUM(CAST(l.seg_marcha AS int)) AS marcha, MIN(l.instante) AS mi, MAX(l.instante) AS ma
        INTO #cand
        FROM dbo.TomaInversorHistorial h
        JOIN #mToma tm ON tm.toma_id = h.toma_id
        JOIN v2.Inversores i ON i.inversor_num = tm.inversor_num
        JOIN v2.LecturasInversor5min l ON l.inversor_num = tm.inversor_num AND l.instante >= h.desde AND l.instante < ISNULL(h.hasta, CAST('9999-12-31' AS datetime2(7)))
        WHERE h.motor_id IS NULL AND h.equipo_id IS NULL AND l.equipo_num IS NOT NULL
          AND l.equipo_num IN (SELECT a.equipo_num FROM v2.AsignacionesEquipo a WHERE a.sonda_id IS NOT NULL GROUP BY a.equipo_num HAVING COUNT(DISTINCT a.funcion_motor_id) > 1)
        GROUP BY tm.inversor_num, i.caja_num, h.desde, h.hasta, l.equipo_num;

        -- Pares: mismo equipo, misma caja y mismo tramo; inv1 < inv2
        SELECT a.caja_num, a.equipo_num, a.hd, a.hh, a.inv AS inv1, b.inv AS inv2, a.mi, a.ma, a.vent, a.marcha AS marcha1, b.marcha AS marcha2
        INTO #par
        FROM #cand a JOIN #cand b ON b.equipo_num = a.equipo_num AND b.caja_num = a.caja_num AND b.hd = a.hd AND b.hh = a.hh AND b.inv > a.inv;

        SELECT @banco = COUNT(*) FROM #par WHERE marcha1 = 0 AND marcha2 = 0;
        SELECT @mixtos = COUNT(*) FROM #par WHERE (marcha1 > 0 AND marcha2 = 0) OR (marcha1 = 0 AND marcha2 > 0);

        BEGIN TRAN;
        INSERT v2.CambiosEstado (equipo_num, inversor_num, inversor2_num, caja_num, tipo, detectado_en, ultima_lectura, prioridad, estado, detalle,
            cerrado_por, cerrado_en, registrado_en, desde, hasta, ventanas, resuelto_en, modo_detectado)
        SELECT p.equipo_num, p.inv1, p.inv2, p.caja_num, N'LECT_SIN_IDENT', CAST(p.mi AS datetime2(3)), CAST(p.ma AS datetime2(3)), N'ALTA', N'CERRADO',
               CONCAT(N'Semilla demo: lecturas de los inversores ', p.inv1, N' y ', p.inv2, N' sin sonda ni motor (corriente en ambos), re-atribuidas al equipo ',
                      p.equipo_num, N' cuando la sonda volvio.'),
               N'SISTEMA', CAST(p.hh AS datetime2(3)), CAST(p.hh AS datetime2(3)), CAST(p.mi AS datetime2(0)), CAST(p.ma AS datetime2(0)), p.vent,
               CAST(p.hh AS datetime2(0)), N'OPERACION'
        FROM #par p WHERE p.marcha1 > 0 AND p.marcha2 > 0
        ORDER BY p.mi, p.equipo_num;
        SET @sem = @@ROWCOUNT;
        COMMIT;

        DROP TABLE #par;
        DROP TABLE #cand;
    END;

    -- ---------- Verificacion final: origen = destino ----------
    SELECT @orig_camb = (SELECT COUNT(*) FROM dbo.CambiosEstado) + (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar);
    SELECT @sem = COUNT(*) FROM v2.CambiosEstado WHERE tipo = N'LECT_SIN_IDENT' AND detalle LIKE N'Semilla demo:%';

    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': origen=', x.v, N' destino=', x.n)
    FROM (VALUES
        (N'CausasParo',          (SELECT COUNT(*) FROM dbo.CausasParo), (SELECT COUNT(*) FROM v2.CausasParo)),
        (N'SesionesMarcha',      (SELECT COUNT(*) FROM dbo.SesionesMarcha), (SELECT COUNT(*) FROM v2.SesionesMarcha)),
        (N'SesionesMarcha seg+kwh', (SELECT CAST(SUM(CAST(seg_marcha AS bigint)) AS decimal(38,3)) + SUM(kwh) FROM dbo.SesionesMarcha),
                                    (SELECT CAST(SUM(CAST(seg_marcha AS bigint)) AS decimal(38,3)) + SUM(kwh) FROM v2.SesionesMarcha)),
        (N'Eventos inversor',    (SELECT COUNT(*) FROM dbo.EventosInversor), (SELECT COUNT(*) FROM v2.Eventos WHERE tipo <> N'POSTURA')),
        (N'Eventos postura',     (SELECT COUNT(*) FROM dbo.EventosPostura), (SELECT COUNT(*) FROM v2.Eventos WHERE tipo = N'POSTURA')),
        (N'EventosRed energia',  (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed), (SELECT COUNT(*) FROM v2.EventosRed WHERE tipo = N'ENERGIA')),
        (N'EventosRed tension',  (SELECT COUNT(*) FROM dbo.EventosTension), (SELECT COUNT(*) FROM v2.EventosRed WHERE tipo = N'TENSION')),
        (N'Paros',               (SELECT COUNT(*) FROM dbo.Paros), (SELECT COUNT(*) FROM v2.Paros)),
        (N'CambiosEstado (+ semilla)', @orig_camb + @sem, (SELECT COUNT(*) FROM v2.CambiosEstado)),
        (N'BloquesEstado R',     (SELECT COUNT(*) FROM dbo.EstadoRegistros), (SELECT COUNT(*) FROM v2.BloquesEstado WHERE clase = 'R')),
        (N'BloquesEstado R reg_enc', (SELECT SUM(CAST(reg_enc AS bigint)) FROM dbo.EstadoRegistros), (SELECT SUM(CAST(reg_enc AS bigint)) FROM v2.BloquesEstado WHERE clase = 'R')),
        (N'BloquesEstado T',     (SELECT COUNT(*) FROM dbo.EstadoTramos), (SELECT COUNT(*) FROM v2.BloquesEstado WHERE clase = 'T')),
        (N'BloquesEstado T registros', (SELECT SUM(CAST(registros AS bigint)) FROM dbo.EstadoTramos), (SELECT SUM(CAST(registros AS bigint)) FROM v2.BloquesEstado WHERE clase = 'T')),
        (N'CiclosMotor E',       (SELECT COUNT(*) FROM dbo.EstadoCiclos), (SELECT COUNT(*) FROM v2.CiclosMotor WHERE clase = 'E')),
        (N'CiclosMotor C',       (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor), (SELECT COUNT(*) FROM v2.CiclosMotor WHERE clase = 'C')),
        (N'CiclosMotor C horas', (SELECT SUM(horas_acumuladas) FROM dbo.ContadoresCicloMotor), (SELECT SUM(horas_acumuladas) FROM v2.CiclosMotor WHERE clase = 'C'))
    ) x(t, v, n) WHERE ISNULL(x.v, -1) <> ISNULL(x.n, -1);
    EXEC #vx053_chk 53100, N'conteos o sumas origen vs destino distintos';

    -- EstadoCalculo ya absorbida en Equipos.calculo: debe haber 0 diferencias
    SELECT @calc = COUNT(*)
    FROM dbo.EstadoCalculo c
    JOIN v2.MapaLlaves m ON m.entidad = N'Equipo' AND m.guid_viejo = c.equipo_id
    LEFT JOIN v2.Equipos e ON e.equipo_num = m.num_nuevo
    WHERE e.equipo_num IS NULL OR ISNULL(e.calculo_version, -1) <> ISNULL(c.version, -1)
       OR ISNULL(e.calculo_pendiente_desde, CAST('1900-01-01' AS datetime2(7))) <> ISNULL(c.pendiente_desde, CAST('1900-01-01' AS datetime2(7)))
       OR ISNULL(e.calculo_ultimo, CAST('1900-01-01' AS datetime2(7))) <> ISNULL(c.ultimo_registro, CAST('1900-01-01' AS datetime2(7)));

    SET @msg = CONCAT(N'V053 OK. v2: ', (SELECT COUNT(*) FROM v2.SesionesMarcha), N' sesiones, ', (SELECT COUNT(*) FROM v2.Eventos), N' eventos, ',
        (SELECT COUNT(*) FROM v2.EventosRed), N' eventos de red, ', (SELECT COUNT(*) FROM v2.Paros), N' paros, ', (SELECT COUNT(*) FROM v2.CausasParo), N' causas, ',
        (SELECT COUNT(*) FROM v2.CambiosEstado), N' en la Bandeja (semilla LECT_SIN_IDENT: ', @sem, N'; pares de banco sin marcha NO sembrados: ', @banco,
        N'; pares mixtos: ', @mixtos, N'), ', (SELECT COUNT(*) FROM v2.BloquesEstado), N' bloques, ', (SELECT COUNT(*) FROM v2.CiclosMotor),
        N' ciclos. EstadoCalculo vs Equipos.calculo: ', @calc, N' diferencias de 116.');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx053_fk;
DROP PROCEDURE #vx053_chk;
DROP TABLE #det;
DROP TABLE #mEq;
DROP TABLE #mSis;
DROP TABLE #mCaja;
DROP TABLE #mPlanta;
DROP TABLE #mSonda;
DROP TABLE #mMotor;
DROP TABLE #mToma;
DROP TABLE #mNodo;
GO
SET NOEXEC OFF;
GO
