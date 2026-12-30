SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.listar_estados_equipo.sql  (V110/V111)
-- Estados y eventos que tocan [@desde, @hasta) (UTC), de un equipo o de todos; por defecto solo los vigentes. Area INSUMOS_GAS VER o EDITAR (50403).
-- 50400 rango no valido; 50404 el equipo no existe. Sin escrituras. REVERSA: DROP PROCEDURE gas.listar_estados_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.listar_estados_equipo
    @actor_id         UNIQUEIDENTIFIER,
    @desde            DATETIME2(3),
    @hasta            DATETIME2(3),
    @equipo_codigo    VARCHAR(30) = NULL,
    @incluir_anuladas BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') NOT IN ('VER', 'EDITAR') THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde THROW 50400, N'El rango no es valido: el fin debe ser posterior al inicio.', 1;
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    IF @equipo_codigo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE codigo = @equipo_codigo) THROW 50404, N'El equipo no existe.', 1;

    SELECT d.*, r.nombre AS registrado_por_nombre, a.nombre AS anulada_por_nombre
    FROM gas.EstadosDetalle d
    JOIN seguridad.Usuarios r ON r.usuario_id = d.registrado_por
    LEFT JOIN seguridad.Usuarios a ON a.usuario_id = d.anulada_por
    WHERE d.inicio < @hasta AND (d.fin IS NULL OR d.fin > @desde)
      AND (@equipo_codigo IS NULL OR d.equipo_codigo = @equipo_codigo)
      AND (@incluir_anuladas = 1 OR d.anulada_en IS NULL)
    ORDER BY d.inicio, d.equipo_codigo, d.estado_id;
END
GO
