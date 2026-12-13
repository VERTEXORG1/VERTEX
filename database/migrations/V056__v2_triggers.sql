SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V056__v2_triggers.sql   (F07, dia 2: triggers sobre las tablas v2 que ya existen)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V056__v2_triggers.sql
-- Requiere V049-V055 y V070-V079. NO toca dbo (los 39 triggers viejos siguen en su sitio hasta el corte).
--
-- INTERRUPTOR (dec. 115): v2.Parametros clave MODO_DEMO_SIN_SELLO (fila vigente). 1 = los triggers de no borrar /
--   inalterable DEJAN PASAR (el DELETE se ejecuta igual); 0 = bloquean como en produccion. Hoy 1, y asi queda.
--   Esta migracion NO cambia el valor. Los triggers v2 leen dbo.fn_vx_modo_demo_v2 (nueva), no la funcion vieja.
--
-- MAPEO (trigger viejo -> v2):
--   TR_Cajas_no_borrar + TR_Nodos_no_borrar            -> TR_v2_Cajas_no_borrar (Nodos se absorbio en Cajas)
--   TR_AsigSC_no_borrar + TR_EqComp_no_borrar          -> TR_v2_AsignacionesEquipo_no_borrar (ya existia; ahora con la funcion v2)
--   TR_EqRol_no_borrar + TR_TomaInv_no_borrar          -> TR_v2_MovimientosEquipo_no_borrar (ya existia)
--   TR_Sondas_no_borrar                                -> TR_v2_Sondas_no_borrar (ya existia)
--   TR_UmbInv_no_borrar                                -> TR_v2_Umbrales_no_borrar (ya existia)
--   TR_ParamHist_no_borrar                             -> TR_v2_Parametros_no_borrar (ya existia) + TR_v2_Parametros_no_alterar (con EXCEPCION marcas de avance)
--   TR_Auditoria_clasificar                            -> TR_v2_Auditoria_clasificar (ya existia; no bloquea, sin interruptor)
--   TR_Inversores_no_borrar                            -> TR_v2_Inversores_no_borrar
--   TR_MapaReg_no_borrar                               -> TR_v2_MapaRegistrosInversor_no_borrar
--   TR_CambEst_no_borrar                               -> TR_v2_CambiosEstado_no_borrar
--   TR_EvInv_no_borrar                                 -> TR_v2_Eventos_no_borrar
--   TR_Interr_no_borrar + TR_EvTens_no_borrar          -> TR_v2_EventosRed_no_borrar (InterrupcionesEnergiaRed + EventosTension se fusionaron)
--   TR_Paros_no_borrar                                 -> TR_v2_Paros_no_borrar
--   TR_SesMar_no_borrar                                -> TR_v2_SesionesMarcha_no_borrar
--   TR_LectInv_EstadoPendiente                         -> TR_v2_LecturasInversor5min_estado_pendiente (EstadoCalculo -> v2.Equipos.calculo_*)
-- ELIMINADOS sin destino (no se recrean): TR_AsigNC_no_borrar, TR_Cortes_no_borrar (CortesEnergia_V013), TR_CortesVista_insert,
--   TR_CortesVista_no_borrar (vista CortesEnergia), TR_EquiposCero_insertar (vista EquiposCero), TR_IntFun_congelada,
--   TR_Mediciones_EstadoPendiente (Mediciones pasa a la logica de captura).
-- DIA 3: ver pendientes_dia3/triggers_dia3.sql.
-- ============================================================

