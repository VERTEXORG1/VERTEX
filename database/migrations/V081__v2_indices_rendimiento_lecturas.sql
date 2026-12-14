SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V081__v2_indices_rendimiento_lecturas.sql   (esquema v2)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V081__v2_indices_rendimiento_lecturas.sql
-- Solo indices: no crea tablas ni columnas ni toca datos. Objetivo: quitar las busquedas de clave (key lookups) de las rutas del backend.
--   a) v2.LecturasInversor5min.IX_LectInv5_equipo (equipo_num, instante): se recrea con INCLUDE (seg_marcha, atraso_min, energia_wh, corr_prom_ca, arranques, temp_motor_prom_dc, sonda_id).
--   b) v2.LecturasInversor5min.IX_LectInv5_toma (inversor_num, instante): se recrea con INCLUDE (equipo_num, energia_wh, seg_marcha, arranques).
--   c) v2.LecturasNodo5min.IX_LectNodo5_caja_instante (caja_num, instante): nuevo.
--   d) v2.LecturasNodo5min.IX_LectNodo5_caja_recibido (caja_num, recibido_en) INCLUDE (rssi_prom_dbm): nuevo.
-- CATALOGO VERIFICADO (VERTEX_V2, 13/12/2026): todas las columnas existen con esos nombres; ninguna omitida. instante e inversor_num (LecturasInversor5min) y instante y caja_num
--   (LecturasNodo5min) son la clave agrupada (PK_v2_LectInv5 / PK_v2_LectNodo5): ya viajan en todo indice y NO se repiten en el INCLUDE.
-- COMPRESION: los indices actuales, la PK y la tabla estan en PAGE; se mantiene PAGE (tambien en los nuevos).
-- EDICION: Enterprise Developer (64-bit): ONLINE = ON permitido y usado. Los indices tienen 3.999.287 filas (inversor) y 1.857.228 (nodo).
-- TAMANO EXTRA ESTIMADO (filas x bytes de columnas agregadas; entre parentesis aprox. ya con PAGE, ~50-60 % del crudo):
--   a) +13 B x 4,0 M = ~52 MB crudo (~25-35 MB)   b) +7 B x 4,0 M = ~28 MB crudo (~14-20 MB)
--   c) 16 B (clave + clave agrupada) x 1,86 M = ~30 MB crudo (~10-16 MB)   d) 18 B x 1,86 M = ~33 MB crudo (~12-18 MB)
--   Total ~60-90 MB comprimido. SORT_IN_TEMPDB = ON: tempdb necesita holgura similar durante la creacion.
-- TRANSACCION: no se envuelve en BEGIN TRAN. Cada CREATE INDEX es atomico por si mismo; con ONLINE + DROP_EXISTING el indice viejo sigue sirviendo hasta el cambio final, y una
--   transaccion larga solo mantendria registro y bloqueos. Es IDEMPOTENTE: (a)(b) solo se recrean si aun no tienen las columnas incluidas; (c)(d) solo si no existen.
-- REVERSA (manual):
--   CREATE INDEX IX_LectInv5_equipo ON v2.LecturasInversor5min (equipo_num, instante) WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE, ONLINE = ON);
--   CREATE INDEX IX_LectInv5_toma   ON v2.LecturasInversor5min (inversor_num, instante) WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE, ONLINE = ON);
--   DROP INDEX IX_LectNodo5_caja_instante ON v2.LecturasNodo5min;  DROP INDEX IX_LectNodo5_caja_recibido ON v2.LecturasNodo5min;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V081: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

IF OBJECT_ID(N'v2.LecturasInversor5min', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasNodo5min', N'U') IS NULL
BEGIN
    RAISERROR(N'V081: faltan v2.LecturasInversor5min o v2.LecturasNodo5min.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- a) IX_LectInv5_equipo: recrear solo si no tiene las 7 columnas incluidas
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_equipo')
   OR (SELECT COUNT(*) FROM sys.index_columns ic WHERE ic.object_id = OBJECT_ID(N'v2.LecturasInversor5min')
         AND ic.index_id = (SELECT index_id FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_equipo')
         AND ic.is_included_column = 1) < 7
BEGIN
    CREATE NONCLUSTERED INDEX IX_LectInv5_equipo ON v2.LecturasInversor5min (equipo_num, instante)
        INCLUDE (seg_marcha, atraso_min, energia_wh, corr_prom_ca, arranques, temp_motor_prom_dc, sonda_id)
        WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ON);
END;
GO

-- b) IX_LectInv5_toma: recrear solo si no tiene las 4 columnas incluidas
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_toma')
   OR (SELECT COUNT(*) FROM sys.index_columns ic WHERE ic.object_id = OBJECT_ID(N'v2.LecturasInversor5min')
         AND ic.index_id = (SELECT index_id FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasInversor5min') AND name = N'IX_LectInv5_toma')
         AND ic.is_included_column = 1) < 4
BEGIN
    CREATE NONCLUSTERED INDEX IX_LectInv5_toma ON v2.LecturasInversor5min (inversor_num, instante)
        INCLUDE (equipo_num, energia_wh, seg_marcha, arranques)
        WITH (DROP_EXISTING = ON, DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ON);
END;
GO

-- c) IX_LectNodo5_caja_instante (nuevo)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasNodo5min') AND name = N'IX_LectNodo5_caja_instante')
BEGIN
    CREATE NONCLUSTERED INDEX IX_LectNodo5_caja_instante ON v2.LecturasNodo5min (caja_num, instante)
        WITH (DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ON);
END;
GO

-- d) IX_LectNodo5_caja_recibido (nuevo)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'v2.LecturasNodo5min') AND name = N'IX_LectNodo5_caja_recibido')
BEGIN
    CREATE NONCLUSTERED INDEX IX_LectNodo5_caja_recibido ON v2.LecturasNodo5min (caja_num, recibido_en)
        INCLUDE (rssi_prom_dbm)
        WITH (DATA_COMPRESSION = PAGE, SORT_IN_TEMPDB = ON, ONLINE = ON);
END;
GO

SET NOEXEC OFF;
GO
PRINT N'V081 lista.';
GO
