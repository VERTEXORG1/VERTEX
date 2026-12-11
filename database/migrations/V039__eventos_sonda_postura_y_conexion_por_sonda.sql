SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V039__eventos_sonda_postura_y_conexion_por_sonda.sql   (F07 / Fase 1b-1, reglas del usuario 10/12/2026)
-- Solo parametros (no hay tablas ni columnas nuevas): garantiza el umbral parametrizado de la TEMPERATURA de la sonda como fuente de EVENTO.
--   * TEMPERATURA_MOT (LecturasInversor5min.temp_motor_prom_dc / 10, en C) ya tiene UMBRAL_MAX = 65 y HABILITADO = 1 en ConfiguracionVariables (V019);
--     fn_vx_umbral lo resuelve por inversor > modelo > general, y sp_vx_estados_recalcular / sp_vx_resumen_estados lo toman como marca de evento.
--     Aqui solo se repone si faltara (idempotente); no se pisa un valor ya cambiado.
--   * POSTURA ACOSTADO (EventosPostura) marca evento por registro: lo hacen los procedimientos (R__), sin parametro nuevo.
--   * PORCENTAJE_EVENTO (ConfiguracionCalculo = 30) no cambia: el ciclo con >= ese % de registros encendidos con marca queda en EVENTO como INDICADOR.
--   * POSTURA_MANT_MIN (30) ya existe en ConfiguracionSistema: queda para el mantenimiento automatico futuro; NO se activa.
-- Objetos reescritos en procedures/ (CREATE OR ALTER): fn_vx_ubicacion_cero_en (suma el movimiento manual), fn_vx_conexion_en y sp_vx_cambios_estado_detectar
--   (por sonda, sin TomaInversorHistorial), sp_vx_estados_recalcular, sp_vx_resumen_estados, fn_vx_estados_parametros (v3), sp_vx_equipo_mover,
--   y por modo demo: sp_vx_compilacion_mensual, sp_vx_archivo_mensual_registrar, sp_vx_produccion_lote_cerrar.
-- Sin reversa (dec. 112). Idempotente. Requiere V019, V024, V031, V038.
-- ============================================================
DECLARE @tmp UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'TEMPERATURA_MOT');
IF @tmp IS NULL
    PRINT '!! No existe la variable TEMPERATURA_MOT: no se repone el umbral.';
ELSE
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionVariables WHERE variable_id = @tmp AND clave = 'UMBRAL_MAX')
    BEGIN
        INSERT INTO dbo.ConfiguracionVariables (confvar_id, variable_id, clave, valor, descripcion)
        VALUES (NEWID(), @tmp, 'UMBRAL_MAX', N'65', N'Marca evento si la temperatura de la sonda del motor supera 65 C (V039; se cambia con sp_vx_umbral_inversor_guardar o aqui).');
        PRINT '++ TEMPERATURA_MOT UMBRAL_MAX = 65 repuesto.';
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionVariables WHERE variable_id = @tmp AND clave = 'HABILITADO')
    BEGIN
        INSERT INTO dbo.ConfiguracionVariables (confvar_id, variable_id, clave, valor, descripcion)
        VALUES (NEWID(), @tmp, 'HABILITADO', N'1', N'Evalua el umbral de la temperatura de la sonda (V039).');
        PRINT '++ TEMPERATURA_MOT HABILITADO = 1 repuesto.';
    END
END
GO
PRINT '-- V039 lista.';
GO