-- ---------- Funcion del interruptor (lee la fila vigente de v2.Parametros) ----------
CREATE OR ALTER FUNCTION dbo.fn_vx_modo_demo_v2 ()
RETURNS BIT
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM v2.Parametros
                             WHERE clave = 'MODO_DEMO_SIN_SELLO' AND ambito = 'GLOBAL' AND ambito_id IS NULL
                               AND vigente_hasta IS NULL AND valor = N'1')
                THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Cajas_no_borrar ON v2.Cajas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Cajas x JOIN deleted d ON x.caja_num = d.caja_num;
        RETURN;
    END;
    THROW 50400, N'Una caja no se borra: se apaga. Un nodo no se borra: se retira de su caja.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_AsignacionesEquipo_no_borrar ON v2.AsignacionesEquipo INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.AsignacionesEquipo x JOIN deleted d ON x.asignacion_num = d.asignacion_num;
        RETURN;
    END;
    THROW 50400, N'El historial de asignaciones de equipo no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_MovimientosEquipo_no_borrar ON v2.MovimientosEquipo INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.MovimientosEquipo x JOIN deleted d ON x.movimiento_num = d.movimiento_num;
        RETURN;
    END;
    THROW 50400, N'El historial de movimientos de equipo no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Sondas_no_borrar ON v2.Sondas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Sondas x JOIN deleted d ON x.sonda_id = d.sonda_id;
        RETURN;
    END;
    THROW 50400, N'Una sonda no se borra: se da de baja.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Umbrales_no_borrar ON v2.Umbrales INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Umbrales x JOIN deleted d ON x.umbral_num = d.umbral_num;
        RETURN;
    END;
    THROW 50400, N'El historial de umbrales no se borra: se cierra su vigencia.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Parametros_no_borrar ON v2.Parametros INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Parametros x JOIN deleted d ON x.parametro_num = d.parametro_num;
        RETURN;
    END;
    THROW 50400, N'El historial de parametros no se borra: se cierra su vigencia.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Inversores_no_borrar ON v2.Inversores INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Inversores x JOIN deleted d ON x.inversor_num = d.inversor_num;
        RETURN;
    END;
    THROW 50400, N'Un inversor no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_MapaRegistrosInversor_no_borrar ON v2.MapaRegistrosInversor INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.MapaRegistrosInversor x JOIN deleted d ON x.mapa_id = d.mapa_id;
        RETURN;
    END;
    THROW 50400, N'El mapa de registros no se borra: se cierra su vigencia.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_CambiosEstado_no_borrar ON v2.CambiosEstado INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.CambiosEstado x JOIN deleted d ON x.cambio_num = d.cambio_num;
        RETURN;
    END;
    THROW 50400, N'El historial de cambios de estado no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Eventos_no_borrar ON v2.Eventos INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Eventos x JOIN deleted d ON x.evento_id = d.evento_id;
        RETURN;
    END;
    THROW 50400, N'Los eventos del inversor no se borran.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_EventosRed_no_borrar ON v2.EventosRed INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.EventosRed x JOIN deleted d ON x.evento_red_id = d.evento_red_id;
        RETURN;
    END;
    THROW 50400, N'El historial de interrupciones de energia, red y bajones de tension no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_Paros_no_borrar ON v2.Paros INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.Paros x JOIN deleted d ON x.paro_id = d.paro_id;
        RETURN;
    END;
    THROW 50400, N'El historial de paros no se borra.', 1;
END;
GO

CREATE OR ALTER TRIGGER v2.TR_v2_SesionesMarcha_no_borrar ON v2.SesionesMarcha INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.SesionesMarcha x JOIN deleted d ON x.sesion_id = d.sesion_id;
        RETURN;
    END;
    THROW 50400, N'Las sesiones de marcha no se borran.', 1;
END;
GO

-- ---------- Parametros: historial inalterable (solo se cierra la vigencia) ----------
-- EXCEPCION (decidida): en las marcas de avance CORTES_REVISADO_HASTA, DETECTOR_RELEVOS_HASTA e INTERRUPCIONES_REVISADO_HASTA
-- (estado operativo, no configuracion) se puede cambiar SOLO `valor`, tambien en produccion. v2.Parametros no tiene columna de
-- fecha de actualizacion: cualquier otro cambio en esas filas sigue bloqueado.
CREATE OR ALTER TRIGGER v2.TR_v2_Parametros_no_alterar ON v2.Parametros AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1 RETURN;
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.parametro_num = i.parametro_num
               WHERE d.vigente_hasta IS NOT NULL OR d.clave <> i.clave OR d.ambito <> i.ambito OR ISNULL(d.ambito_id, '') <> ISNULL(i.ambito_id, '')
                  OR (d.valor <> i.valor AND d.clave NOT IN ('CORTES_REVISADO_HASTA', 'DETECTOR_RELEVOS_HASTA', 'INTERRUPCIONES_REVISADO_HASTA'))
                  OR ISNULL(d.valor_anterior, '') <> ISNULL(i.valor_anterior, '') OR d.vigente_desde <> i.vigente_desde
                  OR ISNULL(d.cambiado_por, CAST(0x0 AS uniqueidentifier)) <> ISNULL(i.cambiado_por, CAST(0x0 AS uniqueidentifier))
                  OR ISNULL(d.motivo, N'') <> ISNULL(i.motivo, N'') OR ISNULL(d.descripcion, N'') <> ISNULL(i.descripcion, N'')
                  OR d.solo_lectura <> i.solo_lectura)
        THROW 50400, N'El historial de parametros es inalterable: solo se cierra la vigencia de la fila abierta.', 1;
