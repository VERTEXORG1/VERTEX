SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.corregir_descargue.sql  (V111)
-- Corrige (o cierra, con @fin) un descargue vigente con los valores nuevos COMPLETOS. Lo anterior queda anulado.
-- Excepcion, la lista de tanques: @destinos NULL conserva los anotados (regla en gas.registrar_descargue) y '[]' los quita; asi, cerrar enviando @fin no
-- los pierde. @galones y @propano_pct si van completos: NULL borra el dato (no se les aplica esa regla).
-- Permisos, errores y reintentos: los de gas.registrar_descargue. REVERSA: DROP PROCEDURE gas.corregir_descargue;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.corregir_descargue
    @actor_id     UNIQUEIDENTIFIER,
    @descargue_id INT,
    @inicio       DATETIME2(3),
    @clave        UNIQUEIDENTIFIER,
    @fin          DATETIME2(3)  = NULL,
    @galones      DECIMAL(9, 3) = NULL,
    @propano_pct  DECIMAL(9, 3) = NULL,
    @destinos     NVARCHAR(MAX) = NULL,
    @ip_origen    VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @descargue_id IS NULL THROW 50400, N'Indique el descargue que se corrige.', 1;
    EXEC gas.registrar_descargue @actor_id = @actor_id, @inicio = @inicio, @clave = @clave, @fin = @fin, @galones = @galones,
         @propano_pct = @propano_pct, @destinos = @destinos, @ip_origen = @ip_origen, @reemplaza_a = @descargue_id;
END
GO
