# Análisis del esquema de tablas de VERTEX (revisión independiente, 11/12/2026)

Fuente: `VERTEX_PRUEBA` local (lectura sin bloqueos), `sys.sql_expression_dependencies`, búsqueda en
`apps/backend/src` y `DECISIONES_CERRADAS.md`. No se cambió nada.

## Resumen para decidir (10 líneas)

1. Hay 124 tablas, pero el volumen real está en 4: lecturas de inversor (777 mil filas, 107 MB), lecturas de nodo
   (298 mil, 44 MB), `Mediciones` (96 mil, 47 MB, formato viejo) y `RegistrosOriginales` (178 MB de paquetes crudos).
2. **La tabla única de lecturas que propone el usuario ya existe**: `LecturasInversor5min` guarda una fila por toma
   cada 5 min con todas las variables del inversor, la temperatura y el número de equipo. Le faltan solo la sonda y el nodo.
3. Lo que el usuario intuye es cierto: sobran tablas. Unas 15 son restos de versiones anteriores, vacías o duplicadas.
4. Lo que no se puede: sacar todo (estados, totales, energía por lote) solo con consultas. La base borra el detalle
   de 5 min cada mes (límite de 10 GB, dec. 11 y 12); lo que deba verse después del mes tiene que quedar guardado.
5. Tampoco se pueden derivar de las lecturas los movimientos de un CERO desconectado (en el banco no envía nada).
6. Un esquema razonable para este dominio son **~60–65 tablas**, no 30: mantenimiento, producción, permisos,
   auditoría y retención tienen reglas propias (inmutables, con versión) que no caben en una tabla genérica.
7. Pasar de 124 a ~62 obliga a reescribir ~100 de 153 procedimientos, ~40 servicios del backend, las pestañas del C3
   y re-minar julio y agosto: 2–3 sprints y alto riesgo justo a mitad de F07.
8. **Recomendación:** ahora, limpieza dirigida (124 → ~100): quitar restos y vacías, fusionar las triviales, sin
   re-minado. La consolidación grande (asignaciones, eventos, catálogos) se hace una sola vez antes de la base real,
   junto con el sello de noviembre (dec. 115), cuando nada esté en movimiento.
9. La tabla de lecturas se completa con `sonda_id` y `nodo_num` (cambio pequeño) para que cada fila diga por sí sola
   qué ESP32, qué toma, qué inversor y qué CERO la generó, como pide el usuario.
10. Prioridad de espacio: `RegistrosOriginales` (paquetes crudos) pesa más que las lecturas; debe purgarse con el mes.

## 1. Inventario por dominio (124 tablas)

Columna «uso»: P = la usan procedimientos/vistas; B = la usa el backend; — = nadie.

