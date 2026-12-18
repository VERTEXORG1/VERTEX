SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sistema.restablecer_demo.sql  (F07, esquema v2; version de R__sp_vx_restablecer_demo.sql)
-- ESCRITA, SIN APLICAR. Restablece los datos de uso de la DEMO a lo sembrado: borra las intervenciones NO sembradas (origen <> 'MINADO' y hallazgos no SEED:) con sus personal/repuestos/historial de planes,
-- suelta sus referencias (Paros, AsignacionesEquipo) y borra los ciclos de motor (clase C) que nacieron de ellas, reabriendo el ultimo ciclo de cada motor que se quede sin ciclo activo. No toca usuarios, roles,
-- secciones, equipos ni variables. Audita RESTABLECER_DEMO.
-- Solo con el interruptor demo (sistema.modo_demo_activo() = 1; antes DB_NAME() = 'VERTEX_DEMO'): 50400 si no. Solo ADMINISTRADOR (50403; el permiso DEMO_RESTABLECER viejo no existe en v2).
-- QUITADO: AutorizacionesOperacion (eliminada: VERTEX mide, no autoriza), MedicionesModificacion / Mediciones / ResultadosIndividuales (eliminadas; no hay ediciones de lecturas ni resultados que restaurar).
-- Firma igual (@usuario_id). Devuelve resultado, timestamp_utc, mensaje. Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE sistema.restablecer_demo;
-- ============================================================
CREATE OR ALTER PROCEDURE sistema.restablecer_demo
    @usuario_id UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF sistema.modo_demo_activo() <> 1
        THROW 50400, N'sistema.restablecer_demo: operacion solo permitida con el modo demo activo.', 1;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @usuario_id, 'ADMINISTRADOR', 'RESTABLECER_DEMO', 'Sistema', NULL, NULL, @username OUTPUT, @contexto OUTPUT;

    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @borrar TABLE (intervencion_num INT PRIMARY KEY);
        INSERT INTO @borrar (intervencion_num)
        SELECT intervencion_num FROM mantenimiento.Intervenciones WHERE origen <> 'MINADO' AND ISNULL(hallazgos, N'') NOT LIKE N'SEED:%';

        UPDATE bandeja.Paros SET intervencion_num = NULL WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);
        UPDATE planta.AsignacionesEquipo SET intervencion_num = NULL WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);
        DELETE FROM mantenimiento.PersonalIntervencion WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);
        DELETE FROM mantenimiento.RepuestosIntervencion WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);
        DELETE FROM produccion.HistorialPlanes WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);
        DELETE FROM mantenimiento.CiclosMotor WHERE clase = 'C' AND intervencion_num IN (SELECT intervencion_num FROM @borrar);
        DECLARE @ciclos_reabiertos INT;
        UPDATE c SET activo = 1, fin = NULL
        FROM mantenimiento.CiclosMotor c
        JOIN (SELECT motor_id, MAX(ciclo) AS ultimo FROM mantenimiento.CiclosMotor WHERE clase = 'C' GROUP BY motor_id) u ON u.motor_id = c.motor_id AND u.ultimo = c.ciclo
        WHERE c.clase = 'C' AND c.activo = 0
          AND NOT EXISTS (SELECT 1 FROM mantenimiento.CiclosMotor a WHERE a.clase = 'C' AND a.motor_id = c.motor_id AND a.activo = 1);
        SET @ciclos_reabiertos = @@ROWCOUNT;
        DECLARE @n_int INT = (SELECT COUNT(*) FROM @borrar);
        DELETE FROM mantenimiento.Intervenciones WHERE intervencion_num IN (SELECT intervencion_num FROM @borrar);

        DECLARE @despues NVARCHAR(MAX) = (SELECT @n_int AS intervenciones_borradas, @ciclos_reabiertos AS ciclos_reabiertos FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        EXEC seguridad.auditar @usuario_id, @username, @contexto, 'RESTABLECER_DEMO', 'Sistema', NULL, NULL, @despues, N'Demo restablecida a estado inicial de seeds.', NULL;
        COMMIT TRANSACTION;

        SELECT 'DEMO_RESTABLECIDA' AS resultado, SYSUTCDATETIME() AS timestamp_utc, 'Base demo restablecida al estado sembrado.' AS mensaje;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END
GO
