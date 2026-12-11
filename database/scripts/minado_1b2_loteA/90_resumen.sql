-- 90_resumen.sql (minado 1b2, lote A): conteos por tabla. Solo informativo (no es un veredicto; la verificacion la corre otro agente).
SET NOCOUNT ON;
SELECT t.n AS tabla, t.c AS filas FROM (
          SELECT 'EstadoRegistros' n, COUNT(*) c FROM dbo.EstadoRegistros UNION ALL SELECT 'EstadoCiclos', COUNT(*) FROM dbo.EstadoCiclos UNION ALL SELECT 'EstadoTramos', COUNT(*) FROM dbo.EstadoTramos
UNION ALL SELECT 'EstadoCalculo', COUNT(*) FROM dbo.EstadoCalculo UNION ALL SELECT 'CambiosEstado', COUNT(*) FROM dbo.CambiosEstado
UNION ALL SELECT 'IntervalosFuncionamiento', COUNT(*) FROM dbo.IntervalosFuncionamiento UNION ALL SELECT 'ResultadosIndividuales', COUNT(*) FROM dbo.ResultadosIndividuales
UNION ALL SELECT 'ContadoresCicloMotor', COUNT(*) FROM dbo.ContadoresCicloMotor UNION ALL SELECT 'EquipoRolHistorial', COUNT(*) FROM dbo.EquipoRolHistorial
UNION ALL SELECT 'Componentes', COUNT(*) FROM dbo.Componentes UNION ALL SELECT 'EquipoComponenteHistorial', COUNT(*) FROM dbo.EquipoComponenteHistorial
UNION ALL SELECT 'PreciosProducto', COUNT(*) FROM dbo.PreciosProducto UNION ALL SELECT 'CostosUnitarios', COUNT(*) FROM dbo.CostosUnitarios UNION ALL SELECT 'TarifasEnergia', COUNT(*) FROM dbo.TarifasEnergia
UNION ALL SELECT 'LecturasMedidorEnergia', COUNT(*) FROM dbo.LecturasMedidorEnergia UNION ALL SELECT 'PermisosPestana', COUNT(*) FROM dbo.PermisosPestana
UNION ALL SELECT 'EventosPostura', COUNT(*) FROM dbo.EventosPostura UNION ALL SELECT 'UbicacionesActivo', COUNT(*) FROM dbo.UbicacionesActivo
UNION ALL SELECT 'IntervencionesMantenimiento', COUNT(*) FROM dbo.IntervencionesMantenimiento UNION ALL SELECT 'EventosInversor', COUNT(*) FROM dbo.EventosInversor
UNION ALL SELECT 'EventosTension (sin via de siembra)', COUNT(*) FROM dbo.EventosTension UNION ALL SELECT 'MinadoError ABIERTO', COUNT(*) FROM dbo.MinadoError WHERE Estado = 'ABIERTO') t ORDER BY 1;
