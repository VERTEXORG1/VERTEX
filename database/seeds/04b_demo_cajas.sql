SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 04b_demo_cajas.sql
-- *** SEMILLA DE DEMOSTRACION *** (F04, Etapa 2). Equivalente a 04_prueba_cajas_ensayo.sql para VERTEX_DEMO. NUNCA en VERTEX_REAL.
-- Activa cajas por linea (L1 = 5, L2 = 7, L3 = 3, L4 = 6, L5 = 8, L6 = 4; 33 en total),
-- cada una con un nodo FICTICIO (MAC FACE0000LLPP), 2 inversores FICTICIOS GA500 en
-- sus tomas, y CERO-010 y CERO-011 en las dos tomas de L1-C01. El resto de las tomas
-- queda sin CERO. Todo pasa por los sp_vx_* (con Auditoria, motivo 'SEMILLA DEMO')
-- con el administrador de la demo (admin.demo; admin.vertex si existe).
--
-- Solo VERTEX_DEMO: en cualquier otra base se detiene. Respaldar antes la base.
-- Re-ejecutable (los procedimientos son idempotentes).
-- Ejecutar con una cuenta con escritura:
--   sqlcmd -b -I -f 65001 -d VERTEX_DEMO -i 04b_demo_cajas.sql
-- Para quitarla: 09_revertir_V012.sql y volver a aplicar V012.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() <> 'VERTEX_DEMO'
    RAISERROR (N'Esta semilla solo se aplica en VERTEX_DEMO.', 20, 1) WITH LOG;
GO

DECLARE @admin UNIQUEIDENTIFIER = COALESCE(
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.vertex' AND activo = 1),
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo'   AND activo = 1));
IF @admin IS NULL THROW 51002, N'Falta el administrador (admin.vertex o admin.demo).', 1;

DECLARE @m NVARCHAR(300) = N'SEMILLA DEMO';
DECLARE @cuantas TABLE (linea TINYINT, n INT);
INSERT @cuantas VALUES (1, 5), (2, 7), (3, 3), (4, 6), (5, 8), (6, 4);

DECLARE @linea TINYINT, @pos TINYINT, @n INT, @caja VARCHAR(8), @mac VARCHAR(12), @t TINYINT, @serie VARCHAR(50), @cero VARCHAR(30), @nombre NVARCHAR(100), @ub NVARCHAR(200), @ob NVARCHAR(500) = N'Caja de prueba (semilla)';

DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT q.linea, p.n, q.n FROM @cuantas q
    JOIN (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10)) p(n) ON p.n <= q.n
    ORDER BY q.linea, p.n;
OPEN c;
FETCH NEXT FROM c INTO @linea, @pos, @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @caja = 'L' + CAST(@linea AS VARCHAR(2)) + '-C' + RIGHT('0' + CAST(@pos AS VARCHAR(2)), 2);
    SET @mac  = 'FACE0000' + RIGHT('00' + CAST(@linea AS VARCHAR(2)), 2) + RIGHT('00' + CAST(@pos AS VARCHAR(2)), 2);
    SET @nombre = N'Nodo ficticio ' + @caja;
    SET @ub = N'Ubicacion ficticia ' + @caja;

    EXEC dbo.sp_vx_caja_activar @admin, @caja, @m;
    EXEC dbo.sp_vx_caja_editar @admin, @caja, @ub, @ob, @m;
    EXEC dbo.sp_vx_nodo_registrar_editar @admin, @mac, @nombre, NULL, 5, NULL, @m;
    EXEC dbo.sp_vx_nodo_asignar_caja @admin, @mac, @caja, @m;

    SET @t = 1;
    WHILE @t <= 2
    BEGIN
        SET @serie = 'FICT-GA500-' + REPLACE(@caja, '-', '') + '-T' + CAST(@t AS VARCHAR(1));
        SET @cero = CASE WHEN @caja = 'L1-C01' AND @t = 1 THEN 'CERO-010'
                         WHEN @caja = 'L1-C01' AND @t = 2 THEN 'CERO-011' END;
        IF @cero IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.EquiposCero WHERE codigo = @cero) SET @cero = NULL;

        EXEC dbo.sp_vx_inversor_registrar @admin, N'GA500', @serie, 'GA500', @m;
        EXEC dbo.sp_vx_inversor_asignar_toma @admin, @serie, @caja, @t, @cero, @m;
        SET @t += 1;
    END

    FETCH NEXT FROM c INTO @linea, @pos, @n;
END
CLOSE c; DEALLOCATE c;

SELECT c.linea, COUNT(*) AS activas,
       SUM(CASE WHEN a.asignacion_id IS NOT NULL THEN 1 ELSE 0 END) AS con_nodo
FROM dbo.CajasInversores c
LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
WHERE c.activa = 1
GROUP BY c.linea ORDER BY c.linea;
GO
