SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cambios_estado_listar.sql
-- Lista de la consola "Cambios de estado" (V013). Solo lectura.
-- Devuelve:
--   1) resumen: pendientes, referencia ("ahora" de la ultima revision), clave_min
--   2) pendientes (prioridad ALTA primero, lo mas reciente arriba)
--   3) historial: clasificados y cerrados (los @limite mas recientes)
--   4) cortes de energia (los @limite mas recientes)
-- Cada aviso: cambio_id, cero, caja, toma, tipo, prioridad, estado, detectado_en,
-- ultima_lectura, motivo, nota, detalle, clasificado_por, clasificado_usuario,
-- clasificado_en, cerrado_por, cerrado_en.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cambios_estado_listar
    @limite INT = 200
AS
BEGIN
    SET NOCOUNT ON;
    IF @limite IS NULL OR @limite < 1 OR @limite > 1000 SET @limite = 200;

    SELECT (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE estado = 'PENDIENTE') AS pendientes,
           (SELECT TRY_CAST(valor AS DATETIME2(3)) FROM dbo.ConfiguracionSistema WHERE clave = 'CORTES_REVISADO_HASTA') AS referencia,
           ISNULL((SELECT TRY_CAST(valor AS INT) FROM dbo.ConfiguracionSistema WHERE clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN'), 30) AS clave_min;

    SELECT c.cambio_id, e.codigo AS cero, cj.codigo AS caja, t.numero AS toma, c.tipo, c.prioridad, c.estado,
           c.detectado_en, c.ultima_lectura, c.motivo, c.nota, c.detalle,
           c.clasificado_por, u.username AS clasificado_usuario, c.clasificado_en, c.cerrado_por, c.cerrado_en
    FROM dbo.CambiosEstado c
    JOIN dbo.EquiposCero e        ON e.equipo_id = c.equipo_id
    LEFT JOIN dbo.Tomas t         ON t.toma_id = c.toma_id
    LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id
    LEFT JOIN dbo.Usuarios u      ON u.usuario_id = c.clasificado_usuario_id
    WHERE c.estado = 'PENDIENTE'
    ORDER BY CASE c.prioridad WHEN 'ALTA' THEN 0 ELSE 1 END, c.detectado_en DESC, e.codigo;

    SELECT TOP (@limite)
           c.cambio_id, e.codigo AS cero, cj.codigo AS caja, t.numero AS toma, c.tipo, c.prioridad, c.estado,
           c.detectado_en, c.ultima_lectura, c.motivo, c.nota, c.detalle,
           c.clasificado_por, u.username AS clasificado_usuario, c.clasificado_en, c.cerrado_por, c.cerrado_en
    FROM dbo.CambiosEstado c
    JOIN dbo.EquiposCero e        ON e.equipo_id = c.equipo_id
    LEFT JOIN dbo.Tomas t         ON t.toma_id = c.toma_id
    LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id
    LEFT JOIN dbo.Usuarios u      ON u.usuario_id = c.clasificado_usuario_id
    WHERE c.estado <> 'PENDIENTE'
    ORDER BY ISNULL(c.cerrado_en, ISNULL(c.clasificado_en, c.detectado_en)) DESC, e.codigo;

    SELECT TOP (@limite) corte_id, inicio, fin, duracion_min, ceros_afectados, ceros
    FROM dbo.CortesEnergia
    ORDER BY inicio DESC;
END
GO
