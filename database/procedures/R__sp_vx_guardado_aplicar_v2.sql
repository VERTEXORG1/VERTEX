SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_guardado_aplicar_v2.sql   (F07, guardado configurable)
-- ESCRITA, SIN APLICAR. Integra los parametros de guardado con la retencion actual. NO borra nada por si solo:
-- @simular = 1 (por defecto) solo devuelve que borraria; hay que llamarla con @simular = 0 a proposito (tarea programada o admin).
--
-- PARAMETROS (dbo.ConfiguracionSistema; V077 los siembra; si faltan se usan estos valores):
--   CRUDO_DIAS       14       dias que se guarda el JSON crudo (dbo.RegistrosOriginales y dbo.PaquetesAdquisicion). Si no existe,
--                             se lee el CRUDO_RETENCION_DIAS de V019/V048.
--   DETALLE_CORTES   '15,FIN' dias del mes (1..28 o FIN) en que se cierra un trozo del detalle de 5 min para archivarlo.
--                             '15,FIN' = trozos 1-15 y 16-fin; '10,20,FIN' = tres trozos. FIN es obligatorio. Se normaliza por orden.
--   DETALLE_MESES    3        meses COMPLETOS de detalle de 5 min que quedan en la base ademas del mes en curso.
--                             Hoy 12/12 con 3: se conserva de septiembre en adelante; lo anterior es candidato.
--
-- RESULTADOS
--   1) Crudo: fila unica con corte (UTC), filas candidatas en RegistrosOriginales y PaquetesAdquisicion.
--   2) Detalle: una fila por (mes, trozo): desde, hasta_excl, cerrado, filas_ancha (LecturasInversor5min), filas_nodo
--      (LecturasNodo5min), mes_archivado (CompilacionesMensuales.estado = ARCHIVADO), resumen_ok (todo dia con detalle tiene
--      su fila en ResumenDiarioEquipo y en ResumenDiarioCaja) y accion:
--        EN_CURSO      el trozo no ha cerrado;  CERRADO       cerrado, aun dentro de DETALLE_MESES (listo para archivar);
--        ESPERAR_ARCHIVO  mas viejo que DETALLE_MESES pero el mes no esta ARCHIVADO (no se borra);
--        ESPERAR_RESUMEN  mas viejo y archivado pero falta resumen diario (no se borra);
--        BORRAR        mas viejo, archivado y con resumen: el mes entero se purga con dbo.sp_vx_purga_ejecutar @forzar = 1.
--      (sp_vx_purga_ejecutar hace ademas sus propias verificaciones de archivo, filas y copias con huella; si el mes no las
--      cumple lo omite y lo informa.)
-- @simular = 0: borra el crudo vencido por lotes (RegistrosOriginales y luego los PaquetesAdquisicion sin registros) y llama a
--   sp_vx_purga_ejecutar @mes = <mes>, @forzar = 1 solo para los meses cuyos trozos estan TODOS en BORRAR.
-- Errores: 50780 DETALLE_CORTES invalido; 50781 DETALLE_MESES o CRUDO_DIAS fuera de rango; 50782 lote invalido.
-- Pendiente: auditar el borrado de crudo (hoy solo audita la purga del detalle, dentro de sp_vx_purga_ejecutar).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_guardado_aplicar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_guardado_aplicar_v2
    @simular    bit = 1,
    @hoy        date = NULL,
    @lote_filas int = 20000
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @simular = ISNULL(@simular, 1);
    IF @lote_filas IS NULL OR @lote_filas < 1000 OR @lote_filas > 200000 THROW 50782, N'El lote debe ser de 1000 a 200000 filas.', 1;
    IF @hoy IS NULL SET @hoy = CAST(SYSUTCDATETIME() AS date);

    DECLARE @crudo_dias int = TRY_CAST(NULLIF(dbo.fn_vx_parametro('CRUDO_DIAS', 'GLOBAL', NULL, NULL), N'') AS int);
    IF @crudo_dias IS NULL SET @crudo_dias = TRY_CAST(NULLIF(dbo.fn_vx_parametro('CRUDO_RETENCION_DIAS', 'GLOBAL', NULL, NULL), N'') AS int);
    IF @crudo_dias IS NULL SET @crudo_dias = 14;
    DECLARE @meses int = TRY_CAST(NULLIF(dbo.fn_vx_parametro('DETALLE_MESES', 'GLOBAL', NULL, NULL), N'') AS int);
    IF @meses IS NULL SET @meses = 3;
    DECLARE @cortes nvarchar(100) = NULLIF(dbo.fn_vx_parametro('DETALLE_CORTES', 'GLOBAL', NULL, NULL), N'');
    IF @cortes IS NULL SET @cortes = N'15,FIN';
    IF @crudo_dias < 1 OR @crudo_dias > 3650 OR @meses < 1 OR @meses > 120 THROW 50781, N'CRUDO_DIAS (1..3650) o DETALLE_MESES (1..120) fuera de rango.', 1;

    -- ---------- Cortes: dia final de cada trozo (FIN = 32) ----------
    DECLARE @c TABLE (dia_fin int NOT NULL PRIMARY KEY);
    INSERT INTO @c (dia_fin)
    SELECT DISTINCT CASE WHEN UPPER(LTRIM(RTRIM(value))) = N'FIN' THEN 32 ELSE TRY_CAST(LTRIM(RTRIM(value)) AS int) END
    FROM STRING_SPLIT(@cortes, N',') WHERE LTRIM(RTRIM(value)) <> N'';
    IF EXISTS (SELECT 1 FROM STRING_SPLIT(@cortes, N',') s WHERE LTRIM(RTRIM(s.value)) <> N''
               AND UPPER(LTRIM(RTRIM(s.value))) <> N'FIN' AND (TRY_CAST(LTRIM(RTRIM(s.value)) AS int) IS NULL OR TRY_CAST(LTRIM(RTRIM(s.value)) AS int) NOT BETWEEN 1 AND 28))
       OR NOT EXISTS (SELECT 1 FROM @c WHERE dia_fin = 32)
        THROW 50780, N'DETALLE_CORTES invalido: use dias 1..28 separados por coma y termine en FIN (ej. 15,FIN).', 1;
    DECLARE @t0 TABLE (ord int NOT NULL PRIMARY KEY, dia_ini int NOT NULL, dia_fin int NOT NULL);
    INSERT INTO @t0 (ord, dia_ini, dia_fin)
    SELECT ROW_NUMBER() OVER (ORDER BY dia_fin), ISNULL(LAG(dia_fin) OVER (ORDER BY dia_fin), 0) + 1, dia_fin FROM @c;

    -- ---------- Meses y trozos ----------
    DECLARE @m0 date = (SELECT DATEFROMPARTS(YEAR(MIN(instante)), MONTH(MIN(instante)), 1) FROM dbo.LecturasInversor5min);
    DECLARE @mes_actual date = DATEFROMPARTS(YEAR(@hoy), MONTH(@hoy), 1);
    DECLARE @limite date = DATEADD(MONTH, -@meses, @mes_actual);     -- los meses anteriores a este son candidatos
    DECLARE @r TABLE (mes date NOT NULL, trozo int NOT NULL, desde date NOT NULL, hasta_excl date NOT NULL, cerrado bit NOT NULL,
                      filas_ancha bigint NULL, filas_nodo bigint NULL, mes_archivado bit NOT NULL, resumen_ok bit NULL, accion varchar(16) NULL,
                      PRIMARY KEY (mes, trozo));
    IF @m0 IS NOT NULL
    BEGIN
        INSERT INTO @r (mes, trozo, desde, hasta_excl, cerrado, mes_archivado)
        SELECT m.mes, t.ord,
               DATEADD(DAY, t.dia_ini - 1, m.mes),
               CASE WHEN t.dia_fin = 32 THEN DATEADD(MONTH, 1, m.mes) ELSE DATEADD(DAY, t.dia_fin, m.mes) END,
               CASE WHEN (CASE WHEN t.dia_fin = 32 THEN DATEADD(MONTH, 1, m.mes) ELSE DATEADD(DAY, t.dia_fin, m.mes) END) <= @hoy THEN 1 ELSE 0 END,
               CASE WHEN EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales k WHERE k.mes = m.mes AND k.estado = 'ARCHIVADO') THEN 1 ELSE 0 END
        FROM (SELECT TOP (DATEDIFF(MONTH, @m0, @mes_actual) + 1) DATEADD(MONTH, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @m0) AS mes
              FROM sys.all_columns) m
        CROSS JOIN @t0 t
        WHERE DATEADD(DAY, t.dia_ini - 1, m.mes) < DATEADD(MONTH, 1, m.mes);

        UPDATE r SET
            filas_ancha = (SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min x WHERE x.instante >= r.desde AND x.instante < r.hasta_excl),
            filas_nodo  = (SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min x WHERE x.instante >= r.desde AND x.instante < r.hasta_excl)
        FROM @r r;
        DELETE FROM @r WHERE ISNULL(filas_ancha, 0) = 0 AND ISNULL(filas_nodo, 0) = 0;

        -- resumen_ok solo donde puede haber borrado (mas viejo que el limite y archivado): cuenta (dia, equipo) y (dia, caja) distintos
        UPDATE r SET resumen_ok = CASE
            WHEN (SELECT COUNT(*) FROM (SELECT DISTINCT CAST(x.instante AS date) AS f, x.equipo_num AS e FROM dbo.LecturasInversor5min x
                                         WHERE x.instante >= r.desde AND x.instante < r.hasta_excl AND x.equipo_num IS NOT NULL) a)
               = (SELECT COUNT(*) FROM v2.ResumenDiarioEquipo q WHERE q.fecha >= r.desde AND q.fecha < r.hasta_excl AND q.muestras > 0)
             AND (SELECT COUNT(*) FROM (SELECT DISTINCT CAST(x.instante AS date) AS f, x.nodo_num AS e FROM dbo.LecturasNodo5min x
                                         WHERE x.instante >= r.desde AND x.instante < r.hasta_excl) b)
               <= (SELECT COUNT(*) FROM v2.ResumenDiarioCaja q WHERE q.fecha >= r.desde AND q.fecha < r.hasta_excl AND q.muestras > 0)
            THEN 1 ELSE 0 END
        FROM @r r WHERE r.mes < @limite AND r.mes_archivado = 1;

        UPDATE @r SET accion = CASE
            WHEN cerrado = 0 THEN 'EN_CURSO'
            WHEN mes >= @limite THEN 'CERRADO'
            WHEN mes_archivado = 0 THEN 'ESPERAR_ARCHIVO'
            WHEN ISNULL(resumen_ok, 0) = 0 THEN 'ESPERAR_RESUMEN'
            ELSE 'BORRAR' END;
    END

    DECLARE @corte_crudo datetime2(3) = CAST(DATEADD(DAY, -@crudo_dias, @hoy) AS datetime2(3));
    DECLARE @n_reg bigint = (SELECT COUNT_BIG(*) FROM dbo.RegistrosOriginales WHERE received_time < @corte_crudo);
    DECLARE @n_paq bigint = (SELECT COUNT_BIG(*) FROM dbo.PaquetesAdquisicion p WHERE p.received_time < @corte_crudo
                              AND NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o WHERE o.paquete_id = p.paquete_id AND o.received_time >= @corte_crudo));

    IF @simular = 1
    BEGIN
        SELECT CAST(1 AS bit) AS simulacion, @crudo_dias AS crudo_dias, @corte_crudo AS crudo_corte_utc, @n_reg AS registros_originales_a_borrar,
               @n_paq AS paquetes_a_borrar, @meses AS detalle_meses, @limite AS detalle_meses_anteriores_a, @cortes AS detalle_cortes;
        SELECT mes, trozo, desde, hasta_excl, cerrado, filas_ancha, filas_nodo, mes_archivado, resumen_ok, accion FROM @r ORDER BY mes, trozo;
        RETURN;
    END

    -- ---------- Aplicacion real ----------
    DECLARE @b int, @borr_reg bigint = 0, @borr_paq bigint = 0, @mes date, @meses_purgados int = 0;
    WHILE 1 = 1
    BEGIN
        DELETE TOP (@lote_filas) FROM dbo.RegistrosOriginales WHERE received_time < @corte_crudo;
        SET @b = @@ROWCOUNT; SET @borr_reg += @b;
        IF @b = 0 BREAK;
    END
    WHILE 1 = 1
    BEGIN
        DELETE TOP (@lote_filas) p FROM dbo.PaquetesAdquisicion p WHERE p.received_time < @corte_crudo
            AND NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales o WHERE o.paquete_id = p.paquete_id);
        SET @b = @@ROWCOUNT; SET @borr_paq += @b;
        IF @b = 0 BREAK;
    END

    DECLARE cm CURSOR LOCAL FAST_FORWARD FOR
        SELECT mes FROM @r GROUP BY mes HAVING SUM(CASE WHEN accion = 'BORRAR' THEN 0 ELSE 1 END) = 0 ORDER BY mes;
    OPEN cm; FETCH NEXT FROM cm INTO @mes;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.sp_vx_purga_ejecutar @lote_filas = @lote_filas, @forzar = 1, @mes = @mes;
        SET @meses_purgados += 1;
        FETCH NEXT FROM cm INTO @mes;
    END
    CLOSE cm; DEALLOCATE cm;

    SELECT CAST(0 AS bit) AS simulacion, @borr_reg AS registros_originales_borrados, @borr_paq AS paquetes_borrados,
           @meses_purgados AS meses_enviados_a_purga;
END;
GO
SET NOEXEC OFF;
GO
