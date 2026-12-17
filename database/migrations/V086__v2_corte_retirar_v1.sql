:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V086__v2_corte_retirar_v1.sql   (CORTE a la version 2; bloque 4 del despliegue, 17/12/2026)
-- Ejecutar SOLO en VERTEX_V2 (o VERTEX_V2_ENSAYO) con un login administrador (-E):
--   sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i V086__v2_corte_retirar_v1.sql
-- PROPOSITO: dejar la base solo con la version 2. Todo en UNA transaccion (XACT_ABORT ON; cualquier THROW revierte todo):
--   1. Quita las claves foraneas de las tablas viejas de dbo (214) y las 3 de las tablas de minado de v2.
--   2. Quita los triggers (39), vistas (21), procedimientos (156) y funciones (25) viejos de dbo, incluidos los de minado
--      (sp_vx_minado_* con y sin _v2, fn_vx_minado_filas*). Lista explicita, generada el 17/12/2026 desde VERTEX_V2.
--   3. Quita las 4 tablas de minado de v2 (MinadoError, MinadoFila, MinadoChequeo, MinadoCorrida) y las 123 tablas viejas de dbo (4 de ellas de minado).
--   4. Pasa dbo.schema_migrations a v2 (ALTER SCHEMA v2 TRANSFER) y registra V086 en ella.
-- SE CONSERVA en dbo todo objeto *_v2 (menos minado): 154 procedimientos, 23 vistas, 29 funciones (7 escalares + 22 en linea).
--   Ningun objeto *_v2 ni de v2 depende de un objeto viejo (revisado con sys.sql_expression_dependencies y por texto sin comentarios;
--   el SQL dinamico de v2 usa el prefijo v2.). El unico objeto de dbo que usa v2 es dbo.fn_vx_modo_demo_v2 (se conserva).
-- CONTEOS en VERTEX_V2 (antes -> despues):
--   tablas      dbo 124 / v2 71  ->  dbo 0 / v2 68        (71 - 4 de minado + schema_migrations)
--   triggers    dbo 39  / v2 25  ->  dbo 0 / v2 25
--   procedim.   dbo 310         ->  dbo 154 (solo *_v2)
--   vistas      dbo 44  / v2 2   ->  dbo 23 (solo *_v2) / v2 2
--   funciones   dbo 54          ->  dbo 29 (solo *_v2)
-- Comprobaciones finales con THROW 50886 (revierte todo).
-- Re-ejecutable: cada DROP es IF EXISTS y la transferencia/registro solo si hace falta.
-- NOTA: el backend (apps/backend/src/domains/admin-minado) llama a dbo.sp_vx_minado_accion_v2 / _revisar_v2 y lee v2.Minado*: ese dominio y su
--   pestana del frontend (ErroresMinadoPage) deben retirarse en el mismo despliegue.
-- REVERSA = restaurar la copia de seguridad previa (no hay reversa parcial):
--   RESTORE DATABASE VERTEX_V2 FROM DISK = N'C:\Users\Public\vertex\VERTEX_V2_20261217_antes-bloque4.bak' WITH REPLACE, RECOVERY;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_V2_ENSAYO')
BEGIN
    RAISERROR(N'V086: solo se ejecuta en VERTEX_V2 o VERTEX_V2_ENSAYO.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF OBJECT_ID(N'v2.Equipos') IS NULL OR OBJECT_ID(N'v2.Permisos') IS NULL OR OBJECT_ID(N'dbo.fn_vx_modo_demo_v2') IS NULL
BEGIN
    RAISERROR(N'V086: no parece la base de la version 2 (faltan v2.Equipos, v2.Permisos o dbo.fn_vx_modo_demo_v2). No se hace nada.', 16, 1);
    SET NOEXEC ON;
END;
GO

BEGIN TRANSACTION;

-- 0. Antes: ningun objeto que se conserva depende de uno que se retira (si alguien lo agrego despues, no se borra nada)
IF EXISTS (SELECT 1 FROM sys.sql_expression_dependencies d
           JOIN sys.objects r ON r.object_id = d.referencing_id AND r.is_ms_shipped = 0
           JOIN sys.objects t ON t.object_id = d.referenced_id
           WHERE (r.schema_id = SCHEMA_ID(N'v2') OR (r.schema_id = 1 AND r.name LIKE N'%[_]v2' AND r.name NOT LIKE N'%minado%'))
             AND t.schema_id = 1 AND t.name NOT LIKE N'%[_]v2' AND t.name <> N'schema_migrations' AND t.type IN ('U','V','P','FN','IF','TF'))
    THROW 50886, N'V086: un objeto v2 (o *_v2) depende de un objeto viejo de dbo. No se borra nada.', 1;

-- 1. Claves foraneas (tablas viejas de dbo; luego las 3 de minado de v2)
IF OBJECT_ID(N'dbo.FK_ArchMes_linea', N'F') IS NOT NULL ALTER TABLE dbo.[ArchivosMensuales] DROP CONSTRAINT [FK_ArchMes_linea];
IF OBJECT_ID(N'dbo.FK_ArchMes_planta', N'F') IS NOT NULL ALTER TABLE dbo.[ArchivosMensuales] DROP CONSTRAINT [FK_ArchMes_planta];
IF OBJECT_ID(N'dbo.FK_Areas_planta', N'F') IS NOT NULL ALTER TABLE dbo.[Areas] DROP CONSTRAINT [FK_Areas_planta];
IF OBJECT_ID(N'dbo.FK_AsigBal_baliza', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionBalizaEquipo] DROP CONSTRAINT [FK_AsigBal_baliza];
IF OBJECT_ID(N'dbo.FK_AsigBal_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionBalizaEquipo] DROP CONSTRAINT [FK_AsigBal_equipo];
IF OBJECT_ID(N'dbo.FK_AsigNC_caja', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionNodoCaja] DROP CONSTRAINT [FK_AsigNC_caja];
IF OBJECT_ID(N'dbo.FK_AsigNC_nodo', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionNodoCaja] DROP CONSTRAINT [FK_AsigNC_nodo];
IF OBJECT_ID(N'dbo.FK_AsigSC_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionSondaCero] DROP CONSTRAINT [FK_AsigSC_equipo];
IF OBJECT_ID(N'dbo.FK_AsigSC_funcion', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionSondaCero] DROP CONSTRAINT [FK_AsigSC_funcion];
IF OBJECT_ID(N'dbo.FK_AsigSC_sonda', N'F') IS NOT NULL ALTER TABLE dbo.[AsignacionSondaCero] DROP CONSTRAINT [FK_AsigSC_sonda];
IF OBJECT_ID(N'dbo.FK_Audit_usr', N'F') IS NOT NULL ALTER TABLE dbo.[Auditoria] DROP CONSTRAINT [FK_Audit_usr];
IF OBJECT_ID(N'dbo.FK_AutorOp_autorizante', N'F') IS NOT NULL ALTER TABLE dbo.[AutorizacionesOperacion] DROP CONSTRAINT [FK_AutorOp_autorizante];
IF OBJECT_ID(N'dbo.FK_AutorOp_solicitante', N'F') IS NOT NULL ALTER TABLE dbo.[AutorizacionesOperacion] DROP CONSTRAINT [FK_AutorOp_solicitante];
IF OBJECT_ID(N'dbo.FK_AvisosLSI_caja', N'F') IS NOT NULL ALTER TABLE dbo.[AvisosLecturasSinIdentificar] DROP CONSTRAINT [FK_AvisosLSI_caja];
IF OBJECT_ID(N'dbo.FK_AvisosLSI_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[AvisosLecturasSinIdentificar] DROP CONSTRAINT [FK_AvisosLSI_equipo];
IF OBJECT_ID(N'dbo.FK_AvisosLSI_inv', N'F') IS NOT NULL ALTER TABLE dbo.[AvisosLecturasSinIdentificar] DROP CONSTRAINT [FK_AvisosLSI_inv];
IF OBJECT_ID(N'dbo.FK_AvisosLSI_toma', N'F') IS NOT NULL ALTER TABLE dbo.[AvisosLecturasSinIdentificar] DROP CONSTRAINT [FK_AvisosLSI_toma];
IF OBJECT_ID(N'dbo.FK_Balizas_lugar', N'F') IS NOT NULL ALTER TABLE dbo.[Balizas] DROP CONSTRAINT [FK_Balizas_lugar];
IF OBJECT_ID(N'dbo.FK_Cajas_linea', N'F') IS NOT NULL ALTER TABLE dbo.[CajasInversores] DROP CONSTRAINT [FK_Cajas_linea];
IF OBJECT_ID(N'dbo.FK_Cajas_tramo', N'F') IS NOT NULL ALTER TABLE dbo.[CajasInversores] DROP CONSTRAINT [FK_Cajas_tramo];
IF OBJECT_ID(N'dbo.FK_CalLin_linea', N'F') IS NOT NULL ALTER TABLE dbo.[CalendarioLineas] DROP CONSTRAINT [FK_CalLin_linea];
IF OBJECT_ID(N'dbo.FK_CambEst_advert', N'F') IS NOT NULL ALTER TABLE dbo.[CambiosEstado] DROP CONSTRAINT [FK_CambEst_advert];
IF OBJECT_ID(N'dbo.FK_CambEst_causa', N'F') IS NOT NULL ALTER TABLE dbo.[CambiosEstado] DROP CONSTRAINT [FK_CambEst_causa];
IF OBJECT_ID(N'dbo.FK_CambEst_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[CambiosEstado] DROP CONSTRAINT [FK_CambEst_equipo];
IF OBJECT_ID(N'dbo.FK_CambEst_paro', N'F') IS NOT NULL ALTER TABLE dbo.[CambiosEstado] DROP CONSTRAINT [FK_CambEst_paro];
IF OBJECT_ID(N'dbo.FK_CambEst_toma', N'F') IS NOT NULL ALTER TABLE dbo.[CambiosEstado] DROP CONSTRAINT [FK_CambEst_toma];
IF OBJECT_ID(N'dbo.FK_CapLF_formato', N'F') IS NOT NULL ALTER TABLE dbo.[CapacidadLineaFormato] DROP CONSTRAINT [FK_CapLF_formato];
IF OBJECT_ID(N'dbo.FK_CapLF_linea', N'F') IS NOT NULL ALTER TABLE dbo.[CapacidadLineaFormato] DROP CONSTRAINT [FK_CapLF_linea];
IF OBJECT_ID(N'dbo.FK_CargasOrdMant_cargado', N'F') IS NOT NULL ALTER TABLE dbo.[CargasOrdenesMant] DROP CONSTRAINT [FK_CargasOrdMant_cargado];
IF OBJECT_ID(N'dbo.FK_CargasOrdMant_conf', N'F') IS NOT NULL ALTER TABLE dbo.[CargasOrdenesMant] DROP CONSTRAINT [FK_CargasOrdMant_conf];
IF OBJECT_ID(N'dbo.FK_CargasOrdMant_planta', N'F') IS NOT NULL ALTER TABLE dbo.[CargasOrdenesMant] DROP CONSTRAINT [FK_CargasOrdMant_planta];
IF OBJECT_ID(N'dbo.FK_CodFalla_modelo', N'F') IS NOT NULL ALTER TABLE dbo.[CodigosFallaInversor] DROP CONSTRAINT [FK_CodFalla_modelo];
IF OBJECT_ID(N'dbo.FK_Comp_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[Componentes] DROP CONSTRAINT [FK_Comp_tipo];
IF OBJECT_ID(N'dbo.FK_ConfVar_variable', N'F') IS NOT NULL ALTER TABLE dbo.[ConfiguracionVariables] DROP CONSTRAINT [FK_ConfVar_variable];
IF OBJECT_ID(N'dbo.FK_ConflAdq_medicion', N'F') IS NOT NULL ALTER TABLE dbo.[ConflictosAdquisicion] DROP CONSTRAINT [FK_ConflAdq_medicion];
IF OBJECT_ID(N'dbo.FK_ContCiclo_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[ContadoresCicloMotor] DROP CONSTRAINT [FK_ContCiclo_equipo];
IF OBJECT_ID(N'dbo.FK_ContCiclo_intervencion', N'F') IS NOT NULL ALTER TABLE dbo.[ContadoresCicloMotor] DROP CONSTRAINT [FK_ContCiclo_intervencion];
IF OBJECT_ID(N'dbo.FK_ContCiclo_motor', N'F') IS NOT NULL ALTER TABLE dbo.[ContadoresCicloMotor] DROP CONSTRAINT [FK_ContCiclo_motor];
IF OBJECT_ID(N'dbo.FK_CopiaArch_archivo', N'F') IS NOT NULL ALTER TABLE dbo.[CopiasArchivoMensual] DROP CONSTRAINT [FK_CopiaArch_archivo];
IF OBJECT_ID(N'dbo.FK_Costos_concepto', N'F') IS NOT NULL ALTER TABLE dbo.[CostosUnitarios] DROP CONSTRAINT [FK_Costos_concepto];
IF OBJECT_ID(N'dbo.FK_Costos_planta', N'F') IS NOT NULL ALTER TABLE dbo.[CostosUnitarios] DROP CONSTRAINT [FK_Costos_planta];
IF OBJECT_ID(N'dbo.FK_Disp_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[Dispositivos] DROP CONSTRAINT [FK_Disp_equipo];
IF OBJECT_ID(N'dbo.FK_EjecCalc_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[EjecucionesCalculo] DROP CONSTRAINT [FK_EjecCalc_usuario];
IF OBJECT_ID(N'dbo.FK_EqComp_componente', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoComponenteHistorial] DROP CONSTRAINT [FK_EqComp_componente];
IF OBJECT_ID(N'dbo.FK_EqComp_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoComponenteHistorial] DROP CONSTRAINT [FK_EqComp_equipo];
IF OBJECT_ID(N'dbo.FK_EMHist_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoMotorHistorial] DROP CONSTRAINT [FK_EMHist_equipo];
IF OBJECT_ID(N'dbo.FK_EMHist_funcion', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoMotorHistorial] DROP CONSTRAINT [FK_EMHist_funcion];
IF OBJECT_ID(N'dbo.FK_EMHist_motor', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoMotorHistorial] DROP CONSTRAINT [FK_EMHist_motor];
IF OBJECT_ID(N'dbo.FK_EqRol_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoRolHistorial] DROP CONSTRAINT [FK_EqRol_equipo];
IF OBJECT_ID(N'dbo.FK_EqRol_linea', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoRolHistorial] DROP CONSTRAINT [FK_EqRol_linea];
IF OBJECT_ID(N'dbo.FK_EqRol_principal', N'F') IS NOT NULL ALTER TABLE dbo.[EquipoRolHistorial] DROP CONSTRAINT [FK_EqRol_principal];
IF OBJECT_ID(N'dbo.FK_EqCero_area', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_EqCero_area];
IF OBJECT_ID(N'dbo.FK_EqCero_linea', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_EqCero_linea];
IF OBJECT_ID(N'dbo.FK_EqCero_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_EqCero_perfil];
IF OBJECT_ID(N'dbo.FK_EqCero_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_EqCero_tipo];
IF OBJECT_ID(N'dbo.FK_Equipos_planta', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_Equipos_planta];
IF OBJECT_ID(N'dbo.FK_Equipos_tipo_num', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_Equipos_tipo_num];
IF OBJECT_ID(N'dbo.FK_Equipos_tramo', N'F') IS NOT NULL ALTER TABLE dbo.[Equipos] DROP CONSTRAINT [FK_Equipos_tramo];
IF OBJECT_ID(N'dbo.FK_EstadoCalculo_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[EstadoCalculo] DROP CONSTRAINT [FK_EstadoCalculo_equipo];
IF OBJECT_ID(N'dbo.FK_EvInv_falla', N'F') IS NOT NULL ALTER TABLE dbo.[EventosInversor] DROP CONSTRAINT [FK_EvInv_falla];
IF OBJECT_ID(N'dbo.FK_EvInv_motivo', N'F') IS NOT NULL ALTER TABLE dbo.[EventosInversor] DROP CONSTRAINT [FK_EvInv_motivo];
IF OBJECT_ID(N'dbo.FK_EvPost_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[EventosPostura] DROP CONSTRAINT [FK_EvPost_equipo];
IF OBJECT_ID(N'dbo.FK_EvTens_caja', N'F') IS NOT NULL ALTER TABLE dbo.[EventosTension] DROP CONSTRAINT [FK_EvTens_caja];
IF OBJECT_ID(N'dbo.FK_EvTens_linea', N'F') IS NOT NULL ALTER TABLE dbo.[EventosTension] DROP CONSTRAINT [FK_EvTens_linea];
IF OBJECT_ID(N'dbo.FK_EvTens_planta', N'F') IS NOT NULL ALTER TABLE dbo.[EventosTension] DROP CONSTRAINT [FK_EvTens_planta];
IF OBJECT_ID(N'dbo.FK_EvTension_causa', N'F') IS NOT NULL ALTER TABLE dbo.[EventosTension] DROP CONSTRAINT [FK_EvTension_causa];
IF OBJECT_ID(N'dbo.FK_FunMot_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[FuncionesMotor] DROP CONSTRAINT [FK_FunMot_tipo];
IF OBJECT_ID(N'dbo.FK_GrafGuard_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[GraficasGuardadas] DROP CONSTRAINT [FK_GrafGuard_usuario];
IF OBJECT_ID(N'dbo.FK_GrafMens_linea', N'F') IS NOT NULL ALTER TABLE dbo.[GraficasMensuales] DROP CONSTRAINT [FK_GrafMens_linea];
IF OBJECT_ID(N'dbo.FK_IntEnRed_causa', N'F') IS NOT NULL ALTER TABLE dbo.[InterrupcionesEnergiaRed] DROP CONSTRAINT [FK_IntEnRed_causa];
IF OBJECT_ID(N'dbo.FK_Interr_caja', N'F') IS NOT NULL ALTER TABLE dbo.[InterrupcionesEnergiaRed] DROP CONSTRAINT [FK_Interr_caja];
IF OBJECT_ID(N'dbo.FK_Interr_linea', N'F') IS NOT NULL ALTER TABLE dbo.[InterrupcionesEnergiaRed] DROP CONSTRAINT [FK_Interr_linea];
IF OBJECT_ID(N'dbo.FK_Interr_planta', N'F') IS NOT NULL ALTER TABLE dbo.[InterrupcionesEnergiaRed] DROP CONSTRAINT [FK_Interr_planta];
IF OBJECT_ID(N'dbo.FK_IntFun_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[IntervalosFuncionamiento] DROP CONSTRAINT [FK_IntFun_equipo];
IF OBJECT_ID(N'dbo.FK_IntFun_motor', N'F') IS NOT NULL ALTER TABLE dbo.[IntervalosFuncionamiento] DROP CONSTRAINT [FK_IntFun_motor];
IF OBJECT_ID(N'dbo.FK_IntMant_autorizacion', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_autorizacion];
IF OBJECT_ID(N'dbo.FK_IntMant_carga', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_carga];
IF OBJECT_ID(N'dbo.FK_IntMant_causa', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_causa];
IF OBJECT_ID(N'dbo.FK_IntMant_comp', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_comp];
IF OBJECT_ID(N'dbo.FK_IntMant_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_equipo];
IF OBJECT_ID(N'dbo.FK_IntMant_motor', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_motor];
IF OBJECT_ID(N'dbo.FK_IntMant_paro', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_paro];
IF OBJECT_ID(N'dbo.FK_IntMant_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_usuario];
IF OBJECT_ID(N'dbo.FK_IntMant_zona', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionesMantenimiento] DROP CONSTRAINT [FK_IntMant_zona];
IF OBJECT_ID(N'dbo.FK_IntPers_interv', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionPersonal] DROP CONSTRAINT [FK_IntPers_interv];
IF OBJECT_ID(N'dbo.FK_IntPers_personal', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionPersonal] DROP CONSTRAINT [FK_IntPers_personal];
IF OBJECT_ID(N'dbo.FK_IntRep_interv', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionRepuestos] DROP CONSTRAINT [FK_IntRep_interv];
IF OBJECT_ID(N'dbo.FK_IntRep_repuesto', N'F') IS NOT NULL ALTER TABLE dbo.[IntervencionRepuestos] DROP CONSTRAINT [FK_IntRep_repuesto];
IF OBJECT_ID(N'dbo.FK_Inv_modelo', N'F') IS NOT NULL ALTER TABLE dbo.[Inversores] DROP CONSTRAINT [FK_Inv_modelo];
IF OBJECT_ID(N'dbo.FK_Inv_motor', N'F') IS NOT NULL ALTER TABLE dbo.[Inversores] DROP CONSTRAINT [FK_Inv_motor];
IF OBJECT_ID(N'dbo.FK_LectInv5_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasInversor5min] DROP CONSTRAINT [FK_LectInv5_equipo];
IF OBJECT_ID(N'dbo.FK_LectInv5_inversor', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasInversor5min] DROP CONSTRAINT [FK_LectInv5_inversor];
IF OBJECT_ID(N'dbo.FK_LectInv5_toma', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasInversor5min] DROP CONSTRAINT [FK_LectInv5_toma];
IF OBJECT_ID(N'dbo.FK_LectInvExtra_variable', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasInversorExtra] DROP CONSTRAINT [FK_LectInvExtra_variable];
IF OBJECT_ID(N'dbo.FK_LectMed_medidor', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasMedidorEnergia] DROP CONSTRAINT [FK_LectMed_medidor];
IF OBJECT_ID(N'dbo.FK_LectNodo5_nodo', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasNodo5min] DROP CONSTRAINT [FK_LectNodo5_nodo];
IF OBJECT_ID(N'dbo.FK_LectPiezas_caja', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasPiezasNodo] DROP CONSTRAINT [FK_LectPiezas_caja];
IF OBJECT_ID(N'dbo.FK_LectPiezas_nodo', N'F') IS NOT NULL ALTER TABLE dbo.[LecturasPiezasNodo] DROP CONSTRAINT [FK_LectPiezas_nodo];
IF OBJECT_ID(N'dbo.FK_Lineas_area', N'F') IS NOT NULL ALTER TABLE dbo.[Lineas] DROP CONSTRAINT [FK_Lineas_area];
IF OBJECT_ID(N'dbo.FK_Lineas_lado', N'F') IS NOT NULL ALTER TABLE dbo.[Lineas] DROP CONSTRAINT [FK_Lineas_lado];
IF OBJECT_ID(N'dbo.FK_Lineas_planta', N'F') IS NOT NULL ALTER TABLE dbo.[Lineas] DROP CONSTRAINT [FK_Lineas_planta];
IF OBJECT_ID(N'dbo.FK_Lugares_padre', N'F') IS NOT NULL ALTER TABLE dbo.[Lugares] DROP CONSTRAINT [FK_Lugares_padre];
IF OBJECT_ID(N'dbo.FK_Lugares_planta', N'F') IS NOT NULL ALTER TABLE dbo.[Lugares] DROP CONSTRAINT [FK_Lugares_planta];
IF OBJECT_ID(N'dbo.FK_Lugares_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[Lugares] DROP CONSTRAINT [FK_Lugares_tipo];
IF OBJECT_ID(N'dbo.FK_MapaReg_modelo', N'F') IS NOT NULL ALTER TABLE dbo.[MapaRegistrosInversor] DROP CONSTRAINT [FK_MapaReg_modelo];
IF OBJECT_ID(N'dbo.FK_MapaReg_variable', N'F') IS NOT NULL ALTER TABLE dbo.[MapaRegistrosInversor] DROP CONSTRAINT [FK_MapaReg_variable];
IF OBJECT_ID(N'dbo.FK_Med_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[Mediciones] DROP CONSTRAINT [FK_Med_equipo];
IF OBJECT_ID(N'dbo.FK_Med_motor', N'F') IS NOT NULL ALTER TABLE dbo.[Mediciones] DROP CONSTRAINT [FK_Med_motor];
IF OBJECT_ID(N'dbo.FK_Med_registro', N'F') IS NOT NULL ALTER TABLE dbo.[Mediciones] DROP CONSTRAINT [FK_Med_registro];
IF OBJECT_ID(N'dbo.FK_Med_sensor', N'F') IS NOT NULL ALTER TABLE dbo.[Mediciones] DROP CONSTRAINT [FK_Med_sensor];
IF OBJECT_ID(N'dbo.FK_Med_variable', N'F') IS NOT NULL ALTER TABLE dbo.[Mediciones] DROP CONSTRAINT [FK_Med_variable];
IF OBJECT_ID(N'dbo.FK_MedMod_medicion', N'F') IS NOT NULL ALTER TABLE dbo.[MedicionesModificacion] DROP CONSTRAINT [FK_MedMod_medicion];
IF OBJECT_ID(N'dbo.FK_MedMod_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[MedicionesModificacion] DROP CONSTRAINT [FK_MedMod_usuario];
IF OBJECT_ID(N'dbo.FK_Medidores_area', N'F') IS NOT NULL ALTER TABLE dbo.[MedidoresEnergia] DROP CONSTRAINT [FK_Medidores_area];
IF OBJECT_ID(N'dbo.FK_Medidores_linea', N'F') IS NOT NULL ALTER TABLE dbo.[MedidoresEnergia] DROP CONSTRAINT [FK_Medidores_linea];
IF OBJECT_ID(N'dbo.FK_Medidores_planta', N'F') IS NOT NULL ALTER TABLE dbo.[MedidoresEnergia] DROP CONSTRAINT [FK_Medidores_planta];
IF OBJECT_ID(N'dbo.FK_MinadoError_chequeo', N'F') IS NOT NULL ALTER TABLE dbo.[MinadoError] DROP CONSTRAINT [FK_MinadoError_chequeo];
IF OBJECT_ID(N'dbo.FK_MinadoError_fila', N'F') IS NOT NULL ALTER TABLE dbo.[MinadoError] DROP CONSTRAINT [FK_MinadoError_fila];
IF OBJECT_ID(N'dbo.FK_MinadoFila_corrida', N'F') IS NOT NULL ALTER TABLE dbo.[MinadoFila] DROP CONSTRAINT [FK_MinadoFila_corrida];
IF OBJECT_ID(N'dbo.FK_Motores_funcion', N'F') IS NOT NULL ALTER TABLE dbo.[Motores] DROP CONSTRAINT [FK_Motores_funcion];
IF OBJECT_ID(N'dbo.FK_Nodos_disp', N'F') IS NOT NULL ALTER TABLE dbo.[Nodos] DROP CONSTRAINT [FK_Nodos_disp];
IF OBJECT_ID(N'dbo.FK_Nodos_lugar', N'F') IS NOT NULL ALTER TABLE dbo.[Nodos] DROP CONSTRAINT [FK_Nodos_lugar];
IF OBJECT_ID(N'dbo.FK_Paquetes_disp', N'F') IS NOT NULL ALTER TABLE dbo.[PaquetesAdquisicion] DROP CONSTRAINT [FK_Paquetes_disp];
IF OBJECT_ID(N'dbo.FK_Paros_causa', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_causa];
IF OBJECT_ID(N'dbo.FK_Paros_causa_sug', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_causa_sug];
IF OBJECT_ID(N'dbo.FK_Paros_interr', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_interr];
IF OBJECT_ID(N'dbo.FK_Paros_planta', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_planta];
IF OBJECT_ID(N'dbo.FK_Paros_sesion', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_sesion];
IF OBJECT_ID(N'dbo.FK_Paros_tramo', N'F') IS NOT NULL ALTER TABLE dbo.[Paros] DROP CONSTRAINT [FK_Paros_tramo];
IF OBJECT_ID(N'dbo.FK_Perfiles_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilesEquipo] DROP CONSTRAINT [FK_Perfiles_tipo];
IF OBJECT_ID(N'dbo.FK_Perfiles_tipo_num', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilesEquipo] DROP CONSTRAINT [FK_Perfiles_tipo_num];
IF OBJECT_ID(N'dbo.FK_PerfFun_funcion', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilesEquipoFuncion] DROP CONSTRAINT [FK_PerfFun_funcion];
IF OBJECT_ID(N'dbo.FK_PerfFun_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilesEquipoFuncion] DROP CONSTRAINT [FK_PerfFun_perfil];
IF OBJECT_ID(N'dbo.FK_PerfRegVar_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilRegistroVariables_V012] DROP CONSTRAINT [FK_PerfRegVar_perfil];
IF OBJECT_ID(N'dbo.FK_PerfRegVar_var', N'F') IS NOT NULL ALTER TABLE dbo.[PerfilRegistroVariables_V012] DROP CONSTRAINT [FK_PerfRegVar_var];
IF OBJECT_ID(N'dbo.FK_PermPestana_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[PermisosPestana] DROP CONSTRAINT [FK_PermPestana_usuario];
IF OBJECT_ID(N'dbo.FK_Personal_esp', N'F') IS NOT NULL ALTER TABLE dbo.[Personal] DROP CONSTRAINT [FK_Personal_esp];
IF OBJECT_ID(N'dbo.FK_Personal_rol', N'F') IS NOT NULL ALTER TABLE dbo.[Personal] DROP CONSTRAINT [FK_Personal_rol];
IF OBJECT_ID(N'dbo.FK_Personal_usuario', N'F') IS NOT NULL ALTER TABLE dbo.[Personal] DROP CONSTRAINT [FK_Personal_usuario];
IF OBJECT_ID(N'dbo.FK_PlanMant_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[PlanesMantenimiento] DROP CONSTRAINT [FK_PlanMant_equipo];
IF OBJECT_ID(N'dbo.FK_PlanMant_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[PlanesMantenimiento] DROP CONSTRAINT [FK_PlanMant_perfil];
IF OBJECT_ID(N'dbo.FK_PrecProd_calidad', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosProducto] DROP CONSTRAINT [FK_PrecProd_calidad];
IF OBJECT_ID(N'dbo.FK_PrecProd_formato', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosProducto] DROP CONSTRAINT [FK_PrecProd_formato];
IF OBJECT_ID(N'dbo.FK_PrecProd_planta', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosProducto] DROP CONSTRAINT [FK_PrecProd_planta];
IF OBJECT_ID(N'dbo.FK_PrecProd_producto', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosProducto] DROP CONSTRAINT [FK_PrecProd_producto];
IF OBJECT_ID(N'dbo.FK_PrecRep_planta', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosRepuesto] DROP CONSTRAINT [FK_PrecRep_planta];
IF OBJECT_ID(N'dbo.FK_PrecRep_repuesto', N'F') IS NOT NULL ALTER TABLE dbo.[PreciosRepuesto] DROP CONSTRAINT [FK_PrecRep_repuesto];
IF OBJECT_ID(N'dbo.FK_LoteCierre_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteCierre] DROP CONSTRAINT [FK_LoteCierre_lote];
IF OBJECT_ID(N'dbo.FK_ProdLoteEq_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteEquipo] DROP CONSTRAINT [FK_ProdLoteEq_equipo];
IF OBJECT_ID(N'dbo.FK_ProdLoteEq_linea', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteEquipo] DROP CONSTRAINT [FK_ProdLoteEq_linea];
IF OBJECT_ID(N'dbo.FK_ProdLoteEq_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteEquipo] DROP CONSTRAINT [FK_ProdLoteEq_lote];
IF OBJECT_ID(N'dbo.FK_ProdLoteFechas_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteFechas] DROP CONSTRAINT [FK_ProdLoteFechas_lote];
IF OBJECT_ID(N'dbo.FK_ProdLoteFechas_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteFechas] DROP CONSTRAINT [FK_ProdLoteFechas_por];
IF OBJECT_ID(N'dbo.FK_ProdLoteMes_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLoteMes] DROP CONSTRAINT [FK_ProdLoteMes_lote];
IF OBJECT_ID(N'dbo.FK_ProdLotes_cancelado_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_cancelado_por];
IF OBJECT_ID(N'dbo.FK_ProdLotes_creado_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_creado_por];
IF OBJECT_ID(N'dbo.FK_ProdLotes_formato', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_formato];
IF OBJECT_ID(N'dbo.FK_ProdLotes_linea', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_linea];
IF OBJECT_ID(N'dbo.FK_ProdLotes_producto', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_producto];
IF OBJECT_ID(N'dbo.FK_ProdLotes_programa', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionLotes] DROP CONSTRAINT [FK_ProdLotes_programa];
IF OBJECT_ID(N'dbo.FK_ProdTrCajas_tramo', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramoCajas] DROP CONSTRAINT [FK_ProdTrCajas_tramo];
IF OBJECT_ID(N'dbo.FK_ProdTrM2_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramoM2] DROP CONSTRAINT [FK_ProdTrM2_por];
IF OBJECT_ID(N'dbo.FK_ProdTrM2_tramo', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramoM2] DROP CONSTRAINT [FK_ProdTrM2_tramo];
IF OBJECT_ID(N'dbo.FK_ProdTramos_cierre_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramos] DROP CONSTRAINT [FK_ProdTramos_cierre_por];
IF OBJECT_ID(N'dbo.FK_ProdTramos_formato', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramos] DROP CONSTRAINT [FK_ProdTramos_formato];
IF OBJECT_ID(N'dbo.FK_ProdTramos_inicio_por', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramos] DROP CONSTRAINT [FK_ProdTramos_inicio_por];
IF OBJECT_ID(N'dbo.FK_ProdTramos_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProduccionTramos] DROP CONSTRAINT [FK_ProdTramos_lote];
IF OBJECT_ID(N'dbo.FK_ProgMesHist_lote', N'F') IS NOT NULL ALTER TABLE dbo.[ProgramaMensualHistorial] DROP CONSTRAINT [FK_ProgMesHist_lote];
IF OBJECT_ID(N'dbo.FK_ProgMesHist_prog', N'F') IS NOT NULL ALTER TABLE dbo.[ProgramaMensualHistorial] DROP CONSTRAINT [FK_ProgMesHist_prog];
IF OBJECT_ID(N'dbo.FK_ProgMes_planta', N'F') IS NOT NULL ALTER TABLE dbo.[ProgramasMensuales] DROP CONSTRAINT [FK_ProgMes_planta];
IF OBJECT_ID(N'dbo.FK_PuntosAcceso_lado', N'F') IS NOT NULL ALTER TABLE dbo.[PuntosAcceso] DROP CONSTRAINT [FK_PuntosAcceso_lado];
IF OBJECT_ID(N'dbo.FK_PuntosAcceso_planta', N'F') IS NOT NULL ALTER TABLE dbo.[PuntosAcceso] DROP CONSTRAINT [FK_PuntosAcceso_planta];
IF OBJECT_ID(N'dbo.FK_RegOrig_disp', N'F') IS NOT NULL ALTER TABLE dbo.[RegistrosOriginales] DROP CONSTRAINT [FK_RegOrig_disp];
IF OBJECT_ID(N'dbo.FK_RegOrig_paquete', N'F') IS NOT NULL ALTER TABLE dbo.[RegistrosOriginales] DROP CONSTRAINT [FK_RegOrig_paquete];
IF OBJECT_ID(N'dbo.FK_Repuestos_comp', N'F') IS NOT NULL ALTER TABLE dbo.[Repuestos] DROP CONSTRAINT [FK_Repuestos_comp];
IF OBJECT_ID(N'dbo.FK_Repuestos_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[Repuestos] DROP CONSTRAINT [FK_Repuestos_perfil];
IF OBJECT_ID(N'dbo.FK_Repuestos_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[Repuestos] DROP CONSTRAINT [FK_Repuestos_tipo];
IF OBJECT_ID(N'dbo.FK_ResInd_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[ResultadosIndividuales] DROP CONSTRAINT [FK_ResInd_equipo];
IF OBJECT_ID(N'dbo.FK_ResInd_execution', N'F') IS NOT NULL ALTER TABLE dbo.[ResultadosIndividuales] DROP CONSTRAINT [FK_ResInd_execution];
IF OBJECT_ID(N'dbo.FK_ResInd_motor', N'F') IS NOT NULL ALTER TABLE dbo.[ResultadosIndividuales] DROP CONSTRAINT [FK_ResInd_motor];
IF OBJECT_ID(N'dbo.FK_ResInd_prevver', N'F') IS NOT NULL ALTER TABLE dbo.[ResultadosIndividuales] DROP CONSTRAINT [FK_ResInd_prevver];
IF OBJECT_ID(N'dbo.FK_ResumenMedHora_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[ResumenMedicionHora] DROP CONSTRAINT [FK_ResumenMedHora_equipo];
IF OBJECT_ID(N'dbo.FK_ResumenMedHora_variable', N'F') IS NOT NULL ALTER TABLE dbo.[ResumenMedicionHora] DROP CONSTRAINT [FK_ResumenMedHora_variable];
IF OBJECT_ID(N'dbo.FK_ResMesEq_funcion', N'F') IS NOT NULL ALTER TABLE dbo.[ResumenMensualEquipo] DROP CONSTRAINT [FK_ResMesEq_funcion];
IF OBJECT_ID(N'dbo.FK_ResMesEq_linea', N'F') IS NOT NULL ALTER TABLE dbo.[ResumenMensualEquipo] DROP CONSTRAINT [FK_ResMesEq_linea];
IF OBJECT_ID(N'dbo.FK_ResMesLinea_linea', N'F') IS NOT NULL ALTER TABLE dbo.[ResumenMensualLinea] DROP CONSTRAINT [FK_ResMesLinea_linea];
IF OBJECT_ID(N'dbo.FK_RolPermisos_perm', N'F') IS NOT NULL ALTER TABLE dbo.[RolPermisos] DROP CONSTRAINT [FK_RolPermisos_perm];
IF OBJECT_ID(N'dbo.FK_RolPermisos_rol', N'F') IS NOT NULL ALTER TABLE dbo.[RolPermisos] DROP CONSTRAINT [FK_RolPermisos_rol];
IF OBJECT_ID(N'dbo.FK_Sensores_disp', N'F') IS NOT NULL ALTER TABLE dbo.[Sensores] DROP CONSTRAINT [FK_Sensores_disp];
IF OBJECT_ID(N'dbo.FK_Sensores_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[Sensores] DROP CONSTRAINT [FK_Sensores_equipo];
IF OBJECT_ID(N'dbo.FK_Sensores_motor', N'F') IS NOT NULL ALTER TABLE dbo.[Sensores] DROP CONSTRAINT [FK_Sensores_motor];
IF OBJECT_ID(N'dbo.FK_Sensores_variable', N'F') IS NOT NULL ALTER TABLE dbo.[Sensores] DROP CONSTRAINT [FK_Sensores_variable];
IF OBJECT_ID(N'dbo.FK_SesMar_paro', N'F') IS NOT NULL ALTER TABLE dbo.[SesionesMarcha] DROP CONSTRAINT [FK_SesMar_paro];
IF OBJECT_ID(N'dbo.FK_SesMarcha_causa', N'F') IS NOT NULL ALTER TABLE dbo.[SesionesMarcha] DROP CONSTRAINT [FK_SesMarcha_causa];
IF OBJECT_ID(N'dbo.FK_Tarifas_franja', N'F') IS NOT NULL ALTER TABLE dbo.[TarifasEnergia] DROP CONSTRAINT [FK_Tarifas_franja];
IF OBJECT_ID(N'dbo.FK_Tarifas_planta', N'F') IS NOT NULL ALTER TABLE dbo.[TarifasEnergia] DROP CONSTRAINT [FK_Tarifas_planta];
IF OBJECT_ID(N'dbo.FK_TipComp_perfil', N'F') IS NOT NULL ALTER TABLE dbo.[TiposComponente] DROP CONSTRAINT [FK_TipComp_perfil];
IF OBJECT_ID(N'dbo.FK_TipComp_tipo', N'F') IS NOT NULL ALTER TABLE dbo.[TiposComponente] DROP CONSTRAINT [FK_TipComp_tipo];
IF OBJECT_ID(N'dbo.FK_TomaInv_equipo', N'F') IS NOT NULL ALTER TABLE dbo.[TomaInversorHistorial] DROP CONSTRAINT [FK_TomaInv_equipo];
IF OBJECT_ID(N'dbo.FK_TomaInv_inversor', N'F') IS NOT NULL ALTER TABLE dbo.[TomaInversorHistorial] DROP CONSTRAINT [FK_TomaInv_inversor];
IF OBJECT_ID(N'dbo.FK_TomaInv_motor', N'F') IS NOT NULL ALTER TABLE dbo.[TomaInversorHistorial] DROP CONSTRAINT [FK_TomaInv_motor];
IF OBJECT_ID(N'dbo.FK_TomaInv_toma', N'F') IS NOT NULL ALTER TABLE dbo.[TomaInversorHistorial] DROP CONSTRAINT [FK_TomaInv_toma];
IF OBJECT_ID(N'dbo.FK_TomaPres_toma', N'F') IS NOT NULL ALTER TABLE dbo.[TomaPresencia] DROP CONSTRAINT [FK_TomaPres_toma];
IF OBJECT_ID(N'dbo.FK_Tomas_caja', N'F') IS NOT NULL ALTER TABLE dbo.[Tomas] DROP CONSTRAINT [FK_Tomas_caja];
IF OBJECT_ID(N'dbo.FK_Tramos_linea', N'F') IS NOT NULL ALTER TABLE dbo.[TramosLinea] DROP CONSTRAINT [FK_Tramos_linea];
IF OBJECT_ID(N'dbo.FK_UbicActivo_lugar', N'F') IS NOT NULL ALTER TABLE dbo.[UbicacionesActivo] DROP CONSTRAINT [FK_UbicActivo_lugar];
IF OBJECT_ID(N'dbo.FK_UmbInv_inversor', N'F') IS NOT NULL ALTER TABLE dbo.[UmbralesInversor] DROP CONSTRAINT [FK_UmbInv_inversor];
IF OBJECT_ID(N'dbo.FK_UmbInv_modelo', N'F') IS NOT NULL ALTER TABLE dbo.[UmbralesInversor] DROP CONSTRAINT [FK_UmbInv_modelo];
IF OBJECT_ID(N'dbo.FK_UmbInv_variable', N'F') IS NOT NULL ALTER TABLE dbo.[UmbralesInversor] DROP CONSTRAINT [FK_UmbInv_variable];
IF OBJECT_ID(N'dbo.FK_UsuarioAreas_area', N'F') IS NOT NULL ALTER TABLE dbo.[UsuarioAreas] DROP CONSTRAINT [FK_UsuarioAreas_area];
IF OBJECT_ID(N'dbo.FK_UsuarioAreas_usr', N'F') IS NOT NULL ALTER TABLE dbo.[UsuarioAreas] DROP CONSTRAINT [FK_UsuarioAreas_usr];
IF OBJECT_ID(N'dbo.FK_UsuarioRoles_asig', N'F') IS NOT NULL ALTER TABLE dbo.[UsuarioRoles] DROP CONSTRAINT [FK_UsuarioRoles_asig];
IF OBJECT_ID(N'dbo.FK_UsuarioRoles_rol', N'F') IS NOT NULL ALTER TABLE dbo.[UsuarioRoles] DROP CONSTRAINT [FK_UsuarioRoles_rol];
IF OBJECT_ID(N'dbo.FK_UsuarioRoles_usr', N'F') IS NOT NULL ALTER TABLE dbo.[UsuarioRoles] DROP CONSTRAINT [FK_UsuarioRoles_usr];
IF OBJECT_ID(N'v2.FK_v2_MinadoError_fila', N'F') IS NOT NULL ALTER TABLE v2.[MinadoError] DROP CONSTRAINT [FK_v2_MinadoError_fila];
IF OBJECT_ID(N'v2.FK_v2_MinadoError_chequeo', N'F') IS NOT NULL ALTER TABLE v2.[MinadoError] DROP CONSTRAINT [FK_v2_MinadoError_chequeo];
IF OBJECT_ID(N'v2.FK_v2_MinadoFila_corrida', N'F') IS NOT NULL ALTER TABLE v2.[MinadoFila] DROP CONSTRAINT [FK_v2_MinadoFila_corrida];

-- 2. Triggers de dbo (39)
DROP TRIGGER IF EXISTS dbo.[TR_ArchMes_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_AsigNC_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_AsigSC_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Auditoria_clasificar];
DROP TRIGGER IF EXISTS dbo.[TR_Cajas_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_CalLin_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_CambEst_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_CopiaArch_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_CortesVista_insert];
DROP TRIGGER IF EXISTS dbo.[TR_CortesVista_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Cortes_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_EqComp_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_EqRol_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_EquiposCero_insertar];
DROP TRIGGER IF EXISTS dbo.[TR_EvInv_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_EvTens_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_IntFun_congelada];
DROP TRIGGER IF EXISTS dbo.[TR_Interr_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Inversores_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_LectInv_EstadoPendiente];
DROP TRIGGER IF EXISTS dbo.[TR_LoteCierre_inmutable];
DROP TRIGGER IF EXISTS dbo.[TR_MapaReg_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Mediciones_EstadoPendiente];
DROP TRIGGER IF EXISTS dbo.[TR_Nodos_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_ParamHist_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Paros_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_ProdLoteEq_inalterable];
DROP TRIGGER IF EXISTS dbo.[TR_ProdLoteFechas_inmutable];
DROP TRIGGER IF EXISTS dbo.[TR_ProdLotes_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_ProdLotes_plan_inmutable];
DROP TRIGGER IF EXISTS dbo.[TR_ProdTrCajas_solo_insertar];
DROP TRIGGER IF EXISTS dbo.[TR_ProdTrM2_solo_insertar];
DROP TRIGGER IF EXISTS dbo.[TR_ProdTramos_inalterable];
DROP TRIGGER IF EXISTS dbo.[TR_ProdTramos_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_ProgMesHist_inmutable];
DROP TRIGGER IF EXISTS dbo.[TR_SesMar_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_Sondas_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_TomaInv_no_borrar];
DROP TRIGGER IF EXISTS dbo.[TR_UmbInv_no_borrar];

-- 3. Vistas de dbo (21)
DROP VIEW IF EXISTS dbo.[CortesEnergia];
DROP VIEW IF EXISTS dbo.[EquiposCero];
DROP VIEW IF EXISTS dbo.[PerfilRegistroVariables];
DROP VIEW IF EXISTS dbo.[PerfilesRegistros];
DROP VIEW IF EXISTS dbo.[UbicacionesEquipo];
DROP VIEW IF EXISTS dbo.[ZonasPlanta];
DROP VIEW IF EXISTS dbo.[vw_AlarmaLecturasSinIdentificar];
DROP VIEW IF EXISTS dbo.[vw_Bandeja];
DROP VIEW IF EXISTS dbo.[vw_CicloEquipo];
DROP VIEW IF EXISTS dbo.[vw_CostoOportunidad];
DROP VIEW IF EXISTS dbo.[vw_EnergiaProductoLinea];
DROP VIEW IF EXISTS dbo.[vw_EquipoLugarVigente];
DROP VIEW IF EXISTS dbo.[vw_EstadoMotores];
DROP VIEW IF EXISTS dbo.[vw_IntervalosFuncionamiento];
DROP VIEW IF EXISTS dbo.[vw_LecturasInversor];
DROP VIEW IF EXISTS dbo.[vw_LotesFranjaRoja];
DROP VIEW IF EXISTS dbo.[vw_MedicionesUnificadas];
DROP VIEW IF EXISTS dbo.[vw_NodoEquiposVigente];
DROP VIEW IF EXISTS dbo.[vw_ResumenIntervenciones];
DROP VIEW IF EXISTS dbo.[vw_SerieCorriente];
DROP VIEW IF EXISTS dbo.[vw_UbicacionCeroVigente];

-- 4. Procedimientos de dbo (156, incluidos los 6 de minado)
DROP PROCEDURE IF EXISTS dbo.[sp_vx_actor_admin_verificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_actor_mantenimiento_verificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_actor_produccion_verificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_arbol_obtener];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_archivo_mensual_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_archivo_mensual_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_area_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_auditoria_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_baliza_asignar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_baliza_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_caja_activar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_caja_desactivar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_caja_detalle_obtener];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_caja_editar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_caja_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_calendario_lineas_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_cambio_estado_clasificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_cambios_estado_detectar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_cambios_estado_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_capacidad_linea_formato_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_captura_lote_recibir];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_catalogo_valor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_causa_paro_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_cierre_mes_archivar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_codigo_falla_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_compilacion_datos];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_compilacion_mensual];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_compilaciones_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_componente_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_contador_ciclo_inicial];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_copia_archivo_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_costo_unitario_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_costos_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_dispositivo_credencial];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_distribucion_obtener];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_equipo_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_equipo_mover];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_equipo_rol_cambiar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_equipos_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_espacio_obtener];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_estados_recalcular];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_evento_inversor_clasificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_formato_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_funcion_motor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_ciclos_motor];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_estado_datos];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_horas_motor];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_indicadores_motor];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_intervenciones];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_get_serie_variable];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_grafica_borrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_grafica_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_grafica_obtener];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_grafica_vista_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_graficas_bandas];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_graficas_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_graficas_objetos];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_graficas_series];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_huerfanas_reatribuir];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_interrupcion_resolver];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_interrupciones_revisar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_intervencion_cerrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_intervencion_personal_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_intervencion_repuestos_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_inversor_asignar_toma];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_inversor_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_linea_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_login_obtener_usuario];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_login_registrar_resultado];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_lote_siguiente_elegir];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_lotes_vencer];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_lugar_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_mapa_registros_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_medidor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_medidor_lectura_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_accion];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_accion_v2];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_indexar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_indexar_v2];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_revisar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_minado_revisar_v2];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_modelo_inversor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_modificar_medicion_demo];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_motor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_nodo_asignar_caja];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_nodo_historial];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_nodo_registrar_editar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_nodo_retirar_caja];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_nodos_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_opcion_captura_cambiar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_opcion_captura_leer];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_orden_clasificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_ordenes_cargar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_ordenes_confirmar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_ordenes_pendientes];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_parametro_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_paro_clasificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_paro_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_paros_revisar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_password_cambiar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_password_restablecer_admin];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_perfil_equipo_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_permisos_pestana_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_permisos_pestana_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_personal_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_plan_mantenimiento_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_planta_auditar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_planta_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_postura_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_precio_producto_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_precio_repuesto_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_precios_producto_sembrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_config_cambiar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_config_leer];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_corte_mes];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_horas_confirmar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_lote_accion];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_lote_cerrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_lote_detalle];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_lotes_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_m2_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_produccion_programa_cargar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_producto_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_programa_modificar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_punto_acceso_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_purga_ejecutar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_registrar_intervencion];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_repuesto_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_restablecer_demo];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_restauracion_comparar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_resultados_individuales_recalcular];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_resumen_estados];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_resumen_estados_cache];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_resumen_estados_sin_lecturas];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_retencion_umbral_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_revision_confirmar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_rol_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sesion_resolver];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sesiones_revisar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_asignar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_baja];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_desasignar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_editar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_historial];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sonda_registrar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_sondas_listar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_tarifa_energia_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_tendencia_variable];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_tipo_componente_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_tipo_equipo_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_toma_configurar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_tramo_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_umbral_inversor_guardar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_usuario_area_asignar];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_usuario_crear];
DROP PROCEDURE IF EXISTS dbo.[sp_vx_usuario_guardar];

