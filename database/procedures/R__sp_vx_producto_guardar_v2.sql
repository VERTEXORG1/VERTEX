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
-- R__sp_vx_producto_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_producto_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un producto (v2.ProduccionProductos). @producto_id NULL = alta; con id = edicion.
--   @nombre obligatorio al crear; unico sin distinguir mayusculas (50409); al editar NULL = sin cambio. @activo baja logica (NULL = sin cambio; al crear NULL = 1).
--   @motivo opcional: si no llega, texto automatico («Producto creado/editado: nombre»).
-- Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088) (50403, DENEGADO auditado). Producto inexistente: 50404. Falta nombre al crear: 50400. Audita PROD_PRODUCTO_GUARDAR (antes/despues).
-- Sin cambios reales al editar: cambio = 0 y no audita. Devuelve: producto_id, nombre, activo, creado (0/1), cambio (0/1).
-- CAMBIOS DE FIRMA: QUITADOS @espesor_mm, @esmalte_g_m2 y @absorcion (v2.ProduccionProductos solo tiene nombre y activo; el formulario de admin-tablas solo envia nombre y activo).
--   Columnas de salida espesor_mm / esmalte_g_m2 / absorcion ya no existen. @nombre NVARCHAR(200) (columna v2). Actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_producto_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_producto_guardar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @producto_id INT           = NULL,
    @nombre      NVARCHAR(200) = NULL,
    @activo      BIT           = NULL,
    @ip_origen   VARCHAR(45)   = NULL,
    @motivo      NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(400) = ISNULL(@nombre, CAST(@producto_id AS NVARCHAR(100)));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, 'PROD_PRODUCTO_GUARDAR', 'ProduccionProductos', @id_texto, @ip_origen,
                                      @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @producto_id IS NULL AND @nombre IS NULL
        THROW 50400, N'Para crear un producto indica el nombre.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @id INT = @producto_id, @creado BIT = 0, @cambio BIT = 1, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);

        IF @nombre IS NOT NULL
           AND EXISTS (SELECT 1 FROM v2.ProduccionProductos WITH (UPDLOCK, HOLDLOCK)
                       WHERE nombre = @nombre AND (@id IS NULL OR producto_id <> @id))
            THROW 50409, N'Ya existe un producto con ese nombre.', 1;

        IF @id IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM v2.ProduccionProductos WITH (UPDLOCK, HOLDLOCK) WHERE producto_id = @id)
                THROW 50404, N'El producto no existe.', 1;
            SET @antes = (SELECT nombre, activo FROM v2.ProduccionProductos WHERE producto_id = @id
                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            UPDATE v2.ProduccionProductos
            SET nombre = ISNULL(@nombre, nombre), activo = ISNULL(@activo, activo)
            WHERE producto_id = @id;
            SET @despues = (SELECT nombre, activo FROM v2.ProduccionProductos WHERE producto_id = @id
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            IF @antes = @despues SET @cambio = 0;
        END
        ELSE
        BEGIN
            INSERT INTO v2.ProduccionProductos (nombre, activo) VALUES (@nombre, ISNULL(@activo, 1));
            SET @id = SCOPE_IDENTITY(); SET @creado = 1;
            SET @despues = (SELECT nombre, activo FROM v2.ProduccionProductos WHERE producto_id = @id
                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        END

        IF @cambio = 1
        BEGIN
            DECLARE @nom_final NVARCHAR(200) = (SELECT nombre FROM v2.ProduccionProductos WHERE producto_id = @id);
            SET @motivo = ISNULL(@motivo, CASE WHEN @creado = 1 THEN CONCAT(N'Producto creado: ', @nom_final) ELSE CONCAT(N'Producto editado: ', @nom_final) END);
            DECLARE @ent NVARCHAR(400) = CAST(@id AS NVARCHAR(100));
            EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_PRODUCTO_GUARDAR', 'ProduccionProductos', @ent,
                                      @antes, @despues, @motivo, @ip_origen;
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    SELECT p.producto_id, p.nombre, p.activo, @creado AS creado, @cambio AS cambio
    FROM v2.ProduccionProductos p WHERE p.producto_id = @id;
END
GO
SET NOEXEC OFF;
GO
