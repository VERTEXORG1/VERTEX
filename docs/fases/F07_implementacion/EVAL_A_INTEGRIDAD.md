# Evaluador A · Integridad primero (agente 09, solo lectura, 12/12/2026)

Entrada: `ESQUEMA_67_TABLAS.md` (66 reales + 4 de minado). Comparado con `VERTEX_PRUEBA` local, solo SELECT al catálogo.

## 1. Lo medido hoy en VERTEX_PRUEBA
| Cifra | Valor |
|---|---|
| Tablas / PK / FK / CHECK / UNIQUE / índices | 124 / 123 / 214 / 207 / 66 / 273 |
| FK con ON DELETE | 214 de 214 en NO ACTION (nunca CASCADE); 0 FK no confiables |
| FK sin índice propio en su primera columna | 138 de 214 (en tablas pequeñas no importa) |
| Triggers de tabla | 39 (inalterables, se conservan) |
| Tablas sin ninguna FK (ni entrante ni saliente) | 14: CompilacionesMensuales, ParametrosHistorial, EstadoRegistros, EstadoTramos, EstadoCiclos, EjecucionesMantenimiento, CortesEnergia_V013, AuditoriaAcciones, schema_migrations, ConfiguracionSistema, ConfiguracionCalculo, ProduccionLoteConsecutivo, ResumenMensualToma, ResumenMensualNodo |
| LecturasInversor5min | 3 999 287 filas, 501 MB (PK 400 MB, IX_equipo 55 MB, IX_toma 45 MB); ~125 B/fila |
| LecturasNodo5min | 1 857 228 filas, 477 MB (PK 77 MB, IX_recibido 35 MB) |
| RegistrosOriginales | 16 939 filas, 362 MB (el crudo; hoy equivale a `Paquetes`) |
| Mediciones | 96 439 filas, 48 MB (legado; no está en las 66) |
| EstadoRegistros | 1 554 704 filas, 39 MB (desaparece con `BloquesEstado`) |

Hoy ya existen CHECK de 5 min (`CK_LectInv5_5min`), origen 1/2, `seg_marcha` 0-300, ROM de sonda de 16 hex (`CK_Sondas_rom`) y estado/baja coherentes (`CK_Sondas_baja`). La base de partida es buena: el rediseño es renombrar y completar, no empezar.