-- 5. Funciones de dbo (25; incluye fn_vx_minado_filas y fn_vx_minado_filas_v2)
DROP FUNCTION IF EXISTS dbo.[fn_vx_conexion_en];
DROP FUNCTION IF EXISTS dbo.[fn_vx_conexion_en_equipo];
DROP FUNCTION IF EXISTS dbo.[fn_vx_corte_lineas];
DROP FUNCTION IF EXISTS dbo.[fn_vx_detalle_filas_mes];
DROP FUNCTION IF EXISTS dbo.[fn_vx_energia_linea];
DROP FUNCTION IF EXISTS dbo.[fn_vx_estados_parametros];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lecturas_equipo];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lecturas_equipo_conexion];
DROP FUNCTION IF EXISTS dbo.[fn_vx_linea_id];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lote_condicion];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lote_equipo_5min];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lote_equipo_mes];
DROP FUNCTION IF EXISTS dbo.[fn_vx_lote_equipo_total];
DROP FUNCTION IF EXISTS dbo.[fn_vx_minado_filas];
DROP FUNCTION IF EXISTS dbo.[fn_vx_minado_filas_v2];
DROP FUNCTION IF EXISTS dbo.[fn_vx_modo_demo];
DROP FUNCTION IF EXISTS dbo.[fn_vx_motor_vigente];
DROP FUNCTION IF EXISTS dbo.[fn_vx_parametro];
DROP FUNCTION IF EXISTS dbo.[fn_vx_planta_id];
DROP FUNCTION IF EXISTS dbo.[fn_vx_produccion_duracion_h];
DROP FUNCTION IF EXISTS dbo.[fn_vx_produccion_tramo_cajas];
DROP FUNCTION IF EXISTS dbo.[fn_vx_produccion_tramo_ceros];
DROP FUNCTION IF EXISTS dbo.[fn_vx_produccion_tramo_resumen];
DROP FUNCTION IF EXISTS dbo.[fn_vx_ubicacion_cero_en];
DROP FUNCTION IF EXISTS dbo.[fn_vx_umbral];

