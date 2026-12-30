SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.anular_estado_equipo.sql  (V110/V111)
-- Anula un estado vigente (no borra). Si ese tramo habia cerrado a otro (el anterior termina justo donde este empieza), el anterior vuelve a durar
-- hasta donde duraba el anulado (NULL = sigue). Los eventos no tocan a nadie. Area INSUMOS_GAS EDITAR (50403).
-- 50404 no existe; 50409 ya anulado, es la cisterna de un descargue, o el Mantenimiento que se extiende cruzaria un evento. Audita GAS_ESTADO_ANULAR. REVERSA: DROP PROCEDURE gas.anular_estado_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.anular_estado_equipo
    @actor_id  UNIQUEIDENTIFIER,
    @estado_id INT,
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_texto NVARCHAR(400) = CONVERT(NVARCHAR(20), @estado_id);
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'GAS_ESTADO_ANULAR', 'EstadosEquipo', @id_texto, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @estado_id IS NULL THROW 50400, N'Indique el registro que se anula.', 1;

    BEGIN TRANSACTION;
    DECLARE @bloqueo INT;
    EXEC @bloqueo = sys.sp_getapplock @Resource = N'gas.operacion', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
    IF @bloqueo < 0 THROW 50409, N'Otra persona esta guardando; intente de nuevo.', 1;

    DECLARE @equipo_num SMALLINT, @estado TINYINT, @inicio DATETIME2(3), @fin DATETIME2(3), @anulada DATETIME2(3), @descargue INT;
    SELECT @equipo_num = equipo_num, @estado = estado, @inicio = inicio, @fin = fin, @anulada = anulada_en, @descargue = descargue_id
    FROM planta.EstadosEquipo WHERE estado_id = @estado_id;
    IF @equipo_num IS NULL THROW 50404, N'El registro no existe.', 1;
    IF @anulada IS NOT NULL THROW 50409, N'El registro ya esta anulado o reemplazado.', 1;
    IF @descargue IS NOT NULL AND EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                                           WHERE e.equipo_num = @equipo_num AND t.codigo = 'CISTERNA_GLP')
        THROW 50409, N'Ese registro es de un descargue: anule el descargue.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT * FROM gas.EstadosDetalle WHERE estado_id = @estado_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE planta.EstadosEquipo SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE estado_id = @estado_id;
    -- El anterior se va a extender: si es Mantenimiento no puede cruzar un evento (el THROW deshace la anulacion)
    IF @estado <> 3
       AND EXISTS (SELECT 1 FROM planta.EstadosEquipo WHERE equipo_num = @equipo_num AND estado = 4 AND anulada_en IS NULL AND fin = @inicio)
       AND EXISTS (SELECT 1 FROM planta.EstadosEquipo WHERE equipo_num = @equipo_num AND estado = 3 AND anulada_en IS NULL
                   AND inicio < ISNULL(@fin, '9999-12-31') AND ISNULL(fin, '9999-12-31') > @inicio)
        THROW 50409, N'El mantenimiento anterior se cruzaria con un evento.', 1;
    IF @estado <> 3
        UPDATE planta.EstadosEquipo SET fin = @fin WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND fin = @inicio;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT * FROM gas.EstadosDetalle WHERE estado_id = @estado_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @id_texto = CONCAT((SELECT codigo FROM planta.Equipos WHERE equipo_num = @equipo_num), N' ', @estado_id);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'GAS_ESTADO_ANULAR', 'EstadosEquipo', @id_texto, @antes, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT d.*, CAST(0 AS BIT) AS repetida FROM gas.EstadosDetalle d WHERE d.estado_id = @estado_id;
END
GO
