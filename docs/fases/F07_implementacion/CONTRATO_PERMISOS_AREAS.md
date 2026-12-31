# Contrato · áreas por rol, pestañas por usuario y gestión de usuarios (28/12/2026, aprobado)

## Reglas
1. **El rol da áreas** (`planta.Secciones` activas; códigos ESMALTE, HORNOS, LINEAS, PASTA, PRENSAS, SELECCION_EMPAQUE, MANTENIMIENTO, SEMIELABORADOS, INSUMOS_GAS): NO / VER / EDITAR. Sin fila = NO. Varios roles: el mayor.
2. **El usuario tiene sus pestañas**: NO / VER / EDITAR, solo filas propias. Sin fila = NO. Se acaba «HEREDA» y las filas de pestaña del rol dejan de contar.
3. ADMINISTRADOR: todo en EDITAR; no se edita. La pestaña ADMINISTRACION es solo suya.
4. **Nivel efectivo de una pestaña** = el menor entre el nivel guardado del usuario y el de su área: MANTENIMIENTO (pestaña) depende del área MANTENIMIENTO; todas las demás, del área LINEAS.
5. Estación de gas: área INSUMOS_GAS, sin pestaña. VER = solo mirar (no anota); EDITAR = como hoy.
   Desde el 31/12/2026 puede fijarse por usuario (`PUT /api/admin/roles/area-usuario`, cuerpo `{ usuarioId, area, nivel | null }`) y manda sobre el rol; null = como el rol; si el rol da NO, no entra.
6. Usuario sin LINEAS ni MANTENIMIENTO: el servidor solo le deja las rutas de gas (si tiene INSUMOS_GAS) y sus permisos; el resto 403 (lista blanca).
7. Suspendido o retirado: 401 aunque tenga la sesión abierta (máx. ~30 s por caché). Cambio de rol o permisos: igual, sin volver a entrar.

## API
- `GET /api/identity/permisos` → `{ esAdmin, verCostos, cargarOrdenes, niveles: Record<PESTANA, Nivel> /* efectivos */, areas: Record<AREA, Nivel> }`. Desaparece `soloGas`.
- `GET /api/admin/roles` → `{ areas: {codigo,nombre,orden}[], pestanas: {codigo,nombre,orden}[], roles: {codigo,nombre,esAdmin,verCostos,cargarOrdenes,areas: Record<AREA,Nivel>}[], filas: {usuarioId,username,rolBase,esAdmin,verCostos,cargarOrdenes,niveles: Record<PESTANA,Nivel> /* GUARDADOS, no efectivos */}[] }`
- `PUT /api/admin/roles/rol/:codigo` cuerpo `{ matriz: {area, nivel}[], motivo }` → respuesta del GET.
- `PUT /api/admin/roles/:usuarioId` cuerpo `{ matriz: {pestana, nivel}[], motivo }` → respuesta del GET. `HEREDA` → 400.
- `PUT /api/admin/roles/accion`: sin cambios.
- `GET /api/identity/usuarios`: como hoy, sin los retirados.
- `POST /api/identity/usuarios`: acepta además `pestanas?: {pestana, nivel}[]` (las que nace viendo).
- `PUT /api/identity/usuarios/:id` cuerpo `{ nombre, email /* '' = quitar */, rol, password_actual }` → 200 `{ ok: true }`.
- `POST /api/identity/usuarios/:id/suspender` y `/:id/reactivar` cuerpo `{ password_actual }` → 200 `{ ok: true }`.
- `DELETE /api/identity/usuarios/:id` cuerpo `{ password_actual }` → 200 `{ borrado: boolean }` (true: borrado del todo; false: tenía historial y quedó retirado).
- Errores de regla: 400/403/404/409 con `{ error }` listo para mostrar. Nadie se suspende, se retira ni se quita su propio rol de administrador; siempre queda un administrador activo.
