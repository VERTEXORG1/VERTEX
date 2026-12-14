# Encargo 04 · Administración C3 (Tablas, Editor de tabla, Usuarios, Roles, Modelos, Parámetros, Cierres, Espacio, Árbol)
Lee: reglas comunes; `CAMBIOS_API_V2_admin_tablas.md` (completo: renombres, fusiones, formularios);
`CAMBIOS_API_V2_admin_otros.md` (roles, espacio); `CAMBIOS_API_V2_red_modelos.md` (/api/admin/modelos);
`CAMBIOS_API_V2_identity_a_retencion.md` (identity, auditoría); tabla del 00.
Archivos: `modules/c3/admin/**` (incluye `admin.test.tsx`, `tablas.test.tsx`).
Rutas: /api/admin/tablas (lista, filas, POST/PUT/DELETE de filas), /admin/roles, /admin/modelos, /admin/parametros,
/admin/cierres, /admin/compilaciones, /admin/espacio, /identity/usuarios, /identity/roles.
Cuidado: nombres de tabla viejos en el código (p. ej. Inversores, MedidoresEnergia, PreciosProducto) → nombre v2 según la tabla de renombres.
Comprobación: tsc y vitest filtrados a `modules/c3/admin`.
