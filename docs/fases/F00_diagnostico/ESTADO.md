# F00 · Diagnóstico del repositorio (Etapa A/B)

- **Estado:** aprobada por el usuario (28/11/2026).
- **Conversación:** "Fases 0–1: diagnóstico y evaluación captura A vs B".
- **Entregable:** `docs/evaluacion-opciones-captura/00_diagnostico.md` (tablas de adquisición, procedimientos `sp_vx_*`, rutas de la API, endpoint del ESP32, datos reales frente a demo).
- **Corrección del 28–29/11:** conteo verificado en el servidor (solo lectura: 655.224 mediciones; 754 reales del CERO-011, último contacto 28/11 01:50 UTC) y §6, requisito de asignar la huella de cada sonda a un CERO y cambiarla en los dos sentidos.
- **Archivos tocados:** solo ese documento. Sin cambios en código, base ni dashboard.
- **Pruebas:** conteo con consulta de solo lectura en el servidor; búsqueda con grep de contraseñas, claves, IP y hashes en los documentos (sin resultados).

## Para corregir esta fase
Leer solo `00_diagnostico.md` y, si hace falta comprobar algo, el `CLAUDE.md` de la carpeta correspondiente (`apps/backend`, `database`, `firmware`).