## 2. Conexiones propuestas (todas FK declaradas, ON DELETE NO ACTION salvo nota)
| Grupo | Hija → Padre (llave) | Tipo | Nota |
|---|---|---|---|
| Jerarquía | Secciones→Plantas · Sistemas→Secciones · Tramos→Sistemas · Ubicaciones→Plantas (+Secciones opcional) | INT | `Sistemas.alimenta_a`→Sistemas (autorreferencia, CHECK ≠ propio id) |
| Caja | Cajas→Sistemas (sistema NOT NULL) y Cajas→Tramos | INT | FK compuesta (tramo, sistema)→Tramos(tramo_id, sistema) con UNIQUE(tramo_id, sistema) en Tramos: **el tramo de la caja no puede ser de otro sistema** |
| Inversor | Inversores→Cajas · Inversores→ModelosInversor · MapaRegistrosInversor→ModelosInversor · PuntosAcceso→Plantas/Ubicaciones · Balizas→Ubicaciones | INT | UNIQUE(caja, posicion_en_caja) y UNIQUE(caja, direccion_modbus): sin dos inversores en la misma posición o dirección Modbus |
| Equipos | Equipos→TiposEquipo · Equipos→Sistemas/Tramos (solo fijos; NULL si móvil) · Motores sin dueño directo | INT | CHECK: si TiposEquipo.es_movil=1 entonces sistema/tramo NULL (se garantiza con columna es_movil copiada + FK compuesta, ver §3) |
| Catálogos de equipo | FuncionesMotor→TiposEquipo · AsignacionesEquipo→Equipos · MovimientosEquipo→Equipos | INT | AsignacionesEquipo: `cual` genérico no admite FK; se parte en 4 columnas nulas (motor_id, sonda_id, baliza_id, componente_id) con CHECK de exactamente una |
| Sonda | AsignacionesEquipo→Sondas; Sondas.huella_64 UNIQUE (hoy `rom` CHAR(16) UNIQUE) | INT / BIGINT | Una sonda con asignación abierta solo en un equipo: índice UNIQUE filtrado `(sonda_id) WHERE hasta IS NULL` |
| Lecturas | LecturasInversor5min→Inversores(inversor_num), →Sondas, →Equipos; LecturasNodo5min→Cajas; LecturasMedidorEnergia→Sistemas (alcance) | INT | PK compuesta (instante, inversor_num) conservada; ver §4 sobre el índice |
| Eventos | Eventos/Paros/SesionesMarcha/CiclosMotor→Equipos (+inversor); Paros→CausasParo (2 FK: real y sugerida); EventosRed→Cajas/Sistemas; CambiosEstado→Equipos, Paros; BloquesEstado→Equipos | INT/BIGINT | Paros↔SesionesMarcha ya tienen FK cruzada (quedan) |
| Producción | ProduccionLotes→Productos, Formatos, ProgramasMensuales, Sistemas, Usuarios (creado/cancelado); CorridasLote→ProduccionLotes; ProduccionLoteEquipo→Lotes+Equipos+Sistemas; PreciosProducto→Productos; CapacidadFormato→Formatos+Sistemas; CalendarioSistemas→Sistemas; HistorialPlanes→Lotes | INT | CorridasLote/Cierre: ON DELETE CASCADE no; inmutable |
| Mantenimiento | Intervenciones→Equipos, PlanesMantenimiento, Paros (opc.); IntervencionPersonal→Intervenciones+Usuarios; IntervencionRepuestos→Intervenciones+Repuestos; PreciosRepuesto→Repuestos; PlanesMantenimiento→Equipos o TiposEquipo | INT | CargasOrdenesMant sin FK dura (texto de SAP) salvo usuario |
| Energía/Retención | ResumenDiarioEquipo→Equipos; ResumenDiarioCaja→Cajas; ArchivosDetalle→(sistema o caja); GraficasGuardadas→Usuarios; TareasProgramadas→Usuarios; CostosUnitarios→Plantas | INT | PK compuesta (fecha, equipo_num / caja_num): sin índice extra |
| Seguridad | UsuarioRoles→Usuarios+Roles; Permisos→Roles o Usuarios (CHECK uno solo); Auditoria→Usuarios; Umbrales→Variables+ModelosInversor; Catalogos autónoma | INT | `Auditoria.usuario` FK sin CASCADE; Parametros sin FK |

## 3. Coherencia equipo / sonda / caja / línea / lote
1. **Caja ↔ sistema ↔ tramo:** FK compuesta (tramo, sistema) descrita arriba (+1 UNIQUE en Tramos).
2. **Inversor ↔ caja ↔ equipo:** el equipo no se guarda en la lectura por confianza, sino derivado: `Inversores.caja` + `MovimientosEquipo(equipo→inversor, desde, hasta)`. Regla en base: índice UNIQUE filtrado `(destino_inversor) WHERE hasta IS NULL` (un inversor, un equipo abierto) y `(equipo) WHERE hasta IS NULL` (un equipo, un destino abierto). Sin solapes de fechas: trigger corto o CHECK vía `desde<hasta` más el filtrado de abiertos (solapes históricos los cubre el procedimiento, no la base).
3. **Sonda ↔ equipo:** `AsignacionesEquipo` con FK a Sondas y UNIQUE filtrado de asignación abierta. Un CERO doble tiene 2 sondas: `TiposEquipo.sondas_esperadas` se valida en el procedimiento de alta (no en CHECK, depende de otra tabla).
4. **Lectura ↔ sonda:** `LecturasInversor5min.sonda_id` NOT NULL con FK→Sondas, `equipo_num` NOT NULL con FK→Equipos. Con la regla V032 (equipo solo por sonda), la coherencia sonda→equipo en el instante se verifica por procedimiento de ingesta, no por FK (la asignación es temporal).
5. **Lote ↔ línea/sistema:** `ProduccionLoteEquipo(lote, equipo, sistema)` con FK compuesta (equipo, sistema)→Equipos(equipo_num, sistema) para que el equipo del lote pertenezca al sistema del lote. Costo: columna sistema denormalizada en Equipos fijos; los móviles no entran al lote por sistema.
6. **Rotación de lotes entre sistemas:** UNIQUE(lote, sistema) y CHECK de fechas ya existentes (`CK_ProdLotes_fechas`, `_real`, `_vigente`) se conservan.

