# Encargo 00 · piezas comunes (va primero, solo)
Lee: `00_REGLAS_COMUNES.md` y los 7 `CAMBIOS_API_V2_*.md` (solo secciones de forma de respuesta / tipos).
Archivos: `contracts/*.ts` (12), `modules/consola/adminApi.ts`, `shared/**` (cliente HTTP, si algo cambia).
Hacer: tipos de respuesta y cuerpos v2 (ids numéricos, campos renombrados/fusionados, rutas retiradas fuera de los
contratos). Mantén los nombres exportados que ya existen cuando el dato sea el mismo, para no romper a 01–05; si un
nombre cambia, deja en el informe la tabla viejo → nuevo (los demás encargos la reciben).
Comprobación: tsc filtrado a `contracts/|shared/|adminApi`.
