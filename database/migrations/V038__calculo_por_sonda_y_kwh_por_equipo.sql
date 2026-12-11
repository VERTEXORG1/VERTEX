SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V038__calculo_por_sonda_y_kwh_por_equipo.sql   (F07 / S3, reglas del usuario 10/12/2026, dec. 111 y 119)
-- Identidad del CERO = su sonda. Conectado -> la CAJA donde el nodo detecta la sonda da la linea; desconectado -> la BALIZA. Estado y variables: el inversor.
-- El listado TomaInversorHistorial es solo siembra: ya no decide que CERO trabajo en una linea o lote.
-- Esquema (solo esto): ProduccionLoteEquipo.origen admite 'CORTE_MES' (sello creado por el corte de mes, sp_vx_produccion_corte_mes).
-- Objetos nuevos (procedures/, CREATE OR ALTER): fn_vx_ubicacion_cero_en + vw_UbicacionCeroVigente (ubicacion por eventos: la senal mas reciente entre la
--   ultima lectura con sonda y la ultima senal de baliza; sin ventanas ni tiempos fijos; no toca TomaPresencia), fn_vx_lote_equipo_5min, fn_vx_lote_equipo_total.
--   El estado y las variables de CADA equipo (CERO, motor de tramo, otros) salen de su inversor (LecturasInversor5min por equipo_num).
-- Objetos reescritos por sonda: sp_vx_produccion_corte_mes (ademas llena ProduccionLoteEquipo), sp_vx_compilacion_datos, sp_vx_estados_recalcular,
--   sp_vx_resumen_estados (ubicacion #ub, acotada a su periodo), fn_vx_lecturas_equipo_conexion. Ya iban por sonda desde V032/V034: fn_vx_energia_linea, fn_vx_lote_equipo_mes,
--   fn_vx_produccion_tramo_ceros, sp_vx_produccion_horas_confirmar.
-- Sin reversa (dec. 112). Idempotente. Requiere V031, V033, V034.
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ProdLoteEq_origen' AND definition LIKE '%CORTE_MES%')
BEGIN
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ProdLoteEq_origen')
        ALTER TABLE dbo.ProduccionLoteEquipo DROP CONSTRAINT CK_ProdLoteEq_origen;
    ALTER TABLE dbo.ProduccionLoteEquipo WITH CHECK ADD CONSTRAINT CK_ProdLoteEq_origen CHECK (origen IN ('CIERRE_LOTE', 'CIERRE_MES', 'CORTE_MES'));
    PRINT '++ CK_ProdLoteEq_origen admite CORTE_MES.';
END
ELSE PRINT '.. CK_ProdLoteEq_origen ya admite CORTE_MES.';
GO
PRINT '-- V038 lista.';
GO