## 4. Reglas en la base (lista)
- NOT NULL en toda FK que identifica al dueño (caja.sistema, inversor.caja, lectura.sonda_id/equipo_num, paro.equipo); NULL solo en opcionales declaradas.
- UNIQUE: huella_64 (Sondas), mac (Cajas, Balizas), serie (Inversores/Equipos/Motores donde exista), (caja,posicion), (caja,direccion_modbus), codigo en cada catálogo (Plantas, Secciones por planta, Sistemas por sección, Tramos por sistema), (variable.codigo), (modelo,variable) en MapaRegistros con vigencia.
- UNIQUE filtrados (asignaciones y movimientos abiertos), ver §3.
- CHECK (mantener los 207 actuales + nuevos): `hasta > desde` en asignaciones, movimientos, bajas; 5 min exactos y rangos (ya existen); `Sistemas.alimenta_a<>sistema_id`; XOR de columnas en Asignaciones/Permisos; porcentajes 0-100; `nivel` y `estado` como listas cerradas (las que hoy son texto libre pasan a CHECK o a FK→Catalogos; recomiendo CHECK para las de ≤ 6 valores estables y FK→Catalogos para las editables).
- ON DELETE: NO ACTION en todo (mantener). Nada se borra de los hechos; los catálogos se desactivan con `activo=0`. CASCADE solo en `IntervencionPersonal`/`IntervencionRepuestos` al borrar una intervención en borrador (decisión del usuario; por defecto no).
- WITH CHECK al crear cada FK, para que queden confiables (el optimizador las usa).
- Tipos de llave: INT IDENTITY en catálogos y equipos; **BIGINT solo en Paquetes, Eventos, CambiosEstado y BloquesEstado**; sonda_id INT con huella_64 BIGINT/BINARY(8) UNIQUE aparte (no usar la huella como llave: 8 B en cada fila de lectura de 4 M filas, +32 MB frente a INT).
- Triggers de inalterable: conservar, bajo el interruptor de modo demo (dec. 115); no sustituyen a las FK.

## 5. Falta / sobra frente a la base actual
- **Falta:** FK Cajas→Sistemas (hoy cuelga de `Lineas` y `TramosLinea` con nombres viejos); FK compuesta tramo-sistema; UNIQUE (caja,posicion) y (caja,direccion_modbus) (verificar si hoy existen); UNIQUE filtrados de asignaciones abiertas; FK de `LecturasInversor5min.sonda_id` (hoy hay FK a toma/inversor/equipo, no a sonda); FK en las 14 tablas huérfanas que sobrevivan (`ResumenDiario*`, `Parametros*`, `EstadoCiclos`→Equipos).
- **Sobra / se fusiona:** FK a Lineas/Tomas/TramosLinea/Nodos/Dispositivos/Lugares/Areas (se renombran a Sistemas/Inversores/Tramos/Cajas); `IX_LectInv5_toma` (45 MB) deja de tener razón al desaparecer toma como llave; FK de `Mediciones` (legado) caen con la tabla; tablas sin FK por ser derivadas (EstadoRegistros, EstadoTramos, ResumenMensualToma/Nodo) se reemplazan por BloquesEstado/ResumenDiario*.
- Los 138 FK sin índice son en tablas pequeñas (< 1 MB): no se indexan, salvo las de tablas de eventos y producción con DELETE/JOIN frecuente.

