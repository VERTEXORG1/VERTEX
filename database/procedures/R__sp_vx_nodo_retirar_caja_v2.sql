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
-- R__sp_vx_nodo_retirar_caja_v2.sql  (F07, esquema v2; version de R__sp_vx_nodo_retirar_caja.sql)
-- ESCRITA, SIN APLICAR. SIN DESTINO EN v2 (decision de sp_vx_caja_desactivar_v2): el ESP32 es parte de la caja (Cajas.mac NOT NULL), no se «retira». Para cambiar de ESP32: sp_vx_nodo_asignar_caja_v2; para dejar de usar la caja: sp_vx_caja_desactivar_v2.
-- Solo da un error claro al backend: verifica al actor (ADMINISTRADOR, 50403) y responde 50400. Firma igual.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_nodo_retirar_caja_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_retirar_caja_v2
    @actor_id  UNIQUEIDENTIFIER,
    @mac       VARCHAR(17),
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'NODO_RETIRAR_CAJA', 'Cajas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    THROW 50400, N'En v2 el ESP32 es parte de la caja y no se retira: para cambiarlo use sp_vx_nodo_asignar_caja_v2; para dejar de usar la caja, sp_vx_caja_desactivar_v2.', 1;
END
GO
SET NOEXEC OFF;
GO
