# Evaluación B · Conexión de las 66 tablas priorizando rendimiento

Evaluador B del agente 09. Solo lectura sobre `VERTEX_PRUEBA` local (SQL Server 2025 **Developer**; Express admite compresión de página y de fila desde 2016 SP1, así que lo medido aplica). Lo marcado «est.» es estimación, no medida.

## 1. Cifras medidas en VERTEX_PRUEBA (12/12/2026)
| Tabla | Filas | MB reservados | Datos / índices | Fila media | Nota |
|---|---|---|---|---|---|
| LecturasInversor5min | 3.999.287 | 501 | 400 / 101 | 55 B (PAGE) | PK (instante, toma_num) + 2 NC: toma,instante (44 MB) y equipo,instante (55 MB) |
| LecturasNodo5min | 1.857.228 | 477 | **111 usados** (76 + 35) | 25 B | 366 MB reservados sin usar (espacio muerto; reconstruir) |
| RegistrosOriginales | 16.939 | 362 | 45 + 312 LOB | ~21 KB | crudo; se vuelve `Paquetes.contenido_comprimido` |
| Mediciones | 96.439 | 48 | 15 / 33 | 5 índices NC | desaparece en las 66 |
| EstadoRegistros | 1.554.704 | 39 | 27 / 2 | 15 B | llave `equipo_id` uniqueidentifier |
| Todo lo demás | < 175.000 c/u | < 16 | | | |
- Base: 124 tablas, **214 FK**, 1.608 MB de datos. Solo 8 de 273 particiones tienen compresión (las Lecturas ya usan PAGE).
- Ritmo: 23.328 filas/día (81 equipos × 288). Con los 175 inversores previstos: ~50.400/día, ~1,5 M/mes.
- Llaves hoy: Equipos, Lineas, Tomas, Cajas, CambiosEstado, Paros, EstadoRegistros, Mediciones usan `uniqueidentifier` (16 B); las Lecturas ya usan `smallint` (`*_num`). Eventos/Paros/Sesiones usan `bigint` (8 B) con < 35.000 filas.
- Fragmentación de las Lecturas ~99 % (minado fuera de orden de instante). En producción el insert es por tiempo: sin particiones partidas.
- DMV de uso de índices vacía (la instancia se reinició); no hay base empírica de índices muertos, la lista de abajo sale del diseño.

## 2. Llaves e índices por grupo
Regla: llave sustituta pequeña, `smallint` salvo catálogos cortos (`tinyint`). Todo `uniqueidentifier` de la base actual pasa a `smallint`/`int` (el `*_num` ya existe). Fechas de lectura `datetime2(0)` (6 B → 6 B hoy a precisión 0 son 6 B; hoy es `datetime2` precisión 7 = 8 B: -2 B/fila × 4 M = ~8 MB, est.).