-- 6. Tablas de minado de v2 (hijas primero)
DROP TABLE IF EXISTS v2.[MinadoError];
DROP TABLE IF EXISTS v2.[MinadoFila];
DROP TABLE IF EXISTS v2.[MinadoChequeo];
DROP TABLE IF EXISTS v2.[MinadoCorrida];

-- 7. Tablas viejas de dbo (123)
DROP TABLE IF EXISTS dbo.[ArchivosMensuales];
DROP TABLE IF EXISTS dbo.[Areas];
DROP TABLE IF EXISTS dbo.[AsignacionBalizaEquipo];
DROP TABLE IF EXISTS dbo.[AsignacionNodoCaja];
DROP TABLE IF EXISTS dbo.[AsignacionSondaCero];
DROP TABLE IF EXISTS dbo.[Auditoria];
DROP TABLE IF EXISTS dbo.[AuditoriaAcciones];
DROP TABLE IF EXISTS dbo.[AutorizacionesOperacion];
DROP TABLE IF EXISTS dbo.[AvisosLecturasSinIdentificar];
DROP TABLE IF EXISTS dbo.[Balizas];
DROP TABLE IF EXISTS dbo.[CajasInversores];
DROP TABLE IF EXISTS dbo.[CalendarioLineas];
DROP TABLE IF EXISTS dbo.[CambiosEstado];
DROP TABLE IF EXISTS dbo.[CapacidadLineaFormato];
DROP TABLE IF EXISTS dbo.[CargasOrdenesMant];
DROP TABLE IF EXISTS dbo.[CatalogosValores];
DROP TABLE IF EXISTS dbo.[CausasParo];
DROP TABLE IF EXISTS dbo.[CodigosFallaInversor];
DROP TABLE IF EXISTS dbo.[CompilacionesMensuales];
DROP TABLE IF EXISTS dbo.[Componentes];
DROP TABLE IF EXISTS dbo.[ConfiguracionCalculo];
DROP TABLE IF EXISTS dbo.[ConfiguracionSistema];
DROP TABLE IF EXISTS dbo.[ConfiguracionVariables];
DROP TABLE IF EXISTS dbo.[ConflictosAdquisicion];
DROP TABLE IF EXISTS dbo.[ContadoresCicloMotor];
DROP TABLE IF EXISTS dbo.[CopiasArchivoMensual];
DROP TABLE IF EXISTS dbo.[CortesEnergia_V013];
DROP TABLE IF EXISTS dbo.[CostosUnitarios];
DROP TABLE IF EXISTS dbo.[Dispositivos];
DROP TABLE IF EXISTS dbo.[EjecucionesCalculo];
DROP TABLE IF EXISTS dbo.[EjecucionesMantenimiento];
DROP TABLE IF EXISTS dbo.[EquipoComponenteHistorial];
DROP TABLE IF EXISTS dbo.[EquipoMotorHistorial];
DROP TABLE IF EXISTS dbo.[EquipoRolHistorial];
DROP TABLE IF EXISTS dbo.[Equipos];
DROP TABLE IF EXISTS dbo.[EstadoCalculo];
DROP TABLE IF EXISTS dbo.[EstadoCiclos];
DROP TABLE IF EXISTS dbo.[EstadoRegistros];
DROP TABLE IF EXISTS dbo.[EstadoTramos];
DROP TABLE IF EXISTS dbo.[EventosInversor];
DROP TABLE IF EXISTS dbo.[EventosPostura];
DROP TABLE IF EXISTS dbo.[EventosTension];
DROP TABLE IF EXISTS dbo.[FuncionesMotor];
DROP TABLE IF EXISTS dbo.[GraficasGuardadas];
DROP TABLE IF EXISTS dbo.[GraficasMensuales];
DROP TABLE IF EXISTS dbo.[InterrupcionesEnergiaRed];
DROP TABLE IF EXISTS dbo.[IntervalosFuncionamiento];
DROP TABLE IF EXISTS dbo.[IntervencionPersonal];
DROP TABLE IF EXISTS dbo.[IntervencionRepuestos];
DROP TABLE IF EXISTS dbo.[IntervencionesMantenimiento];
DROP TABLE IF EXISTS dbo.[Inversores];
DROP TABLE IF EXISTS dbo.[LecturasInversor5min];
DROP TABLE IF EXISTS dbo.[LecturasInversorExtra];
DROP TABLE IF EXISTS dbo.[LecturasMedidorEnergia];
DROP TABLE IF EXISTS dbo.[LecturasNodo5min];
DROP TABLE IF EXISTS dbo.[LecturasPiezasNodo];
DROP TABLE IF EXISTS dbo.[Lineas];
DROP TABLE IF EXISTS dbo.[Lugares];
DROP TABLE IF EXISTS dbo.[MapaRegistrosInversor];
DROP TABLE IF EXISTS dbo.[Mediciones];
DROP TABLE IF EXISTS dbo.[MedicionesModificacion];
DROP TABLE IF EXISTS dbo.[MedidoresEnergia];
DROP TABLE IF EXISTS dbo.[MinadoChequeo];
DROP TABLE IF EXISTS dbo.[MinadoCorrida];
DROP TABLE IF EXISTS dbo.[MinadoError];
DROP TABLE IF EXISTS dbo.[MinadoFila];
DROP TABLE IF EXISTS dbo.[ModelosInversor];
DROP TABLE IF EXISTS dbo.[Motores];
DROP TABLE IF EXISTS dbo.[Nodos];
DROP TABLE IF EXISTS dbo.[PaquetesAdquisicion];
DROP TABLE IF EXISTS dbo.[ParametrosHistorial];
DROP TABLE IF EXISTS dbo.[Paros];
DROP TABLE IF EXISTS dbo.[PerfilRegistroVariables_V012];
DROP TABLE IF EXISTS dbo.[PerfilesEquipo];
DROP TABLE IF EXISTS dbo.[PerfilesEquipoFuncion];
DROP TABLE IF EXISTS dbo.[PerfilesRegistros_V012];
DROP TABLE IF EXISTS dbo.[Permisos];
DROP TABLE IF EXISTS dbo.[PermisosPestana];
DROP TABLE IF EXISTS dbo.[Personal];
DROP TABLE IF EXISTS dbo.[PlanesMantenimiento];
DROP TABLE IF EXISTS dbo.[Plantas];
DROP TABLE IF EXISTS dbo.[PreciosProducto];
DROP TABLE IF EXISTS dbo.[PreciosRepuesto];
DROP TABLE IF EXISTS dbo.[ProduccionFormatos];
DROP TABLE IF EXISTS dbo.[ProduccionLoteCierre];
DROP TABLE IF EXISTS dbo.[ProduccionLoteConsecutivo];
DROP TABLE IF EXISTS dbo.[ProduccionLoteEquipo];
DROP TABLE IF EXISTS dbo.[ProduccionLoteFechas];
DROP TABLE IF EXISTS dbo.[ProduccionLoteMes];
DROP TABLE IF EXISTS dbo.[ProduccionLotes];
DROP TABLE IF EXISTS dbo.[ProduccionProductos];
DROP TABLE IF EXISTS dbo.[ProduccionTramoCajas];
DROP TABLE IF EXISTS dbo.[ProduccionTramoM2];
DROP TABLE IF EXISTS dbo.[ProduccionTramos];
DROP TABLE IF EXISTS dbo.[ProgramaMensualHistorial];
DROP TABLE IF EXISTS dbo.[ProgramasMensuales];
DROP TABLE IF EXISTS dbo.[PuntosAcceso];
DROP TABLE IF EXISTS dbo.[RegistrosOriginales];
DROP TABLE IF EXISTS dbo.[Repuestos];
DROP TABLE IF EXISTS dbo.[ResultadosIndividuales];
DROP TABLE IF EXISTS dbo.[ResumenMedicionHora];
DROP TABLE IF EXISTS dbo.[ResumenMensualEquipo];
DROP TABLE IF EXISTS dbo.[ResumenMensualLinea];
DROP TABLE IF EXISTS dbo.[ResumenMensualNodo];
DROP TABLE IF EXISTS dbo.[ResumenMensualToma];
DROP TABLE IF EXISTS dbo.[RolPermisos];
DROP TABLE IF EXISTS dbo.[Roles];
DROP TABLE IF EXISTS dbo.[Sensores];
DROP TABLE IF EXISTS dbo.[SesionesMarcha];
DROP TABLE IF EXISTS dbo.[Sondas];
DROP TABLE IF EXISTS dbo.[TarifasEnergia];
DROP TABLE IF EXISTS dbo.[TiposComponente];
DROP TABLE IF EXISTS dbo.[TiposEquipo];
DROP TABLE IF EXISTS dbo.[TomaInversorHistorial];
DROP TABLE IF EXISTS dbo.[TomaPresencia];
DROP TABLE IF EXISTS dbo.[Tomas];
DROP TABLE IF EXISTS dbo.[TramosLinea];
DROP TABLE IF EXISTS dbo.[UbicacionesActivo];
DROP TABLE IF EXISTS dbo.[UmbralesInversor];
DROP TABLE IF EXISTS dbo.[UsuarioAreas];
DROP TABLE IF EXISTS dbo.[UsuarioRoles];
DROP TABLE IF EXISTS dbo.[Usuarios];
DROP TABLE IF EXISTS dbo.[Variables];

