SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_minado_revisar.sql  (F07 / S3 · V033, registro del minado)
-- Revisa las filas indexadas de @Mes ('AAAA-MM') con el catalogo ACTIVO de MinadoChequeo. Cada chequeo corre en su propio
-- BEGIN TRY / BEGIN CATCH: si uno falla se anota un error REVISION_FALLIDA (con el mensaje) y la revision sigue.
-- Cada chequeo anota UNA fila de MinadoError por fila mala (no un conteo), con el detalle concreto, y pone MinadoFila.Estado = 'ERROR'.
-- Los errores ABIERTOS de un chequeo que corrio bien y que ya no aparecen pasan a CORREGIDO (Accion AUTOMATICA si no la fijo una
-- accion); un error CANCELADO (aceptado) no se reabre. Una fila sin errores abiertos vuelve a OK (CORREGIDA si tuvo alguno corregido).
-- Las filas CANCELADA y ELIMINADA no se revisan. Re-ejecutable.
-- Los chequeos salen de los verificadores verificar_S3_bloque1b..5 y verificar_S3_agosto, convertidos de conteo a nivel de fila.
-- Horas en UTC. Devuelve (si @Silencioso = 0) un resumen por codigo.
-- [11/12/2026] Modo demo (dbo.fn_vx_modo_demo() = 1): cada linea se evalua solo hasta su corte de linea (dbo.fn_vx_corte_lineas): lo posterior no genera alarmas. Modo 0: sin cambios.
--   Una interrupcion (o un paro sin toma ni equipo) ABIERTA cuya linea (o toda la planta) aun no llega al fin del mes no es error: INTERRUPCION_FIN_INVALIDO, INTERRUPCION_SIN_RESOLVER y PARO_SIN_FIN la omiten.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_minado_revisar
    @Mes        CHAR(7),
    @Silencioso BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT OFF;   -- un chequeo que falla no debe tumbar la revision

    DECLARE @d DATE = TRY_CONVERT(DATE, @Mes + '-01', 23);
    IF @d IS NULL OR @Mes NOT LIKE '[0-9][0-9][0-9][0-9]-[01][0-9]'
        THROW 50433, N'El mes debe ser AAAA-MM (por ejemplo 2026-07).', 1;
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@d AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @d) AS DATETIME2(3)));
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @maxd DATETIME2(3) = '9999-12-31';
    -- Corte por linea (modo demo = 1; modo 0: '9999-12-31' y nada se omite). @corte_max = corte de la linea mas avanzada (para lo de alcance planta)
    CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();
    DECLARE @corte_max DATETIME2(0) = ISNULL((SELECT MAX(corte) FROM #corte), '0001-01-01');

    -- Filas a revisar: las del mes aun vivas
    CREATE TABLE #f (FilaId BIGINT NOT NULL PRIMARY KEY, Tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, Clave NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, FechaDato DATETIME2(3) NULL);
    INSERT #f (FilaId, Tabla, Clave, FechaDato)
    SELECT f.FilaId, f.Tabla, f.Clave, f.FechaDato
    FROM dbo.MinadoFila f JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId
    WHERE c.Mes = @Mes AND f.Estado IN ('OK', 'ERROR', 'CORREGIDA') AND f.Tabla <> N'(REVISION)';
    CREATE UNIQUE INDEX IX_f_tc ON #f (Tabla, Clave);

    -- Estado actual del origen (fecha propia actual de cada fila vigente)
    CREATE TABLE #cur (Tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, Clave NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, FechaDato DATETIME2(3) NULL, PRIMARY KEY (Tabla, Clave));
    INSERT #cur (Tabla, Clave, FechaDato)
    SELECT x.Tabla, x.Clave, x.FechaDato FROM dbo.fn_vx_minado_filas() x
    WHERE EXISTS (SELECT 1 FROM #f f WHERE f.Tabla = x.Tabla AND f.Clave = x.Clave);
    INSERT #cur (Tabla, Clave, FechaDato)
    SELECT f.Tabla, f.Clave, f.FechaDato FROM #f f
    WHERE f.Tabla = N'PaquetesAdquisicion'
      AND EXISTS (SELECT 1 FROM dbo.PaquetesAdquisicion p WHERE CONVERT(NVARCHAR(100), p.paquete_id) = f.Clave);

    CREATE TABLE #h (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL, FilaId BIGINT NOT NULL, Detalle NVARCHAR(400) COLLATE DATABASE_DEFAULT NOT NULL);
    CREATE TABLE #act (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
    CREATE TABLE #ok (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
    CREATE TABLE #fallo (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, Mensaje NVARCHAR(400) COLLATE DATABASE_DEFAULT NOT NULL);
    INSERT #act (Codigo) SELECT Codigo FROM dbo.MinadoChequeo WHERE Activo = 1 AND Codigo <> 'REVISION_FALLIDA';

    -- =====================================================================================================
    -- GENERALES
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'FECHA_NULA')
    BEGIN TRY
        INSERT #h SELECT 'FECHA_NULA', f.FilaId, LEFT(CONCAT(f.Tabla, N' ', f.Clave, N': la fecha propia del dato está vacía.'), 400)
        FROM #f f JOIN #cur c ON c.Tabla = f.Tabla AND c.Clave = f.Clave WHERE c.FechaDato IS NULL;
        INSERT #ok VALUES ('FECHA_NULA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('FECHA_NULA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'FECHA_FUERA_MES')
    BEGIN TRY
        INSERT #h SELECT 'FECHA_FUERA_MES', f.FilaId,
               LEFT(CONCAT(f.Tabla, N' ', f.Clave, N': fecha ', CONVERT(VARCHAR(19), c.FechaDato, 120), N' UTC fuera del mes ', @Mes,
                           N' (', CONVERT(VARCHAR(19), @ini, 120), N' a ', CONVERT(VARCHAR(19), @fin, 120), N' UTC).'), 400)
        FROM #f f JOIN #cur c ON c.Tabla = f.Tabla AND c.Clave = f.Clave
        WHERE c.FechaDato IS NOT NULL AND (c.FechaDato < @ini OR c.FechaDato >= @fin);
        INSERT #ok VALUES ('FECHA_FUERA_MES');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('FECHA_FUERA_MES', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'FILA_ORIGEN_DESAPARECIDA')
    BEGIN TRY
        INSERT #h SELECT 'FILA_ORIGEN_DESAPARECIDA', f.FilaId, LEFT(CONCAT(f.Tabla, N' ', f.Clave, N': la fila ya no existe en su tabla.'), 400)
        FROM #f f WHERE NOT EXISTS (SELECT 1 FROM #cur c WHERE c.Tabla = f.Tabla AND c.Clave = f.Clave);
        INSERT #ok VALUES ('FILA_ORIGEN_DESAPARECIDA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('FILA_ORIGEN_DESAPARECIDA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- SESIONES DE MARCHA (verificar_S3_bloque3/4/agosto: sesiones, huerfanas)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'SESION_FIN_INVALIDO')
    BEGIN TRY
        INSERT #h SELECT 'SESION_FIN_INVALIDO', f.FilaId,
               LEFT(CONCAT(N'Sesión ', s.sesion_id, N' de la toma ', s.toma_num, N' (', s.estado, N'): inicio ', CONVERT(VARCHAR(19), s.inicio, 120),
                           N' UTC, fin ', ISNULL(CONVERT(VARCHAR(19), s.fin, 120), N'vacío'), N'.'), 400)
        FROM #f f JOIN dbo.SesionesMarcha s ON f.Tabla = N'SesionesMarcha' AND f.Clave = CONVERT(NVARCHAR(100), s.sesion_id)
        WHERE s.fin < s.inicio OR (s.fin IS NULL AND s.estado <> 'ABIERTA');
        INSERT #ok VALUES ('SESION_FIN_INVALIDO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('SESION_FIN_INVALIDO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'SESION_SOLAPADA')
    BEGIN TRY
        INSERT #h SELECT 'SESION_SOLAPADA', f.FilaId,
               LEFT(CONCAT(N'Sesión ', a.sesion_id, N' (toma ', a.toma_num, N', inversor ', a.inversor_num, N', ', CONVERT(VARCHAR(19), a.inicio, 120), N' a ',
                           ISNULL(CONVERT(VARCHAR(19), a.fin, 120), N'abierta'), N' UTC) se solapa con la sesión ', b.sesion_id, N' (',
                           CONVERT(VARCHAR(19), b.inicio, 120), N' a ', ISNULL(CONVERT(VARCHAR(19), b.fin, 120), N'abierta'), N' UTC).'), 400)
        FROM dbo.SesionesMarcha a
        JOIN #f f ON f.Tabla = N'SesionesMarcha' AND f.Clave = CONVERT(NVARCHAR(100), a.sesion_id)
        JOIN dbo.SesionesMarcha b ON b.toma_num = a.toma_num AND b.inversor_num = a.inversor_num AND b.sesion_id <> a.sesion_id
             AND b.inicio < ISNULL(a.fin, @maxd) AND a.inicio < ISNULL(b.fin, @maxd) AND b.estado <> 'DESCARTADA'
        WHERE a.estado <> 'DESCARTADA';
        INSERT #ok VALUES ('SESION_SOLAPADA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('SESION_SOLAPADA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'SESION_HUERFANA_SIN_REATRIBUIR')
    BEGIN TRY
        INSERT #h SELECT 'SESION_HUERFANA_SIN_REATRIBUIR', f.FilaId,
               LEFT(CONCAT(N'Sesión ', s.sesion_id, N' de la toma ', s.toma_num, N', inversor ', s.inversor_num, N', ', CONVERT(VARCHAR(19), s.inicio, 120),
                           N' UTC: huérfana (equipo ', ISNULL(CAST(s.equipo_num AS VARCHAR(6)), N'sin equipo'), N') y sin resolver.'), 400)
        FROM #f f JOIN dbo.SesionesMarcha s ON f.Tabla = N'SesionesMarcha' AND f.Clave = CONVERT(NVARCHAR(100), s.sesion_id)
        WHERE s.estado = 'HUERFANA' AND s.resuelto_en IS NULL AND s.causa_id IS NULL;
        INSERT #ok VALUES ('SESION_HUERFANA_SIN_REATRIBUIR');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('SESION_HUERFANA_SIN_REATRIBUIR', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'AVISO_LECTURAS_SIN_IDENTIFICAR')
    BEGIN TRY
        INSERT #h SELECT 'AVISO_LECTURAS_SIN_IDENTIFICAR', f.FilaId,
               LEFT(CONCAT(N'Aviso ', a.aviso_id, N': inversor ', a.inversor_num, N' (toma ', a.toma_num, N'), ', a.ventanas, N' ventanas sin sonda del ',
                           CONVERT(VARCHAR(19), a.desde, 120), N' al ', CONVERT(VARCHAR(19), a.hasta, 120), N' UTC, sigue ACTIVO.'), 400)
        FROM #f f JOIN dbo.AvisosLecturasSinIdentificar a ON f.Tabla = N'AvisosLecturasSinIdentificar' AND f.Clave = CONVERT(NVARCHAR(100), a.aviso_id)
        WHERE a.estado = 'ACTIVO';
        INSERT #ok VALUES ('AVISO_LECTURAS_SIN_IDENTIFICAR');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('AVISO_LECTURAS_SIN_IDENTIFICAR', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- PAROS (verificar_S3_bloque4)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PARO_FIN_INVALIDO')
    BEGIN TRY
        INSERT #h SELECT 'PARO_FIN_INVALIDO', f.FilaId,
               LEFT(CONCAT(N'Paro ', p.paro_id, N' (', p.alcance, N'): inicio ', CONVERT(VARCHAR(19), p.inicio, 120), N' UTC, fin ',
                           CONVERT(VARCHAR(19), p.fin, 120), N' UTC anterior al inicio.'), 400)
        FROM #f f JOIN dbo.Paros p ON f.Tabla = N'Paros' AND f.Clave = CONVERT(NVARCHAR(100), p.paro_id)
        WHERE p.fin < p.inicio;
        INSERT #ok VALUES ('PARO_FIN_INVALIDO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PARO_FIN_INVALIDO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PARO_SIN_FIN')
    BEGIN TRY
        INSERT #h SELECT 'PARO_SIN_FIN', f.FilaId,
               LEFT(CONCAT(N'Paro ', p.paro_id, N' (', p.alcance, N', ', p.estado, N'): inicio ', CONVERT(VARCHAR(19), p.inicio, 120),
                           N' UTC sin fin; el mes terminó el ', CONVERT(VARCHAR(19), @fin, 120), N' UTC.'), 400)
        FROM #f f JOIN dbo.Paros p ON f.Tabla = N'Paros' AND f.Clave = CONVERT(NVARCHAR(100), p.paro_id)
        LEFT JOIN dbo.Tomas tm ON tm.toma_id = p.toma_id
        LEFT JOIN dbo.Equipos eq ON eq.equipo_id = p.equipo_id
        WHERE p.fin IS NULL AND p.inicio < DATEADD(DAY, -1, @fin)
          -- [09/12/2026] Es normal que siga abierto si el equipo/toma no volvio a marchar en el mes (sigue parado): solo es error si
          -- hay una sesion de marcha posterior al inicio del paro dentro del mes. Un paro sin toma ni equipo (linea, caja) conserva la regla anterior.
          AND (p.toma_id IS NULL AND p.equipo_id IS NULL
               AND NOT (dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = p.linea_id), @corte_max) < @fin)
               OR EXISTS (SELECT 1 FROM dbo.SesionesMarcha s
                          WHERE s.estado <> 'DESCARTADA' AND s.inicio > p.inicio AND s.inicio < @fin
                            AND ((tm.toma_num IS NOT NULL AND s.toma_num = tm.toma_num) OR (eq.equipo_num IS NOT NULL AND s.equipo_num = eq.equipo_num))));
        INSERT #ok VALUES ('PARO_SIN_FIN');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PARO_SIN_FIN', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PARO_SIN_CAUSA')
    BEGIN TRY
        INSERT #h SELECT 'PARO_SIN_CAUSA', f.FilaId,
               LEFT(CONCAT(N'Paro ', p.paro_id, N' (', p.alcance, N', ', CONVERT(VARCHAR(19), p.inicio, 120), N' UTC) CONFIRMADO sin causa; sugerida ',
                           ISNULL(CAST(p.causa_sugerida_id AS VARCHAR(6)), N'ninguna'), N'.'), 400)
        FROM #f f JOIN dbo.Paros p ON f.Tabla = N'Paros' AND f.Clave = CONVERT(NVARCHAR(100), p.paro_id)
        WHERE p.estado = 'CONFIRMADO' AND p.causa_id IS NULL;
        INSERT #ok VALUES ('PARO_SIN_CAUSA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PARO_SIN_CAUSA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PARO_DESCARTADO_SIN_NOTA')
    BEGIN TRY
        INSERT #h SELECT 'PARO_DESCARTADO_SIN_NOTA', f.FilaId,
               LEFT(CONCAT(N'Paro ', p.paro_id, N' (', CONVERT(VARCHAR(19), p.inicio, 120), N' UTC) DESCARTADO sin nota de descarte.'), 400)
        FROM #f f JOIN dbo.Paros p ON f.Tabla = N'Paros' AND f.Clave = CONVERT(NVARCHAR(100), p.paro_id)
        WHERE p.estado = 'DESCARTADO' AND (p.nota_descarte IS NULL OR LEN(LTRIM(RTRIM(p.nota_descarte))) = 0);
        INSERT #ok VALUES ('PARO_DESCARTADO_SIN_NOTA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PARO_DESCARTADO_SIN_NOTA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PARO_CLASIFICADO_ANTES_DEL_FIN')
    BEGIN TRY
        INSERT #h SELECT 'PARO_CLASIFICADO_ANTES_DEL_FIN', f.FilaId,
               LEFT(CONCAT(N'Paro ', p.paro_id, N': clasificado ', CONVERT(VARCHAR(19), p.clasificado_en, 120), N' UTC, antes de ',
                           CASE WHEN p.fin IS NULL THEN N'su inicio ' ELSE N'su fin ' END, CONVERT(VARCHAR(19), ISNULL(p.fin, p.inicio), 120), N' UTC.'), 400)
        FROM #f f JOIN dbo.Paros p ON f.Tabla = N'Paros' AND f.Clave = CONVERT(NVARCHAR(100), p.paro_id)
        WHERE p.clasificado_en IS NOT NULL AND p.clasificado_en < ISNULL(p.fin, p.inicio);
        INSERT #ok VALUES ('PARO_CLASIFICADO_ANTES_DEL_FIN');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PARO_CLASIFICADO_ANTES_DEL_FIN', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- INTERRUPCIONES Y BAJONES (verificar_S3_bloque4)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERRUPCION_FIN_INVALIDO')
    BEGIN TRY
        INSERT #h SELECT 'INTERRUPCION_FIN_INVALIDO', f.FilaId,
               LEFT(CONCAT(N'Interrupción ', i.interrupcion_id, N' (', i.clase, N'): inicio ', CONVERT(VARCHAR(19), i.inicio, 120), N' UTC, fin ',
                           ISNULL(CONVERT(VARCHAR(19), i.fin, 120), N'vacío'), N'.'), 400)
        FROM #f f JOIN dbo.InterrupcionesEnergiaRed i ON f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = CONVERT(NVARCHAR(100), i.interrupcion_id)
        WHERE i.fin < i.inicio
           OR (i.fin IS NULL AND NOT (dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = i.linea_id), @corte_max) < @fin));
        INSERT #ok VALUES ('INTERRUPCION_FIN_INVALIDO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERRUPCION_FIN_INVALIDO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERRUPCION_SIN_RESOLVER')
    BEGIN TRY
        INSERT #h SELECT 'INTERRUPCION_SIN_RESOLVER', f.FilaId,
               LEFT(CONCAT(N'Interrupción ', i.interrupcion_id, N' (', i.clase, N', ', CONVERT(VARCHAR(19), i.inicio, 120), N' UTC) sin resolver; causa ',
                           ISNULL(i.causa, N'vacía'), N'.'), 400)
        FROM #f f JOIN dbo.InterrupcionesEnergiaRed i ON f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = CONVERT(NVARCHAR(100), i.interrupcion_id)
        WHERE i.clase <> 'RED_LOCAL' AND i.resuelto_en IS NULL
          AND NOT (i.fin IS NULL AND dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = i.linea_id), @corte_max) < @fin);
        INSERT #ok VALUES ('INTERRUPCION_SIN_RESOLVER');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERRUPCION_SIN_RESOLVER', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'RED_LOCAL_SIN_CAUSA')
    BEGIN TRY
        INSERT #h SELECT 'RED_LOCAL_SIN_CAUSA', f.FilaId,
               LEFT(CONCAT(N'Interrupción RED_LOCAL ', i.interrupcion_id, N' (', CONVERT(VARCHAR(19), i.inicio, 120), N' UTC, ', i.alcance,
                           N'): causa ', ISNULL(CAST(i.causa_id AS VARCHAR(6)), N'vacía'), N', resuelta ',
                           ISNULL(CONVERT(VARCHAR(19), i.resuelto_en, 120), N'nunca'), N'.'), 400)
        FROM #f f JOIN dbo.InterrupcionesEnergiaRed i ON f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = CONVERT(NVARCHAR(100), i.interrupcion_id)
        WHERE i.clase = 'RED_LOCAL' AND (i.causa_id IS NULL OR i.resuelto_en IS NULL);
        INSERT #ok VALUES ('RED_LOCAL_SIN_CAUSA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('RED_LOCAL_SIN_CAUSA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERRUPCION_DURACION_INCOHERENTE')
    BEGIN TRY
        INSERT #h SELECT 'INTERRUPCION_DURACION_INCOHERENTE', f.FilaId,
               LEFT(CONCAT(N'Interrupción ', i.interrupcion_id, N': duración guardada ', CAST(i.duracion_min AS VARCHAR(20)), N' min, pero entre ',
                           CONVERT(VARCHAR(19), i.inicio, 120), N' y ', CONVERT(VARCHAR(19), i.fin, 120), N' UTC hay ',
                           DATEDIFF(MINUTE, i.inicio, i.fin), N' min.'), 400)
        FROM #f f JOIN dbo.InterrupcionesEnergiaRed i ON f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = CONVERT(NVARCHAR(100), i.interrupcion_id)
        WHERE i.fin IS NOT NULL AND i.duracion_min IS NOT NULL AND ABS(CAST(i.duracion_min AS DECIMAL(18, 2)) - DATEDIFF(MINUTE, i.inicio, i.fin)) > 1;
        INSERT #ok VALUES ('INTERRUPCION_DURACION_INCOHERENTE');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERRUPCION_DURACION_INCOHERENTE', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'BAJON_FIN_INVALIDO')
    BEGIN TRY
        INSERT #h SELECT 'BAJON_FIN_INVALIDO', f.FilaId,
               LEFT(CONCAT(N'Bajón ', e.evento_id, N' (', e.alcance, N'): inicio ', CONVERT(VARCHAR(19), e.inicio, 120), N' UTC, fin ',
                           ISNULL(CONVERT(VARCHAR(19), e.fin, 120), N'vacío'), N'.'), 400)
        FROM #f f JOIN dbo.EventosTension e ON f.Tabla = N'EventosTension' AND f.Clave = CONVERT(NVARCHAR(100), e.evento_id)
        WHERE e.fin IS NULL OR e.fin < e.inicio;
        INSERT #ok VALUES ('BAJON_FIN_INVALIDO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('BAJON_FIN_INVALIDO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'BAJON_SIN_RESOLVER')
    BEGIN TRY
        INSERT #h SELECT 'BAJON_SIN_RESOLVER', f.FilaId,
               LEFT(CONCAT(N'Bajón ', e.evento_id, N' (', e.alcance, N', ', CONVERT(VARCHAR(19), e.inicio, 120), N' UTC, bus DC mínimo ',
                           ISNULL(CAST(e.bus_dc_min_v AS VARCHAR(8)), N'?'), N' V) sin resolver.'), 400)
        FROM #f f JOIN dbo.EventosTension e ON f.Tabla = N'EventosTension' AND f.Clave = CONVERT(NVARCHAR(100), e.evento_id)
        WHERE e.resuelto_en IS NULL;
        INSERT #ok VALUES ('BAJON_SIN_RESOLVER');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('BAJON_SIN_RESOLVER', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- PRODUCCION: LOTES, TRAMOS, CALENDARIO (verificar_S3_bloque1b/2/5)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'LOTE_FECHAS_INVERTIDAS')
    BEGIN TRY
        INSERT #h SELECT 'LOTE_FECHAS_INVERTIDAS', f.FilaId,
               LEFT(CONCAT(N'Lote ', l.codigo, N' (', l.lote_id, N'): real ', ISNULL(CONVERT(VARCHAR(19), l.inicio_real, 120), N'-'), N' a ',
                           ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), N'-'), N'; vigente ', ISNULL(CONVERT(VARCHAR(19), l.inicio_vigente, 120), N'-'), N' a ',
                           ISNULL(CONVERT(VARCHAR(19), l.fin_vigente, 120), N'-'), N'; programada ', CONVERT(VARCHAR(19), l.inicio_prog, 120), N' a ',
                           CONVERT(VARCHAR(19), l.fin_prog, 120), N' UTC.'), 400)
        FROM #f f JOIN dbo.ProduccionLotes l ON f.Tabla = N'ProduccionLotes' AND f.Clave = CONVERT(NVARCHAR(100), l.lote_id)
        WHERE l.fin_real < l.inicio_real OR l.fin_vigente < l.inicio_vigente OR l.fin_prog < l.inicio_prog;
        INSERT #ok VALUES ('LOTE_FECHAS_INVERTIDAS');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('LOTE_FECHAS_INVERTIDAS', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'LOTE_SIN_CIERRE')
    BEGIN TRY
        INSERT #h SELECT 'LOTE_SIN_CIERRE', f.FilaId,
               LEFT(CONCAT(N'Lote ', l.codigo, N' (', l.lote_id, N') TERMINADO: fin real ', ISNULL(CONVERT(VARCHAR(19), l.fin_real, 120), N'vacío'),
                           N', cierre ', CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id) THEN N'presente' ELSE N'ausente' END, N'.'), 400)
        FROM #f f JOIN dbo.ProduccionLotes l ON f.Tabla = N'ProduccionLotes' AND f.Clave = CONVERT(NVARCHAR(100), l.lote_id)
        WHERE l.estado = 'TERMINADO'
          AND (l.fin_real IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = l.lote_id));
        INSERT #ok VALUES ('LOTE_SIN_CIERRE');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('LOTE_SIN_CIERRE', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'LOTE_VENCIDO_SIN_CERRAR')
    BEGIN TRY
        INSERT #h SELECT 'LOTE_VENCIDO_SIN_CERRAR', f.FilaId,
               LEFT(CONCAT(N'Lote ', l.codigo, N' (', l.lote_id, N') sigue PROGRAMADO; su fin ', CONVERT(VARCHAR(19), ISNULL(l.fin_vigente, l.fin_prog), 120),
                           N' UTC es anterior al fin del mes (', CONVERT(VARCHAR(19), @fin, 120), N' UTC).'), 400)
        FROM #f f JOIN dbo.ProduccionLotes l ON f.Tabla = N'ProduccionLotes' AND f.Clave = CONVERT(NVARCHAR(100), l.lote_id)
        WHERE l.estado = 'PROGRAMADO' AND ISNULL(l.fin_vigente, l.fin_prog) < @fin;
        INSERT #ok VALUES ('LOTE_VENCIDO_SIN_CERRAR');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('LOTE_VENCIDO_SIN_CERRAR', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'TRAMO_FECHAS_INVERTIDAS')
    BEGIN TRY
        INSERT #h SELECT 'TRAMO_FECHAS_INVERTIDAS', f.FilaId,
               LEFT(CONCAT(N'Tramo ', t.tramo_id, N' (lote ', t.lote_id, N', línea ', t.linea, N'): inicio ', ISNULL(CONVERT(VARCHAR(19), t.inicio_real, 120), N'vacío'),
                           N', fin ', ISNULL(CONVERT(VARCHAR(19), t.fin_real, 120), N'vacío'), N' UTC, cierre ', ISNULL(t.cierre_tipo, N'ninguno'), N'.'), 400)
        FROM #f f JOIN dbo.ProduccionTramos t ON f.Tabla = N'ProduccionTramos' AND f.Clave = CONVERT(NVARCHAR(100), t.tramo_id)
        WHERE t.fin_real < t.inicio_real OR (t.cierre_tipo IS NOT NULL AND t.fin_real IS NULL);
        INSERT #ok VALUES ('TRAMO_FECHAS_INVERTIDAS');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('TRAMO_FECHAS_INVERTIDAS', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'TRAMO_SIN_CIERRE')
    BEGIN TRY
        INSERT #h SELECT 'TRAMO_SIN_CIERRE', f.FilaId,
               LEFT(CONCAT(N'Tramo ', t.tramo_id, N' (lote ', t.lote_id, N', línea ', t.linea, N'): inicio ', CONVERT(VARCHAR(19), t.inicio_real, 120),
                           N' UTC sin fin real.'), 400)
        FROM #f f JOIN dbo.ProduccionTramos t ON f.Tabla = N'ProduccionTramos' AND f.Clave = CONVERT(NVARCHAR(100), t.tramo_id)
        JOIN dbo.ProduccionLotes lx ON lx.lote_id = t.lote_id
        WHERE t.fin_real IS NULL AND t.inicio_real < DATEADD(DAY, -1, @fin)
          AND NOT (lx.estado IN ('EN_PROCESO', 'DETENIDO') AND COALESCE(lx.fin_vigente, lx.fin_prog) >= DATEADD(DAY, -1, @fin));   -- lote en curso al fin del mes (EN TRANSICION): no es error
        INSERT #ok VALUES ('TRAMO_SIN_CIERRE');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('TRAMO_SIN_CIERRE', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'TRAMO_SOLAPADO')
    BEGIN TRY
        INSERT #h SELECT 'TRAMO_SOLAPADO', f.FilaId,
               LEFT(CONCAT(N'Tramo ', a.tramo_id, N' (línea ', a.linea, N', ', CONVERT(VARCHAR(19), a.inicio_real, 120), N' a ',
                           ISNULL(CONVERT(VARCHAR(19), a.fin_real, 120), N'abierto'), N' UTC) se solapa con el tramo ', b.tramo_id, N' (',
                           CONVERT(VARCHAR(19), b.inicio_real, 120), N' a ', ISNULL(CONVERT(VARCHAR(19), b.fin_real, 120), N'abierto'), N' UTC).'), 400)
        FROM dbo.ProduccionTramos a
        JOIN #f f ON f.Tabla = N'ProduccionTramos' AND f.Clave = CONVERT(NVARCHAR(100), a.tramo_id)
        JOIN dbo.ProduccionTramos b ON b.linea = a.linea AND b.tramo_id <> a.tramo_id AND b.inicio_real IS NOT NULL
             AND b.inicio_real < ISNULL(a.fin_real, @maxd) AND a.inicio_real < ISNULL(b.fin_real, @maxd)
        WHERE a.inicio_real IS NOT NULL;
        INSERT #ok VALUES ('TRAMO_SOLAPADO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('TRAMO_SOLAPADO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'CALENDARIO_FECHAS_INVERTIDAS')
    BEGIN TRY
        INSERT #h SELECT 'CALENDARIO_FECHAS_INVERTIDAS', f.FilaId,
               LEFT(CONCAT(N'Periodo ', c.cal_id, N' (', c.estado, N'): desde ', CONVERT(VARCHAR(19), c.desde, 120), N' UTC, hasta ',
                           CONVERT(VARCHAR(19), c.hasta, 120), N' UTC no es posterior.'), 400)
        FROM #f f JOIN dbo.CalendarioLineas c ON f.Tabla = N'CalendarioLineas' AND f.Clave = CONVERT(NVARCHAR(100), c.cal_id)
        WHERE c.hasta IS NOT NULL AND c.hasta <= c.desde;
        INSERT #ok VALUES ('CALENDARIO_FECHAS_INVERTIDAS');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('CALENDARIO_FECHAS_INVERTIDAS', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'CALENDARIO_SOLAPADO')
    BEGIN TRY
        INSERT #h SELECT 'CALENDARIO_SOLAPADO', f.FilaId,
               LEFT(CONCAT(N'Periodo ', a.cal_id, N' (', a.estado, N', ', CONVERT(VARCHAR(19), a.desde, 120), N' a ', ISNULL(CONVERT(VARCHAR(19), a.hasta, 120), N'sin fin'),
                           N' UTC) se solapa con el periodo ', b.cal_id, N' (', b.estado, N', ', CONVERT(VARCHAR(19), b.desde, 120), N' a ',
                           ISNULL(CONVERT(VARCHAR(19), b.hasta, 120), N'sin fin'), N' UTC) de la misma línea.'), 400)
        FROM dbo.CalendarioLineas a
        JOIN #f f ON f.Tabla = N'CalendarioLineas' AND f.Clave = CONVERT(NVARCHAR(100), a.cal_id)
        JOIN dbo.CalendarioLineas b ON b.linea_id = a.linea_id AND b.cal_id <> a.cal_id
             AND b.desde < ISNULL(a.hasta, @maxd) AND a.desde < ISNULL(b.hasta, @maxd);
        INSERT #ok VALUES ('CALENDARIO_SOLAPADO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('CALENDARIO_SOLAPADO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- MANTENIMIENTO Y PROGRAMA (verificar_S3_bloque5)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERVENCION_FECHAS_INVERTIDAS')
    BEGIN TRY
        INSERT #h SELECT 'INTERVENCION_FECHAS_INVERTIDAS', f.FilaId,
               LEFT(CONCAT(N'Orden ', ISNULL(m.numero_sap, CONVERT(NVARCHAR(40), m.intervencion_id)), N' (', m.clase, N'): inicio ', CONVERT(VARCHAR(19), m.fecha_inicio, 120),
                           N', fin ', ISNULL(CONVERT(VARCHAR(19), m.fecha_fin, 120), N'-'), N', retirado ', ISNULL(CONVERT(VARCHAR(19), m.retirado_en, 120), N'-'),
                           N', regreso ', ISNULL(CONVERT(VARCHAR(19), m.regreso_en, 120), N'-'), N' UTC.'), 400)
        FROM #f f JOIN dbo.IntervencionesMantenimiento m ON f.Tabla = N'IntervencionesMantenimiento' AND f.Clave = CONVERT(NVARCHAR(100), m.intervencion_id)
        WHERE m.fecha_fin < m.fecha_inicio OR m.regreso_en < m.retirado_en;
        INSERT #ok VALUES ('INTERVENCION_FECHAS_INVERTIDAS');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERVENCION_FECHAS_INVERTIDAS', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERVENCION_CERRADA_SIN_FIN')
    BEGIN TRY
        INSERT #h SELECT 'INTERVENCION_CERRADA_SIN_FIN', f.FilaId,
               LEFT(CONCAT(N'Orden ', ISNULL(m.numero_sap, CONVERT(NVARCHAR(40), m.intervencion_id)), N' CERRADA con inicio ', CONVERT(VARCHAR(19), m.fecha_inicio, 120),
                           N' UTC y sin fecha de fin.'), 400)
        FROM #f f JOIN dbo.IntervencionesMantenimiento m ON f.Tabla = N'IntervencionesMantenimiento' AND f.Clave = CONVERT(NVARCHAR(100), m.intervencion_id)
        WHERE m.estado = 'CERRADA' AND m.fecha_fin IS NULL;
        INSERT #ok VALUES ('INTERVENCION_CERRADA_SIN_FIN');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERVENCION_CERRADA_SIN_FIN', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'INTERVENCION_CORRECTIVA_SIN_CAUSA')
    BEGIN TRY
        INSERT #h SELECT 'INTERVENCION_CORRECTIVA_SIN_CAUSA', f.FilaId,
               LEFT(CONCAT(N'Orden correctiva ', ISNULL(m.numero_sap, CONVERT(NVARCHAR(40), m.intervencion_id)), N' (', CONVERT(VARCHAR(19), m.fecha_inicio, 120),
                           N' UTC, estado ', m.estado, N') sin causa.'), 400)
        FROM #f f JOIN dbo.IntervencionesMantenimiento m ON f.Tabla = N'IntervencionesMantenimiento' AND f.Clave = CONVERT(NVARCHAR(100), m.intervencion_id)
        WHERE m.clase = 'CORRECTIVO' AND m.causa_id IS NULL;
        INSERT #ok VALUES ('INTERVENCION_CORRECTIVA_SIN_CAUSA');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('INTERVENCION_CORRECTIVA_SIN_CAUSA', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'PROGRAMA_SIN_CONFIRMAR')
    BEGIN TRY
        INSERT #h SELECT 'PROGRAMA_SIN_CONFIRMAR', f.FilaId,
               LEFT(CONCAT(N'Programa ', p.programa_id, N' del mes ', CONVERT(VARCHAR(10), p.mes, 23), N' en estado ', p.estado, N' (no CONFIRMADO).'), 400)
        FROM #f f JOIN dbo.ProgramasMensuales p ON f.Tabla = N'ProgramasMensuales' AND f.Clave = CONVERT(NVARCHAR(100), p.programa_id)
        WHERE p.estado <> 'CONFIRMADO';
        INSERT #ok VALUES ('PROGRAMA_SIN_CONFIRMAR');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('PROGRAMA_SIN_CONFIRMAR', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'EVENTO_FALLA_SIN_CODIGO')
    BEGIN TRY
        INSERT #h SELECT 'EVENTO_FALLA_SIN_CODIGO', f.FilaId,
               LEFT(CONCAT(N'Evento FALLA ', e.evento_id, N' de la toma ', e.toma_num, N' (', CONVERT(VARCHAR(19), e.instante, 120), N' UTC) sin código de falla.'), 400)
        FROM #f f JOIN dbo.EventosInversor e ON f.Tabla = N'EventosInversor' AND f.Clave = CONVERT(NVARCHAR(100), e.evento_id)
        WHERE e.tipo = 'FALLA' AND e.codigo_falla_id IS NULL;
        INSERT #ok VALUES ('EVENTO_FALLA_SIN_CODIGO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('EVENTO_FALLA_SIN_CODIGO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- CAPTURA (verificar_S3_bloque3)
    -- =====================================================================================================
    IF EXISTS (SELECT 1 FROM #act WHERE Codigo = 'LOTE_CAPTURA_SIN_REGISTRO')
    BEGIN TRY
        INSERT #h SELECT 'LOTE_CAPTURA_SIN_REGISTRO', f.FilaId,
               LEFT(CONCAT(N'Lote de captura ', p.packet_id, N' (', CONVERT(VARCHAR(19), f.FechaDato, 120), N' UTC): estado ', p.estado, N', ',
                           ISNULL(CAST(p.num_registros AS VARCHAR(12)), N'?'), N' registros, registro original ',
                           CASE WHEN EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o WHERE o.paquete_id = p.paquete_id) THEN N'presente' ELSE N'ausente' END, N'.'), 400)
        FROM #f f JOIN dbo.PaquetesAdquisicion p ON f.Tabla = N'PaquetesAdquisicion' AND f.Clave = CONVERT(NVARCHAR(100), p.paquete_id)
        WHERE p.estado <> 'PROCESADO' OR ISNULL(p.num_registros, 0) <= 0
           OR NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o WHERE o.paquete_id = p.paquete_id);
        INSERT #ok VALUES ('LOTE_CAPTURA_SIN_REGISTRO');
    END TRY
    BEGIN CATCH
        INSERT #fallo VALUES ('LOTE_CAPTURA_SIN_REGISTRO', LEFT(ERROR_MESSAGE(), 400));
    END CATCH

    -- =====================================================================================================
    -- REGISTRO DE RESULTADOS
    -- =====================================================================================================
    -- Revision fallida: una pseudo-fila por chequeo (Tabla '(REVISION)') en la ultima corrida del mes
    IF EXISTS (SELECT 1 FROM #fallo)
    BEGIN TRY
        DECLARE @cid INT = (SELECT TOP (1) CorridaId FROM dbo.MinadoCorrida WHERE Mes = @Mes ORDER BY CorridaId DESC);
        IF @cid IS NULL
        BEGIN
            INSERT dbo.MinadoCorrida (Bloque, Mes, Guion, Fin, Estado, Nota)
            VALUES (N'REVISION', @Mes, NULL, SYSUTCDATETIME(), 'COMPLETA', N'Corrida creada por la revisión.');
            SET @cid = SCOPE_IDENTITY();
        END
        INSERT dbo.MinadoFila (CorridaId, Tabla, Clave, NumFila, FechaDato, Estado)
        SELECT @cid, N'(REVISION)', CONCAT(@Mes, N'|', x.Codigo), 1, @ini, 'ERROR'
        FROM #fallo x
        WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoFila f WHERE f.Tabla = N'(REVISION)' AND f.Clave = CONCAT(@Mes, N'|', x.Codigo));
        INSERT #h (Codigo, FilaId, Detalle)
        SELECT 'REVISION_FALLIDA', f.FilaId, LEFT(CONCAT(N'El chequeo ', x.Codigo, N' no pudo correr: ', x.Mensaje), 400)
        FROM #fallo x JOIN dbo.MinadoFila f ON f.Tabla = N'(REVISION)' AND f.Clave = CONCAT(@Mes, N'|', x.Codigo);
    END TRY
    BEGIN CATCH
        PRINT CONCAT(N'No se pudo anotar REVISION_FALLIDA: ', ERROR_MESSAGE());
    END CATCH

    -- Un hallazgo por (codigo, fila)
    SELECT Codigo, FilaId, MIN(Detalle) AS Detalle INTO #hd FROM #h GROUP BY Codigo, FilaId;
    DECLARE @nuevos TABLE (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT);
    DECLARE @corr TABLE (Codigo VARCHAR(40) COLLATE DATABASE_DEFAULT);

    -- Errores nuevos (no se reabre un error CANCELADO: ya fue aceptado)
    INSERT dbo.MinadoError (FilaId, Codigo, Detalle, Estado, Creado)
    OUTPUT inserted.Codigo INTO @nuevos
    SELECT h.FilaId, h.Codigo, h.Detalle, 'ABIERTO', @ahora
    FROM #hd h
    WHERE NOT EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = h.FilaId AND e.Codigo = h.Codigo AND e.Estado IN ('ABIERTO', 'CANCELADO'));

    -- Detalle al dia en los que siguen abiertos
    UPDATE e SET Detalle = h.Detalle
    FROM dbo.MinadoError e JOIN #hd h ON h.FilaId = e.FilaId AND h.Codigo = e.Codigo
    WHERE e.Estado = 'ABIERTO' AND e.Detalle <> h.Detalle;

    -- Corregidos: abiertos de un chequeo que corrio bien y que ya no aparecen
    UPDATE e SET Estado = 'CORREGIDO', Resuelto = @ahora, Accion = ISNULL(e.Accion, 'AUTOMATICA'), Usuario = ISNULL(e.Usuario, N'sistema')
    OUTPUT inserted.Codigo INTO @corr
    FROM dbo.MinadoError e
    JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
    JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId AND c.Mes = @Mes
    WHERE e.Estado = 'ABIERTO'
      AND ((f.Tabla <> N'(REVISION)' AND e.Codigo IN (SELECT Codigo FROM #ok))
        OR (f.Tabla = N'(REVISION)' AND e.Codigo = 'REVISION_FALLIDA'))
      AND NOT EXISTS (SELECT 1 FROM #hd h WHERE h.FilaId = e.FilaId AND h.Codigo = e.Codigo);

    -- Estado de cada fila
    UPDATE f SET Estado = 'ERROR'
    FROM dbo.MinadoFila f JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId AND c.Mes = @Mes
    WHERE f.Estado IN ('OK', 'CORREGIDA') AND EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = f.FilaId AND e.Estado = 'ABIERTO');
    UPDATE f SET Estado = CASE WHEN EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = f.FilaId AND e.Estado = 'CORREGIDO') THEN 'CORREGIDA' ELSE 'OK' END
    FROM dbo.MinadoFila f JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId AND c.Mes = @Mes
    WHERE f.Estado = 'ERROR' AND NOT EXISTS (SELECT 1 FROM dbo.MinadoError e WHERE e.FilaId = f.FilaId AND e.Estado = 'ABIERTO');

    IF @Silencioso = 0
        SELECT k.Codigo, k.Tabla, k.Descripcion,
               CASE WHEN fa.Codigo IS NOT NULL THEN 'FALLO' WHEN k.Codigo = 'REVISION_FALLIDA' THEN 'AUTOMATICO'
                    WHEN a.Codigo IS NULL THEN 'INACTIVO' ELSE 'CORRIO' END AS Chequeo,
               ISNULL(de.n, 0) AS Detectadas, ISNULL(nu.n, 0) AS Nuevos, ISNULL(co.n, 0) AS Corregidos, ISNULL(ab.n, 0) AS Abiertos, k.AccionSugerida
        FROM dbo.MinadoChequeo k
        LEFT JOIN #act a ON a.Codigo = k.Codigo
        LEFT JOIN #fallo fa ON fa.Codigo = k.Codigo
        LEFT JOIN (SELECT Codigo, COUNT(*) n FROM #hd GROUP BY Codigo) de ON de.Codigo = k.Codigo
        LEFT JOIN (SELECT Codigo, COUNT(*) n FROM @nuevos GROUP BY Codigo) nu ON nu.Codigo = k.Codigo
        LEFT JOIN (SELECT Codigo, COUNT(*) n FROM @corr GROUP BY Codigo) co ON co.Codigo = k.Codigo
        LEFT JOIN (SELECT e.Codigo, COUNT(*) n FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
                   JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId AND c.Mes = @Mes
                   WHERE e.Estado = 'ABIERTO' GROUP BY e.Codigo) ab ON ab.Codigo = k.Codigo
        ORDER BY k.Codigo;
END
GO
