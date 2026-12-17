:on error exit
-- ============================================================
-- aplicar_V088.sql  (permisos por rol). Modo SQLCMD. Ejecutar DESDE la carpeta database (las rutas :r son relativas):
--   cd 06_PROYECTO\database
--   sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i scripts\aplicar_V088.sql
-- Orden: migracion V088 (rol GERENTE y matriz), funcion de nivel, actor (la usa), guardado por rol y por usuario, y los procedimientos que pasan a @pestanas
-- (BANDEJA, MANTENIMIENTO, PRODUCCION, GRAFICAS). Aplicado en VERTEX_V2 local el 16/12/2026. Cada archivo es re-ejecutable.
-- ============================================================
:r migrations/V088__v2_permisos_por_rol.sql
:r procedures/R__fn_vx_nivel_pestana_v2.sql
:r procedures/R__sp_vx_actor_auditar_v2.sql
:r procedures/R__sp_vx_permisos_rol_guardar_v2.sql
:r procedures/R__sp_vx_permisos_pestana_guardar_v2.sql
:r procedures/R__sp_vx_caso_gestionar_v2.sql
:r procedures/R__sp_vx_paro_clasificar_v2.sql
:r procedures/R__sp_vx_cambio_estado_clasificar_v2.sql
:r procedures/R__sp_vx_registrar_intervencion_v2.sql
:r procedures/R__sp_vx_ordenes_cargar_v2.sql
:r procedures/R__sp_vx_ordenes_confirmar_v2.sql
:r procedures/R__sp_vx_produccion_programa_cargar_v2.sql
:r procedures/R__sp_vx_programa_modificar_v2.sql
:r procedures/R__sp_vx_produccion_lote_accion_v2.sql
:r procedures/R__sp_vx_produccion_m2_guardar_v2.sql
:r procedures/R__sp_vx_produccion_lote_cerrar_v2.sql
:r procedures/R__sp_vx_calendario_lineas_guardar_v2.sql
:r procedures/R__sp_vx_capacidad_linea_formato_guardar_v2.sql
:r procedures/R__sp_vx_formato_guardar_v2.sql
:r procedures/R__sp_vx_lote_siguiente_elegir_v2.sql
:r procedures/R__sp_vx_producto_guardar_v2.sql
:r procedures/R__sp_vx_grafica_vista_v2.sql
GO
PRINT N'V088 aplicada.';