| Grupo | Llaves | Índices (además del PK clúster) |
|---|---|---|
| Lecturas (4) | Inversor5min: PK (instante, inversor_num) clúster, orden de inserción; Nodo5min: (instante, caja_num); Paquetes: `int` identity; Medidor: (medidor_codigo `tinyint`, desde) | Inversor: **un solo NC** (equipo_num, instante) INCLUDE (estado, seg_marcha, energia_wh); se **elimina** (toma,instante) -44 MB. Nodo: (caja_num, instante) clúster alterno no, solo NC (caja_num, recibido_en) si la bandeja lo pide. **Sin FK** |
| Planta (11) | Plantas `tinyint`; Secciones `tinyint`; Sistemas `smallint`; Tramos `smallint`; Cajas `smallint`; Inversores `smallint`; Ubicaciones `smallint`; Balizas/PuntosAcceso `smallint`; ModelosInversor `tinyint` | Cajas UNIQUE (mac) y (sistema, tramo); Inversores (caja, posicion); Sistemas (seccion, orden). FK sí |
| Equipos (9) | Equipos `smallint`; Motores `smallint`; Sondas `smallint` + UNIQUE huella_64 (binary(8)); Tipos/Funciones `tinyint`; Variables `smallint` | Sondas UNIQUE (huella_64); AsignacionesEquipo filtrado `WHERE hasta IS NULL` (equipo, objeto) y (objeto, cual) filtrado: es la unión caliente sonda→equipo; MovimientosEquipo (equipo, desde) y filtrado abiertos. FK sí |
| Eventos (8) | `int` identity (no bigint; 2.100 M sobra) | Eventos (equipo_num, instante) y (instante); Paros (equipo_num, inicio) INCLUDE (causa, seg); CambiosEstado: filtrado `abierto`, (estado, detectado_en); SesionesMarcha (equipo_num, inicio). FK sí (volumen bajo) |
| Producción (11) | `int`/`smallint`; Productos/Formatos `smallint` | ProduccionLoteEquipo (lote, equipo_num) y (equipo_num, lote); CalendarioSistemas (sistema, fecha) clúster; HistorialPlanes (lote, orden). FK sí |
| Mantenimiento (7) | `int` identity | Intervenciones (equipo_num, fecha_programada_sap) y filtrado `estado<>'cerrada'` para la pestaña; Planes (equipo_num, activo). FK sí |
| Energía y Retención (6) | ResumenDiarioEquipo/Caja con PK compuesto (ver 3) | CostosUnitarios (tipo, vigente_desde); ArchivosDetalle (mes, tabla). FK sí |
| Seguridad y Config (10) | `smallint`; Parametros llave `varchar(40)` clúster | UsuarioRoles, Permisos (rol, pestaña); Auditoria (instante) clúster, sin FK |

**FK:** de 214 a ~60 (solo dimensiones y tablas < 100.000 filas, con `WITH CHECK`). Sin FK en LecturasInversor5min, LecturasNodo5min, Paquetes, ResumenDiario* (los valida el procedimiento de ingreso: la sonda y la caja se resuelven por catálogo antes de insertar; huérfanas van a aviso, como hoy).

## 3. Resumen diario precalculado
Se alimenta con un procedimiento nocturno (`TareasProgramadas`) y un recálculo del día en curso cada 5 min (solo hoy, 175 filas).
```
ResumenDiarioEquipo  PK clúster (fecha date, equipo_num smallint)        -- 3 B + 2 B
  sistema_num smallint (foto del día), seg_marcha int, seg_paro int, seg_sin_dato int,
  arranques smallint, kwh decimal(9,3), corr_prom_dA smallint, corr_max_dA smallint,
  frec_prom_chz smallint, t_max_dC smallint, n_fallas tinyint, n_paros tinyint, calidad tinyint   (~48 B)
  NC (equipo_num, fecha) INCLUDE (seg_marcha, kwh)                        -- historia de un equipo
ResumenDiarioCaja    PK clúster (fecha, caja_num smallint)
  rssi_prom, rssi_min, reconexiones, seg_sin_red, modbus_errores, piezas int, bateria_min, reinicios  (~30 B)
```
Tamaño: 175 equipos × 365 d × 48 B ≈ 3,1 MB/año (+1,3 MB de NC); caja 50 × 365 × 30 B ≈ 0,5 MB/año. Para siempre: ~5 MB/año, despreciable frente a 10 GB.
Pestañas que lo usan: Dashboard (KPI y tendencia mensual), Planta, Producción, Energía y costos (kWh = suma de ResumenDiarioEquipo × CostosUnitarios), Red y nodos (histórico). **Solo el momento actual y el día en curso leen las Lecturas**; todo período cerrado lee el resumen.

