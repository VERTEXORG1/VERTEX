SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 30_revertir_V033.sql
-- Quita V033: (1) devuelve cada disparador de proteccion a su definicion anterior (la de V011-V031, sin el modo demo),
-- (2) borra la clave MODO_DEMO_SIN_SELLO y dbo.fn_vx_modo_demo, (3) borra los tres procedimientos y la funcion del registro
-- del minado y las tablas MinadoError, MinadoFila, MinadoChequeo y MinadoCorrida (se pierde el registro de filas y errores;
-- las tablas operativas minadas no se tocan). Ejecutar con un login con escritura. Idempotente.
-- ============================================================
SET NOCOUNT ON;
GO
IF OBJECT_ID('dbo.sp_vx_minado_accion', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_minado_accion;
IF OBJECT_ID('dbo.sp_vx_minado_revisar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_minado_revisar;
IF OBJECT_ID('dbo.sp_vx_minado_indexar', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_minado_indexar;
IF OBJECT_ID('dbo.fn_vx_minado_filas', 'IF') IS NOT NULL DROP FUNCTION dbo.fn_vx_minado_filas;
GO

-- Disparadores a su definicion anterior
IF OBJECT_ID(N'dbo.ArchivosMensuales', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ArchMes_no_borrar ON dbo.ArchivosMensuales INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Los archivos mensuales no se borran: son la fuente fiel del detalle de 5 minutos.'', 1; END');
GO

IF OBJECT_ID(N'dbo.AsignacionNodoCaja', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_AsigNC_no_borrar ON dbo.AsignacionNodoCaja INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de nodos por caja no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.AsignacionSondaCero', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_AsigSC_no_borrar ON dbo.AsignacionSondaCero INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de asignaciones de sondas no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.CajasInversores', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Cajas_no_borrar ON dbo.CajasInversores INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Una caja no se borra: se apaga.'', 1; END');
GO

IF OBJECT_ID(N'dbo.CalendarioLineas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CalLin_no_borrar ON dbo.CalendarioLineas INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El calendario de lineas no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.CambiosEstado', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CambEst_no_borrar ON dbo.CambiosEstado INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de cambios de estado no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.CopiasArchivoMensual', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CopiaArch_no_borrar ON dbo.CopiasArchivoMensual INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El registro de copias no se borra: se verifica de nuevo.'', 1; END');
GO

IF OBJECT_ID(N'dbo.CortesEnergia_V013', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Cortes_no_borrar ON dbo.CortesEnergia_V013 INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de cortes de energia no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.EquipoComponenteHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EqComp_no_borrar ON dbo.EquipoComponenteHistorial INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de componentes por equipo no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.EquipoRolHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EqRol_no_borrar ON dbo.EquipoRolHistorial INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de roles de equipo no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.EventosInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EvInv_no_borrar ON dbo.EventosInversor INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Los eventos del inversor no se borran.'', 1; END');
GO

IF OBJECT_ID(N'dbo.EventosTension', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_EvTens_no_borrar ON dbo.EventosTension INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de bajones de tension no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.InterrupcionesEnergiaRed', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Interr_no_borrar ON dbo.InterrupcionesEnergiaRed INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de interrupciones de energia y red no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.Inversores', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Inversores_no_borrar ON dbo.Inversores INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Un inversor no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteCierre', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_LoteCierre_inmutable ON dbo.ProduccionLoteCierre INSTEAD OF UPDATE, DELETE AS
BEGIN THROW 50400, N''El cierre del lote es inmutable: una correccion es una version nueva con su motivo.'', 1; END');
GO

IF OBJECT_ID(N'dbo.MapaRegistrosInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_MapaReg_no_borrar ON dbo.MapaRegistrosInversor INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El mapa de registros no se borra: se cierra su vigencia.'', 1; END');
GO

IF OBJECT_ID(N'dbo.Nodos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Nodos_no_borrar ON dbo.Nodos INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Un nodo no se borra: se retira de su caja.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ParametrosHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ParamHist_no_borrar ON dbo.ParametrosHistorial INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de parametros no se borra: se cierra su vigencia.'', 1; END');
GO

IF OBJECT_ID(N'dbo.Paros', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Paros_no_borrar ON dbo.Paros INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de paros no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteEquipo', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLoteEq_inalterable ON dbo.ProduccionLoteEquipo INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50400, N''El sello lote x equipo es inalterable: cada fila se escribe una sola vez.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLoteFechas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLoteFechas_inmutable ON dbo.ProduccionLoteFechas INSTEAD OF UPDATE, DELETE AS
BEGIN SET NOCOUNT ON; THROW 50400, N''La bitacora de fechas del lote es inmutable.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionLotes', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLotes_no_borrar ON dbo.ProduccionLotes INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Los lotes de produccion no se borran: se cancelan.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionTramoCajas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTrCajas_solo_insertar ON dbo.ProduccionTramoCajas INSTEAD OF UPDATE, DELETE AS
BEGIN THROW 50400, N''La foto de cajas del tramo es inalterable.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionTramoM2', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTrM2_solo_insertar ON dbo.ProduccionTramoM2 INSTEAD OF UPDATE, DELETE AS
BEGIN THROW 50400, N''Los m2 del tramo ya se guardaron: solo el administrador los corrige.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionTramos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTramos_no_borrar ON dbo.ProduccionTramos INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Los tramos de produccion son inalterables: no se borran.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProgramaMensualHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProgMesHist_inmutable ON dbo.ProgramaMensualHistorial INSTEAD OF UPDATE, DELETE AS
BEGIN THROW 50400, N''La bitacora de ediciones del programa no se cambia ni se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.SesionesMarcha', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_SesMar_no_borrar ON dbo.SesionesMarcha INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Las sesiones de marcha no se borran.'', 1; END');
GO

IF OBJECT_ID(N'dbo.Sondas', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_Sondas_no_borrar ON dbo.Sondas INSTEAD OF DELETE AS
BEGIN THROW 50400, N''Una sonda no se borra: se da de baja.'', 1; END');
GO

IF OBJECT_ID(N'dbo.TomaInversorHistorial', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_TomaInv_no_borrar ON dbo.TomaInversorHistorial INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de inversores por toma no se borra.'', 1; END');
GO

IF OBJECT_ID(N'dbo.UmbralesInversor', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_UmbInv_no_borrar ON dbo.UmbralesInversor INSTEAD OF DELETE AS
BEGIN THROW 50400, N''El historial de umbrales no se borra: se cierra su vigencia.'', 1; END');
GO

IF OBJECT_ID(N'dbo.ProduccionTramos', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdTramos_inalterable ON dbo.ProduccionTramos AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.tramo_id = d.tramo_id
        WHERE d.sellado_en IS NOT NULL
           OR i.lote_id <> d.lote_id OR i.numero <> d.numero OR i.linea <> d.linea
           OR i.formato_id <> d.formato_id OR i.area_m2 <> d.area_m2
           OR i.inicio_clic <> d.inicio_clic OR i.inicio_por <> d.inicio_por OR i.inicio_nota <> d.inicio_nota
           OR (d.inicio_real   IS NOT NULL AND (i.inicio_real   IS NULL OR i.inicio_real   <> d.inicio_real))
           OR (d.inicio_fuente IS NOT NULL AND (i.inicio_fuente IS NULL OR i.inicio_fuente <> d.inicio_fuente))
           OR (d.cierre_tipo   IS NOT NULL AND (i.cierre_tipo   IS NULL OR i.cierre_tipo   <> d.cierre_tipo))
           OR (d.cierre_clic   IS NOT NULL AND (i.cierre_clic   IS NULL OR i.cierre_clic   <> d.cierre_clic))
           OR (d.cierre_por    IS NOT NULL AND (i.cierre_por    IS NULL OR i.cierre_por    <> d.cierre_por))
           OR (d.cierre_nota   IS NOT NULL AND (i.cierre_nota   IS NULL OR i.cierre_nota   <> d.cierre_nota))
           OR (d.fin_real      IS NOT NULL AND (i.fin_real      IS NULL OR i.fin_real      <> d.fin_real))
           OR (d.fin_fuente    IS NOT NULL AND (i.fin_fuente    IS NULL OR i.fin_fuente    <> d.fin_fuente))
           OR (d.piezas_prom   IS NOT NULL AND (i.piezas_prom   IS NULL OR i.piezas_prom   <> d.piezas_prom))
           OR (d.m2_prom       IS NOT NULL AND (i.m2_prom       IS NULL OR i.m2_prom       <> d.m2_prom))
           OR (d.perdida       IS NOT NULL AND (i.perdida       IS NULL OR i.perdida       <> d.perdida))
           OR (d.obstruido_s   IS NOT NULL AND (i.obstruido_s   IS NULL OR i.obstruido_s   <> d.obstruido_s))
           OR (d.horas         IS NOT NULL AND (i.horas         IS NULL OR i.horas         <> d.horas))
           OR (d.ah            IS NOT NULL AND (i.ah            IS NULL OR i.ah            <> d.ah))
           OR (d.kwh           IS NOT NULL AND (i.kwh           IS NULL OR i.kwh           <> d.kwh))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
    )
        THROW 50400, N''Los tramos de produccion son inalterables: cada dato se escribe una sola vez.'', 1;
END;');
GO

IF OBJECT_ID(N'dbo.ProduccionLotes', N'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_ProdLotes_plan_inmutable ON dbo.ProduccionLotes AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF NOT (UPDATE(producto_id) OR UPDATE(formato_id) OR UPDATE(inicio_prog) OR UPDATE(m2_necesidad) OR UPDATE(m2_stock) OR UPDATE(umbral_pct) OR UPDATE(linea) OR UPDATE(linea_id)) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.lote_id = i.lote_id
        JOIN dbo.ProgramasMensuales p ON p.programa_id = d.programa_id AND p.estado = ''CONFIRMADO''
        WHERE EXISTS (SELECT i.producto_id, i.formato_id, i.inicio_prog, i.m2_necesidad, i.m2_stock, i.umbral_pct, i.linea, i.linea_id EXCEPT SELECT d.producto_id, d.formato_id, d.inicio_prog, d.m2_necesidad, d.m2_stock, d.umbral_pct, d.linea, d.linea_id)
          AND NOT (CAST(ISNULL(SESSION_CONTEXT(N''vx_programa_modificar''), 0) AS INT) = 1
                   AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = d.lote_id))
    )
        THROW 50400, N''El programa del mes esta confirmado: producto, formato, linea, inicio, necesidad, stock y umbral solo se cambian con la edicion reautenticada.'', 1;
END;');
GO

-- Interruptor (los disparadores ya no lo usan)
DELETE FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO';
GO
IF OBJECT_ID('dbo.fn_vx_modo_demo', 'FN') IS NOT NULL DROP FUNCTION dbo.fn_vx_modo_demo;
GO
IF OBJECT_ID('dbo.MinadoError', 'U') IS NOT NULL DROP TABLE dbo.MinadoError;
IF OBJECT_ID('dbo.MinadoFila', 'U') IS NOT NULL DROP TABLE dbo.MinadoFila;
IF OBJECT_ID('dbo.MinadoChequeo', 'U') IS NOT NULL DROP TABLE dbo.MinadoChequeo;
IF OBJECT_ID('dbo.MinadoCorrida', 'U') IS NOT NULL DROP TABLE dbo.MinadoCorrida;
PRINT '-- V033 revertida: disparadores como antes, interruptor y registro del minado borrados.';
GO
