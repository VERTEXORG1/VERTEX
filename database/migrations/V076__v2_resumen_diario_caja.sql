SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V076__v2_resumen_diario_caja.sql   (F07, dia 1: resumen diario, tabla de caja)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V076__v2_resumen_diario_caja.sql
-- Requiere V050 (v2.Cajas). No toca dbo.
--
-- PROPOSITO
--   Crear v2.ResumenDiarioCaja: una fila por (fecha UTC, caja_num), para siempre (~0,5 MB/ano).
--   REEMPLAZA a dbo.ProduccionTramoCajas (vacia, sin tocar): el detalle de corrida por caja se calcula con
--   dbo.fn_vx_corrida_cajas_v2 desde este resumen (dias completos; ver limite en esa funcion).
--   Sin FK (los resumenes los valida el procedimiento).
--   Hoy las lecturas de nodo usan nodo_num y las piezas viven en dbo.LecturasPiezasNodo (nodo_num = caja_num: verificado,
--   las 60 cajas coinciden con v2.Cajas); si las lecturas migran a caja_num solo cambia fn_vx_resumen_caja_calc_v2.
--
-- COLUMNAS
--   fecha date, caja_num smallint           PK clustered, DATA_COMPRESSION = PAGE
--   piezas int NULL                         SUM(LecturasPiezasNodo.piezas) del dia (NULL = caja sin sensor / sin datos de piezas)
--   m2 decimal(14,3) NULL                   piezas x area_m2 del tramo de produccion activo de su linea en cada instante
--   perdida int NULL                        piezas de la primera caja con sensor de la linea - piezas de esta (NULL en la primera
--                                           y si la linea no tiene otra caja con sensor: hoy siempre NULL, 1 sensor por linea)
--   obstruido_s decimal(9,3) NULL           obs_suma_ms / piezas / 1000 (segundos obstruidos por pieza, promedio del dia)
--   rssi_min smallint NULL                  MIN(rssi_min_dbm) ;  reconexiones int ;  seg_sin_red int (sumas)
--   muestras smallint                       filas de 5 min del dia de LecturasNodo5min (control)
--   calculado_en datetime2(0)
--
-- IDEMPOTENTE: si existe con la forma esperada solo informa; si existe distinta, THROW.
-- REVERSA:  DROP TABLE v2.ResumenDiarioCaja;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V076: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

BEGIN TRY
    IF OBJECT_ID(N'v2.Cajas', N'U') IS NULL
        THROW 51077, N'V076: falta v2.Cajas (V050).', 1;

    IF OBJECT_ID(N'v2.ResumenDiarioCaja', N'U') IS NOT NULL
    BEGIN
        IF COL_LENGTH(N'v2.ResumenDiarioCaja', N'seg_sin_red') IS NULL OR COL_LENGTH(N'v2.ResumenDiarioCaja', N'obstruido_s') IS NULL
            THROW 51078, N'V076: v2.ResumenDiarioCaja existe pero con otra forma; revisar a mano.', 1;
        PRINT N'V076: v2.ResumenDiarioCaja ya existe; nada que hacer.';
    END
    ELSE
    BEGIN
        BEGIN TRANSACTION;
        CREATE TABLE v2.ResumenDiarioCaja (
            fecha         date           NOT NULL,
            caja_num      smallint       NOT NULL,
            piezas        int            NULL,
            m2            decimal(14, 3) NULL,
            perdida       int            NULL,
            obstruido_s   decimal(9, 3)  NULL,
            rssi_min      smallint       NULL,
            reconexiones  int            NOT NULL,
            seg_sin_red   int            NOT NULL,
            muestras      smallint       NOT NULL,
            calculado_en  datetime2(0)   NOT NULL CONSTRAINT DF_ResDiaCaja_calc DEFAULT SYSUTCDATETIME(),
            CONSTRAINT PK_ResDiaCaja PRIMARY KEY CLUSTERED (fecha, caja_num) WITH (DATA_COMPRESSION = PAGE),
            CONSTRAINT CK_ResDiaCaja_valores CHECK (reconexiones >= 0 AND seg_sin_red >= 0 AND muestras >= 0 AND (piezas IS NULL OR piezas >= 0))
        );
        COMMIT TRANSACTION;
        PRINT N'V076: v2.ResumenDiarioCaja creada.';
    END
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
SET NOEXEC OFF;
GO
