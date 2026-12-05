# F03 · Plan de implementación de la propuesta elegida (P6)

**Estado:** aprobada el 29/11/2026, con la marca `fase-F03`. Todavía no hay código: la implementación es F04.

## Entregables
- `01_plan_por_etapas.md`: el plan por etapas y las decisiones D1–D12, todas respondidas por el usuario. Cada etapa indica:
  - migraciones;
  - procedimientos `sp_vx_*`;
  - rutas del backend;
  - módulos del frontend;
  - pruebas;
  - efecto en el sitio de Cloudflare.
- `02_estudio_ga500.md`: el estudio del GA500 a partir del manual oficial:
  - registros Modbus que se leen;
  - indicadores que calcula el ESP32;
  - paso al formato actual y 14 variables nuevas;
  - configuración del variador.

## Etapas
| Etapa | Contenido |
|---|---|
| 0 | Preparación: copia fija de la Opción A, base de ensayo, token en `/api/equipos`, corrección de la nota del límite por base [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026] |
| 1 | Sondas (V011) y esqueleto de la consola |
| 2 | Cajas, nodos y tomas (V012): Distribución y Detalle |
| 3 | Sesiones, avisos de 24 h, baliza y huérfanas (V013) |
| 4 | Ficha del CERO |
| 5 | Retención y limpieza configurable (V014) |
| 6 | Despliegue, etapa por etapa |
| 7 | Programar el ESP32 desde la consola, con configuración por caja |
| 8 | Corte de energía y falta de red: estados internos del administrador |

El plan incluye además dos secciones que van con varias etapas: la lectura del GA500, y los umbrales y parámetros, todos ajustables.

## Decisiones clave del usuario
- **Acceso:** la consola la ve solo el usuario.
- **Opciones de captura:** un selector A/B en la consola; la Opción A queda intacta.
- **Formato:** el ESP32 convierte lo del inverter y envía al servidor el mismo formato de hoy.
- **Configuración en la consola:**
  - el intervalo de envío, que empieza en 5 min;
  - la limpieza de datos, que empieza en "nunca", con compilación mensual y el detalle de los eventos críticos conservado;
  - el tiempo que se guardan las lecturas sin CERO, que empieza en 2 h, con la baliza encendida mientras dure y sonido opcional;
  - todos los umbrales y parámetros de cálculo, por CERO y por variable;
  - la configuración de cada caja, por separado.
- **Cortes de energía:** se detectan comparando con los demás CEROS, sin hardware nuevo.
- **Programa del ESP32:** el paquete de cada caja se mantiene siempre al día.

## Agentes que trabajaron (todos con Sonnet 5.5)
1. Ingeniero de base de datos
2. Desarrollador backend
3. Desarrollador frontend
4. Ingeniero de pruebas y despliegue
5. Ingeniero de firmware y web
6. Ingeniero electrónico
7. Especialista en variadores (GA500)

El coordinador fue Opus 5.5.

## Archivos tocados
- `docs/fases/F03_plan_implementacion/` (este archivo, `01_plan_por_etapas.md` y `02_estudio_ga500.md`)
- `CLAUDE.md` raíz (fila F03 y fila F04)

No se tocó código.

## Pendientes para F04
- Pruebas de banco del convertidor del ESP32: escala de la potencia y registro de la corriente.
- `.claude/launch.json` sigue sin guardar en git; se incluye cuando F04 toque el frontend.

## Cómo corregir esta fase
Leer solo este archivo y `01_plan_por_etapas.md` (y `02_estudio_ga500.md` si la corrección es del inverter).
