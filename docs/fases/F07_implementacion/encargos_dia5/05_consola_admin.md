# Encargo 05 · Consola del administrador (planta, sondas, producción, registro, cambios de estado, espacio, caja, distribución, minado)
Lee: reglas comunes; `CAMBIOS_API_V2_admin_otros.md` (planta, sondas, minado, espacio, retiradas);
`CAMBIOS_API_V2_identity_a_retencion.md` (cambios-estado, auditoría, retención); `CAMBIOS_API_V2_produccion.md` (programa, lotes/acción); tabla del 00.
Archivos: `modules/consola/**` salvo `adminApi.ts` (del 00), y `modules/admin/**` (minado, usuarios, ErroresMinadoPage).
Rutas: /api/admin/planta, /admin/sondas, /admin/ceros/:cero/sonda, /admin/minado (resumen, errores, columnas-fecha),
/admin/espacio (+umbral), /admin/cambios-estado (+clasificar), /admin/auditoria, /admin/distribucion, /api/produccion/programa y lotes.
Comprobación: tsc y vitest filtrados a `modules/consola|modules/admin`.
