# Modelo de datos y plan del proyecto

Documentos de planificación posteriores a la entrega del semestre (desde el 03/12/2026). Nada de esta carpeta se ha aplicado a
una base ni al código; cada fase tiene su `ESTADO.md` con estado, decisiones y cómo corregirla.

## Contenido

| Carpeta | Qué es | Estado |
|---|---|---|
| `F05_basedatos_diccionario_y_migraciones/` | **F05 · base de datos · diccionario y migraciones**: `diccionario_de_datos.md` (cada tabla y columna con fuente, frecuencia, quién la llena, retención y hardware) y `migraciones_en_papel.md` (lista cerrada V017–V028 y volumen frente a 10 GB) | En revisión, no aprobada |
| `F06_gestion_charter_y_sprints/` | **F06 · gestión · charter y sprints**: `charter_del_proyecto.md` v0.2 (propósito, alcance, indicadores, línea base, sprints S0–S15 con S9a/S9b, riesgos, control de cambios) | En revisión, no aprobada; corregida tras la revisión del 03/12 |
| `investigacion_energia_y_precios/` | Síntesis de la investigación web: tarifa del kWh y precio del m² (valores iniciales estimados, a reemplazar por la factura y los datos de la planta) | Referencia |

## Convención de nombres

- **Fases:** `código · capa o tema · alias que diga de qué trata`, p. ej. «F05 · base de datos · diccionario y migraciones».
  Carpeta: `F0x_<capa>_<alias>` en minúsculas y sin tildes, p. ej. `F06_gestion_charter_y_sprints`.
- **Sprints:** `código · capa · nombre`, p. ej. «S2 · base de datos · migraciones en VERTEX_PRUEBA», «S4 · frontend · señal y
  sesiones». Los sprints del semestre se citan como E0-S1 … E0-S6.
- **Fases antiguas (E0, F00–F04):** conservan su carpeta en `docs/fases/`; el alias propuesto está en el §5 del charter.
- **Commits:** empiezan por el código de fase (`F06: …`) y se hacen solo con «aprobado»; al aprobar una fase, marca `fase-<código>`.
- Una sola versión de cada archivo; git guarda las anteriores. Sin claves, direcciones IP, correos ni datos confidenciales.
