:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V101__retirar_objetos_sin_uso.sql
-- Ejecutar en la base v2 (VERTEX_V2) con login administrador, despues de V100:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V101__retirar_objetos_sin_uso.sql
-- En el servidor solo con autorizacion aparte.
-- QUE HACE (idempotente): retira 52 objetos que la app no usa (29 procedimientos, 12 vistas y 11 funciones).
--   No toca ninguna tabla ni dato. Los DROP van en orden de dependencias: primero quien usa, despues lo usado.
-- GUARDA: si un modulo que no esta en la lista depende de alguno, THROW 50901 y no se borra nada.
--   (Las dependencias no ven SQL dinamico: se reviso aparte el 23/12/2026.)
-- REVERSA: recuperar desde git (commit 7793d82) los database/procedures/R__*.sql retirados y los bloques quitados de
--   R__planta.ResumenMensualEquipo.sql, R__planta.ubicacion_cero_vigente_en.sql y R__retencion.listar_compilaciones.sql, y aplicarlos
--   con scripts/aplicar_funciones_vistas_y_procedimientos.ps1 -Aplicar; luego DELETE sistema.MigracionesAplicadas WHERE version = N'V101';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
DECLARE @lista TABLE (nombre nvarchar(260) NOT NULL PRIMARY KEY);
INSERT INTO @lista (nombre) VALUES
    (N'bandeja.LotesFranjaRoja'),
    (N'bandeja.clasificar_evento_inversor'),
    (N'bandeja.reatribuir_lecturas_huerfanas'),
    (N'bandeja.resolver_interrupcion'),
    (N'bandeja.resolver_sesion'),
    (N'energia.listar_costos'),
    (N'graficas.SerieCorriente'),
    (N'graficas.obtener_grafica_mensual'),
    (N'graficas.obtener_serie_variable'),
    (N'mantenimiento.EstadoMotores'),
    (N'mantenimiento.ResumenIntervenciones'),
    (N'mantenimiento.abrir_ciclo_inicial'),
    (N'mantenimiento.cambiar_estado_intervencion'),
    (N'mantenimiento.clasificar_orden'),
    (N'mantenimiento.confirmar_revision'),
    (N'mantenimiento.guardar_personal_intervencion'),
    (N'mantenimiento.guardar_tipo_componente'),
    (N'mantenimiento.motor_vigente'),
    (N'mantenimiento.obtener_ciclos_motor'),
    (N'mantenimiento.obtener_horas_motor'),
    (N'mantenimiento.obtener_indicadores_motor'),
    (N'mantenimiento.obtener_intervenciones'),
    (N'mantenimiento.ordenes_pendientes'),
    (N'planta.EquiposCero'),
    (N'planta.MovimientosEquipoUbicacion'),
    (N'planta.ResumenMensualCaja'),
    (N'planta.ResumenMensualLinea'),
    (N'planta.UbicacionCeroVigente'),
    (N'planta.huella_parametros_estados'),
    (N'planta.obtener_actualidad_datos'),
    (N'planta.recalcular_estados_equipo'),
    (N'planta.resumen_estados_desde_cache'),
    (N'produccion.corte_lineas'),
    (N'produccion.detalle_corrida'),
    (N'produccion.elegir_lote_siguiente'),
    (N'produccion.lote_equipo_5min'),
    (N'produccion.lote_equipo_total'),
    (N'produccion.sembrar_precios_producto'),
    (N'red.LecturasInversor'),
    (N'red.PerfilRegistroVariables'),
    (N'red.PerfilesRegistros'),
    (N'red.energia_cero_por_instante'),
    (N'red.lecturas_equipo'),
    (N'red.lecturas_equipo_conexion'),
    (N'red.registrar_postura'),
    (N'red.tomas_de_equipo_en_instante'),
    (N'red.umbral_vigente'),
    (N'retencion.aplicar_guardado'),
    (N'seguridad.asignar_usuario_seccion'),
    (N'seguridad.guardar_permiso'),
    (N'sistema.leer_parametro'),
    (N'sistema.restablecer_demo');

DECLARE @ajeno nvarchar(600) =
   (SELECT TOP (1) CONCAT(ISNULL(OBJECT_SCHEMA_NAME(d.referencing_id) + N'.' + OBJECT_NAME(d.referencing_id),
                                 (SELECT t.name FROM sys.triggers t WHERE t.object_id = d.referencing_id)), N' -> ', l.nombre)
    FROM sys.sql_expression_dependencies d
    JOIN @lista l ON d.referenced_id = OBJECT_ID(l.nombre)
                  OR (d.referenced_id IS NULL AND CONCAT(d.referenced_schema_name, N'.', d.referenced_entity_name) = l.nombre)
    WHERE NOT EXISTS (SELECT 1 FROM @lista x WHERE OBJECT_ID(x.nombre) = d.referencing_id));
