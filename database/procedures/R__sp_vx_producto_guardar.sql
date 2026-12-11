SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_producto_guardar.sql  (F07, mejoras 20 y 22; requiere V046 y V047)
-- Alta o edicion de un producto (dbo.ProduccionProductos). @producto_id NULL = alta; con id = edicion.
--   @nombre         obligatorio al crear; unico sin distinguir mayusculas (50409); hasta 100. Al editar NULL = sin cambio.
--   @espesor_mm     > 0 (DECIMAL(4,1)); @esmalte_g_m2 > 0 (DECIMAL(6,1)); @absorcion hasta 20 caracteres.
--                   NULL = sin cambio al editar (opcionales al crear).
--   @activo         baja logica (V047): 1 activo, 0 inactivo. NULL = sin cambio al editar; al crear NULL = 1.
--   @motivo         opcional: si no llega, texto automatico («Producto creado/editado: nombre»).
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403, DENEGADO auditado). Producto inexistente: 50404. Valor invalido: 50400.
-- Audita PROD_PRODUCTO_GUARDAR con antes/despues. Sin cambios reales al editar: cambio = 0 y no audita.
-- Devuelve: producto_id, nombre, espesor_mm, esmalte_g_m2, absorcion, activo, creado (0/1), cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_producto_guardar
    @actor_id      UNIQUEIDENTIFIER,
    @producto_id   INT = NULL,
    @nombre        NVARCHAR(100) = NULL,
    @espesor_mm    DECIMAL(4, 1) = NULL,
    @esmalte_g_m2  DECIMAL(6, 1) = NULL,
    @absorcion     VARCHAR(20) = NULL,
    @activo        BIT = NULL,
    @ip_origen     VARCHAR(45) = NULL,
    @motivo        NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nombre    = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @absorcion = NULLIF(LTRIM(RTRIM(@absorcion)), '');
    SET @motivo    = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = ISNULL(@nombre, CAST(@producto_id AS NVARCHAR(100)));
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_PRODUCTO_GUARDAR', 'ProduccionProductos', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @espesor_mm IS NOT NULL AND @espesor_mm <= 0
        THROW 50400, N'El espesor debe ser mayor que cero.', 1;
    IF @esmalte_g_m2 IS NOT NULL AND @esmalte_g_m2 <= 0
        THROW 50400, N'El esmalte (g/m2) debe ser mayor que cero.', 1;
    IF @producto_id IS NULL AND @nombre IS NULL
        THROW 50400, N'Para crear un producto indica el nombre.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @id INT = @producto_id, @creado BIT = 0, @cambio BIT = 1, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);

        IF EXISTS (SELECT 1 FROM dbo.ProduccionProductos WITH (UPDLOCK, HOLDLOCK)
                   WHERE nombre = @nombre AND (@id IS NULL OR producto_id <> @id))
            THROW 50409, N'Ya existe un producto con ese nombre.', 1;

        IF @id IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @id)
                THROW 50404, N'El producto no existe.', 1;
            SET @antes = (SELECT nombre, espesor_mm, esmalte_g_m2, absorcion, activo FROM dbo.ProduccionProductos WHERE producto_id = @id
                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            UPDATE dbo.ProduccionProductos
            SET nombre = ISNULL(@nombre, nombre), espesor_mm = ISNULL(@espesor_mm, espesor_mm),
                esmalte_g_m2 = ISNULL(@esmalte_g_m2, esmalte_g_m2), absorcion = ISNULL(@absorcion, absorcion),
                activo = ISNULL(@activo, activo)
            WHERE producto_id = @id;
            SET @despues = (SELECT nombre, espesor_mm, esmalte_g_m2, absorcion, activo FROM dbo.ProduccionProductos WHERE producto_id = @id
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            IF @antes = @despues SET @cambio = 0;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.ProduccionProductos (nombre, espesor_mm, esmalte_g_m2, absorcion, activo)
            VALUES (@nombre, @espesor_mm, @esmalte_g_m2, @absorcion, ISNULL(@activo, 1));
            SET @id = SCOPE_IDENTITY(); SET @creado = 1;
            SET @despues = (SELECT nombre, espesor_mm, esmalte_g_m2, absorcion, activo FROM dbo.ProduccionProductos WHERE producto_id = @id
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        END

        IF @cambio = 1
        BEGIN
            DECLARE @nom_final NVARCHAR(100) = (SELECT nombre FROM dbo.ProduccionProductos WHERE producto_id = @id);
            SET @motivo = ISNULL(@motivo, CASE WHEN @creado = 1 THEN CONCAT(N'Producto creado: ', @nom_final) ELSE CONCAT(N'Producto editado: ', @nom_final) END);
            DECLARE @ent NVARCHAR(100) = CAST(@id AS NVARCHAR(100));
            EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_PRODUCTO_GUARDAR', 'ProduccionProductos', @ent,
                                          @antes, @despues, @motivo, @ip_origen;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT p.producto_id, p.nombre, p.espesor_mm, p.esmalte_g_m2, p.absorcion, p.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.ProduccionProductos p WHERE p.producto_id = @id;
END
GO
