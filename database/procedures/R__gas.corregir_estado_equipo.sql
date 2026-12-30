SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.corregir_estado_equipo.sql  (V110/V111)
-- Corrige un estado vigente con los valores nuevos COMPLETOS (@fin NULL = sigue). El equipo se conserva y la fila anterior queda anulada.
-- Permisos, errores y reintentos: los de gas.registrar_estado_equipo. REVERSA: DROP PROCEDURE gas.corregir_estado_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.corregir_estado_equipo
    @actor_id           UNIQUEIDENTIFIER,
    @estado_id          INT,
    @estado             TINYINT,
    @inicio             DATETIME2(3),
    @clave              UNIQUEIDENTIFIER,
    @fin                DATETIME2(3)   = NULL,
    @tipo_evento        VARCHAR(80)    = NULL,
    @contraparte_codigo VARCHAR(30)    = NULL,
    @consumo_m3h        DECIMAL(9, 3)  = NULL,
    @porcentaje         DECIMAL(9, 3)  = NULL,
    @caudal_gal_h       DECIMAL(12, 3) = NULL,
    @ip_origen          VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @estado_id IS NULL THROW 50400, N'Indique el registro que se corrige.', 1;
    DECLARE @equipo_codigo VARCHAR(30) = (SELECT equipo_codigo FROM gas.EstadosDetalle WHERE estado_id = @estado_id);
    IF @equipo_codigo IS NULL THROW 50404, N'El registro no existe.', 1;
    EXEC gas.registrar_estado_equipo @actor_id = @actor_id, @equipo_codigo = @equipo_codigo, @estado = @estado, @inicio = @inicio, @clave = @clave,
         @fin = @fin, @tipo_evento = @tipo_evento, @contraparte_codigo = @contraparte_codigo, @consumo_m3h = @consumo_m3h, @porcentaje = @porcentaje,
         @caudal_gal_h = @caudal_gal_h, @ip_origen = @ip_origen, @reemplaza_a = @estado_id;
END
GO