## 6. Cifras estimadas de la propuesta
| Concepto | Estimación | Base de la cifra |
|---|---|---|
| Espacio extra, índices de FK en tablas grandes | **0 MB** en lecturas: la FK a Sondas/Equipos/Inversores se declara **sin índice** (los padres casi no se borran). Si se quisiera `IX_sonda` en lecturas: +55 MB por 4 M filas (igual que `IX_LectInv5_equipo` medido) | |
| Espacio, índices de FK en eventos, paros, producción, mantenimiento | +3 a 6 MB en total (tablas < 40 k filas) | 138 FK sin índice, tablas < 1 MB |
| Espacio, UNIQUE filtrados y compuestos nuevos | < 1 MB | tablas de catálogo y asignaciones (< 1 000 filas) |
| Espacio liberado | ~45 MB (`IX_toma`) + ~362 MB si el crudo pasa de 16 k paquetes a crudo N días | medido |
| Total frente a 10 GB | datos actuales ≈ 1,5 GB; el cambio es despreciable (< 0,5 %) | |
| Velocidad de inserción de lecturas (4 M filas) | FK validada contra 3 padres pequeños en caché (Inversores 240, Sondas 218, Equipos 190): +5 a 10 % por lote; menos si la carga es por bloque con `INSERT...SELECT` | estimado, sin prueba de carga hecha |
| Velocidad, carga de migración con FK `WITH CHECK` | validar 4 M filas ≈ segundos a 1-2 min por FK | estimado |
| Migración | **~6 migraciones**: (1) renombres y fusiones de catálogo, (2) jerarquía + Cajas, (3) Equipos/Sondas/Asignaciones (+UNIQUE filtrados), (4) lecturas (re-FK, retirada de `IX_toma`), (5) eventos/producción/mantenimiento, (6) seguridad/retención/Parametros. Tablas tocadas ≈ 60 de 66 | por la regla «datos se migran sin re-minado» |

## 7. Riesgos
1. **Huérfanos al crear FK `WITH CHECK`:** si el minado dejó lecturas con equipo o sonda nulos, la migración falla. Mitigación: guion previo con `LEFT JOIN ... IS NULL` por cada FK antes de `ADD CONSTRAINT`; si hay huérfanos, regla del usuario (11/12): se corrigen directo.
2. **FK compuestas (caja-tramo-sistema, equipo-sistema):** exigen columna denormalizada y UNIQUE extra; si luego cambia el sistema de un equipo hay que actualizar en dos sitios. Mitigación: solo para Cajas (obligatoria) y ProduccionLoteEquipo; el resto por procedimiento.
3. **Triggers de inalterable + migración con UPDATE masivo:** hay que apagarlos con el interruptor de modo demo durante la migración y restituirlos; no olvidar.
4. **Procedimientos `sp_vx_*` (153):** renombrar tablas rompe las referencias; el cambio de nombre exige reescribir en bloque (decisiones 11, 12, 16, 39, 106, 113). Es el mayor costo real, mayor que el de las FK.
5. **Autorreferencia `alimenta_a` y ciclos:** CHECK solo evita el auto-apuntado; un ciclo A→B→A lo valida el procedimiento.
6. **Rendimiento de inserción:** la estimación no está medida; propongo una prueba de 100 k filas en `VERTEX_PRUEBA` antes del «sí» de ejecución (puntos de control: con y sin FK a Sondas).
7. **Borrado de sonda dada de baja:** nunca se borra (`baja_en`), por eso la FK sin índice en lecturas es segura; si un día se purga, un DELETE de Sondas escanearía 4 M filas.

## 8. Recomendación corta
Declarar todas las FK arriba (≈ 160 en las 66 tablas), con `WITH CHECK`, NO ACTION, sin índice en las dos tablas grandes de lecturas; 2 FK compuestas (Cajas y lote-equipo); UNIQUE filtrados para asignaciones abiertas; CHECK para listas cerradas pequeñas. Costo de espacio ≈ +5 MB, de inserción +5-10 % (por medir), de migración ~6 pasos.
