-- Registra en sistema.MigracionesAplicadas las migraciones V032-V088 que se aplicaron sin anotarse (17/12/2026).
-- Solo bitácora: no cambia esquema ni datos. Idempotente. Requiere V086 aplicada (bitácora en v2).
-- Uso: sqlcmd ... -d <base> -i database/scripts/registrar_migraciones_V032_V088.sql
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO') THROW 50900, N'Base no permitida.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL THROW 50901, N'Falta V086: la bitácora no está en v2.', 1;

DECLARE @m TABLE (version NVARCHAR(10) PRIMARY KEY, nombre NVARCHAR(200));
INSERT INTO @m VALUES
 (N'V032',N'regla_sonda_huerfanas_y_alarma'),(N'V033',N'registro_minado'),(N'V034',N'corte_produccion_por_mes'),
 (N'V035',N'causa_cambio_referencia'),(N'V036',N'sensor_piezas_fin_de_linea'),(N'V037',N'piezas_por_nodo'),
 (N'V038',N'calculo_por_sonda_y_kwh_por_equipo'),(N'V039',N'eventos_sonda_postura_y_conexion_por_sonda'),
 (N'V040',N'detector_relevos_incremental'),(N'V044',N'calidad_tercera_desactivada'),(N'V045',N'auditoria_accion_sonda_editar'),
 (N'V046',N'auditoria_acciones_usuario_producto_formato'),(N'V047',N'producto_activo'),(N'V048',N'espacio_lecturas_nodo_y_crudo'),
 (N'V049',N'v2_esquema_y_mapa_llaves'),(N'V050',N'v2_planta'),(N'V051',N'v2_equipos'),(N'V052',N'v2_lecturas'),
 (N'V053',N'v2_eventos'),(N'V054',N'v2_minado'),(N'V055',N'v2_motor_inversor_y_piezas'),(N'V056',N'v2_triggers'),
 (N'V057',N'v2_mantenimiento'),(N'V058',N'v2_produccion'),(N'V059',N'v2_energia_retencion'),(N'V070',N'v2_catalogos'),
 (N'V071',N'v2_usuarios_roles'),(N'V072',N'v2_parametros'),(N'V073',N'v2_permisos'),(N'V074',N'v2_auditoria_umbrales_fallas'),
 (N'V075',N'v2_resumen_diario_equipo'),(N'V076',N'v2_resumen_diario_caja'),(N'V077',N'v2_parametros_guardado_y_resumen'),
 (N'V078',N'v2_resumen_diario_llenado_inicial'),(N'V079',N'v2_resumen_diario_verificacion'),(N'V080',N'v2_vw_produccion_lote_mes_m2'),
 (N'V081',N'v2_indices_rendimiento_lecturas'),(N'V082',N'v2_grant_secuencia_lote'),(N'V083',N'v2_permisos_secuencia_lote'),
 (N'V084',N'v2_m2_esperados_calculada'),(N'V085',N'v2_parametro_sobrecarga_corte'),(N'V087',N'v2_casos_gestion'),
 (N'V088',N'v2_permisos_por_rol');

BEGIN TRAN;
INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
SELECT m.version, m.nombre + N' (aplicada antes del 17/12/2026, registrada después)',
       LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', m.version + N'__' + m.nombre), 2)), 0
FROM @m m WHERE NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas s WHERE s.version = m.version);
IF (SELECT COUNT(*) FROM sistema.MigracionesAplicadas s JOIN @m m ON m.version = s.version) <> 43
    THROW 50902, N'No quedaron las 43 migraciones registradas.', 1;
COMMIT;
SELECT COUNT(*) AS total_registradas, MAX(version) AS ultima FROM sistema.MigracionesAplicadas;
