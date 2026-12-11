SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_graficas_objetos.sql  (F07 / S4, pestana Graficas del C3; contrato apps/frontend/src/contracts/graficas.ts)
-- Sin parametros. Solo lectura.
-- Resultset 1 (una fila): mes con datos = mes Colombia (UTC-5) del MAX(LecturasInversor5min.instante): desde / hasta como AAAA-MM-DD
--   (primer y ultimo dia del mes). Sin lecturas: desde y hasta NULL.
-- Resultset 2: objetos por ambito (columnas ambito, codigo, linea):
--   C = CEROS (Equipos.codigo LIKE 'CERO-%'; primero los que tienen lecturas en el mes, luego por codigo); linea = numero de la linea de su ultima lectura del mes (NULL si no hay)
--   K = cajas (CajasInversores.codigo)               linea = Lineas.numero
--   L = 'Linea N' de Lineas activas (con i acentuada)  linea = numero
--   T = tramos activos: Lineas.codigo + '-' + TramosLinea.codigo (p. ej. L1-T01; TramosLinea.codigo se repite en cada linea)  linea = Lineas.numero
--   P = Plantas.nombre (activas)                      linea = NULL
-- Re-ejecutable (CREATE OR ALTER). Texto de comentarios en ASCII.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_objetos
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @max DATETIME2(3) = (SELECT MAX(instante) FROM dbo.LecturasInversor5min);
    DECLARE @loc DATETIME2(3) = DATEADD(HOUR, -5, @max);
    DECLARE @m1 DATE = DATEFROMPARTS(YEAR(@loc), MONTH(@loc), 1);          -- NULL si no hay lecturas
    DECLARE @m2 DATE = EOMONTH(@m1);
    DECLARE @ini DATETIME2(3) = DATEADD(HOUR, 5, CAST(@m1 AS DATETIME2(3)));   -- inicio del mes Colombia en UTC
    DECLARE @fin DATETIME2(3) = DATEADD(HOUR, 5, CAST(DATEADD(DAY, 1, @m2) AS DATETIME2(3)));

    SELECT CONVERT(CHAR(10), @m1, 23) AS desde, CONVERT(CHAR(10), @m2, 23) AS hasta;

    SELECT x.ambito, x.codigo, x.linea
    FROM (
        SELECT CAST('C' AS CHAR(1)) AS ambito, e.codigo AS codigo, u.numero AS linea,
               CASE WHEN u.toma_num IS NOT NULL THEN 0 ELSE 1 END AS grupo
        FROM dbo.Equipos e
        OUTER APPLY (SELECT TOP (1) li.toma_num, ln.numero
                     FROM dbo.LecturasInversor5min li
                     JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
                     JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
                     JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
                     WHERE li.equipo_num = e.equipo_num AND li.instante >= @ini AND li.instante < @fin
                     ORDER BY li.instante DESC) u
        WHERE e.codigo LIKE 'CERO-%'
        UNION ALL
        SELECT 'K', c.codigo, l.numero, 0
        FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
        UNION ALL
        SELECT 'L', N'L' + NCHAR(237) + N'nea ' + CAST(l.numero AS NVARCHAR(3)), l.numero, 0
        FROM dbo.Lineas l WHERE l.activo = 1
        UNION ALL
        SELECT 'T', l.codigo + N'-' + t.codigo, l.numero, 0
        FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id WHERE t.activo = 1
        UNION ALL
        SELECT 'P', p.nombre, NULL, 0
        FROM dbo.Plantas p WHERE p.activo = 1
    ) x
    ORDER BY CASE x.ambito WHEN 'C' THEN 1 WHEN 'K' THEN 2 WHEN 'L' THEN 3 WHEN 'T' THEN 4 ELSE 5 END, x.grupo, x.codigo;
END
GO
