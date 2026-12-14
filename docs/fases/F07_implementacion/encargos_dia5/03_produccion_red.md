# Encargo 03 · pestañas Producción y Red y nodos
Lee: reglas comunes; `CAMBIOS_API_V2_produccion.md`; `CAMBIOS_API_V2_red_modelos.md` (solo /api/red/c3); tabla del 00.
Archivos: `modules/c3/{ProduccionC3,RedC3}.tsx`, `modules/c3/{produccion,red}/**`.
Rutas: /api/produccion/c3 (+/lote/:loteId), /api/produccion/lotes (+/:id, /accion), /programa(/validar), /tramos/:id/m2, /config; /api/red/c3.
Comprobación: tsc y vitest filtrados a esas carpetas.