IF @ajeno IS NOT NULL
BEGIN
    DECLARE @msg nvarchar(2048) = CONCAT(N'V101: un modulo ajeno a la lista depende de un objeto a retirar: ', @ajeno);
    THROW 50901, @msg, 1;
END;

DROP PROCEDURE IF EXISTS planta.resumen_estados_desde_cache;
DROP PROCEDURE IF EXISTS planta.recalcular_estados_equipo;
DROP FUNCTION IF EXISTS planta.huella_parametros_estados;
DROP PROCEDURE IF EXISTS bandeja.clasificar_evento_inversor;
DROP PROCEDURE IF EXISTS bandeja.reatribuir_lecturas_huerfanas;
DROP PROCEDURE IF EXISTS bandeja.resolver_interrupcion;
DROP PROCEDURE IF EXISTS bandeja.resolver_sesion;
DROP PROCEDURE IF EXISTS energia.listar_costos;
DROP PROCEDURE IF EXISTS graficas.obtener_grafica_mensual;
DROP PROCEDURE IF EXISTS graficas.obtener_serie_variable;
DROP PROCEDURE IF EXISTS mantenimiento.abrir_ciclo_inicial;
DROP PROCEDURE IF EXISTS mantenimiento.cambiar_estado_intervencion;
DROP PROCEDURE IF EXISTS mantenimiento.clasificar_orden;
DROP PROCEDURE IF EXISTS mantenimiento.confirmar_revision;
DROP PROCEDURE IF EXISTS mantenimiento.guardar_personal_intervencion;
DROP PROCEDURE IF EXISTS mantenimiento.guardar_tipo_componente;
DROP PROCEDURE IF EXISTS mantenimiento.obtener_ciclos_motor;
DROP PROCEDURE IF EXISTS mantenimiento.obtener_horas_motor;
DROP PROCEDURE IF EXISTS mantenimiento.obtener_indicadores_motor;
DROP PROCEDURE IF EXISTS mantenimiento.obtener_intervenciones;
DROP PROCEDURE IF EXISTS mantenimiento.ordenes_pendientes;
DROP PROCEDURE IF EXISTS planta.obtener_actualidad_datos;
DROP PROCEDURE IF EXISTS produccion.elegir_lote_siguiente;
DROP PROCEDURE IF EXISTS produccion.sembrar_precios_producto;
DROP PROCEDURE IF EXISTS red.registrar_postura;
DROP PROCEDURE IF EXISTS retencion.aplicar_guardado;
DROP PROCEDURE IF EXISTS seguridad.asignar_usuario_seccion;
DROP PROCEDURE IF EXISTS seguridad.guardar_permiso;
DROP PROCEDURE IF EXISTS sistema.leer_parametro;
DROP PROCEDURE IF EXISTS sistema.restablecer_demo;
DROP VIEW IF EXISTS bandeja.LotesFranjaRoja;
DROP VIEW IF EXISTS graficas.SerieCorriente;
DROP VIEW IF EXISTS mantenimiento.EstadoMotores;
DROP VIEW IF EXISTS mantenimiento.ResumenIntervenciones;
DROP VIEW IF EXISTS planta.EquiposCero;
DROP VIEW IF EXISTS planta.MovimientosEquipoUbicacion;
DROP VIEW IF EXISTS planta.ResumenMensualCaja;
DROP VIEW IF EXISTS planta.ResumenMensualLinea;
DROP VIEW IF EXISTS planta.UbicacionCeroVigente;
DROP VIEW IF EXISTS red.LecturasInversor;
DROP VIEW IF EXISTS red.PerfilRegistroVariables;
DROP VIEW IF EXISTS red.PerfilesRegistros;
DROP FUNCTION IF EXISTS mantenimiento.motor_vigente;
DROP FUNCTION IF EXISTS produccion.corte_lineas;
DROP FUNCTION IF EXISTS produccion.detalle_corrida;
DROP FUNCTION IF EXISTS produccion.lote_equipo_5min;
DROP FUNCTION IF EXISTS produccion.lote_equipo_total;
DROP FUNCTION IF EXISTS red.energia_cero_por_instante;
DROP FUNCTION IF EXISTS red.lecturas_equipo;
DROP FUNCTION IF EXISTS red.lecturas_equipo_conexion;
DROP FUNCTION IF EXISTS red.tomas_de_equipo_en_instante;
DROP FUNCTION IF EXISTS red.umbral_vigente;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V101')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V101', N'retirar_objetos_sin_uso', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V101__retirar_objetos_sin_uso'), 2)), 0);
COMMIT TRANSACTION;
SELECT COUNT(*) AS objetos_que_quedan_de_la_lista FROM @lista WHERE OBJECT_ID(nombre) IS NOT NULL;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
