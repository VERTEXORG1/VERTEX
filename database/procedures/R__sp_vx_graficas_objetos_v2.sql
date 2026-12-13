SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_graficas_objetos_v2.sql  (F07, esquema v2; contrato apps/frontend/src/contracts/graficas.ts)
-- Version _v2 de sp_vx_graficas_objetos. Sin parametros, solo lectura. Resultset 1: desde/hasta (AAAA-MM-DD) del mes Colombia (UTC-5) de MAX(v2.LecturasInversor5min.instante).
-- Resultset 2 (ambito, codigo, linea): C = CEROS (v2.Equipos CERO-%; primero los con lecturas en el mes; linea = numero del sistema de su ultima lectura); K = cajas (v2.Cajas.codigo; linea = numero del sistema);
--   L = 'Linea N' de v2.Sistemas activos; T = tramos activos (Sistemas.codigo + '-' + Tramos.codigo); P = v2.Plantas.nombre activas (linea NULL).
-- CAMBIOS: Lineas -> Sistemas, CajasInversores -> Cajas, Tomas -> Inversores (toma_num -> inversor_num), TramosLinea -> Tramos. Sin cambio de firma ni de columnas. Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_objetos_v2
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @max DATETIME2(3) = (SELECT MAX(instante) FROM v2.LecturasInversor5min);
    DECLARE @loc DATETIME2(3) = DATEADD(HOUR, -5, @max);
    DECLARE @m1 DATE = DATEFROMPARTS(YEAR(@loc), MONTH(@loc), 1);
    DECLARE @m2 DATE = EOMONTH(@m1);
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@m1 AS DATETIME2(3)));
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(DAY, 1, @m2) AS DATETIME2(3)));

    SELECT CONVERT(CHAR(10), @m1, 23) AS desde, CONVERT(CHAR(10), @m2, 23) AS hasta;

    SELECT x.ambito, x.codigo, x.linea
    FROM (
        SELECT CAST('C' AS CHAR(1)) AS ambito, CAST(e.codigo AS NVARCHAR(60)) AS codigo, u.numero AS linea,
               CASE WHEN u.inversor_num IS NOT NULL THEN 0 ELSE 1 END AS grupo
        FROM v2.Equipos e
        OUTER APPLY (SELECT TOP (1) li.inversor_num, sx.numero
                     FROM v2.LecturasInversor5min li
                     JOIN v2.Inversores iv ON iv.inversor_num = li.inversor_num
                     JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
                     JOIN v2.Sistemas sx ON sx.sistema_id = cj.sistema_id
                     WHERE li.equipo_num = e.equipo_num AND li.instante >= @ini AND li.instante < @fin
                     ORDER BY li.instante DESC) u
        WHERE e.codigo LIKE 'CERO-%'
        UNION ALL
        SELECT 'K', CAST(c.codigo AS NVARCHAR(60)), s.numero, 0
        FROM v2.Cajas c JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id
        UNION ALL
        SELECT 'L', CAST(N'L' + NCHAR(237) + N'nea ' + CAST(s.numero AS NVARCHAR(3)) AS NVARCHAR(60)), s.numero, 0
        FROM v2.Sistemas s WHERE s.activo = 1
        UNION ALL
        SELECT 'T', CAST(s.codigo + N'-' + t.codigo AS NVARCHAR(60)), s.numero, 0
        FROM v2.Tramos t JOIN v2.Sistemas s ON s.sistema_id = t.sistema_id WHERE t.activo = 1
        UNION ALL
        SELECT 'P', CAST(p.nombre AS NVARCHAR(60)), NULL, 0
        FROM v2.Plantas p WHERE p.activa = 1
    ) x
    ORDER BY CASE x.ambito WHEN 'C' THEN 1 WHEN 'K' THEN 2 WHEN 'L' THEN 3 WHEN 'T' THEN 4 ELSE 5 END, x.grupo, x.codigo;
END
GO
