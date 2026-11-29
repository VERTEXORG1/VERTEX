# F01 · Evaluación paralela de dos formas de captura (A frente a B)

- **Estado:** aprobada por el usuario (28/11/2026). La elección entre A y B queda en manos del usuario.
- **Entregables:** `docs/evaluacion-opciones-captura/01_electronica_embebidos.md`, `02_electrico_accionamientos.md`, `03_vibraciones.md`, `04_alimentacion.md`, `05_conectividad.md`, `06_mantenimiento_confiabilidad.md`, `07_base_datos_backend.md`, `08_experiencia_operario.md`, `09_costos_abastecimiento.md` (subagentes Sonnet) y `10_comparacion_A_vs_B.md` (orquestador), sin recomendar ninguna opción.
- **Archivos tocados:** solo esos documentos y este `ESTADO.md`. Sin cambios en código, base ni dashboard.
- **Pruebas:** `git status` (solo documentos en `docs/`); grep de IP, claves, `.env` y hashes (sin resultados); grep de frases de recomendación (sin resultados); cada informe tiene sección de referencias.
- **Pendientes que pueden cambiar la comparación:** §6 de `10_…` (manual del GA500, inversores no GA500, cotizaciones, Wi-Fi en planta, límite de SQL Server Express, piloto).
- **Encargo común de los subagentes:** carpeta de notas de la sesión (`F01_encargo_comun.md`), fuera del repositorio.
- **Conversación:** "Fases 0–1: diagnóstico y evaluación captura A vs B".
- **Qué se entregará:** 9 informes, uno por rol (`docs/evaluacion-opciones-captura/01_…` a `09_…`, subagentes Sonnet en paralelo con búsqueda web), y la comparación `10_comparacion_A_vs_B.md`, sin recomendar ninguna opción (la decisión es del usuario).
- **Opción A:** un dispositivo por CERO. **Opción B:** un nodo ESP32 por caja de inversores, con lectura Modbus de los Yaskawa GA500 e identificación del CERO por el código de 64 bits de su sonda DS18B20. El detalle está en el encargo de la conversación.

## Reglas de la fase
- Sin commit ni push hasta "aprobado"; solo documentos en `docs/`.
- Sin contraseñas ni valores de `.env`; lo que falte va como [PENDIENTE].
- Lo tomado de internet en **negrilla**, citas (Autor, año) y APA 7 al final; primera persona; lo no hecho, en futuro.

## Para corregir esta fase
Leer este archivo, la comparación `10_…` y solo el informe del rol afectado.