| Dominio | Tablas (filas) | Uso | Clase |
|---|---|---|---|
| **Lecturas** (12) | LecturasInversor5min (777.630), LecturasNodo5min (298.098), LecturasPiezasNodo (17.577), LecturasMedidorEnergia (20), LecturasInversorExtra (0) | P B | a |
| | Mediciones (96.439, solo `SIMULADA` de julio), MedicionesModificacion (0) | P B | d (formato EAV viejo) |
| | RegistrosOriginales (5.588, **178 MB**), PaquetesAdquisicion (5.588) | P | e (trazabilidad del paquete) |
| | ConflictosAdquisicion (0), AvisosLecturasSinIdentificar (0), Sensores (0) | P | d |
| **Topología** (18) | Plantas, Areas, Lineas, Lugares, TramosLinea, CajasInversores, Tomas, Nodos, PuntosAcceso, Inversores, MedidoresEnergia, Balizas | P B | a |
| | Dispositivos (61) ↔ Nodos (61) | P B | b (uno por nodo: fusionar) |
| | TomaPresencia (240) | P | b (columna de `Tomas`) |
| | ModelosInversor, MapaRegistrosInversor, CodigosFallaInversor, UmbralesInversor | P B | a (dec. 8: inversor de cualquier marca) |
| **Equipos** (13) | Equipos (190), Motores (218), Sondas (218), TiposEquipo, FuncionesMotor, PerfilesEquipo, Componentes, TiposComponente, Variables | P B | a |
| | PerfilesEquipoFuncion (4), ConfiguracionVariables (10) | P B | b |
| | PerfilesRegistros_V012 (1), PerfilRegistroVariables_V012 (0) | — | d (restos V012) |
| **Historiales de asignación** (8) | AsignacionNodoCaja, AsignacionSondaCero, AsignacionBalizaEquipo, TomaInversorHistorial, EquipoMotorHistorial, EquipoRolHistorial, EquipoComponenteHistorial, UbicacionesActivo | P B | b → 1–2 tablas (ver §3) |
| **Estados y eventos** (15) | SesionesMarcha (162), CambiosEstado (69, Bandeja), EventosInversor (3.044) | P B | a/e |
| | EstadoRegistros (28.440), EstadoCalculo, EstadoCiclos, EstadoTramos | P | c (caché de cálculo) |
| | EventosPostura, EventosTension, InterrupcionesEnergiaRed | P B | b (→ una tabla de eventos) |
| | CortesEnergia_V013 (0) | — | d (dec. 49: dueño único `InterrupcionesEnergiaRed`) |
| | ResultadosIndividuales (15), EjecucionesCalculo (0), IntervalosFuncionamiento (0), ContadoresCicloMotor (13) | P | c/d (motor de cálculo de F04) |
| **Paros** (3) | Paros, CausasParo, AutorizacionesOperacion (0) | P B | a |
| **Producción** (16) | ProduccionLotes, ProduccionProductos, ProduccionFormatos, ProduccionTramos, ProgramasMensuales, PreciosProducto, CalendarioLineas, CapacidadLineaFormato | P B | a |
| | ProduccionLoteCierre (versionado, dec. 17), ProduccionLoteEquipo (sello lote×equipo, dec. 111), ProduccionLoteMes (dec. 106) | P B | e (sobreviven a la purga) |
| | ProduccionLoteFechas, ProgramaMensualHistorial | P | b (→ auditoría de negocio) |
| | ProduccionTramoM2, ProduccionTramoCajas (0) | P | c |
| | ProduccionLoteConsecutivo (1) | P | d (una `SEQUENCE`) |
| **Mantenimiento** (9) | IntervencionesMantenimiento, IntervencionPersonal, IntervencionRepuestos, PlanesMantenimiento, CargasOrdenesMant, Repuestos, PreciosRepuesto, Personal | P B | a |
| | EjecucionesMantenimiento (75) | P | b (con Intervenciones) |
| **Energía y costos** (2) | TarifasEnergia, CostosUnitarios | P B | a |
| **Retención** (10) | ArchivosMensuales, CopiasArchivoMensual, CompilacionesMensuales, GraficasMensuales | P B | e (huella y 4 copias, dec. 12–14) |
| | ResumenMensualEquipo/Linea/Nodo/Toma (todas 0) | P B | b (→ 1 con nivel) |
| | ResumenMedicionHora (0), GraficasGuardadas (0) | P | c (temporal de compilación) |
| **Seguridad y auditoría** (9) | Usuarios, Roles, UsuarioRoles, UsuarioAreas, Auditoria (5.309) | P B | a/e |
| | Permisos, RolPermisos, PermisosPestana, AuditoriaAcciones | P | b (3–4 → 2) |
| **Configuración** (5) | ConfiguracionSistema, ParametrosHistorial, CatalogosValores, schema_migrations | P B | a |
| | ConfiguracionCalculo (7) | P | b (con ConfiguracionSistema) |
| **Minado demo** (4) | MinadoCorrida, MinadoFila, MinadoError, MinadoChequeo | P B | d* (se van con la demo) |

\* Las tablas de minado son de soporte; se conservan mientras dure la demo (memoria «herramientas de prueba se
conservan») y no deben pasar a la base real.

## 2. La propuesta del usuario: una tabla única de lecturas

**Ya está hecha a medias.** `LecturasInversor5min` tiene hoy: `instante, toma_num, inversor_num, equipo_num` y unas 35
variables (marcha, arranques, frecuencia, corriente, tensión, potencia, energía, contadores, fallas, temperatura del
motor, calidad, origen). Es exactamente la «fila ancha» que describe el usuario.

