SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.listar_lecturas_tanque.sql  (V109)
-- Lecturas de los tanques de GLP con @desde <= instante < @hasta (UTC), de un equipo o de todos. Por defecto solo las vigentes; @incluir_anuladas = 1
-- trae tambien las anuladas y reemplazadas. Area INSUMOS_GAS con nivel VER o EDITAR (50403). 50400 rango no valido; 50404 el equipo no existe.
-- Sin escrituras. REVERSA: DROP PROCEDURE gas.listar_lecturas_tanque;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.listar_lecturas_tanque
    @actor_id         UNIQUEIDENTIFIER,
    @desde            DATETIME2(0),
    @hasta            DATETIME2(0),
    @equipo_codigo    VARCHAR(30) = NULL,
    @incluir_anuladas BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') NOT IN ('VER', 'EDITAR') THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde THROW 50400, N'El rango no es valido: el fin debe ser posterior al inicio.', 1;
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    DECLARE @equipo_num SMALLINT = (SELECT equipo_num FROM planta.Equipos WHERE codigo = @equipo_codigo);
    IF @equipo_codigo IS NOT NULL AND @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;

    SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c, l.estimado, l.origen,
           l.registrado_por, r.nombre AS registrado_por_nombre, l.registrado_en, l.reemplaza_a,
           l.anulada_en, l.anulada_por, a.nombre AS anulada_por_nombre, l.solo_compara, l.del_operario
    FROM gas.LecturasTanque l
    JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
    JOIN seguridad.Usuarios r ON r.usuario_id = l.registrado_por
    LEFT JOIN seguridad.Usuarios a ON a.usuario_id = l.anulada_por
    WHERE l.instante >= @desde AND l.instante < @hasta
      AND (@equipo_num IS NULL OR l.equipo_num = @equipo_num)
      AND (@incluir_anuladas = 1 OR l.anulada_en IS NULL)
    ORDER BY l.instante, e.codigo, l.lectura_id;
END
GO
