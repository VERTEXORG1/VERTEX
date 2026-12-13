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
-- R__sp_vx_medidor_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_medidor_guardar.sql)
-- ESCRITA, SIN APLICAR. SIN DESTINO EN v2 (duda de diseno): MedidoresEnergia fue absorbida por v2.LecturasMedidorEnergia (el medidor es medidor_codigo + alcance + sistema_id de cada lectura); no hay donde guardar un medidor sin lectura ni desactivarlo.
-- Solo da un error claro al backend: verifica al actor (ADMINISTRADOR, 50403) y responde 50400. Recomendacion: quitar el endpoint y usar sp_vx_medidor_lectura_registrar_v2; si se quiere catalogo de medidores, crear v2.Medidores en una migracion.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_medidor_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_medidor_guardar_v2
    @actor_id   UNIQUEIDENTIFIER,
    @codigo     VARCHAR(20),
    @alcance    VARCHAR(6),
    @motivo     NVARCHAR(300),
    @sistema_id SMALLINT    = NULL,
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'MEDIDOR_GUARDAR', 'LecturasMedidorEnergia', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    THROW 50400, N'En v2 los medidores no se guardan aparte: registre la lectura con sp_vx_medidor_lectura_registrar_v2 (el medidor es su codigo).', 1;
END
GO
SET NOEXEC OFF;
GO