Cómo quedaría completa (columnas):
`instante · nodo_num (ESP32 de la caja) · caja_id · toma_num (posición 1..n en la caja) · inversor_num · sonda_id
(huella que identifica al equipo) · equipo_num · tipo_equipo (CERO/TRAMO) · linea_id · variables del inversor ·
temp_motor · calidad · origen`. Clave: (instante, toma_num). Índices: por equipo+instante y por línea+instante.

**Qué gana**
- Una sola fuente de verdad para lo medido; cada fila se explica sola aunque el CERO rote (se graba quién era en ese
  instante, no se reconstruye después).
- Permite quitar `Mediciones` (formato viejo, una fila por variable: 10–40 veces más filas para lo mismo) y
  `LecturasInversorExtra`.
- Estados de 5 min (`EstadoRegistros`, `EstadoTramos`, `EstadoCiclos`) pueden ser vistas o cálculo bajo demanda:
  un mes son ~1 millón de filas (120 tomas × 8.640), manejable con índices.

**Qué pierde o no resuelve**
- **La purga mensual** (dec. 11–12, 10 GB): el detalle de 5 min sale de la base al cerrar el mes. Todo lo que el
  Dashboard muestre de meses cerrados (estados, totales, energía por equipo y por lote, dec. 16 y 111) tiene que
  estar **guardado**, no calculado. Por eso existen `ResumenMensual*`, `ProduccionLoteMes` y `ProduccionLoteEquipo`.
- **Lotes que cruzan meses** (dec. 106, 113): el kWh de un lote abierto en julio y cerrado en septiembre no se puede
  recalcular en septiembre porque julio ya fue purgado.
- **CERO desconectado**: en el banco o en mantenimiento no envía lecturas; su ubicación y su historial de sonda,
  motor y componentes no salen de la tabla de lecturas. Hace falta un historial aparte.
- **Datos humanos**: causas de paro, confirmación en Bandeja, órdenes SAP, repuestos, horas-hombre y cierres de
  lote los escribe una persona; no son lecturas.
- **Sellos inalterables** (cierres de lote, archivos con huella): necesitan tabla propia con trigger (dec. 17, 115).
- Lecturas del nodo (RSSI, batería, reinicios) tienen otra clave (nodo, no toma) y otra frecuencia: meterlas en la
  misma fila repetiría el dato del nodo en cada toma. Conviene dejar `LecturasNodo5min` aparte.

Conclusión: la idea central (una tabla de lecturas que lo identifica todo) es correcta y ya es el diseño; la
segunda mitad («lo demás solo con consultas») choca con la retención mensual y con los datos que escribe la gente.

## 3. Esquema objetivo (~62 tablas)

| Grupo | Tablas | N.º |
|---|---|---|
| Lecturas | LecturasInversor5min (+ sonda_id, nodo_num), LecturasNodo5min, LecturasPiezasNodo, LecturasMedidorEnergia, PaquetesAdquisicion (+ crudo comprimido, se purga con el mes) | 5 |
| Topología | Plantas, Areas, Lineas, Lugares, TramosLinea, CajasInversores, Tomas (+ presencia), Nodos (+ credencial), PuntosAcceso, Inversores, ModelosInversor, MapaRegistrosInversor, MedidoresEnergia, Balizas | 14 |
| Equipos | Equipos, Motores, Sondas, Componentes, Variables, PerfilesEquipo | 6 |
| Asignaciones | **Asignaciones** (objeto: sonda/motor/inversor/baliza/nodo/componente → destino: equipo/toma/caja/lugar; desde, hasta, motivo, usuario) | 1 |
| Eventos | SesionesMarcha, **Eventos** (inversor, postura, tensión, red; tipo + valores), CambiosEstado (Bandeja), Paros | 4 |
| Producción | ProduccionLotes, ProduccionLoteCierre, ProduccionLoteEquipo, ProduccionLoteMes, ProduccionProductos, ProduccionFormatos, ProduccionTramos, ProgramasMensuales, PreciosProducto, CalendarioLineas, CapacidadLineaFormato | 11 |
| Mantenimiento | Intervenciones (+ ejecuciones), IntervencionPersonal, IntervencionRepuestos, PlanesMantenimiento, CargasOrdenesMant, Repuestos, PreciosRepuesto, Personal | 8 |
| Energía | TarifasEnergia, CostosUnitarios | 2 |
| Retención | ArchivosMensuales, CopiasArchivoMensual, CompilacionesMensuales, GraficasMensuales, **ResumenMensual** (nivel equipo/toma/nodo/línea) | 5 |
| Seguridad | Usuarios, Roles, UsuarioRoles, UsuarioAreas, Permisos (con pestaña), Auditoria (+ historiales de negocio) | 6 |
| Configuración | ConfiguracionSistema (+ cálculo), ParametrosHistorial, **Catalogos** (causas de paro, códigos de falla, tipos de equipo/componente, funciones de motor, acciones de auditoría, umbrales) | 3 |
| Demo (temporal) | MinadoCorrida, MinadoFila, MinadoError, MinadoChequeo | (4) |

