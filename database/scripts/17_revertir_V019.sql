SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 17_revertir_V019.sql
-- Deja la base como estaba antes de V019 (variables descritas, ParametrosHistorial, UmbralesInversor, correcciones).
-- Orden: revertir antes V020 (usa Variables.variable_num). Borra ParametrosHistorial y UmbralesInversor.
-- Restaura los valores anteriores solo si todavia tienen el valor que puso V019 (no pisa cambios hechos despues).
-- Las claves que V019 pudo crear en bases que no las tenian (UMBRAL_ACTUALIDAD_MIN, HORAS_CICLO_OBJETIVO, INTERVALO_REGISTRO_MIN,
-- TOLERANCIA_HUECO_MIN, BATERIA_AVISO_PCT) quedan con el valor anterior, no se borran.
-- Re-ejecutable.
-- ============================================================
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.LecturasInversor5min', 'U') IS NOT NULL OR OBJECT_ID('dbo.LecturasInversorExtra', 'U') IS NOT NULL
    THROW 50020, N'Revertir antes V020 (LecturasInversorExtra referencia Variables.variable_num).', 1;
GO

-- 1. Tablas nuevas
DROP TRIGGER IF EXISTS dbo.TR_UmbInv_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_ParamHist_no_borrar;
DROP TABLE IF EXISTS dbo.UmbralesInversor;
DROP TABLE IF EXISTS dbo.ParametrosHistorial;
GO

-- 2. Valores de configuracion
UPDATE dbo.ConfiguracionSistema SET valor = N'A', actualizado_en = SYSUTCDATETIME() WHERE clave = 'OPCION_CAPTURA' AND valor = N'B';
UPDATE dbo.ConfiguracionSistema SET valor = N'6', actualizado_en = SYSUTCDATETIME(),
       descripcion = N'Minutos sin dato para considerar estado DESACTUALIZADO.'
WHERE clave = 'UMBRAL_ACTUALIDAD_MIN' AND valor = N'12';
UPDATE dbo.ConfiguracionSistema SET valor = N'720', actualizado_en = SYSUTCDATETIME(),
       descripcion = N'Horas objetivo por ciclo. 90 dias * 8h/dia. PROVISIONAL.'
WHERE clave = 'HORAS_CICLO_OBJETIVO' AND valor = N'2160';
GO
UPDATE dbo.ConfiguracionCalculo SET valor = N'1',
       descripcion = N'Intervalo normal entre registros, en minutos. Dispositivo real y datos demo: 1 minuto.'
WHERE clave = 'INTERVALO_REGISTRO_MIN' AND valor = N'5';
UPDATE dbo.ConfiguracionCalculo SET
       descripcion = N'Diferencia maxima de event_time entre registros consecutivos, en minutos, que se acepta como paquetes perdidos. Un hueco MAYOR a 30 min es MANTENIMIENTO; uno de 30 min o menos conserva el estado del registro anterior.'
WHERE clave = 'TOLERANCIA_HUECO_MIN';
UPDATE dbo.ConfiguracionCalculo SET
       descripcion = N'Corriente (A) igual o menor se trata como corriente 0 (motor apagado). Si el registro no trae corriente, se usa ESTADO_MOTOR = 0.'
WHERE clave = 'CORRIENTE_CERO_MAX';
GO
UPDATE cv SET descripcion = N'Voltaje nominal de los equipos (V).'
FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id
WHERE v.codigo = 'VOLTAJE_MOTOR' AND cv.clave = 'NOMINAL';
UPDATE cv SET valor = N'1', descripcion = NULL
FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id
WHERE v.codigo = 'VIBRACION_MOT' AND cv.clave = 'HABILITADO';
GO
DELETE FROM dbo.ConfiguracionSistema
WHERE clave IN ('BALIZA_PILA_AVISO_PCT', 'RSSI_DEBIL_DBM', 'RSSI_META_DBM', 'PREVENTIVO_TOLERANCIA_DIAS', 'IVA_PCT',
                'PROD_UMBRAL_PERDIDA_PCT', 'SEDIM_PICO_FACTOR', 'SEDIM_DESCONEXION_MIN', 'SEDIM_DESCONEXION_MAX', 'POSTURA_MANT_MIN',
                'FREC_CAMBIO_MIN_HZ', 'TENSION_BUS_DC_MIN_PCT', 'SENAL_HUECO_INTERVALOS', 'SENAL_TOTAL_PCT', 'SESION_VENTANA_SONDA_MIN',
                'RETENCION_DETALLE', 'CIERRE_DESTINOS_REQUERIDOS', 'CRUDO_RETENCION_DIAS', 'RETENCION_TOTALES_ANOS');
