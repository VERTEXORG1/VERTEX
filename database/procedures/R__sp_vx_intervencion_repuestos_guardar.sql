SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_intervencion_repuestos_guardar.sql  (F07 / S2, V025)
-- Fija los repuestos usados por una orden: reemplaza IntervencionRepuestos de la orden.
--   @repuestos JSON [{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2,"sin_existencia":1},{"repuesto_id":3,"cantidad":1}]
--   cantidad > 0; sin_existencia 1 = faltaba en almacen (alimenta «veces sin existencia»). Arreglo vacio = quita todo.
--   Orden inexistente 50404; ANULADA 50409; repuesto inexistente o inactivo, duplicado o cantidad no valida 50400.
-- Audita INTERVENCION_REPUESTOS_GUARDAR. Devuelve: repuesto_id, codigo, nombre, cantidad, sin_existencia.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_intervencion_repuestos_guardar
    @actor_id        UNIQUEIDENTIFIER,
    @intervencion_id UNIQUEIDENTIFIER,
    @repuestos       NVARCHAR(MAX),
    @ip_origen       VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@intervencion_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, 'INTERVENCION_REPUESTOS_GUARDAR', 'IntervencionRepuestos', @id_texto, @ip_origen,
                                                 @username OUTPUT, @contexto OUTPUT;
    IF @repuestos IS NULL OR ISJSON(@repuestos) = 0
        THROW 50400, N'Los repuestos no tienen el formato esperado.', 1;

    CREATE TABLE #r (repuesto_id INT, codigo VARCHAR(30) COLLATE DATABASE_DEFAULT, nombre NVARCHAR(150) COLLATE DATABASE_DEFAULT,
                     cantidad DECIMAL(9, 2), sin_existencia BIT);
    INSERT INTO #r (repuesto_id, codigo, nombre, cantidad, sin_existencia)
    SELECT re.repuesto_id, re.codigo, re.nombre, TRY_CAST(j.cantidad AS DECIMAL(9, 2)), ISNULL(TRY_CAST(j.sin_existencia AS BIT), 0)
    FROM OPENJSON(@repuestos) WITH (repuesto_id INT '$.repuesto_id', codigo VARCHAR(30) '$.codigo', cantidad NVARCHAR(20) '$.cantidad',
                                    sin_existencia NVARCHAR(5) '$.sin_existencia') j
    LEFT JOIN dbo.Repuestos re ON re.activo = 1 AND (re.repuesto_id = j.repuesto_id OR (j.repuesto_id IS NULL AND re.codigo = j.codigo));
    IF EXISTS (SELECT 1 FROM #r WHERE repuesto_id IS NULL)
        THROW 50400, N'Hay repuestos inexistentes o inactivos.', 1;
    IF EXISTS (SELECT 1 FROM #r WHERE cantidad IS NULL OR cantidad <= 0)
        THROW 50400, N'La cantidad de cada repuesto debe ser mayor que cero.', 1;
    IF EXISTS (SELECT repuesto_id FROM #r GROUP BY repuesto_id HAVING COUNT(*) > 1)
        THROW 50400, N'Un repuesto aparece mas de una vez.', 1;

    BEGIN TRANSACTION;
    DECLARE @estado VARCHAR(16) = (SELECT estado FROM dbo.IntervencionesMantenimiento WITH (UPDLOCK, HOLDLOCK) WHERE intervencion_id = @intervencion_id);
    IF @estado IS NULL THROW 50404, N'La orden no existe.', 1;
    IF @estado = 'ANULADA' THROW 50409, N'La orden esta anulada.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT re.codigo, ir.cantidad, ir.sin_existencia FROM dbo.IntervencionRepuestos ir JOIN dbo.Repuestos re ON re.repuesto_id = ir.repuesto_id
                                    WHERE ir.intervencion_id = @intervencion_id FOR JSON PATH);
    DELETE FROM dbo.IntervencionRepuestos WHERE intervencion_id = @intervencion_id;
    INSERT INTO dbo.IntervencionRepuestos (intervencion_id, repuesto_id, cantidad, sin_existencia) SELECT @intervencion_id, repuesto_id, cantidad, sin_existencia FROM #r;
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, cantidad, sin_existencia FROM #r FOR JSON PATH);
    DECLARE @motivo NVARCHAR(300) = CONCAT((SELECT COUNT(*) FROM #r), N' repuestos, ', (SELECT COUNT(*) FROM #r WHERE sin_existencia = 1), N' sin existencia');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INTERVENCION_REPUESTOS_GUARDAR', 'IntervencionRepuestos', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT repuesto_id, codigo, nombre, cantidad, sin_existencia FROM #r ORDER BY codigo;
END
GO
