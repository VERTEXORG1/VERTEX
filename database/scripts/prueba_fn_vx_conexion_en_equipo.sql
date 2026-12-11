-- ============================================================
-- prueba_fn_vx_conexion_en_equipo.sql   (solo SELECT; correr en VERTEX_PRUEBA tras crear la funcion)
-- Compara dbo.fn_vx_conexion_en(@t) WHERE equipo_id = @eq contra dbo.fn_vx_conexion_en_equipo(@t, @eq)
-- para 5 equipos (3 CEROS + 2 de otro tipo) x 3 instantes de casos reales (CambiosEstado.detectado_en, EventosInversor.instante, Paros.inicio si existen).
-- Cada par EXCEPT (ida y vuelta) debe dar 0 filas. Imprime OK/FALLO por combinacion y los tiempos.
-- Uso: sqlcmd -S localhost -E -d VERTEX_PRUEBA -i database\scripts\prueba_fn_vx_conexion_en_equipo.sql
-- ============================================================
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @eqs TABLE (n INT IDENTITY(1,1), equipo_id UNIQUEIDENTIFIER, codigo VARCHAR(60));
INSERT @eqs (equipo_id, codigo)
SELECT TOP (3) e.equipo_id, e.codigo FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
WHERE e.activo = 1 AND t.codigo = 'CERO' ORDER BY e.equipo_num;
INSERT @eqs (equipo_id, codigo)
SELECT TOP (2) e.equipo_id, e.codigo FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
WHERE e.activo = 1 AND t.codigo <> 'CERO' ORDER BY e.equipo_num;

DECLARE @ts TABLE (n INT IDENTITY(1,1), t DATETIME2(3), origen VARCHAR(20));
INSERT @ts (t, origen) SELECT TOP (1) CAST(detectado_en AS DATETIME2(3)), 'CAMBIO_ESTADO' FROM dbo.CambiosEstado ORDER BY detectado_en;          -- el mas antiguo
INSERT @ts (t, origen) SELECT TOP (1) CAST(detectado_en AS DATETIME2(3)), 'CAMBIO_ESTADO' FROM dbo.CambiosEstado ORDER BY detectado_en DESC;     -- el mas reciente
INSERT @ts (t, origen) SELECT TOP (1) CAST(instante AS DATETIME2(3)), 'EVENTO_INVERSOR' FROM dbo.EventosInversor ORDER BY instante DESC;         -- un evento del inversor

DECLARE @i INT = 1, @j INT, @eq UNIQUEIDENTIFIER, @cod VARCHAR(60), @t DATETIME2(3), @org VARCHAR(20), @a INT, @b INT, @f INT, @msg NVARCHAR(300);
WHILE @i <= (SELECT COUNT(*) FROM @eqs)
BEGIN
    SELECT @eq = equipo_id, @cod = codigo FROM @eqs WHERE n = @i;
    SET @j = 1;
    WHILE @j <= (SELECT COUNT(*) FROM @ts)
    BEGIN
        SELECT @t = t, @org = origen FROM @ts WHERE n = @j;
        SELECT @a = COUNT(*) FROM (SELECT * FROM dbo.fn_vx_conexion_en(@t) WHERE equipo_id = @eq
                                   EXCEPT SELECT * FROM dbo.fn_vx_conexion_en_equipo(@t, @eq)) x;
        SELECT @b = COUNT(*) FROM (SELECT * FROM dbo.fn_vx_conexion_en_equipo(@t, @eq)
                                   EXCEPT SELECT * FROM dbo.fn_vx_conexion_en(@t) WHERE equipo_id = @eq) x;
        SELECT @f = COUNT(*) FROM dbo.fn_vx_conexion_en_equipo(@t, @eq);
        SET @msg = CONCAT(CASE WHEN @a = 0 AND @b = 0 THEN 'OK     ' ELSE 'FALLO  ' END, @cod, ' @ ', CONVERT(VARCHAR(23), @t, 121), ' (', @org,
                          ') filas_equipo=', @f, ' solo_en_original=', @a, ' solo_en_equipo=', @b);
        PRINT @msg;
        SET @j += 1;
    END;
    SET @i += 1;
END;

-- Tiempos y lecturas: original (190 equipos) frente a la funcion por equipo, con el primer equipo y el ultimo instante.
SELECT TOP (1) @eq = equipo_id FROM @eqs ORDER BY n;
SELECT TOP (1) @t = t FROM @ts ORDER BY n DESC;
PRINT '--- fn_vx_conexion_en(@t) WHERE equipo_id = @eq ---';
SET STATISTICS TIME ON; SET STATISTICS IO ON;
SELECT COUNT(*) AS filas FROM dbo.fn_vx_conexion_en(@t) WHERE equipo_id = @eq;
PRINT '--- fn_vx_conexion_en_equipo(@t, @eq) ---';
SELECT COUNT(*) AS filas FROM dbo.fn_vx_conexion_en_equipo(@t, @eq);
SET STATISTICS TIME OFF; SET STATISTICS IO OFF;