## 4. Lecturas por pestaña (mínimo de uniones sobre las grandes)
| Pestaña | Fuente | Uniones con Lecturas |
|---|---|---|
| Dashboard | ResumenDiarioEquipo + últimas 12 h de Inversor5min por rango del clúster (instante) | 0 con dimensiones (sistema_num ya viene en la fila) |
| Planta | Sistemas/Tramos/AsignacionesEquipo filtrado + resumen del día | 0 |
| Equipos | Equipos + ResumenDiarioEquipo; detalle de 5 min por NC (equipo_num, instante) | 0-1 |
| Bandeja | CambiosEstado filtrado abierto + Eventos | 0 |
| Mantenimiento | Intervenciones filtrado + horas = SUM(seg_marcha) del resumen | 0 |
| Producción | ProduccionLoteEquipo + Calendario + resumen | 0 |
| Energía y costos | resumen × CostosUnitarios (7 filas) | 0 |
| Red y nodos | LecturasNodo5min por (caja_num, instante) y ResumenDiarioCaja | 0 |

## 5. Cifras: espacio, velocidad, migración y riesgo
| Concepto | Cifra | Base |
|---|---|---|
| Se libera por borrar Mediciones, EstadoRegistros, ResumenMedicionHora y sus índices | -87 MB | medido (48 + 39) |
| Se libera por comprimir el crudo (`COMPRESS`, gzip, ya en `contenido_comprimido`) | -250 a -300 MB de los 362 | est. 5-7× en JSON/binario repetitivo |
| Se libera por reconstruir LecturasNodo5min (reservado 477, usado 111) | -366 MB | medido (reserva muerta) |
| Se libera por quitar IX_LectInv5_toma | -44 MB | medido |
| Se libera por `uniqueidentifier`→`smallint` en llaves de tablas medianas y fechas `datetime2(0)` | -25 a -35 MB | est. |
| Se gasta: ResumenDiario + índices | +5 MB/año | est. |
| **Balance neto** | **~ -0,7 a -0,8 GB hoy**; retención 5,4 meses ≈ 0,5 GB con 81 equipos; a 175 equipos ≈ 1,1 GB/mes de Lecturas con índices (50 B + índices ≈ 70 B/fila × 1,5 M × 1 mes ≈ 105-150 MB/mes) | extrapolado de 100 B/fila total medido |
| Capacidad 10 GB | 175 equipos, 12 meses de detalle = 1,8 GB + crudo 30 d (~60 MB) + resúmenes 5 MB/año: **cabe con ~80 % libre** | est. |
| Lectura de pestañas de mes | 1,5 M filas (~80 MB leídos) → 5.250 filas (~0,3 MB): **~100-250× menos E/S** en Dashboard, Energía y Producción | est. |
| Lectura de equipo o caja puntual | seek por NC: igual que hoy (ms) | |
| Inserción (~4 M lecturas) | 3 → 2 índices por fila: **-25 a -30 %** de escrituras; sin FK ni validación por fila; insertar en orden de instante: sin particiones partidas | est. |
| Migración | **~6 migraciones** (llaves guid→smallint en dimensiones; Lecturas: quitar índice y reconstruir; resumen diario + procedimiento; FK recortadas; compresión PAGE a las ~15 tablas de volumen; retirar Mediciones y afines). **~70 tablas tocadas** (todas las que llevan `uniqueidentifier`) y **~40 procedimientos** que cambian de llave | est. |
| Riesgo | Integridad: sin FK en Lecturas (huérfanos posibles: mitigado con validación del procedimiento y control nocturno de huérfanos); resumen desfasado si falla la tarea (mitigado: recálculo idempotente de los últimos 3 días); guid→smallint es la parte cara y de mayor riesgo (reescritura de sp_vx_*); `smallint` limita a 32.767 equipos/cajas (sobra) | |

## 6. Recomendación
Adoptar las llaves cortas y el resumen diario ya; mantener las Lecturas **sin FK** y con un solo índice no agrupado; quitar `uniqueidentifier` en todas las tablas (el costo de migrar es el más alto pero se paga una vez, y el esquema nuevo ya parte con `*_num`); aplicar PAGE a Lecturas, Paquetes, Eventos y Auditoría. Antes de migrar: reconstruir LecturasNodo5min y verificar `datetime2(0)` en `instante`.