END;
GO

-- ---------- Auditoria: clasifica area / categoria / origen cuando vienen NULL (no bloquea; sin interruptor) ----------
CREATE OR ALTER TRIGGER v2.TR_v2_Auditoria_clasificar ON v2.Auditoria AFTER INSERT AS
BEGIN
    SET NOCOUNT ON;
    UPDATE a
       SET categoria = COALESCE(a.categoria, c.categoria, 'OTRO'),
           area = COALESCE(a.area, c.area),
           origen = COALESCE(a.origen, c.origen, CASE WHEN a.usuario_id IS NOT NULL OR a.username IS NOT NULL THEN 'MANUAL' ELSE 'AUTOMATICO' END)
      FROM v2.Auditoria a
      JOIN inserted i ON i.auditoria_num = a.auditoria_num
      LEFT JOIN v2.Catalogos c ON c.catalogo = 'AUDITORIA_ACCION'
       AND c.codigo = CASE WHEN a.accion LIKE 'REGISTRAR[_]INTERVENCION[_]%' THEN 'REGISTRAR_INTERVENCION' ELSE a.accion END
     WHERE a.categoria IS NULL OR a.origen IS NULL OR a.area IS NULL;
END;
GO

-- ---------- Lecturas: una lectura nueva o corregida marca pendiente el calculo de estados del equipo ----------
-- (antes TR_LectInv_EstadoPendiente sobre EstadoCalculo; ahora columnas calculo_* de v2.Equipos.) Un equipo sin calculo previo
-- (calculo_ultimo NULL) todavia no tiene cache: nada que marcar. No bloquea; sin interruptor.
CREATE OR ALTER TRIGGER v2.TR_v2_LecturasInversor5min_estado_pendiente ON v2.LecturasInversor5min AFTER INSERT, UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    WITH cambios AS (
        SELECT equipo_num, MIN(instante) AS desde
        FROM (SELECT equipo_num, instante FROM inserted
              UNION ALL
              SELECT equipo_num, instante FROM deleted) x
        WHERE equipo_num IS NOT NULL
        GROUP BY equipo_num
    )
    UPDATE e
       SET calculo_pendiente_desde = CASE WHEN e.calculo_pendiente_desde IS NULL OR c.desde < e.calculo_pendiente_desde
                                          THEN c.desde ELSE e.calculo_pendiente_desde END,
           calculo_version = ISNULL(e.calculo_version, 0) + 1
      FROM v2.Equipos e
      JOIN cambios c ON c.equipo_num = e.equipo_num
     WHERE e.calculo_ultimo IS NOT NULL;
END;
GO

-- ---------- Comprobaciones ----------
SELECT t.name AS trigger_v2, OBJECT_NAME(t.parent_id) AS tabla, t.is_disabled
  FROM sys.triggers t WHERE t.parent_class = 1 AND OBJECT_SCHEMA_NAME(t.parent_id) = 'v2' ORDER BY t.name;
SELECT COUNT(*) AS triggers_v2_esperados_16 FROM sys.triggers t WHERE t.parent_class = 1 AND OBJECT_SCHEMA_NAME(t.parent_id) = 'v2';
SELECT clave, valor AS interruptor_debe_ser_1, dbo.fn_vx_modo_demo_v2() AS funcion_v2_debe_ser_1
  FROM v2.Parametros WHERE clave = 'MODO_DEMO_SIN_SELLO' AND vigente_hasta IS NULL;
GO