GO

-- 3. Mapa del GA500 y variables nuevas (el mapa tiene trigger "no borrar": se desactiva solo para esta limpieza)
IF OBJECT_ID('dbo.TR_MapaReg_no_borrar', 'TR') IS NOT NULL
    DISABLE TRIGGER dbo.TR_MapaReg_no_borrar ON dbo.MapaRegistrosInversor;
GO
DELETE r FROM dbo.MapaRegistrosInversor r
JOIN dbo.Variables v ON v.variable_id = r.variable_id
WHERE v.codigo IN ('ESTADO_BITS', 'FALLA_GRUPOS', 'FRECUENCIA_REF', 'BUS_DC', 'PAR_PCT', 'T_DISIPADOR', 'ARRANQUES', 'KWH_CONTADOR',
                   'HORAS_INVERSOR', 'HORAS_VENTILADOR', 'FALLA_CODIGO', 'ALARMA_CODIGO', 'SOBRECARGA_TERMICA', 'PICO_CORRIENTE',
                   'CORRIENTE_NOM_INVERSOR');
GO
IF OBJECT_ID('dbo.TR_MapaReg_no_borrar', 'TR') IS NOT NULL
    ENABLE TRIGGER dbo.TR_MapaReg_no_borrar ON dbo.MapaRegistrosInversor;
GO
DELETE FROM dbo.Variables
WHERE codigo IN ('ESTADO_BITS', 'FALLA_GRUPOS', 'FRECUENCIA_REF', 'BUS_DC', 'PAR_PCT', 'T_DISIPADOR', 'ARRANQUES', 'KWH_CONTADOR',
                 'HORAS_INVERSOR', 'HORAS_VENTILADOR', 'FALLA_CODIGO', 'ALARMA_CODIGO', 'SOBRECARGA_TERMICA', 'PICO_CORRIENTE',
                 'CORRIENTE_NOM_INVERSOR', 'CORRIENTE_MOTOR_PROGRAMADA', 'VELOCIDAD_ESTIMADA', 'ENERGIA_INTERVALO', 'SEG_MARCHA',
                 'CARGA_PCT', 'ANOMALIA_IDX', 'RSSI', 'REINICIO_CAUSA', 'COLA_LECTURAS', 'ERRORES_MODBUS', 'T_NODO', 'V_ALIM_NODO');
GO

-- 4. Variables existentes: nombres y estados originales
UPDATE dbo.Variables
SET codigo = 'FRECUENCIA_RED', nombre = N'Frecuencia de red el' + NCHAR(233) + N'ctrica',
    descripcion = N'Frecuencia de la red de alimentaci' + NCHAR(243) + N'n (Colombia: 60 Hz)'
WHERE codigo = 'FRECUENCIA_SALIDA';
UPDATE dbo.Variables SET estado = 'HABILITADA' WHERE codigo IN ('VIBRACION_MOT', 'RPM_MOTOR');
GO

-- 5. Columnas de Variables (de los defaults y checks a las columnas)
IF OBJECT_ID(N'dbo.UQ_Var_num')     IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT UQ_Var_num;
IF OBJECT_ID(N'dbo.CK_Var_fuente')  IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT CK_Var_fuente;
IF OBJECT_ID(N'dbo.CK_Var_alcance') IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT CK_Var_alcance;
IF OBJECT_ID(N'dbo.DF_Var_fuente')  IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT DF_Var_fuente;
IF OBJECT_ID(N'dbo.DF_Var_alcance') IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT DF_Var_alcance;
IF OBJECT_ID(N'dbo.DF_Var_acum')    IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT DF_Var_acum;
IF OBJECT_ID(N'dbo.DF_Var_estim')   IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT DF_Var_estim;
IF OBJECT_ID(N'dbo.DF_Var_escala')  IS NOT NULL ALTER TABLE dbo.Variables DROP CONSTRAINT DF_Var_escala;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.Variables DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.Variables')
  AND c.name IN (N'variable_num', N'fuente', N'alcance', N'es_acumulador', N'es_estimada', N'columna_lectura', N'escala');
EXEC (@sql);
GO

IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL
    DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('PARAMETRO_GUARDAR', 'UMBRAL_INVERSOR_GUARDAR');
GO
DELETE FROM dbo.schema_migrations WHERE version = 'V019';
PRINT '-- V019 revertida.';
GO
