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

> **Replanteo aprobado el 08/12/2026:** julio completo (S3: V031 y bloques 4–6) y visible en las pestañas C3 de la app real (S4), con la consola de cierre del mes (S4b) y la conformidad del usuario. Después, julio sube a `VERTEX_DEMO` y el código nuevo se despliega a la vez; luego viene S5, agosto a noviembre mes a mes. Ya está en `F07_cronograma.gan` (editado a mano el 08/12). **Pendiente del usuario:** abrir el `.gan` en GanttProject para que recalcule las fechas, guardarlo y regenerar el `.xml` (Proyecto › Exportar).
>
> **Las fechas y el costo son solo documentales:** el único límite real son los créditos de Claude y se trabaja las horas que haga falta al día.
>
> **Ciclo de S5 por mes M:** minar en `VERTEX_PRUEBA` partiendo de M−1 → verificar → prueba del usuario y empalme → subir M a `VERTEX_DEMO` → un agente que no minó prueba el empalme M−1→M en el servidor → el usuario compila M−1 → borrar M−1 de `VERTEX_PRUEBA`. Noviembre queda sin compilar hasta que entren datos reales (S14).

| Sprint | Inicio | Fin | Sesiones | Depende de | Costo (COP) |
|---|---|---|---|---|---|
| S0 · documentación · límite de 10 GB | 07/12/2026 | 07/12/2026 | 1 | — | 480.000 |
| S1 · base de datos · aprobación de F05 | 04/12/2026 | 05/12/2026 | 2 (hecho) | — | 960.000 |
| S2 · base de datos · migraciones y procedimientos en VERTEX_PRUEBA | 08/12/2026 | 11/12/2026 | 4 | S0, S1 | 1.920.000 |
| S3 · base de datos · julio completo (hechos bloques 1–3; faltan V031, 4 interrupciones y paros, 5 mantenimiento, 6 producción y contadores) | 07/12/2026 | 16/12/2026 | 3 hechas + 7 | S2 | 4.800.000 |
| S4 · frontend y backend · pestañas C3 con julio sobre `VERTEX_PRUEBA` (orden abajo) | 17/12/2026 | 07/01/2027 | 22 | S3 | 10.560.000 |
| S4b · consola · cierre y compilación del mes (la corre el usuario desde `VERTEX_DEMO`) | 08/01/2027 | 09/01/2027 | 2 | S4 | 960.000 |
| Conformidad del usuario · julio visible en `localhost:5173` | 10/01/2027 | — | hito | S4, S4b | — |
| Paso a producción · julio reemplaza `VERTEX_DEMO` y se despliega el código nuevo (sin compilar) | 10/01/2027 | 10/01/2027 | 1 | conformidad | 480.000 |
| S5 · base de datos · agosto a noviembre mes a mes (ciclo arriba) | 11/01/2027 | 16/01/2027 | 6 | paso a producción | 2.880.000 |
| S6 · consola · configuración de planta | tras S5 | | 3 | S5 | 1.440.000 |
| S7 · producción · carga inmutable y cierre de lote (las pantallas ya van en S4) | tras S5 | | 1 | S5 | 480.000 |
| S8 · mantenimiento · paros, órdenes y repuestos (las pantallas ya van en S4) | tras S5 | | 1 | S5 | 480.000 |
| S10 · frontend · exportables e historial (las gráficas ya van en S4) | tras S5 | | 1 | S5 | 480.000 |
| S9a · costos · precios con vigencia | 22/12/2026 | 23/12/2026 | 2 | S7, S8 | 960.000 |
| S9b · costos · cobertura con contadores y factura | 24/12/2026 | 24/12/2026 | 1 | S9a + terceros | 480.000 |
| S11 · base de datos · espacio y revisión final de VERTEX_DEMO (el volcado ya se hace cada mes) | tras S6–S10 | | 1 | S6–S8, S9a, S10 | 480.000 |

**Orden de S4 (sesiones):** piezas comunes (árbol de lectura, selección global, permisos por pestaña y `VER_COSTOS`, series por ámbito sobre LI5/LN5) 3 · Administración 2 · Producción 2 · Dashboard 2 · Equipos + Gráficas 3 · Planta 2 · Red y nodos 1,5 · Bandeja 2 · Mantenimiento 2 · Energía y costos 2. Las fechas posteriores a S5 las recalcula GanttProject.
| S12 · firmware · captura real en una caja | 12/12/2026 | 10/01/2027 | 3 + 14 días de prueba | S2 (firmware), S11 (servidor) | 9.140.000 |
| S13 · hardware · piloto de ubicación BLE | 28/12/2026 | 28/01/2027 | 4 + ~14 días en planta | S12 | 4.288.000 |
| S14 · operación · paso a datos reales | 11/01/2027 | 12/02/2027 | 2 + ~1 mes | S11, S12 | 960.000 |
| S15 · equipos · motores de tramo de correa | 13/01/2027 | — | por definir | S14 | — |

**Ruta crítica:** S0 → S2 → S3 → S4 → S4b → conformidad → S5 → S6/S8/S10 → S11 → S12 (instalación y 2 semanas de prueba) → S14 → borrar `VERTEX_DEMO`.
S9a también va en la ruta (S7/S8 → S9a → S11).
**Paralelos:** S1 con S0; S6, S7, S8 y S10 desde S5; el firmware de S12 desde S2; S13 durante S14.
**Fuera de la ruta:** S9b (depende de factura y contadores) y S15 (futuro).
**Regla:** nada que cambie configuración o meta lecturas en `VERTEX_PRUEBA` corre mientras se mina (S3, S5).

**Hitos del Gantt:** modelo nuevo en `VERTEX_PRUEBA` (fin de S2) · minado hasta noviembre (fin de S5) · `VERTEX_DEMO` con el
modelo nuevo en producción (fin de S11) · captura real estable (fin de S12) · borrar `VERTEX_DEMO` (fin de S14).

## Costos estimados (COP)

| Rubro | Base | Valor |
|---|---|---|
| Mano de obra | 68 sesiones (41 + 27 del replanteo del 08/12) × 4 h × 120.000 COP/h (hora de programador senior, estimado) | 32.640.000 |
| Hardware del piloto (S12) | 1 caja, 2 SIM por 6 meses y ensayos (F01b §1c) | 7.700.000 |
| Balizas BLE (S13) | 740 USD (máximo del rango 250–740, sin verificar) × TRM 3.200 | 2.368.000 |
| Servicios | Claude Pro 20 USD + servidor Hetzner ~9 USD = 29 USD/mes × 3 meses × TRM 3.200 | 278.400 |
| **Total del plan S0–S14** | | **42.986.400** (~13.400 USD) |

- La TRM de 3.200 COP/USD es la de F01 (`11_09_costos_F01b.md`); la tarifa, la hora por sesión y la TRM se cambian en
  GanttProject (Recursos › tarifa estándar por día = 480.000; costo fijo de cada compra en la tarea).
- Fuera del plan (referencia de F01b §1c): extender a 1 línea (10 cajas) ≈ 24,6 M COP de inversión; a toda la planta (60 cajas,
  77 sondas) ≈ 143,9 M COP de inversión y 20,2 M COP de operación anual. Mano de obra de los electricistas de planta: no se cuenta.

## GitHub (con permiso aparte)

- Los hitos de E0 (S1–S6) **ya están cerrados**; no hay nada que cerrar.
- Por crear: un hito por sprint con el nombre completo (S0, S1 cerrado, S2–S8, S9a, S9b, S10–S15).