Total: **65 con minado, 61 en la base real**. Estados de 5 min y m² por tramo pasan a vistas o funciones.

Precio de la fusión «genérica» (asignaciones, eventos, catálogos): se pierden las llaves foráneas directas (una
columna apunta a tablas distintas según el tipo) y las restricciones propias de cada caso; se compensa con
restricciones por tipo y procedimientos. Es un intercambio, no una mejora gratuita.

## 4. Costo y riesgo

| Opción | Qué se hace | Tablas | Toca | Re-minado | Riesgo |
|---|---|---|---|---|---|
| **A. Limpieza dirigida (ahora)** | Quitar: Mediciones, MedicionesModificacion, PerfilesRegistros_V012, PerfilRegistroVariables_V012, CortesEnergia_V013, Sensores, ConflictosAdquisicion, ResultadosIndividuales, EjecucionesCalculo, IntervalosFuncionamiento, LecturasInversorExtra (si no hay variable extra prevista), ProduccionLoteConsecutivo (→ SEQUENCE). Fusionar: TomaPresencia→Tomas, Dispositivos→Nodos, ConfiguracionCalculo→ConfiguracionSistema, ResumenMensual ×4→1, EjecucionesMantenimiento→Intervenciones. Añadir sonda_id y nodo_num a las lecturas. | 124 → ~102 | ~30 procedimientos (`Mediciones` sola está en 16), ~10 servicios (equipos, retención, espacio), 1 migración | No (datos se conservan o se mueven con la migración) | Bajo–medio |
| **B. Consolidación completa** | A + asignaciones 8→1, eventos 4→1, catálogos ~7→1, permisos 4→2, historiales de negocio → Auditoria, estados a vistas | 124 → ~62 | ~100 de 153 procedimientos, ~40 servicios, las 9 pestañas C3, pruebas del minado | Sí: julio y agosto (dec. 112: recrear y re-minar) | Alto; 2–3 sprints |
| **C. Dejar como está** | Nada | 124 | — | — | Sin costo inmediato; el desorden y 47 MB de `Mediciones` viajan a la base real |

**Recomendación:** A ahora (con su propio «sí», dec. de corridas completas), anotar B en `PENDIENTES_MEJORA.md` y
ejecutarla una sola vez antes de crear la base real (tras el sello de noviembre), cuando la base vacía reciba la
estructura nueva (dec. 25) y el re-minado ya no cueste nada. Así el usuario llega a ~60 tablas sin parar F07.

## 5. Avisos

- `RegistrosOriginales` guarda el paquete crudo (178 MB por 5.588 paquetes): hoy es la tabla más pesada. Debe entrar
  en la purga mensual y en el archivo con huella, o comprimirse siempre.
- `Mediciones` aún la leen `sp_vx_captura_lote_recibir`, `sp_vx_cambios_estado_detectar`, `sp_vx_equipos_listar`,
  `fn_vx_lecturas_equipo` y 4 archivos del backend (`equipos.service.ts`, `lecturasPrueba.ts`, `retencion.service.ts`,
  `admin-espacio.service.ts`): quitarla exige repuntarlos a `LecturasInversor5min` primero.
- `ResultadosIndividuales` alimenta `vw_EstadoMotores` y `sp_vx_get_horas_motor`: confirmar que ninguna pestaña C3
  la usa antes de quitarla.
- Las tablas con 0 filas no son todas sobrantes: `ArchivosMensuales`, `CompilacionesMensuales`, `ResumenMensual*` y
  `ProduccionTramoCajas` están vacías porque aún no se ha cerrado un mes ni hay sensor de piezas real (dec. 7 y 39).
