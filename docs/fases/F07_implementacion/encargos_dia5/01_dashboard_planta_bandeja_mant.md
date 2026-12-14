# Encargo 01 · pestañas Dashboard, Planta, Bandeja, Mantenimiento
Lee: reglas comunes; `CAMBIOS_API_V2_arbol_a_series.md` (completo); tabla viejo→nuevo del informe del 00.
Archivos: `modules/c3/{DashboardC3,DashCabecera,DashDona,DashResumen,DashTendencia,ArbolC3,PlantaC3,BandejaC3,MantenimientoC3,Anillos,Senales,franja,seleccion}.tsx`,
`modules/c3/{arbol.service,dash.service,momento.service,dashComun,dashEstado,pestanasComun}.ts`, `modules/c3/{planta,bandeja,mantenimiento}/**`, `modules/c3/dash.test.tsx`.
Rutas: /api/arbol, /api/bandeja (+caso/:id/serie), /api/mantenimiento (+kpi), /api/periodo/momento, /api/series, /api/dashboard/resumen.
Comprobación: tsc y vitest filtrados a esas rutas.
