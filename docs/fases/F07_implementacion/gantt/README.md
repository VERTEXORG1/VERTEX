# F07 · gestión · cronograma S0–S15 (Gantt)

Cronograma de referencia del charter v0.3 §10 (sprints, dependencias, paralelos y tamaños), con la definición de terminado
común (§11) y el control de cambios (§13). Generado el 05/12/2026.

| Archivo | Para qué |
|---|---|
| `F07_cronograma.gan` | Archivo propio de **GanttProject 3.3** (instalado en `C:\Program Files (x86)\GanttProject-3.3`). Es el que se edita. |
| `F07_cronograma.xml` | Copia en MS Project XML (MSPDI), para ProjectLibre o MS Project. Se regenera al cambiar el `.gan` (Proyecto › Exportar). |

## Fechas: solo de referencia (decisión 100)

- Se trabaja **a diario, en dúo con Claude y los agentes**, también domingos y festivos, según las horas disponibles y los tokens.
- Calendario del Gantt: **7 días por semana, sin festivos; 1 día = 1 sesión de trabajo (4 h)**, con el tamaño mayor de cada rango
  del charter. Arranque de referencia: 07/12/2026.
- Si un sprint empieza antes o después, **no hay conflicto**: se mueve la barra (o se marca el avance) y GanttProject recalcula
  las dependencias. Nunca se espera una fecha para empezar un sprint; lo que manda es su dependencia y su mensaje 1-4.
- Las esperas sin trabajo (2 semanas de captura en S12, ~2 semanas del piloto BLE en S13, ~1 mes de datos reales en S14) van en
  gris, sin recurso ni costo de mano de obra.

## Sprints y ruta crítica

| Sprint | Inicio | Fin | Sesiones | Depende de | Costo (COP) |
|---|---|---|---|---|---|
| S0 · documentación · límite de 10 GB | 07/12/2026 | 07/12/2026 | 1 | — | 480.000 |
| S1 · base de datos · aprobación de F05 | 04/12/2026 | 05/12/2026 | 2 (hecho) | — | 960.000 |
| S2 · base de datos · migraciones y procedimientos en VERTEX_PRUEBA | 08/12/2026 | 11/12/2026 | 4 | S0, S1 | 1.920.000 |
| S3 · base de datos · minado de julio | 12/12/2026 | 14/12/2026 | 3 | S2 | 1.440.000 |
| S4 · frontend · red y nodos | 15/12/2026 | 16/12/2026 | 2 | S3 | 960.000 |
| S5 · base de datos · minado de agosto a noviembre | 15/12/2026 | 18/12/2026 | 4 | S3 | 1.920.000 |
| S6 · consola · configuración de planta | 19/12/2026 | 21/12/2026 | 3 | S5 | 1.440.000 |
| S7 · producción · carga inmutable y cierre de lote | 19/12/2026 | 20/12/2026 | 2 | S5 | 960.000 |
| S8 · mantenimiento · paros, órdenes y repuestos | 19/12/2026 | 21/12/2026 | 3 | S5 | 1.440.000 |
| S10 · frontend · gráficas comparables, exportables e historial | 19/12/2026 | 21/12/2026 | 3 | S5 | 1.440.000 |
| S9a · costos · precios con vigencia | 22/12/2026 | 23/12/2026 | 2 | S7, S8 | 960.000 |
| S9b · costos · cobertura con contadores y factura | 24/12/2026 | 24/12/2026 | 1 | S9a + terceros | 480.000 |
| S11 · base de datos · espacio y volcado a VERTEX_DEMO | 24/12/2026 | 25/12/2026 | 2 | S4–S8, S9a, S10 | 960.000 |
| S12 · firmware · captura real en una caja | 12/12/2026 | 10/01/2027 | 3 + 14 días de prueba | S2 (firmware), S11 (servidor) | 9.140.000 |
| S13 · hardware · piloto de ubicación BLE | 28/12/2026 | 28/01/2027 | 4 + ~14 días en planta | S12 | 4.288.000 |
| S14 · operación · paso a datos reales | 11/01/2027 | 12/02/2027 | 2 + ~1 mes | S11, S12 | 960.000 |
| S15 · equipos · motores de tramo de correa | 13/01/2027 | — | por definir | S14 | — |

**Ruta crítica:** S0 → S2 → S3 → S5 → S6/S8/S10 → S11 → S12 (instalación y 2 semanas de prueba) → S14 → borrar `VERTEX_DEMO`.
S9a también va en la ruta (S7/S8 → S9a → S11).
**Paralelos:** S1 con S0; S4 desde S3; S6, S7, S8 y S10 desde S5; el firmware de S12 desde S2; S13 durante S14.
**Fuera de la ruta:** S9b (depende de factura y contadores) y S15 (futuro).
**Regla:** nada que cambie configuración o meta lecturas en `VERTEX_PRUEBA` corre mientras se mina (S3, S5).

**Hitos del Gantt:** modelo nuevo en `VERTEX_PRUEBA` (fin de S2) · minado hasta noviembre (fin de S5) · `VERTEX_DEMO` con el
modelo nuevo en producción (fin de S11) · captura real estable (fin de S12) · borrar `VERTEX_DEMO` (fin de S14).

## Costos estimados (COP)

| Rubro | Base | Valor |
|---|---|---|
| Mano de obra | 41 sesiones × 4 h × 120.000 COP/h (hora de programador senior, estimado) | 19.680.000 |
| Hardware del piloto (S12) | 1 caja, 2 SIM por 6 meses y ensayos (F01b §1c) | 7.700.000 |
| Balizas BLE (S13) | 740 USD (máximo del rango 250–740, sin verificar) × TRM 3.200 | 2.368.000 |
| Servicios | Claude Pro 20 USD + servidor Hetzner ~9 USD = 29 USD/mes × 3 meses × TRM 3.200 | 278.400 |
| **Total del plan S0–S14** | | **30.026.400** (~9.400 USD) |

- La TRM de 3.200 COP/USD es la de F01 (`11_09_costos_F01b.md`); la tarifa, la hora por sesión y la TRM se cambian en
  GanttProject (Recursos › tarifa estándar por día = 480.000; costo fijo de cada compra en la tarea).
- Fuera del plan (referencia de F01b §1c): extender a 1 línea (10 cajas) ≈ 24,6 M COP de inversión; a toda la planta (60 cajas,
  77 sondas) ≈ 143,9 M COP de inversión y 20,2 M COP de operación anual. Mano de obra de los electricistas de planta: no se cuenta.

## GitHub (con permiso aparte)

- Los hitos de E0 (S1–S6) **ya están cerrados**; no hay nada que cerrar.
- Por crear: un hito por sprint con el nombre completo (S0, S1 cerrado, S2–S8, S9a, S9b, S10–S15).
