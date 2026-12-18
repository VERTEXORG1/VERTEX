SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_repuestos_intervencion.sql  (F07, esquema v2; version de R__sp_vx_intervencion_repuestos_guardar.sql)
-- ESCRITA, SIN APLICAR. Fija los repuestos usados por una orden: reemplaza mantenimiento.RepuestosIntervencion de la orden. Misma logica y errores (50400/50403/50404/50409).
--   @repuestos JSON [{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2,"sin_existencia":1},{"repuesto_id":3,"cantidad":1}]
-- CAMBIOS DE FIRMA: @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT; "repuesto_id" del JSON es ahora smallint de mantenimiento.Repuestos (los ids viejos cambiaron: V057, #mRep).
--   La columna vieja `cantidad` es mantenimiento.RepuestosIntervencion.cantidad_usada (la cantidad_programada no se toca aqui; se conserva la que ya tuviera cada repuesto de la orden).
--   El JSON sigue usando la clave "cantidad" y la respuesta devuelve `cantidad` (= cantidad_usada).
-- Audita INTERVENCION_REPUESTOS_GUARDAR. Devuelve: repuesto_id, codigo, nombre, cantidad, sin_existencia.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_repuestos_intervencion;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_repuestos_intervencion
    @actor_id         UNIQUEIDENTIFIER,
    @intervencion_num INT,
    @repuestos        NVARCHAR(MAX),
    @ip_origen        VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@intervencion_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'INTERVENCION_REPUESTOS_GUARDAR', 'IntervencionRepuestos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @repuestos IS NULL OR ISJSON(@repuestos) = 0
        THROW 50400, N'Los repuestos no tienen el formato esperado.', 1;

    DECLARE @r TABLE (repuesto_id SMALLINT NULL, codigo VARCHAR(30) NULL, nombre NVARCHAR(150) NULL, cantidad DECIMAL(9, 2) NULL, sin_existencia BIT NULL);
    INSERT INTO @r (repuesto_id, codigo, nombre, cantidad, sin_existencia)
    SELECT re.repuesto_id, re.codigo, re.nombre, TRY_CAST(j.cantidad AS DECIMAL(9, 2)), ISNULL(TRY_CAST(j.sin_existencia AS BIT), 0)
    FROM OPENJSON(@repuestos) WITH (repuesto_id SMALLINT '$.repuesto_id', codigo VARCHAR(30) '$.codigo', cantidad NVARCHAR(20) '$.cantidad',
                                    sin_existencia NVARCHAR(5) '$.sin_existencia') j
    LEFT JOIN mantenimiento.Repuestos re ON re.activo = 1 AND (re.repuesto_id = j.repuesto_id OR (j.repuesto_id IS NULL AND re.codigo = j.codigo));
    IF EXISTS (SELECT 1 FROM @r WHERE repuesto_id IS NULL)
        THROW 50400, N'Hay repuestos inexistentes o inactivos.', 1;
    IF EXISTS (SELECT 1 FROM @r WHERE cantidad IS NULL OR cantidad <= 0)
        THROW 50400, N'La cantidad de cada repuesto debe ser mayor que cero.', 1;
    IF EXISTS (SELECT repuesto_id FROM @r GROUP BY repuesto_id HAVING COUNT(*) > 1)
        THROW 50400, N'Un repuesto aparece mas de una vez.', 1;

    BEGIN TRANSACTION;
    DECLARE @estado VARCHAR(16) = (SELECT estado FROM mantenimiento.Intervenciones WITH (UPDLOCK, HOLDLOCK) WHERE intervencion_num = @intervencion_num);
    IF @estado IS NULL THROW 50404, N'La orden no existe.', 1;
    IF @estado = 'ANULADA' THROW 50409, N'La orden esta anulada.', 1;

    -- Se conserva la cantidad_programada de los repuestos que ya estaban en la orden
    DECLARE @prog TABLE (repuesto_id SMALLINT PRIMARY KEY, cantidad_programada DECIMAL(9, 2) NULL);
    INSERT INTO @prog (repuesto_id, cantidad_programada) SELECT repuesto_id, cantidad_programada FROM mantenimiento.RepuestosIntervencion WHERE intervencion_num = @intervencion_num;

    DECLARE @antes NVARCHAR(MAX) = (SELECT re.codigo, ir.cantidad_usada AS cantidad, ir.sin_existencia FROM mantenimiento.RepuestosIntervencion ir JOIN mantenimiento.Repuestos re ON re.repuesto_id = ir.repuesto_id
                                    WHERE ir.intervencion_num = @intervencion_num FOR JSON PATH);
    DELETE FROM mantenimiento.RepuestosIntervencion WHERE intervencion_num = @intervencion_num;
    INSERT INTO mantenimiento.RepuestosIntervencion (intervencion_num, repuesto_id, cantidad_programada, cantidad_usada, sin_existencia)
    SELECT @intervencion_num, r.repuesto_id, p.cantidad_programada, r.cantidad, r.sin_existencia FROM @r r LEFT JOIN @prog p ON p.repuesto_id = r.repuesto_id;
    -- Los programados que ya no vienen se conservan solo con su cantidad programada (no se pierde lo previsto)
    INSERT INTO mantenimiento.RepuestosIntervencion (intervencion_num, repuesto_id, cantidad_programada, cantidad_usada, sin_existencia)
    SELECT @intervencion_num, p.repuesto_id, p.cantidad_programada, NULL, 0 FROM @prog p
    WHERE p.cantidad_programada IS NOT NULL AND NOT EXISTS (SELECT 1 FROM @r r WHERE r.repuesto_id = p.repuesto_id);
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, cantidad, sin_existencia FROM @r FOR JSON PATH);
    DECLARE @motivo NVARCHAR(300) = CONCAT((SELECT COUNT(*) FROM @r), N' repuestos, ', (SELECT COUNT(*) FROM @r WHERE sin_existencia = 1), N' sin existencia');
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'INTERVENCION_REPUESTOS_GUARDAR', 'IntervencionRepuestos', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT repuesto_id, codigo, nombre, cantidad, sin_existencia FROM @r ORDER BY codigo;
END
GO