-- 8. schema_migrations pasa a v2 y se registra V086
IF OBJECT_ID(N'dbo.schema_migrations', N'U') IS NOT NULL AND OBJECT_ID(N'v2.schema_migrations', N'U') IS NULL
    ALTER SCHEMA v2 TRANSFER dbo.schema_migrations;

IF NOT EXISTS (SELECT 1 FROM v2.schema_migrations WHERE version = N'V086')
    INSERT INTO v2.schema_migrations (version, description, checksum, execution_ms)
    VALUES (N'V086', N'v2_corte_retirar_v1', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V086__v2_corte_retirar_v1'), 2)), 0);

-- Comprobaciones
IF (SELECT COUNT(*) FROM sys.tables WHERE schema_id = SCHEMA_ID(N'v2')) <> 68
    THROW 50886, N'V086: v2 debe quedar con 68 tablas.', 1;
IF EXISTS (SELECT 1 FROM sys.tables WHERE schema_id <> SCHEMA_ID(N'v2') AND is_ms_shipped = 0)
    THROW 50886, N'V086: quedaron tablas de usuario fuera de v2.', 1;
IF EXISTS (SELECT 1 FROM sys.tables WHERE name LIKE N'Minado%')
    THROW 50886, N'V086: quedaron tablas de minado.', 1;
IF EXISTS (SELECT 1 FROM sys.triggers WHERE parent_class = 1 AND is_ms_shipped = 0 AND OBJECT_SCHEMA_NAME(parent_id) = N'dbo')
    THROW 50886, N'V086: quedaron triggers en dbo.', 1;
IF (SELECT COUNT(*) FROM sys.triggers WHERE parent_class = 1 AND is_ms_shipped = 0 AND OBJECT_SCHEMA_NAME(parent_id) = N'v2') <> 25
    THROW 50886, N'V086: v2 debe conservar sus 25 triggers.', 1;
IF (SELECT COUNT(*) FROM sys.views WHERE schema_id = SCHEMA_ID(N'v2')) <> 2
    THROW 50886, N'V086: v2 debe conservar sus 2 vistas.', 1;
IF EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = 1 AND is_ms_shipped = 0 AND type IN ('V','P','FN','IF','TF') AND (name NOT LIKE N'%[_]v2' OR name LIKE N'%minado%'))
    THROW 50886, N'V086: quedaron en dbo procedimientos, vistas o funciones que no son *_v2 (o de minado).', 1;
IF (SELECT COUNT(*) FROM sys.objects WHERE schema_id = 1 AND type = 'P') <> 154
    THROW 50886, N'V086: dbo debe quedar con 154 procedimientos.', 1;
IF (SELECT COUNT(*) FROM sys.objects WHERE schema_id = 1 AND type = 'V') <> 23
    THROW 50886, N'V086: dbo debe quedar con 23 vistas.', 1;
IF (SELECT COUNT(*) FROM sys.objects WHERE schema_id = 1 AND type IN ('FN','IF','TF')) <> 29
    THROW 50886, N'V086: dbo debe quedar con 29 funciones.', 1;
IF NOT EXISTS (SELECT 1 FROM v2.schema_migrations WHERE version = N'V086')
    THROW 50886, N'V086: no quedo registrada en v2.schema_migrations.', 1;
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE OBJECT_SCHEMA_NAME(parent_object_id) <> N'v2' OR OBJECT_SCHEMA_NAME(referenced_object_id) <> N'v2')
    THROW 50886, N'V086: quedaron claves foraneas fuera de v2.', 1;

COMMIT TRANSACTION;
GO
SET NOEXEC OFF;
GO
