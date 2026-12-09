# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

## Punto de partida
- Código: `main` en 389a54b (GitHub), todo lo de F04 desplegado y aceptado por el usuario.
- Modelo: `docs/modelo_de_datos_y_plan_del_proyecto/` (diccionario y migraciones V017–V028 en papel; charter v0.2 con sprints). Pendiente del «aprobado» del usuario para su commit.

## En análisis (03/12/2026, solo documentos)
- A. Ubicación genérica: cualquier equipo (CERO, motor, nodo, caja, componente) puede ubicarse u operar en cualquier área; la línea es un tipo de zona más.
- B. Límites sanos del ESP32 por caja (sondas DS18B20 por pin, inversores por RS-485, sondeo, CPU/RAM/flash, temperatura, Wi-Fi, vigilante).
- C. Mapa de pestañas y vistas nuevo, partiendo de lo ya programado.

## Decisiones del usuario (03/12/2026)
- Precios de producto por producto, formato y calidad, con vigencia editable por el administrador; nunca valores fijos. Costo de oportunidad = m² no producidos × precio vigente del producto del lote.
- Líneas activas/apagadas seleccionables por periodo (hoy L3 y L5 apagadas; hace 15 días L2 y L4).
- Prueba decisiva: minado completo de **julio** en `VERTEX_PRUEBA` con la estructura nueva. Si hay conformidad: pasa a `VERTEX_DEMO`, se borra `VERTEX_PRUEBA`, se compila la demo a Drive (detalle comprimido + imagen) y en la base quedan solo eventos y estados. En la prueba, copias de correo y USB simuladas.
- `VERTEX_DEMO` captura datos reales 1–3 meses hasta quedar ajustado; luego la base real (vacía) recibe la estructura nueva y empieza a capturar.

## Avance del 04/12/2026 (boceto C3 de pantallas)
- Boceto unificado C3 aprobado por el usuario en todas sus pestañas (Dashboard, Planta, Equipos, Bandeja, Mantenimiento,
  Producción, Energía y costos, Red y nodos, Administración), con modo claro/oscuro. Está FUERA del repositorio:
  `C:/Users/ISLENDER/AppData/Local/Claude-Data/claude_pzs8sxrjxfjjc/side-session-notes/local_bb03b3d5-5971-4864-8d9e-45e75a780066/analisis_ABC_03dic/C3_unificado/boceto.html`
  (copia fija `boceto_aprobado_04dic.html`; se ve en http://localhost:5191/C3_unificado/boceto.html). Cambios en
  `side-session-notes/local_7c7210d4-…/CAMBIOS_dashboard_ronda1_04dic.md` y `side-session-notes/local_dce4f222-…/CAMBIOS_boceto_C3_04dic_noche.md`.
- **Copia en el repositorio (04/12):** `docs/fases/F07_implementacion/boceto_C3/boceto_C3_aprobado_04dic.html` (versión
  aprobada, autocontenida) y las dos notas de cambios. La carpeta `docs/modelo_de_datos_y_plan_del_proyecto/` ya tiene commit.
- **Preguntas de F05/F06 cerradas (04/12)** con respuestas ya dadas por el usuario: sin promedios de precio del m² (precio por
  producto, formato y calidad), IVA 19 %, líneas apagadas alternativas, copias del minado simuladas, `VERTEX_PRUEBA` se borra
  tras volcar a demo, placas Techtop/Cemer e inversor GA500, resumen por hora solo como paso intermedio de la gráfica.

## Paso siguiente (análisis del 04/12/2026)
No se pasa todavía al cronograma tipo Gantt: el charter dice que las fechas se fijan al aprobar los sprints, y F05 y F06 siguen
«en revisión, no aprobadas» y se escribieron el 03/12, antes del boceto C3. Orden propuesto:
1. ✅ (04/12) **Guardar el boceto C3 en el repositorio** (p. ej. `docs/fases/F07_implementacion/boceto_C3/`) y hacer commit de la carpeta
   `docs/modelo_de_datos_y_plan_del_proyecto/` con «aprobado» del usuario, para no perder trabajo.
2. **Conciliar F05 y F06 con el boceto C3:** variables, tablas y pantallas que el boceto usa y el diccionario no tiene (o al
   revés); reemplazar las propuestas de pantallas P1–P13 del charter (§14) por las pestañas del C3; ajustar S4, S6–S10.
3. **Responder las preguntas abiertas** de F05 y F06 (precio del m² mediana/promedio e IVA, líneas apagadas, copias simuladas o
   reales en el minado, `VERTEX_PRUEBA` se conserva, resumen por hora en base, etc.) y **aprobar F05 (S1) y F06** (marcas `fase-F05`, `fase-F06`).
4. **Cronograma (Gantt):** con los sprints aprobados, poner fechas y dependencias (S0–S15, paralelos del §10) en la herramienta que
   el usuario elija (GanttProject/ProjectLibre, hitos de GitHub o ambos) y crear los hitos S0–S15 en GitHub (con permiso).
5. Arrancar S0 (límite de 10 GB en documentos y código), que puede ir junto con S1.

## Conciliación C3 ↔ F05/F06 (04/12/2026, noche)
Informe del agente: `docs/fases/F07_implementacion/conciliacion_C3_F05_F06.md` (24 «FALTA», 4 dudas, sprints, mapa P1–P13 →
pestañas, 17 lugares del resumen por hora). **Aún no aplicado** a F05/F06.

**Decisiones del usuario sobre el informe (04/12):**
- **Regla 20/80:** nada de F05 se retira aunque el boceto no lo use; lo que no tenga pantalla queda en el modelo (columnas
  NULL, tablas listas para cruzar) y se alimenta después. Nada debe obligar a reinstalar o rehacer el proyecto.
- Datos de producto (m² de tercera, código de lote `L1-2612-03`, espesor, esmalte g/m², absorción y demás características
  de esmaltes): se contemplan como tablas/columnas opcionales; **no bloquean** nada.
- **S10 no se recorta:** se conservan «comparar 2–4 variables» y «exportar». La pestaña **Gráficas** es **solo del
  administrador** (cruce de variables seleccionables); está pendiente de boceto hasta tener datos, pero el modelo la contempla.
- Resto de ajustes de sprints del informe (S4 = Red y nodos completa; calendario de líneas de S6 a S7): aceptados.
- **Resumen por hora:** corregir los 17 lugares de los documentos (se retira `RESUMEN_HORA_EN_BASE`; el código, en S2).
- **Meses cerrados:** solo en el Dashboard (estados, totales y gráfica guardada del mes); nunca baja de Drive el detalle de
  5 min; las demás pestañas ven solo el mes en curso. Confirmado.
- **Plan de mantenimiento:** SAP = preventivo cada **3 meses** calendario (no por falla); en horas = 90 d × 24 h =
  **2.160 h** (valor de F05). El boceto dice 1.500 h: se corrige a 2.160.
- **Configuración:** agregar subpestañas de Administración (líneas, tipos de equipo, perfiles, umbrales, parámetros,
  catálogos…); el administrador ve todas las pestañas.
- **Montar en el boceto** (no dejar sin pantalla): formulario de cierre de lote (verificar primero lo que ya hay en
  Producción › Lotes y cierre / «+ Abrir lote»), botón «Descartar» en Bandeja y MTBF/MTTR en Mantenimiento.
- **Estética al agregar:** sin segundas filas de botones (reducir tamaños/espacios para que quepan en la misma línea);
  cada formulario nuevo en la pestaña que le corresponde.
- **Trabajo largo: delegar varios agentes**, uno por tarea concreta.
- **Caso aparte (después, no ahora):** el tema claro del boceto aprobado «no es competente»; el usuario quiere el claro de
  la versión «desplegada en Claude» (preguntar cuál artefacto exacto), compatible con lo actual.

## Conciliación aplicada (04/12/2026, noche) · pendiente de «aprobado»
- **A (documentos):** las FALTA del informe están dentro de V017–V028 en `diccionario_de_datos.md` (nueva §15 por migración) y
  `migraciones_en_papel.md` (bloques «Agregado C3»); charter v0.3 con S4 = Red y nodos, calendario en S7, S10 completo + Gráficas
  del administrador, §14 = mapa P→pestaña C3; `RESUMEN_HORA_EN_BASE` retirado en los 17 lugares. Agregados del boceto:
  `Paros.nota_descarte`, `PREVENTIVO_TOLERANCIA_DIAS = 7`, `Motores.marca/modelo/potencia_kw/corriente_nominal_alt_a`,
  `UmbralesInversor.umbral_paro/histeresis`, `GraficasGuardadas` (V027), `PermisosPestana` (V028). Precio de TERCERA sin semilla
  («por definir»). F05 y F06 siguen sin aprobar.
- **B (boceto):** `boceto_C3/boceto_C3_trabajo.html` (base `boceto.html` de las 19:56; el aprobado intacto). Todo lo nuevo va en
  `.plano` («BORRADOR · por pulir», borde ámbar) para pulirlo después: Administración › Configuración (12 secciones, incl.
  Productos y formatos), cierre de lote y 5 variables de Pegar programa, Precios con 3 calidades e IVA 19 %, «Descartar» en
  Bandeja, MTBF/MTTR en Mantenimiento › Ciclo, prioridad y «llega al banco», «Confirmar revisión», «Programar nodo», pestaña
  **Gráficas** (solo administrador), 2.160 h. Tema claro = el del frontend desplegado («L» azul marino #1F3864, clave
  `tema_vertex`, claro por defecto). Fragmentos y guía de cada agente en la carpeta de notas de la sesión local_43351645.
- **Sin verificar:** descargas reales de Exportar CSV/SVG, vista < 900 px, tema tras recargar.
- **Por decidir:** ¿se quita de Energía › Precios la ficha estática aprobada (espesor/esmalte/absorción por línea), ahora
  duplicada en Administración › Productos y formatos? El boceto lee `CausasParo.activo`, que no está en el diccionario.

## Pedido del usuario (04/12/2026, 22:20) · siguiente paso
- Quitar lo repetido en Energía › Precios (aprobado; en curso con el integrador).
- **Sin huecos para el minado:** reportar cada FALTA (y cada elemento del §2 del informe sin pantalla) con su **pestaña/sector**.
  Si es de m², energía, producción, mantenimiento, gráficas o proyecciones: tabla completa, se **mina** y tiene formulario o
  pestaña en el boceto. Solo las características técnicas del producto (espesor, esmalte, absorción, peso por litro…) pueden
  quedar vacías.
- **Placas:** fotos nuevas en `placas_motores/` (placa_01–04). El motor vertical del CERO doble es el **mismo** del CERO de un
  solo motor. Quitar todo «pendiente de fotos/PENDIENTE» de placas en F05/F06/boceto si las fotos lo confirman.
- **Que no se repitan preguntas ya respondidas:** crear `DECISIONES_CERRADAS.md` (F07) con todas las respuestas del usuario y
  revisarlo antes de preguntar o de marcar algo como pendiente.

## Sin huecos para el minado (04–05/12/2026) · en curso, sin commit
- Hecho: `DECISIONES_CERRADAS.md` (filas 1–90; consultarlo antes de preguntar), `sin_huecos_minado.md` (Tablas 1–3:
  66 + 26 filas, 60 tablas editables en Administración › Tablas por 8 sectores; instrucciones por archivo), charter y
  `ESTADO.md` de F05/F06, `diccionario_de_datos.md` y `migraciones_en_papel.md` (V017–V028 con plan del minado de julio;
  manda sobre los demás).
- **Completado (05/12, tras el límite de uso):** integrador alineó diccionario, charter y `sin_huecos_minado.md` con migraciones
  (conexión `Y/D/D_Y`, 8 áreas, `tipo_equipo_num` con FK corregidas, `Inversores.motor_id`, `Nodos.tipo` VARCHAR(14),
  19 causas, velocidad fija de tramos, `Motores.voltaje_trabajo_v` = 440). Boceto: Administración › Tablas (8 sectores, 60
  tablas) reemplaza Configuración; Bandeja «Cambio de frecuencia»; Energía › Medidores e «Informe mensual de costos»;
  Programa del mes con 5 columnas (tabla aparte); postdata, baliza/postura, receptor de banco, diagnóstico del nodo;
  Gráficas ámbito «Tramo» (serie inventada: en la demo los tramos no tienen lecturas). Dashboard sin cambios. `node --check`
  y recorrido en el navegador sin errores de JavaScript. Respaldo previo del boceto en el scratchpad de la sesión.
- Por pulir: postdata y receptor en bloques aparte (no dentro del despiece ni de la topología); 5 columnas del programa en
  tabla aparte; en pantalla angosta la fila de botones de Tablas se desplaza de lado.
- Commit 09a79cc (05/12, aprobado). CLAUDE.md índice actualizado con la línea de F07 y la remisión a `DECISIONES_CERRADAS.md`.

## Archivos tocados
- Este `ESTADO.md`; `boceto_C3/` (nuevo; commit 6221254); `conciliacion_C3_F05_F06.md` (nuevo, sin commit); F05 y F06 `ESTADO.md`, `diccionario_de_datos.md`, `migraciones_en_papel.md` y
  `charter_del_proyecto.md` (preguntas cerradas el 04/12).

## Aprobación de F05 y F06 y siguiente paso (05/12/2026)
- F05 y F06 aprobadas (commit 11592e6, marcas `fase-F05` y `fase-F06`); CLAUDE.md al día (1360840). Sin push de nada del 05/12.
- **Siguiente: Gantt e hitos.** Cronograma S0–S15 desde el charter §10 (dependencias, paralelos y tamaños en sesiones) en
  GanttProject/ProjectLibre (archivo MS Project XML en `docs/fases/F07_implementacion/gantt/`) y hitos S0–S15 en GitHub
  (además cerrar los hitos E0 «S5» y «S6»), **con permiso aparte** para GitHub y para el push. Luego S0 junto con S1.

## Gantt de F07 (05/12/2026)
- Entregables en `gantt/`: `F07_cronograma.gan` (GanttProject 3.3, el que se edita), `F07_cronograma.xml` (MS Project XML) y
  `README.md` (tabla de sprints, ruta crítica, paralelos, hitos y costos). Decisión 100: fechas solo de referencia.
- Referencia: S0 el 07/12/2026 → volcado S11 el 25/12 → captura estable 11/01/2027 → borrar `VERTEX_DEMO` 12/02/2027.
  41 sesiones; costo estimado 30,0 M COP (mano de obra 19,7 M; hardware piloto 7,7 M; BLE 2,4 M; servicios 0,3 M).
- Prueba: GanttProject 3.3 abrió el `.gan` y lo exportó a CSV con las mismas fechas, dependencias y costos.
- Pendiente con permiso aparte: crear los hitos S0–S15 en GitHub (los de E0 ya están cerrados) y el push del 05/12.

## S0 · documentación · límite de 10 GB (05/12/2026)
- Código: `R__sp_vx_espacio_obtener.sql` (capacidad 10.240 MB, límite `LIMITE_10GB`), `database/tests/V016_retencion_pruebas.sql`,
  `admin-espacio.spec.ts` y la consola de espacio (`espacio.service.ts`, `formato.ts`, `DialogoEspacio.tsx`, `espacio.test.tsx`;
  demo en 24 % = 2,4 GB de 10 GB). Documentos: `OPERACION.md`, F02a, F03, F04, F05 con la etiqueta «corregido en S0»; bocetos de
  F02b y F04 con nota de registro histórico.
- Pruebas: Vitest backend 144/144, frontend 98/98, `tsc` verde; V016 30/30 en `VERTEX_PRUEBA` (procedimiento aplicado ahí:
  32,8 % de 10 GB). Búsqueda sin resultados vivos. 3 evaluadores Sonnet: sin hallazgos bloqueantes.
- Inventario de «1..6» fijo (16 sitios en backend, frontend y procedimientos), para S6.
- Lección: el backend usa Vitest, no Jest (el charter dice Jest).
- `VERTEX_DEMO` y el servidor no se tocan: el procedimiento y la consola nuevos llegan a producción en S11 (volcado), como todo lo de `VERTEX_PRUEBA`. El push solo con permiso (Cloudflare se actualiza desde `main`).

## S2 · respaldo previo (05/12/2026)
- Remoto `vertex-drive` creado en el servidor (Google Drive del usuario, permiso `drive.file`; la autorización de rclone 1.76 del PC
  se convirtió al formato de rclone 1.60 del servidor). Los remotos de Sinerbyte no se tocaron. La copia semanal de los domingos
  ya tiene destino.
- Copia de `VERTEX_PRUEBA` antes de S2: `VERTEX-respaldos/VERTEX_PRUEBA/VERTEX_PRUEBA-antes-S2-20261205-1040.bak.gz` (920 MB) con
  su `.sha256`; huella verificada bajándola de Drive y `gzip -t` correcto; borrada del servidor.
- Aclarado con el usuario: sin semilla mínima aparte; cada prueba SQL crea y borra sus datos; lo primero que entra es julio (S3).
- **Aprobado por el usuario (05/12, «Sí, recréala»):** borrar y recrear `VERTEX_PRUEBA` vacía; aún no se ha hecho. Sigue: recrearla, aplicar V001–V016 y escribir y aplicar V017–V028 con reversas `database/scripts/15…26` (aplicar → revertir → aplicar), luego procedimientos (4 implementadores Sonnet por grupo), `domains/retencion` (archivo del mes y restauración) y evaluadores. Sin semilla mínima aparte. `CLAUDE.md` (raíz, frontend, backend, database) con la fila de S0 **sin commit**, esperando «aprobado».

## S2 · etapa 1 · VERTEX_PRUEBA recreada (05/12/2026, 16:45 UTC)
- Respaldo confirmado en Drive antes de borrar. `VERTEX_PRUEBA` borrada y creada vacía (Latin1_General_CI_AS, SIMPLE, nivel 160,
  dueño `sa`); aplicadas V001–V016 (registradas en `schema_migrations` con su SHA-256), los 64 `R__*` (dos pasadas por
  dependencias), `seeds/01_reference_data.sql` (catálogos) y `scripts/05_parametros_calculo_estados.sql`. Usuarios
  `app_demo_user` (SELECT/EXECUTE, DENY INSERT/UPDATE/DELETE) y `vertex_seed_user` como antes; sin datos demo ni mediciones.
- Guion: `/root/s2e1/run.sh` en el servidor (archivos pasados a UTF-8; sqlcmd con `-S 127.0.0.1` y `< /dev/null`, si no relee la
  entrada del bucle).
- Verificado: mismas tablas, columnas, procedimientos, funciones, vistas y disparadores que `VERTEX_DEMO`; `sp_vx_espacio_obtener`
  corre como `app_demo_user` (0,1 % de 10 GB). V012 deja la estructura de 60 cajas y 120 tomas; no hay CEROS.
- Para corregir en V017+ (decisión 21): `ConfiguracionSistema` trae `MODO_BASE=DEMO`, `SEEDS_DEMO_APLICADOS=true`,
  `VERSION_ESQUEMA=V005`, `UMBRAL_ACTUALIDAD_MIN=6`, `OPCION_CAPTURA=A`. `CORTES_REVISADO_HASTA` lo escribe el backend al usarla.
- Sigue: etapa 2 (V017–V028 con reversas `scripts/15…26`, aplicar → revertir → aplicar).

## S2 · etapa 2 · V017–V028 y reversas 15–26 (05/12/2026, 17:18 UTC)
- Escritas por 3 implementadores Sonnet (V017–V020, V021–V024, V025–V028) desde el papel; probadas por Opus en el servidor con
  `/root/s2e2/t2.sh`: restaurar la copia de la etapa 1 (`/var/opt/mssql/backup/VERTEX_PRUEBA-S2-etapa1-vacia.bak`) → aplicar
  V017–V028 → reaplicar (idempotencia) → recompilar los `R__` → revertir 26…15 → **foto del esquema idéntica a la etapa 1**
  (objetos, columnas, índices, restricciones, texto de módulos, filas por tabla y configuración) → aplicar otra vez → **igual a la
  primera aplicación**. `VERTEX_PRUEBA` queda con V001–V028.
- Correcciones de Opus: tipo GUID en `vw_EquipoLugarVigente` (V024); reversa 19 apaga el trigger «no borrar» de
  `ParametrosHistorial`; reversa 24 recrea `TR_ProdTramos_inalterable` con el texto exacto de V015; V027 registra
  `retencion_meta_pct` y el umbral 80 en `ParametrosHistorial` (y la reversa 25 lo deshace).
- Decisiones [S2] de los implementadores (comentadas en cada archivo): `tipo_equipo_num` SMALLINT junto al GUID `tipo_equipo_id`
  en `PerfilesEquipo`/`Equipos`; `Motores` reutiliza `modelo`, `potencia_kw`, `rpm_nominal`; `CambiosEstado.tipo` admite
  `ADVERTENCIA`; `CalendarioLineas` sin semilla (la escribe el minado); `Lugares` sin coordenadas; `ProduccionLotes.codigo` pasa
  a columna real; roles nuevos `TECNICO` y `CONTABILIDAD` (se reutiliza `DIRECTOR_PRODUCCION`); `VER_COSTOS` en dominio CONFIG;
  `retencion_meta_pct = 50`; textos con tildes vía `NCHAR()` (archivos solo ASCII).
- Para la etapa 3 (procedimientos): rotos por el esquema nuevo `sp_vx_caja_detalle_obtener`, `sp_vx_distribucion_obtener`,
  `sp_vx_inversor_registrar` (`Inversores.perfil_id`); fallarán al ejecutarse `sp_vx_produccion_programa_cargar` (`codigo`,
  `linea_id`), `sp_vx_registrar_intervencion` (`clase`) y el insert de `GraficasMensuales` (`linea_id`). `PreciosProducto` se
  siembra desde los lotes existentes (vacía en base nueva): definir en la etapa 3 cómo entran los precios sin re-ejecutar V028.
  `IntervalosFuncionamiento` queda congelada (los seeds demo viejos ya no corren). Faltan `fn_vx_parametro` y `fn_vx_umbral`.

## S2 · etapa 3 · procedimientos (05/12/2026, 20:33 UTC, sin commit)
- Commit de etapas 1–2: `a898d0c`. Opus: `R__fn_vx_parametro` (ámbito > GLOBAL en `ParametrosHistorial` > `ConfiguracionSistema`
  > `ConfiguracionCalculo`) y `R__fn_vx_umbral` (INVERSOR > MODELO > `ConfiguracionVariables`). Ayudante solo para `VERTEX_PRUEBA`:
  `scratchpad/vx_prueba.sh` (rechaza otras bases; por eso las migraciones se reaplican desde copia sin el nombre de la base demo).
- 4 implementadores Sonnet (se cortaron una vez por conexión y otra por el límite de 5 h; retomados con créditos extra):
  A jerarquía/equipos/lugares (89 pruebas), B parámetros/lecturas/eventos/sesiones/interrupciones (40), C paros/mantenimiento/
  producción (87), D cierre/archivo/copias/purga/costos/permisos (60). **131 archivos `R__`** (≈ 55 nuevos). Pruebas en
  `database/tests/S2_A…S2_D_*.sql`, cada caso en `BEGIN TRAN … ROLLBACK`. Acciones de auditoría y parámetros nuevos agregados al
  final de V017–V028 (idempotentes) con su borrado en las reversas.
- Integración (Opus, `/root/s2e3/t3.sh`): copia de la etapa 1 → V017–V028 dos veces → 131 `R__` sin fallos → pruebas
  **276 OK / 0 FALLO** → base sin datos de prueba → revertir 26…15 = esquema de la etapa 1 (sin contar `R__`) → aplicar otra vez →
  `R__` → pruebas otra vez 276/0 → foto idéntica a la primera aplicación.
- Correcciones de Opus: `EventosTension.origen_deteccion` VARCHAR(16) (no cabía `BROWNOUT_NODO`); V019 copia los parámetros a
  `ParametrosHistorial` solo la primera vez.
- Decisiones [S2] de cada grupo: en el encabezado de cada `R__` y resumidas en los informes. Las más visibles: los `*_guardar`
  identifican por código; captura con `@lecturas` (JSON) y `@nodo_mac` opcionales; `sp_vx_cambios_estado_detectar` delega cortes
  en `sp_vx_interrupciones_revisar`; `sp_vx_paros_revisar` propone y nunca confirma; código de lote `L{n}-{aamm}-{nn}`;
  precios por `sp_vx_precios_producto_sembrar`; cierre exige copias con huella y `@restauracion_ok = 1` antes de ARCHIVADO.
- Pendiente para la etapa 4 (backend): `sp_vx_dispositivo_credencial` devuelve nodos (backend aún compara `equipo_codigo`);
  llamar `sp_vx_sesiones_revisar`, `sp_vx_interrupciones_revisar` y `sp_vx_paros_revisar` desde la tarea periódica;
  `domains/retencion` con el contrato del grupo D (compilar → gráfica → archivo por línea con SHA-256 → copias → restaurar y
  comparar → archivar → purgar). `V015_produccion_pruebas.sql` y `V016_retencion_pruebas.sql` dependen de datos demo (cubiertos
  en S2_C y S2_D). Rendimiento con ~1 M lecturas/mes sin medir (se mide en S3).

## S2 · etapa 4 · backend `domains/retencion` (05/12/2026, 23:27 UTC, sin commit, espera visto bueno)
- Hecha por Opus sin agentes. Archivos nuevos: `apps/backend/src/domains/retencion/{archivo-formato.ts, retencion.db.ts,
  retencion.service.ts, tests/retencion.spec.ts}` y `apps/backend/scripts/retencion-cerrar-mes.ts` (guion del cierre; sale con 1 si
  hay diferencias). Tocados: `captura.{repository,controller}.ts` + su prueba, `cambios-estado.service.ts` + su prueba,
  `vitest.config.mts` (añade `retencion` y `captura`: la prueba de captura **no estaba en la lista y no corría**).
- Formato `VX-CSV-1`: texto «;» en gzip con encabezado (versión, mes, línea, escalas), bloque por tabla y `fin;<filas>`;
  huella SHA-256 del `.csv.gz`. [S2] Lecturas del inversor → archivo de su línea (toma → caja → línea); nodo, estados y mediciones →
  archivo de planta (`@linea` NULL). Flujo `cerrarMes`: exportar y registrar → copias simuladas en `<dir>/copias/<DESTINO>/` con huella
  releída → restaurar desde la copia DRIVE en `VERTEX_RESTAURA_<aaaamm>_<azar>` (tablas creadas con `SELECT TOP 0 … UNION ALL`, sin
  IDENTITY) verificando la huella de las 4 copias → `sp_vx_restauracion_comparar` → si diferencia 0: archivar y purgar (`@forzar=1`,
  `@mes`); la base temporal se borra siempre. Con diferencias se detiene antes de archivar.
- Vuelta de 5 min (`revisarTodo`): `sp_vx_sesiones_revisar` → `sp_vx_cambios_estado_detectar` (ya llama `sp_vx_interrupciones_revisar`,
  no se repite) → `sp_vx_paros_revisar`; cada paso sigue aunque otro falle. Ojo: en `VERTEX_DEMO` (sin V021/V023) avisará fallo cada
  5 min hasta S11. Captura: un dispositivo de nodo (`equipo_codigo` NULL) recibe 400 en el formato por CERO (el formato del nodo,
  `@lecturas`, se conecta en S12).
- Pruebas: backend **165/165** (11 archivos), frontend **98/98** y `tsc` limpio. Servidor (`/root/s2e4/t4.sh`, log `t4.log`): base de la
  etapa 1 → V017–V028 → 131 `R__` → semilla del grupo D (875 filas, 2025-02) → guion: 3 archivos (L1 288, L2 288, planta 299),
  12 copias verificadas, restauración **diferencia 0** (8 conceptos), ARCHIVADO → purga 875 → PURGADO, detalle restante 0, sin bases
  temporales; luego la base se dejó limpia otra vez (V001–V028 + `R__`, 0 usuarios, 0 archivos).
- Pendiente para S11: copias reales (Drive, correos, USB) y el permiso de crear bases para el login del backend (el guion usó `sa`).
- Etapa 4 aprobada por el usuario (05/12/2026).

## S2 · etapa 5 · cierre (05/12/2026, sin commit)
- Pruebas: backend **168/168** (3 nuevas), `tsc` limpio; frontend **98/98**, `tsc -b` limpio. 3 evaluadores Sonnet (§11).
- Lecciones (correcciones de Opus):
  - La restauración comparaba solo sumas (filas, kWh, segundos): una pérdida en columnas sin suma (`Mediciones.valor`,
    temperaturas, extras) pasaba y luego se purgaba. Ahora `restaurarYComparar` añade por tabla `TABLA_FILAS` y `TABLA_SUMA`
    (`CHECKSUM_AGG(BINARY_CHECKSUM(*))` del mes en origen frente a la base temporal).
  - `cerrarMes` exige `DB_NAME() = VERTEX_PRUEBA` antes de exportar (purga con `@forzar=1`; las copias reales llegan en S11).
  - Base temporal: si ya existe, se detiene sin crearla ni borrarla (antes podía borrar una ajena); `reimportar` valida el nombre.
  - El archivo de planta vacío ya no se escribe en disco; el guion rechaza un valor de argumento que empiece por `--`.
  - Pruebas SQL: marcador `'$2b$PRUEBA'` en `password_hash` (no es un hash bcrypt; `CK_Usuarios_hash` exige el prefijo, por eso
    `'PRUEBA'` solo falló con 547); `S2_C` con la guarda de `VERTEX_PRUEBA` como las demás.
- Servidor (`/root/s2e4/t5.sh`, log `t5.log`): ciclo de la etapa 4 con el código corregido → restauración **18 conceptos,
  diferencia 0** (8 del procedimiento + 10 por tabla), ARCHIVADO, PURGADO, sin bases temporales; base limpia otra vez y pruebas
  S2_A–D **276 OK / 0 FALLO**; 0 usuarios al terminar.
- Queda para S3 (rendimiento): `exportarLinea` carga el mes entero en memoria; con ~1 M lecturas/mes hay que medir y, si hace
  falta, pasar a lectura por partes (`request.stream`) y gzip por bloques. Latentes, sin efecto hoy: `literalSql` con DECIMAL en
  notación científica y fechas con más de 3 decimales o TIME (no existen en las tablas exportadas).
- `CLAUDE.md` raíz, `apps/backend/CLAUDE.md` y `database/CLAUDE.md` actualizados con el «sí» del usuario (05/12/2026).
- Commit `b054488` (05/12/2026), sin push.

## S3 · plan acordado (05/12/2026, empieza tras renovar el límite semanal el 07/12 08:00 UTC)
- (06/12) Se hace en una **conversación nueva** (la de S2 pasó del 50 % por el análisis de tokens). Selector: Opus 5.5. Minero Sonnet 5.5,
  verificador independiente Opus 5.5 (o Sonnet) que no escribió el minado. Referencias: charter S3 (líneas ~329–362),
  `sin_huecos_minado.md`, decisiones 2, 7, 23, 26, 27, 30, 58 de `DECISIONES_CERRADAS.md`.
- Guion de minado en `database/scripts/` (bash + sqlcmd en el servidor, con `nohup` y log), **solo procedimientos normales**,
  por bloques que se prueban uno a uno sobre `VERTEX_PRUEBA` limpia:
  1. Catálogo y ubicaciones: 24 CEROS dobles + 36 simples (84 de 120 tomas), placas Cemer/Techtop, rodamientos, ubicación MANUAL y
     lugares, 120 tramos de correa (motor, inversor sin toma, sonda, velocidad), balizas/receptor/medidores (supuesto demo).
  2. Calendario de líneas con rotación (L3/L5 apagadas ahora, L2/L4 hace 15 días) y programa del mes (+1 edición reautenticada).
  3. Lecturas de 5 min de julio (inversor y nodo), sesiones, eventos y cambios de frecuencia (~60 % con motivo).
  4. Interrupciones, bajones, huérfanas (~70 % resueltas), paros con causa propuesta, sedimentación, indicios de falla, A/B/C.
  5. Mantenimiento: órdenes con horas-hombre y repuestos, prioridad de revisión, «llega al banco», 1–2 «Confirmar revisión».
  6. Producción: lotes con kWh, m² (incl. tercera), lecturas de contadores jul–nov (`fuente = MINADO`).
  Vacíos a propósito: `CostosUnitarios`, `PreciosRepuesto`, `caudal_lh`, `LecturasInversorExtra`, datos técnicos del producto,
  áreas distintas de Líneas; no se mina vibración.
- Luego: O2 al 100 % → compilar julio → archivos por línea con SHA-256 → copias (Drive asistida; correo 1, correo 2 y USB con
  permiso del usuario en cada envío, o registro simulado según responda) → restaurar y comparar (diferencia 0 por tabla) → purga →
  respaldo de `VERTEX_PRUEBA` a Drive con huella. Cifras: espacio < 60 % de 10 GB; dashboard igual antes y después de la purga.
- Antes de escribir el bloque 3, medir el rendimiento de `exportarLinea` con ~1 M lecturas (lección de S2 · etapa 5).
- Sigue: commit `F07: S2 · …` con «aprobado» (sin `.claude/launch.json`) → S3.

- (Plan original de la etapa 5:) **etapa 5 · cierre** (3 evaluadores Sonnet según §11 —avisar antes por el límite
  semanal—, correcciones, `ESTADO.md`/`CLAUDE.md` con permiso, commit `F07: S2 · …` solo con «aprobado»; sin `.claude/launch.json`).

## S3 · bloque 1 · catálogo y ubicaciones (07/12/2026, sin commit)
- Hecho en `VERTEX_PRUEBA` con `database/scripts/minado_S3_bloque1.sh` (log `/root/s3b1/ultimo.log`) y `verificar_S3_bloque1.sql`:
  78/78 chequeos y 2 corridas más sin duplicar. Verificador Opus independiente: CONFORME.
- Cifras: 6 líneas × 10 cajas × 2 tomas (120), cajas encendidas desde 01/07; 70 CEROS (60 en línea al azar con semilla: 24 dobles
  + 36 simples = 84 tomas; 10 Disponibles = 4 dobles + 6 simples, ubicación MANUAL); 120 inversores y 120 guardamotores de toma;
  60 nodos ESP32 (uno por caja); 120 tramos (motor Cemer, inversor sin toma, sonda, 18 m/min); 218 motores y 218 sondas;
  70 balizas + 1 fija del banco y receptor; 7 medidores sin lecturas. Vigencias desde 2026-07-01 00:00 UTC.
- Usuarios (11): admin (tú; sin contraseña utilizable), 1 ING_MANT_MECANICO, 1 ING_MANT_ELECTRICO, 2 TECNICO_MECANICO,
  2 TECNICO_ELECTRICO, 3 TECNICO_OPERATIVO (área LINEAS), 1 DIRECTOR_PRODUCCION; correos `@demo.vertex.local`. Roles anteriores intactos.
- Reglas saltadas con autorización del usuario: V029 (`Tomas.guardamotor`, reversa `scripts/27_revertir_V029.sql` sin ciclo);
  `@desde` opcional en `sp_vx_{sonda_asignar,inversor_asignar_toma,nodo_asignar_caja,caja_activar}`; `@guardamotor` en
  `sp_vx_toma_configurar`; nuevos `sp_vx_rol_guardar` (roles digitables) y `sp_vx_usuario_area_asignar`; un INSERT directo (admin inicial).
- Pendiente posterior (no de S3): que el técnico operativo vea en dashboard, árbol y barra solo su área (`UsuarioAreas`).
- Observaciones menores del verificador, sin corregir: accesos a pestañas por usuario (`PermisosPestana`) no fijados para los
  usuarios nuevos; vigencias a 00:00 UTC se verían 30/06 19:00 en hora de Colombia (bloques siguientes desde 05:00 UTC).

## S3 · bloque 2 · calendario y programa de julio (07/12/2026, sin commit, NO CONFORME)
- Minado en `VERTEX_PRUEBA` con `database/scripts/minado_S3_bloque2.sh` y `verificar_S3_bloque2.sql`: calendario 16 periodos
  (L2/L4 apagadas 01–10/07, L3/L5 10–25/07, L1/L6 25/07–09/08; 05:00 UTC), 6 capacidades, programa de julio CONFIRMADO
  (38 lotes, 5 variables) y 1 edicion reautenticada. 23/23 chequeos e idempotente.
- Verificador Opus: NO CONFORME. (1) la edicion dejo necesidad + stock ≠ programados y su lote pisa 13 h al siguiente;
  (2) `duracion_estimada_h` = 79,2 h > ventana de 72 h (m2_esperados suma el umbral 10 %): cada lote pisa 1 h 12 min al
  siguiente y L3/L5-2607-03 terminan 3 h dentro de APAGADA; (3) la auditoria guarda la fecha real y origen MANUAL (no el
  instante simulado ni MINADO): comportamiento de los procedimientos, sin decidir.
- Ya corregido SOLO en el guion local (sin correr): m2 / 1,10, edicion −10 % con necesidad = programados − stock, 3 chequeos nuevos.
- Julio no se puede rehacer (programa inmutable, calendario no se borra). Decision del usuario: julio pasa despues a
  `VERTEX_DEMO`, no puede quedar con errores → recrear `VERTEX_PRUEBA` y repetir bloques 1–2 (pedir permiso expreso),
  DESPUES de modelar los requisitos nuevos.

## Requisitos nuevos del usuario (07/12/2026) · por analizar contra el modelo
- **Lote vencido sin cierre:** al pasar `fin_prog` sin cierre, el SISTEMA deja el fin ABIERTO (una sola vez, no dia a dia)
  y registra quien cambio la fecha (SISTEMA o persona). Entre el fin programado y el cierre, los m2 se muestran del lote en
  franja ROJA, sin cargarse aun. El supervisor digita fecha y hora reales de cierre → la franja desaparece y el lote se
  queda con los m2 hasta esa hora; lo producido desde ahi (si ya corria el lote siguiente, mismo formato) va al siguiente.
- **Al cerrar, pregunta si sigue el lote del programa:** Si → el siguiente arranca en la fecha real (cambio marcado SISTEMA).
  No → primero ofrece ADELANTAR un lote del programa del mes (lista); si no, ficha tecnica del producto nuevo.
- **Carga de ordenes de mantenimiento** (mientras llega SAP): documento cargado como el programa de produccion; el lector
  clasifica cada orden en ELECTRICA o MECANICA; cada tecnico ve solo sus pendientes. Se deja construido aunque no se use aun.
- Pistas: `ProduccionLotes.adelantado` ya existe; revisar `DECISIONES_CERRADAS.md` antes de proponer.
- **Dudas resueltas el 07/12** → decisiones 101–110 de `DECISIONES_CERRADAS.md` (la 39 reescrita: el modelo ya lee piezas).

## V030 · lote vencido, cierre encadenado y órdenes SAP (07/12/2026, escrita, SIN aplicar ni probar)
- `database/migrations/V030__lote_vencido_cierre_encadenado_ordenes_sap.sql` y `database/scripts/28_revertir_V030.sql`.
- `ProduccionLotes` + `inicio_vigente`, `fin_vigente`, `inicio_real`, `fin_real`, `fin_abierto_en`, `origen_lote`
  (`inicio_prog`/`fin_prog` = plan original). Nuevas: `ProduccionLoteFechas` (inmutable; origen SISTEMA·PERSONA·MINADO,
  fuente DIGITADO·DETECTADO), `ProduccionLoteMes` (lote por mes calendario), `CargasOrdenesMant` (Excel SAP).
  `IntervencionesMantenimiento` + `especialidad`, `carga_id`, `fecha_programada`, `fecha_ultima_sap`; origen `ARCHIVO`;
  `numero_sap` único (no se crea si hay repetidos). Tramos: fuente `CIERRE`.
- Procedimientos pendientes (siguiente conversación):
  - `sp_vx_lotes_vencer` (vuelta de 5 min; sella `fin_abierto_en` una vez + fila FIN_ABIERTO SISTEMA).
  - `sp_vx_produccion_lote_cerrar` (cambia): solo DIRECTOR_PRODUCCION y ADMINISTRADOR; `@fin_real`, `@fuente`; cierra el
    tramo abierto en `@fin_real`; si `@fin_real` < ahora, devuelve lo leído desde `@fin_real` para el lote siguiente.
  - `sp_vx_lote_siguiente_elegir` (@modo SIGUE | ADELANTAR @lote_id | NUEVO @producto/@formato): arranca B con
    `inicio_real` = `A.fin_real`, abre su tramo (fuente CIERRE), reprograma vigentes (SISTEMA) y escribe `ProduccionLoteFechas`.
  - Vista de franja roja (lote EN_PROCESO con ahora > `COALESCE(fin_vigente, fin_prog)`) y m² parciales = piezas × área.
  - `ProduccionLoteMes` desde `sp_vx_cierre_mes_archivar` antes de la purga.
  - `sp_vx_ordenes_cargar` (BORRADOR, mapeo de columnas, «ELECTR»/«MECAN», falta obligatoria → error con su nombre),
    `sp_vx_orden_clasificar`, `sp_vx_ordenes_confirmar`, `sp_vx_ordenes_pendientes` (por especialidad del usuario) y aviso
    en Bandeja si `fecha_ultima_sap` difiere > `PREVENTIVO_TOLERANCIA_DIAS` de la última orden cerrada.
  - Acciones de `AuditoriaAcciones` de lo anterior; pruebas `tests/S3_V030_*.sql` en `BEGIN TRAN … ROLLBACK`.
- El guion del bloque 2 debe usar las columnas nuevas (vigentes/reales, `ProduccionLoteFechas` con origen MINADO e
  instante simulado) antes de repetirse.

## V030 · procedimientos y pruebas (07/12/2026, tarde, sin commit)
- Hecho con 2 implementadores Sonnet (lotes; órdenes SAP) y revisión Opus. `VERTEX_PRUEBA` **recreada** desde
  `VERTEX_PRUEBA-S2-etapa1-vacia.bak` → V017–V030 → 140 `R__` → pruebas en base limpia, **todas 0 FALLO**:
  S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_V030_A 50, S3_V030_B 34. Guion: `database/scripts/rehacer_VERTEX_PRUEBA.sh` (en el servidor `/root/s3r`).
- Luego bloques 1 y 2 minados de nuevo: 78/78 y 28/28 (2 chequeos V030 nuevos), repetidos sin duplicar. El NO CONFORME
  del bloque 2 queda resuelto en (1) y (2); (3) se cubre con `ProduccionLoteFechas` (origen MINADO, dec. 105).
- Nuevos: `R__sp_vx_{lotes_vencer,lote_siguiente_elegir,ordenes_cargar,orden_clasificar,ordenes_confirmar,ordenes_pendientes}`,
  `R__vw_vx_lotes_franja_roja` (`vw_LotesFranjaRoja`), `tests/S3_V030_{A_lotes,B_ordenes}_pruebas.sql`.
- Cambiados: `sp_vx_produccion_lote_cerrar` (`@fin_real`, `@fuente`; sella el tramo abierto con fuente CIERRE; 4.º resultado =
  lo leído desde `@fin_real`), `sp_vx_cierre_mes_archivar` (llena `ProduccionLoteMes`, prorrateo por tiempo, tarifa UNICA),
  `sp_vx_produccion_horas_confirmar` (la vuelta de 5 min llama a `sp_vx_lotes_vencer`; el backend no cambia).
- Correcciones: V030 §6 quita `CK_ProdTramos_{inicio,fin}_fte` de V015 (impedían CIERRE); §7 acciones de auditoría; §8
  `equipo_id` NULL en órdenes y tipo `CRUCE_SAP` en `CambiosEstado` (aviso de Bandeja). Reversa 28 al día.
  `@desde` de bloque 1 (`caja_activar`, `inversor_asignar_toma`, `nodo_asignar_caja`, `sonda_asignar`): se comparaba el valor
  redondeado a ms con la hora y daba «futuro» (7 fallos de S2_A). `fn_vx_produccion_tramo_ceros`: el CERO doble contaba dos
  veces corriente, piezas y kWh (ahora energía por toma y corriente/piezas una vez).
- Especialidad por rol: `ADMINISTRADOR` e `ING_MANTENIMIENTO` todo; `*_ELECTRICO` eléctricas; `*_MECANICO` mecánicas.
- Usuario (07/12): la especialidad por rol se deja; lo que ve cada rol lo marca el administrador en la pantalla de permisos
  (al construirla, la especialidad de órdenes debe ser configurable por rol, no fija en el procedimiento). El aviso `CRUCE_SAP`
  en el frontend llega con la pantalla de Bandeja del C3 (sprint posterior, no ahora). Pruebas S2_* adaptadas para correr
  también sobre la base minada (línea, caja y tomas propias; meses de 2025; correos únicos): 0 FALLO en base limpia y en
  minada (S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_A 50, S3_B 34). Defecto real corregido: `sp_vx_cambios_estado_detectar`
  fallaba (PK de `#v`) con un CERO doble en 2 tomas; toma una fila por CERO (la toma abierta más antigua).

## S3 · bloque 3 · lecturas de 5 min de julio (07/12/2026, sin commit, pendiente de verificación independiente)
- `database/scripts/minado_S3_bloque3.sh` (rango por argumentos, `IDEMP=1` fuerza reenvío; los días se corren en orden porque la
  referencia se arrastra) y `verificar_S3_bloque3.sql` (23 chequeos); en el servidor `/root/s3b3`. Solo procedimientos normales:
  `sp_vx_codigo_falla_guardar`, `sp_vx_umbral_inversor_guardar`, `sp_vx_punto_acceso_guardar`, `sp_vx_captura_lote_recibir`
  (formato B, `SIMULADA`), `sp_vx_sesiones_revisar`, `sp_vx_evento_inversor_clasificar`. Día de Colombia (05:05–05:00 UTC),
  semilla 20260701 (SHA2-256), 11 huecos documentados para el bloque 4.
- **Qué se mina y de dónde sale** (todo lo no listado es ruido de simulación sin significado de negocio):
  - Marcha solo con línea ACTIVA y lote; motores de 440 V; factor de potencia y corriente programada de la placa (si faltan,
    el guion aborta: no se inventan). Contadores = suma exacta de las ventanas.
  - Cambio de frecuencia: 0–3 por toma-día en marcha, saltos 0,8–5 Hz, 40–58 Hz, referencia conservada al parar, **sin relación
    con lotes ni horas**. El sistema solo registra el movimiento; no infiere causas. `frec_cambios` = cambios de la ventana.
  - Origen del cambio: siempre `DESCONOCIDO` (decisión 45; si el GA500 distingue botones/PLC se sabrá con la captura real).
  - Motivo (supuesto de demo, decisión 28; editable en Bandeja por quien sea y cuando sea, decisión 43): ~60 % de los cambios,
    uniforme entre los valores activos de `MOTIVO_OPERARIO` (catálogo ampliable por el administrador).
  - `anomalia_idx_m` = NULL hasta tener línea base (diccionario).
  - Códigos GA500 del manual *GA500 Technical Reference* SIEPC71061752B: fallas (registro 0080, tabla 6.14) oC = 7, oH1 = 10,
    oL1 = 11; alarmas (007F, tabla 6.15) oH2 = 4, CALL = 22; bits del 0021 (tabla 6.12) oC 0, oH1 3, oL1 9. Los códigos son
    editables por modelo de inversor (`sp_vx_codigo_falla_guardar`); falta comprobar la pantalla de la consola.
  - Umbral SOBRECARGA_TERMICA del GA500 = 100 % (U4-16 en 0,1 % del nivel de detección oL1: 100 % = disparo), decisión del usuario.
  - Red (supuesto de demo, decisión del usuario): AP-1 (lado MECÁNICO, L1/L2/L6, BSSID 02A0B1000001, canal 1) y AP-2 (lado
    OPUESTO, L3/L4/L5, 02A0B1000002, canal 6); cada nodo reporta el de su lado. RSSI, reconexiones, segundos sin red, uptime y
    huecos sirven para evaluar la señal de la planta (pantalla «Red y nodos», S4).
  - Eventos sembrados a propósito: 5 FALLA (con REARME), 7 ALARMA, 3 SOBRECARGA (115 %), 3 episodios de temperatura > 65 °C.
    El verificador exige que el sistema detecte exactamente esos (no define qué es anomalía).
- **Corrida (07/12, 23:30–23:49 UTC, con permiso):** `/root/s3r/cadena3.sh` = recrear `VERTEX_PRUEBA` + pruebas (S2_A 89/0,
  S2_B 40/0, S2_D 60/0, S3_V030 rc 0) + bloque 1 (78/0) + bloque 2 (28/0) + bloque 3. Logs `rehacer_4.log`, `nohup_b{1,2}_4.log`,
  `/root/s3b3/nohup_b3_4.log`. Bloque 3: **23 OK / 0 FALLO**. Cifras: 749.753 lecturas de inversor, 535.536 de nodo, 1.860 lotes,
  923 ARRANQUE, 2.222 CAMBIO_FRECUENCIA (1.339 con motivo, 60,3 %: VISCOSIDAD 335, GRAMAJE 313, CAMBIO_PRODUCTO 359, OTRO 332),
  936 sesiones, FALLA 5, REARME 5, ALARMA 7, SOBRECARGA 3.
- Verificador escrito por el agente auditor (no minó ni corrigió el guion); el guion lo corrigió el orquestador. Las ALARMA quedan
  sin `fin` (el procedimiento no las cierra; tenerlo en cuenta en el bloque 4). Limitación del catálogo: clave (modelo, sigla),
  así que una sigla no puede ser falla y alarma a la vez (el GA500 tiene oL1 en ambos registros: 11 y 23); revisar en el bloque 4.
- `exportarLinea` (medido con la primera corrida de julio, `/root/s3b3/medir`, fuera de `/opt/vertex`): líneas 5–10 s y
  0,9–1,5 MB; planta 532 mil filas, 5,7 MB, 17 s; total 62 s; pico de memoria 1 GB (carga cada tabla entera).
- **Agente B · verificación independiente (08/12/2026, Opus, solo SELECT): CONFORMIDAD NO.**
  - OK: todas las cifras; nada fuera de 01/07 05:05 – 01/08 05:00 UTC; marcha solo con línea ACTIVA y lote; 440 V; contadores
    exactos; reglas de frecuencia (0–3 por toma-día, saltos de 0,8–5 Hz, 40–58 Hz, sin cambios en paro); origen DESCONOCIDO;
    anomalía NULL; códigos GA500 y umbral de 100 %; AP-1/AP-2 por lado; exactamente los 11 huecos documentados.
  - **FALLO:** en los 24 CEROS dobles, el guion toma el factor de potencia del motor con menor `funcion_motor_id` del equipo y
    no el de `TomaInversorHistorial.motor_id`. Por eso 136.904 de 454.684 ventanas en marcha tienen una potencia incoherente.
  - Verificador complaciente:
    - el chequeo 14 acepta fp 0,60–0,85 y no tiene piso de 1,10 para el pico de arranque;
    - el 13 no exige que la referencia se conserve en paro;
    - el 3 compara la lista de huecos consigo misma;
    - el 15 y el 22 usan `>= 1`, y el 6, el 11 y el 13 tienen umbrales holgados;
    - no cubre BSSID, canal y lado, rangos del nodo, uptime, datos fuera de julio ni conteos exactos.
  - Observaciones (no son fallos):
    - las 7 ALARMA quedan sin `fin`;
    - hay 144 reinicios sin `causa_reinicio`;
    - el nodo no deja rastro tras un hueco (reconexiones, `seg_sin_red` y cola en 0, y uptime continuo).

## Siguiente conversación (08/12/2026) · replantear el orden: julio completo y visible antes de minar más meses
- Hecho: bloque 3 de julio con conformidad del agente B y commit `146974b` (sin push).
- **Decisión del usuario (08/12):** antes de minar agosto a noviembre (S5), julio tiene que estar COMPLETO y VISIBLE en las
  pestañas del boceto C3 aprobado dentro de la app real, y el usuario lo prueba. Con su conformidad se minan los demás meses.
  El cierre y la compilación del mes (O2, archivos por línea con SHA-256, copias, purga) los hace el usuario desde la consola
  de administración, no el orquestador con guiones.
- Boceto de referencia: http://localhost:5191/C3_unificado/boceto_trabajo.html#/0 (= `boceto_C3/boceto_C3_trabajo.html`,
  455.899 bytes; aprobado fijo `boceto_C3_aprobado_04dic.html`). Tiene 9 pestañas (Dashboard, Planta, Equipos, Bandeja,
  Mantenimiento, Producción, Energía y costos, Red y nodos, Administración) con datos de ejemplo escritos en el HTML (1 `fetch`).
- Situación (08/12):
  - `apps/frontend` no tiene esas pestañas.
  - En el backend solo `cambios-estado` y `retencion` leen las tablas nuevas (`LecturasInversor`, `LecturasNodo`,
    `EventosInversor`, `SesionesMarcha`).
  - De julio faltan los bloques 4 (interrupciones, paros, indicios), 5 (mantenimiento) y 6 (producción y contadores).
  - El Gantt (`gantt/README.md`) ponía S4 y S6–S10 después de S5.
- Tareas de la próxima conversación:
  1. Replantear los sprints en este `ESTADO.md` y en `gantt/README.md`:
     - S3 = julio con los bloques 4–6;
     - sprint nuevo: pestañas C3 en `apps/frontend/src/modules/<módulo>` y backend en `apps/backend/src/domains/<dominio>`,
       sobre `VERTEX_PRUEBA` (`backend-tunel` del `.claude/launch.json`);
     - consola de cierre y compilación del mes;
     - prueba de conformidad del usuario en `localhost:5173`;
     - solo entonces S5.
  2. Inventario por pestaña con un agente Sonnet en solo lectura (~60–80 k): datos que muestra el boceto → tabla o
     procedimiento que los tiene → endpoint del backend existente → qué falta (incluye lo que depende de los bloques 4–6).
  3. Proponer el orden de construcción y esperar el «sí».
- Sugerencias del agente B para el bloque 4 (ver bloque 3): chequeo 14 con `@dfp = 24` y motor vigente por instante.

## Boceto C3 · árbol único y selección global (08/12/2026, sin commit)
- Hecho en `boceto_C3/boceto_C3_trabajo.html`; detalle en `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md`. Se ve con `boceto-c3`
  (`.claude/launch.json`, puerto 5191). Probado en el navegador: árbol, casillas, aviso, parpadeo, teclas y panel de Energía.
- Decisiones del usuario: un solo árbol en todas las pestañas; casillas CERO y Tramo que se complementan sin depender;
  tramos fijos (el número mayor) con activar, desactivar, agregar o quitar por línea; sin pestañas nuevas («Energía y costos»
  sigue igual; quien no deba ver montos no ve la pestaña); todo equipo con motor e inversor suma a la energía de su línea;
  entrada en Planta sin selección y sin recordar nada; sin buscador; sin pantallas vacías con listas; teclas sin leyenda.
- Pendiente en papel (V031): `Inversores.nodo_id` con vigencia (tramo ↔ nodo ↔ CERO), confirmar `Motores` → equipo, suma de
  energía por todo motor con inversor del equipo vigente en la línea (hoy el sellado de lotes suma solo los CEROS por caja),
  vistas por CERO con la conexión vigente en cada instante (`TomaInversorHistorial`).
- **Replanteo de sprints aprobado («sí», 08/12):** S3 bloques 4–6 → S4 pestañas C3 (frontend y backend sobre `VERTEX_PRUEBA`,
  incluye Red y nodos) → S4b consola de cierre y compilación del mes → conformidad del usuario en `localhost:5173` → S5.
  Registrado en `gantt/README.md`; falta pasarlo al `.gan` en GanttProject y regenerar el `.xml`.
- Sigue pendiente el «sí» al agente del inventario por pestaña (Sonnet, solo lectura, ~60–80 k) y la V031 en papel.

## Siguiente conversación (09/12/2026) · inventario por pestaña y Gantt
- Hecho el 08/12: boceto C3 aprobado (commit `2716a05`, sin push) y replanteo de sprints aprobado («sí»): S3 bloques 4–6 →
  S4 pestañas C3 → S4b consola de cierre → conformidad → S5. Registrado en este archivo, `gantt/README.md` y `CLAUDE.md` raíz
  (esos tres cambios **sin commit**: van con el próximo «aprobado»).
- Tareas:
  1. Inventario por pestaña (el usuario pidió hacerlo): un agente Sonnet en solo lectura, ~60–80 k, informe ≤ 15 líneas por
     pestaña: datos que muestra `boceto_C3/boceto_C3_trabajo.html` → tabla o procedimiento que los tiene (F05, V017–V030) →
     endpoint del backend existente (`apps/backend/src/domains`) → qué falta (incluye lo que depende de los bloques 4–6 y la V031).
  2. Con el inventario, proponer el orden de construcción de S4 y estimar sesiones de S3–S5; esperar el «sí».
  3. Pasar el replanteo a `gantt/F07_cronograma.gan` (GanttProject 3.3) y regenerar el `.xml` (o dejar instrucciones si no se puede editar a mano con seguridad).
- Archivos a leer: este `ESTADO.md` (esta sección y «Siguiente conversación (08/12/2026) · replantear el orden»), `gantt/README.md`.
- Aún pendiente en papel: V031 (sección «Boceto C3 · árbol único y selección global»).
- Servidor del boceto: `boceto-c3` ya corre en el puerto 5191 (no arrancar otro: cae en 5192 y no sirve).

## Inventario por pestaña y plan de S3–S5 (08/12/2026, «sí»)
- Inventario hecho por un agente Sonnet en solo lectura (~106 k tokens). Abreviaturas: LI5/LN5 = `LecturasInversor5min`/`LecturasNodo5min`, SM = `SesionesMarcha`, EI = `EventosInversor`, CE = `CambiosEstado`, TIH = `TomaInversorHistorial`.
  - **Lo que ya existe:**
    - `/api/produccion`: lotes, programa, programa/validar, acción de lote, m² por tramo, config.
    - `/api/admin`: árbol, distribución, cajas, nodos, inversores, sondas, espacio, compilaciones, auditoría, cambios de estado (casi todo exige rol admin).
    - `/api/identity`: usuarios y roles.
    - `/api/equipos`: lee el **modelo viejo** (`fn_vx_lecturas_equipo`), no LI5/LN5.
    - Vistas ya creadas: `vw_Bandeja`, `vw_CicloEquipo`, `vw_CostoOportunidad`, `vw_EnergiaProductoLinea`, `vw_EquipoLugarVigente`, `vw_IntervalosFuncionamiento`.
  - El boceto tiene una **10.ª vista, «Gráficas»** (series por ámbito, `GraficasGuardadas`). Existe `sp_vx_grafica_guardar`; falta el sp de series.
  - **Piezas comunes que faltan:**
    - Árbol de lectura para todos los roles, con estado, lote, RSSI y casillas CERO/Tramo.
    - Selección global.
    - Permisos por pestaña (`PermisosPestana`, `sp_vx_permisos_pestana_guardar`) y `VER_COSTOS` en el backend.
    - Contrato de series sobre LI5/LN5 por CERO, línea y nodo, con SM y EI.
  - **Tamaño y dependencias por pestaña:**

    | Pestaña | Tamaño | Depende de |
    |---|---|---|
    | Dashboard | L | V031 (T1/T2 por TIH), bloque 4 (marcas) |
    | Planta | L | bloque 5 (fuera de línea), V031 |
    | Equipos | L | bloque 4 (SM/EI), bloque 5 (vida del equipo), V031 (Motores→equipo) |
    | Bandeja | L | bloque 4, bloque 6 (costo) |
    | Mantenimiento | M-L | bloque 5 completo, bloque 4 (horas por SM); sp de órdenes sin ruta HTTP |
    | Producción | M | bloque 6 (kWh/m², contadores); la mejor cubierta |
    | Energía y costos | M-L | V031 (energía por todo motor con inversor), bloques 4, 5 y 6 |
    | Red y nodos | M | V031 (`Inversores.nodo_id`), bloque 4 (cortes y bajones) |
    | Administración | M | casi cubierta; faltan PUT de permisos, modelos de inversor y la ruta de ~50 tablas por sector |
    | Gráficas | M-L | sp de series por ámbito |
- **Plan aprobado** (las sesiones son de referencia documental; el único límite real son los créditos):
  - S3: V031 (papel, migración, sellado) → bloque 4 → bloque 5 → bloque 6. Son 7 sesiones.
  - S4 (22 sesiones): piezas comunes 3 · Administración 2 · Producción 2 · Dashboard 2 · Equipos + Gráficas 3 · Planta 2 · Red y nodos 1,5 · Bandeja 2 · Mantenimiento 2 · Energía y costos 2.
  - S4b: consola de cierre, 2 sesiones.
  - Conformidad del usuario con julio en `localhost:5173`.
  - Paso a producción, 1 sesión. Antes se verifica que el respaldo de `VERTEX_DEMO` existe en el servidor; Drive, correo y USB los confirma el usuario. Julio reemplaza `VERTEX_DEMO`, el código nuevo se despliega a la vez y julio queda **sin compilar**.
  - S5: agosto a noviembre mes a mes, 6 sesiones.
  - S7, S8 y S10 bajan a 1 sesión cada uno (sus pantallas entran en S4). S11 queda en 1 (revisión final; el volcado ya es mensual).
- **Ciclo de S5 por mes M:**
  1. Minar M en `VERTEX_PRUEBA` partiendo de M−1, y verificar.
  2. El usuario prueba M y revisa el empalme M−1→M.
  3. Subir M a `VERTEX_DEMO`.
  4. Un agente que no minó prueba el empalme M−1→M **en el servidor**.
  5. El usuario compila M−1 desde la consola en `VERTEX_DEMO`.
  6. Borrar M−1 de `VERTEX_PRUEBA`.
  - Se mina hasta noviembre. Noviembre queda sin compilar hasta que entren datos reales (S14).
- Gantt: `gantt/F07_cronograma.gan` editado a mano (XML válido; tareas nuevas 33 S4b, 34 conformidad, 35 paso a producción) y `gantt/README.md` actualizado. **Pendiente del usuario:** abrir el `.gan` en GanttProject para que recalcule las fechas y exportar el `.xml`.

## S3 · V031 escrita (09/12/2026, «sí» al papel; SIN aplicar ni probar, sin commit)
- Decisión 82 reescrita en `DECISIONES_CERRADAS.md` (inversor de tramo con punto en la caja más cercana; sin lecturas en la demo).
- `database/migrations/V031__inversor_nodo_energia_linea_conexion_vigente.sql`: FK `TomaInversorHistorial.equipo_id` → `Equipos`
  (verifica; ya lo era tras el renombre de V018); `kwh_otros` en `ProduccionTramos`, `ProduccionLoteCierre`, `ProduccionLoteMes`
  y `ResumenMensualLinea`; `TR_ProdTramos_inalterable` + `kwh_otros`; `vw_EnergiaProductoLinea` + `kwh_otros` y `kwh_total`.
- R__ nuevos: `R__fn_vx_motor_vigente.sql`, `R__fn_vx_energia_linea.sql`, `R__fn_vx_conexion_en.sql` (con `vw_NodoEquiposVigente`),
  `R__fn_vx_lecturas_cero.sql`. Las funciones van como R__ (convención del proyecto), no dentro de la migración.
- R__ que cambian: `sp_vx_inversor_asignar_toma` (cualquier equipo), `sp_vx_estados_recalcular` (sin la vista `EquiposCero`),
  `fn_vx_produccion_tramo_ceros` y `sp_vx_produccion_horas_confirmar` (**solo CEROS**: sin este filtro, al dar punto a los tramos
  se habrían contado como CEROS en el sello y en la hora real; el sello guarda `kwh_otros` y lo mete en el hash),
  `sp_vx_produccion_lote_cerrar` (`kwh_otros`; la lectura posterior a `fin_real` separa CEROS y otros), `sp_vx_cierre_mes_archivar`
  (`kwh_otros` prorrateado; `costo_energia` = (kwh + kwh_otros) × tarifa) y `sp_vx_compilacion_mensual` (`kwh_ceros` y
  `ceros_distintos` solo CERO; `kwh_otros` el resto).
- `TR_LectInv_EstadoPendiente` (V020) no filtraba por CERO: no cambia (corregido en el papel).
- Reversa: `29_revertir_V031.sql` escrita y luego borrada el 09/12 (dec. 112: sin reversas con datos minados).
- Pruebas: `database/tests/S3_V031_conexion_energia_pruebas.sql` (10 chequeos en 7 casos, `BEGIN TRAN … ROLLBACK`; el 6b solo corre
  si la base tiene un tramo sellado).
- Pendiente: tabla «Cambios por fase» de `database/CLAUDE.md`; chequeos del punto 2 en el verificador (los escribe otro agente:
  separación minero/verificador).

## Siguiente conversación (09/12/2026) · revisar la V031 contra «cada equipo es independiente» (SOLO LECTURA Y RESPUESTA)
**Aclaración del usuario (09/12, textual en lo esencial):** cada equipo es independiente. Cada equipo toma de un inversor y ese
inversor va a un nodo; un nodo puede tener 1 CERO, 2 CEROS o 3 tramos (ya existe el listado de cuántas señales abarca cada ESP32).
Los tramos nunca debieron «sumar como CEROS». En la tabla de **costos de energía** el usuario **selecciona cada equipo** para que
sume al **costo del producto** o al **costo mensual**. Por ahora solo se minan los CEROS, pero al **agregar cualquier equipo** deben
habilitarse para él todas las consultas y acciones: mantenimiento, consumo eléctrico por lote, consumo por mes y estados, igual
que a un CERO. El usuario está molesto: 5 conversaciones solo leyendo; quiere que la siguiente responda y la que sigue avance.

**Qué hizo la V031 escrita (sin aplicar, sin commit):** separa la energía en dos cifras, `kwh`/`kwh_ceros` (CEROS) y `kwh_otros`
(todo lo demás junto). Eso **no** cumple la selección por equipo: agrupa los no-CERO en una sola cifra. El filtro «solo CERO» que se
puso en `fn_vx_produccion_tramo_ceros` y `horas_confirmar` corrige un defecto del código viejo (contaba todo equipo de la caja como
CERO), pero tampoco es por equipo.

**Tarea de la siguiente conversación (no escribir código ni tocar la base):** responder al usuario, corto:
1. ¿Con la inserción actual (tabla ancha `LecturasInversor5min` por `equipo_num` y toma; `ResumenMensualEquipo` por equipo;
   `TomaInversorHistorial` con vigencias) se puede calcular el costo por producto (lote) y por mes **con la selección de equipos**
   del usuario? Qué falta (p. ej. tabla de selección equipo → suma al costo, sello del tramo por equipo en vez de `kwh_otros`).
2. Lista de lo que debe habilitarse al agregar un equipo (mantenimiento, consumo por lote y por mes, estados) y dónde ya está o falta.
3. Cómo queda la V031: qué se conserva (funciones de conexión vigente, motor vigente, `asignar_toma` y `estados_recalcular` para todo
   equipo) y qué se cambia (`kwh_otros` → detalle por equipo). Pedir «sí» antes de reescribir.
**Leer solo (buscar y leer rangos, no archivos enteros):** esta sección; «S3 · V031 escrita» (arriba); `DECISIONES_CERRADAS.md`
(buscar «Energía y costos», «costo», «48», «82»); `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md` y `conciliacion_C3_F05_F06.md`
(buscar «Energía y costos»); sección «Inventario por pestaña» de este ESTADO; `migraciones_en_papel.md` sección «## V031» y
«## V028» (medidores, precios y costos). Si hace falta el esquema: `fn_vx_energia_linea` y `R__sp_vx_compilacion_mensual.sql`
l.95–155 y 309–330. No leer el proyecto entero: no hace falta.

**Respuesta dada y acordada (09/12, «sí»):** decisión 111 en `DECISIONES_CERRADAS.md` (y 82 ajustada).
- Energía por equipo, suma por casillas en pantalla (no se guarda la selección; sin tabla equipo → costo producto/mensual).
- Falta en la base: **sello lote × equipo** (kWh, marcha) al cerrar el lote (la purga mensual saca las lecturas de 5 min);
  `fn_vx_lecturas_cero` → `fn_vx_lecturas_equipo`; revisar el **enlace sonda ↔ equipo** (si falta, agregarlo).
- Se quita `kwh_otros` de las 4 tablas, del trigger y de la vista; `ResumenMensualLinea` guarda solo lo de CEROS (dec. 48) y el
  total por equipo sale de `ResumenMensualEquipo`.

## S3 · V031 reescrita por equipo (09/12/2026, dec. 111; SIN aplicar ni probar, sin commit)
- Papel: `migraciones_en_papel.md` «## V031» reescrita. `kwh_otros` fuera de todo (migración, trigger, vista y 4 R__).
- Migración: FK `TomaInversorHistorial.equipo_id` → `Equipos`; verifica que `AsignacionSondaCero.equipo_id` → `Equipos` (el enlace
  sonda ↔ equipo **ya existía**, sin columna nueva); tabla nueva **`ProduccionLoteEquipo`** (lote × mes × equipo: kWh, seg_marcha,
  arranques, ventanas, origen, sellado_en, hash; PK lote+mes+equipo; `TR_ProdLoteEq_inalterable` INSTEAD OF UPDATE, DELETE → 50400).
  `TR_ProdTramos_inalterable` y `vw_EnergiaProductoLinea` ya no cambian.
- Funciones: `fn_vx_energia_linea` (+ `arranques`, `linea_id`; una fila por equipo), `fn_vx_lecturas_equipo_conexion` (renombrada desde
  `fn_vx_lecturas_cero`; `fn_vx_lecturas_equipo` ya existía en S2 con otro contrato y no se toca), nueva `R__fn_vx_lote_equipo_mes.sql` (corta los tramos del lote por
  mes calendario, **corte exacto, sin prorrateo**). Sin cambio: `fn_vx_motor_vigente`, `fn_vx_conexion_en`, `vw_NodoEquiposVigente`.
- R__: `cierre_mes_archivar` sella el mes (origen `CIERRE_MES`, antes de la purga, también lotes abiertos); `lote_cerrar` sella los
  meses no archivados (`CIERRE_LOTE`) y su lectura posterior a `@fin_real` cuenta solo CEROS; `horas_confirmar`, `tramo_ceros` y
  `compilacion_mensual` quedan con el filtro «solo CERO» sin `kwh_otros`; `asignar_toma` y `estados_recalcular` sin cambio.
  `cierre_mes_archivar` y `lote_cerrar` se restauraron de git antes de editarlos (finales de línea pasados a LF).
- Sin reversa (dec. 112, 09/12: no se escriben ni corren reversas mientras los datos sean minados; `29_revertir_V031.sql` borrado).
  Pruebas `S3_V031_conexion_energia_pruebas.sql` reescritas (4: energía del tramo en su fila;
  6a–6d: sin `kwh_otros`, lote que cruza junio→julio, sello inalterable, cierres que sellan; el 6b/6c solo corre si hay productos y formatos).
- Decisión de diseño a confirmar al aprobar: el sello es por **mes calendario exacto** (no prorrateado como `ProduccionLoteMes`) y
  solo guarda equipos **con lecturas** (`ventanas > 0`).

## S3 · V031 aplicada y probada en VERTEX_PRUEBA (08/12/2026, 23:45 UTC, «sí»; sin commit)
- Usuario aprueba el diseño: sello por **mes calendario exacto** y solo equipos **con lecturas** (`ventanas > 0`).
- Aplicada sobre la base **minada** actual (sin recrear; bloques 1–3 intactos): V031 registrada en `schema_migrations` + 12 R__
  tocados, 0 fallos en la 1.ª pasada. Carpeta del servidor `/root/s3v031` (guion `v031.sh`, salidas `out_*.txt`). Sin reversa (dec. 112).
- Pruebas, 0 FALLO: S3_V031 12/0, S2_A 89, S2_B 40, S2_C 87, S2_D 60, S3_V030_A 50, S3_V030_B 34.
- Corregido en la corrida: (1) prueba 6c de S3_V031: el `THROW` del trigger condena la transacción (3930 en el `SAVE TRANSACTION`);
  ahora va en un lote aparte, una transacción por intento, sobre un lote y equipo existentes (mes 2000-01). (2) Defecto previo, no de
  la V031: `sp_vx_interrupciones_revisar` desbordaba (517) sin `INTERRUPCIONES_REVISADO_HASTA` y con `LecturasNodo5min` (bloque 3):
  `@ini` = 0001-01-01 menos 1 día. Ahora parte de 0001-01-02.
- Queda en la base la función vieja `fn_vx_lecturas_cero` (renombrada en el repo; nadie la usa). Se quita al recrear `VERTEX_PRUEBA`.

## S3 · bloque 1b tras la V031 (09/12/2026, «sí»; sin commit)
- `database/scripts/minado_S3_bloque1b.sh` (servidor `/root/s3b1b`), solo `sp_vx_*`, idempotente (2.ª corrida: 0 cambios):
  - `TramosLinea.activo` como el boceto C3: 106 activos (L1 20, L2 18, L3 16, L4 20, L5 14, L6 18), 14 inactivos.
  - Puntos 3 y 4 en las 60 cajas (tramo Tnn → caja `Lx-Cyy`, yy = ceil(nn/2); impar 3, par 4; guardamotor 1,6–2,5 A): 240 puntos.
  - Los 120 inversores de tramo (también los de tramos inactivos) en su punto desde 01/07 00:00 UTC, con equipo `MT-nnn` y motor.
- Verificador aparte (agente Sonnet): `verificar_S3_bloque1b.sql` 39/0, CONFORME. `verificar_S3_bloque1.sql` ajustado en 9 chequeos
  (cuenta solo puntos 1–2 e inversores de CERO; «tramos sin toma» espera 0): 77/1. El fallo restante es previo, del bloque 3
  («LecturasInversor5min sin lecturas» espera 0); queda pendiente actualizar ese chequeo.
- Decisión del usuario (09/12): **no se sella ni se cierra nada ahora**. El sello de julio se revisa solo después de minar julio y
  agosto; luego: verificar julio → comprimir → a la nube, y en el servidor quedan solo los eventos.

## Siguiente conversación (09/12/2026) · S3 · bloque 4
- Bloque 4 del minado de julio (con las sugerencias del agente B: chequeo 14 con `@dfp = 24` y motor vigente por instante). Necesita
  «sí» de corrida. Sin sellar ni cerrar meses (ver «S3 · bloque 1b»). Leer solo esta sección, «S3 · bloque 1b» y lo que liste el plan de S3.

## (Anterior) Siguiente conversación (09/12/2026) · S3 · bloque 1 del minado tras la V031
- Bloque 1 del minado (puntos que falten, 120 inversores de tramo desde 01/07, `TramosLinea.activo` como el boceto) y re-sellar julio
  (`ProduccionLoteEquipo`). Necesita «sí» de corrida. Leer solo esta sección y «S3 · V031 aplicada y probada».

## (Anterior) Siguiente conversación (09/12/2026) · S3 · V031: aplicar y probar (necesita «sí» de corrida)
- Primero: el usuario aprueba (o corrige) el diseño de la V031 reescrita: corte exacto por mes y solo equipos con lecturas.
- Con permiso de corrida: aplicar V031 + etapa R__ (incluida `R__fn_vx_lote_equipo_mes` antes de `lote_cerrar` y `cierre_mes_archivar`)
  en `VERTEX_PRUEBA` y correr `S3_V031` y las anteriores (S2, S3_V030 A/B). Sin reversa (dec. 112). Después, bloque 1 del
  minado (puntos que falten, 120 inversores de tramo desde 01/07, `TramosLinea.activo` como el boceto) y re-sellar julio.
- Leer solo: esta sección y «S3 · V031 reescrita por equipo».

## (Anterior) Siguiente conversación (09/12/2026) · S3 · reescribir la V031 por equipo (papel + archivos, SIN aplicar)
- Tarea: reescribir en papel (`migraciones_en_papel.md` «## V031») y en archivos la V031 según la decisión 111:
  - Se conserva: `fn_vx_motor_vigente`, `fn_vx_conexion_en`, `vw_NodoEquiposVigente`, `fn_vx_energia_linea`, `asignar_toma` y
    `estados_recalcular` para todo equipo, filtro «solo CERO» en `fn_vx_produccion_tramo_ceros`/`horas_confirmar` para el sello de CEROS.
  - Sale: `kwh_otros` (migración, `TR_ProdTramos_inalterable`, `vw_EnergiaProductoLinea`, `lote_cerrar`, `cierre_mes_archivar`,
    `compilacion_mensual`).
  - Entra: tabla de sello lote × equipo (kWh, seg_marcha, arranques; inalterable, en la huella del sello), llenada al cerrar el lote
    y prorrateada por mes en el cierre; `fn_vx_lecturas_equipo` (renombra `fn_vx_lecturas_cero`); enlace sonda ↔ equipo si no existe.
  - Ajustar reversa `29_revertir_V031.sql` y pruebas `S3_V031_*.sql`. No aplicar a la base sin «sí» de corrida.
- Leer solo: esta sección, «S3 · V031 escrita», decisión 111, `migraciones_en_papel.md` «## V031» y los archivos de la V031
  (por búsqueda y rangos).

## (Anterior, reemplazada arriba) Siguiente conversación (09/12/2026) · S3 · V031: aplicar y probar
- Con permiso de corrida: aplicar V031 + etapa R__ en `VERTEX_PRUEBA`, correr `S3_V031` y las anteriores (S2, S3_V030 A/B) y la
  reversa 29 de ida y vuelta. Después, el bloque 1 del minado (puntos que falten, 120 inversores de tramo desde 01/07,
  `TramosLinea.activo` como el boceto) y re-sellar julio.
- Archivos a leer: esta sección y la anterior («S3 · V031 escrita»).

## (Anterior) Siguiente conversación (09/12/2026) · S3 · V031: «sí» y migración
- Hecho el 08/12: V031 en papel en `migraciones_en_papel.md`, sección «V031__inversor_nodo_energia_linea_conexion_vigente.sql»
  (corregida con el usuario: «toma» = punto de la caja, enchufe o cable directo; cada caja tiene los puntos que necesite, 1–8; el inversor
  de tramo ocupa un punto de la caja más cercana en `TomaInversorHistorial`; sin tablas nuevas; estados para todo equipo con inversor;
  `kwh_otros` aparte de los CEROS). Espera el «sí»; con el «sí» se reescribe la decisión 82 en `DECISIONES_CERRADAS.md`.
- Tarea: con el «sí», escribir `database/migrations/V031__…sql` y `database/scripts/29_revertir_V031.sql`, los R__ que cambian y
  `tests/S3_V031_*.sql`. No aplicar ni minar sin permiso de corrida.
- **Esquema ya revisado (no volver a explorar):** `TomaInversorHistorial` (V012 l.168: toma_id, inversor_id, equipo_id, desde, hasta;
  + motor_id en V018); `Tomas` (V012 l.108, numero 1–8); `AsignacionNodoCaja` (V012 l.86); `TramosLinea` (V017 l.273, activo);
  `Inversores.motor_id` (V018 l.357); `EquipoMotorHistorial` (fecha_inicio, fecha_fin, funcion_motor_id; ver `R__sp_vx_motor_guardar.sql`
  l.155); `LecturasInversor5min` (V020 l.37, PK instante+toma_num); kWh: `ProduccionTramos.kwh` (V026 l.175), `ProduccionLoteCierre.kwh_ceros`
  (V026 l.142), `vw_EnergiaProductoLinea` (V026 l.262), `ResumenMensualLinea.kwh_ceros` (V027 l.92), `ProduccionLoteMes.kwh` (V030 l.86);
  sello: `R__sp_vx_produccion_horas_confirmar.sql` y `R__fn_vx_produccion_tramo_ceros.sql` (kwh l.98–121). Leer solo esos rangos.
- Archivos a leer: esta sección y la sección V031 de `migraciones_en_papel.md` (≈ 60 líneas; buscar «## V031»).

## (Anterior) Siguiente conversación (09/12/2026) · S3 · V031 en papel
- Cambios sin commit, para el próximo «aprobado»: este `ESTADO.md`, `gantt/README.md`, `gantt/F07_cronograma.gan` y `CLAUDE.md` raíz.
- Tarea: escribir la V031 en papel con lo pendiente de la sección «Boceto C3 · árbol único y selección global»:
  - `Inversores.nodo_id` con vigencia (tramo ↔ nodo ↔ CERO);
  - confirmar `Motores` → equipo;
  - energía por todo motor con inversor del equipo vigente en la línea;
  - vistas por CERO con TIH vigente.
  Esperar el «sí»; después, migración y sellado. Luego, el bloque 4 (con las sugerencias del agente B: chequeo 14 con `@dfp = 24` y motor vigente por instante).
- Archivos a leer: esta sección, «Boceto C3 · árbol único y selección global» y «Inventario por pestaña y plan de S3–S5».

## (Anterior) Siguiente conversación (08/12/2026, noche) · boceto C3: pedido pendiente y aprobación
- Boceto `boceto_C3/boceto_C3_trabajo.html` (sin commit; servidor `boceto-c3` de `.claude/launch.json`, puerto 5191). Cambios de hoy en `boceto_C3/CAMBIOS_boceto_C3_08dic_arbol.md` (tandas 1–3) y, después de esa nota:
  - Cabecera 59 px; logo y título −10 %; Dashboard sin «Resumen operativo», con fechas y variables en la cabecera y «Actualizado» como marca de agua; franja inferior de ruta (#caj) oculta.
  - Árbol: sin chip de selección; segundo clic en la línea la repliega; letra 12 px; Señales fija al pie (`.colsc` desplaza solo el árbol, barra casi invisible) y sus íconos en la columna de flechas.
  - Dona: medidas de `DonutPanel` (origin/main) adaptadas; etiquetas 12 px gris con brillo; valores monoespaciados sin negrilla, que bajan de 12 a 9 px para caber en un renglón (`dUnaLinea`); Sonda con punto y color como Estado; dona centrada y adaptable al alto.
  - Títulos de tarjetas 12 px negrita con brillo (`.dbtit`); cuadros de ciclo 27×19 px; resumen del período con tabla de 10,5 px (5 filas a 1100×700).
  - Esquina superior izquierda de `#main` en tema claro ya recta (`#main::before` oculto); la tarjeta de la dona queda redondeada.
  - Planta › Línea N: el lote va como ruta en la cabecera (`Línea 1  Lote L1-2612-03 › Kalahari Beige 60×60 › 42 piezas/min › 10 CEROS · 7 en marcha`); sin botones «Toda la planta / Línea N», sin `lineaHead` ni la nota inferior; tabla del desglose sin cortes de renglón (`.tlin`). Cabe sin desplazamiento a 1024×768.
  - Tanda del 08/12 noche: Planta › Línea N sin desplazamiento de pantalla, solo la tabla se desplaza (`.plin`); Equipos: la franja de piezas termina en el borde del dibujo y las sub-pestañas abarcan las dos tarjetas (`ajustarEqHd`), postura (acostado) dentro de la fila Mantenimiento de «Vida del equipo» (sin recuadro «Postura»); Mantenimiento: sin «Recorrido de la última orden», aros del mapa que se recogen y vuelven a llenar al pasar el mouse, SAP en horas calendario (días × 24) en cabecera, dona, leyenda y mapa; Energía: sin panel izquierdo, menú «Mostrar» dentro del dibujo (CEROS, Tramos, Soportes sin dato), tramos como correa separada debajo de los CEROS.
  - Tabla de hitos de Mantenimiento: se deja como borrador; se pule cuando la información y los movimientos estén organizados.
  - Recorridos (Equipos y Bandeja): la pieza que va pasando se rellena del azul de la sub-pestaña elegida (`--hon`); nombre completo al pasar el mouse en piezas y sub-pestañas. Equipos sin desplazamiento en Componentes, Motores y Toma, rol y lugar (`.eqgrid.fit`, dibujo con `maxh`, tarjeta compacta); Resumen sigue con desplazamiento. Bandeja sin el título «Dónde ocurre · caja + CERO + señales».
  - Última tanda: Equipos (fuera de Resumen) con dibujo a todo el alto, letrero «Clic en una pieza…» dentro del dibujo abajo a la izquierda (blanco sobre fondo oscuro) y tarjeta derecha que se achica con `zoom` hasta igualar el alto del dibujo; Mantenimiento: zona de paso fija por CERO (círculo transparente r 27) y solo se anima el interior (`.tmv`), sin parpadeo; Energía: «Agregar equipos» a la izquierda (despliega CEROS, Tramos, Soportes), «Por mes / Por lote» como botones a la derecha con el selector, título del flujo como pie de página (`.enpie`); Medidores sin desplazamiento de pantalla (solo la tabla, `.plin`); Precios con campos alineados; todas las tablas con el formato del resumen del período (10,5 px); costo de oportunidad: «Apagada por programa» y filas en un renglón.
- Verificado en el navegador (1366×680 y 1180×640): esquina recta, barra del árbol, Planta, Equipos, Energía, Medidores, Precios y Costo de oportunidad. El parpadeo de Mantenimiento no se pudo ver con el mouse en la prueba: lo revisa el usuario.
- Mantenimiento (aros del mapa sin parpadeo): el usuario lo dio por bueno.
- **Pedido del 08/12, noche: HECHO y boceto APROBADO (08/12).** Verificado en 1366×680, 1536×730 y 1180×640. Notas: emergentes cerradas por un oyente de clic en captura; recorridos con fotogramas `hglowN` armados por `hilo()` (5 s por pieza, ámbar `--qry`); `ajustarRH` con holgura 25 px (Producción) / 30 px (Energía) y recorte de lo que sobre; botón «Agregar equipos» a 20 px dentro del dibujo, contorno claro y letra blanca con relieve; `.enbar` alineada a 21 px. Pedido original:
  1. Ventanas emergentes (ficha del CERO en Planta al elegir una toma, menú «Agregar equipos», cualquier otra emergente y las pestañas): se cierran con la X, con un clic en el mismo sitio donde se abrieron **o con un clic en cualquier parte de la pantalla**.
  2. Equipos (Componentes, Motores y sondas, Toma, rol y lugar): la tarjeta derecha del **mismo alto** que el contenedor del dibujo, en las tres (hoy en Componentes queda desproporcionada). Resumen queda igual.
  3. Equipos: el letrero «Clic en una pieza…» no se ve; ponerlo arriba, a la altura del ventilador del motor.
  4. Recorridos (Equipos y Bandeja): cada pieza se queda **~5 s** rellena antes de pasar a la siguiente (el desvanecido sigue a la velocidad actual). Cambiar el azul `--hon` por un color acorde a las pantallas (el de Mantenimiento), igual en todos los recorridos.
  5. Producción › Flujo: quitar ~3 mm de alto para que la pantalla no se desplace (hoy sobran ~5 mm).
  6. Energía › Flujo de energía: el botón «Agregar equipos» va **dentro** del recuadro azul del dibujo, arriba a la izquierda (el menú tapa el dibujo mientras se elige). «Por mes», «Por lote / producto» y el selector vuelven a la izquierda, alineados con el borde izquierdo de ese botón. El dibujo, al máximo alto posible sin desplazamiento de pantalla.
  7. Energía › Precios: los campos de fecha del **mismo ancho** que el del precio por m² (todos iguales).
- Pendientes del usuario: «sí» al inventario por pestaña (el replanteo de sprints ya está aprobado, sección del 08/12 de arriba); V031 en papel.

## (Anterior) Siguiente conversación (07/12/2026, noche)
- Sin commit: bloque 3 (`database/scripts/{minado,verificar}_S3_bloque3.*`) y este `ESTADO.md`.
- **(08/12, 05:53–06:08 UTC, con permiso) Corrida 5:** `/root/s3r/cadena5.sh`, logs `*_5.log`. Pruebas con rc 0,
  bloque 1 78/0, bloque 2 28/0, julio con las mismas cifras. Verificador nuevo (auditor, 2 arreglos de compilación en el
  chequeo 3: subconsulta en PRINT e intercalación de `#hd.fuente`): **27 OK / 0 FALLO**, `/root/s3b3/verif_5.log`; 24 CEROS
  dobles con potencia por el fp de su motor. **Agente B nuevo (08/12): conformidad SÍ.** Guion del servidor = local,
  0 discrepancias de potencia en 454.684 ventanas en marcha, regresión exacta; con el fp antiguo el chequeo 14 habría
  fallado en 136.904 ventanas. Sugerencias para el bloque 4: (a) que el chequeo 14 exija `@dfp = 24`; (b) que el guion y el
  chequeo 14 usen el motor vigente en cada instante (`desde <= t < hasta`), no `hasta IS NULL`, para cuando un motor cambie
  a mitad de mes. Hecho (08/12): los guiones de minado de los bloques 1, 2 y 3 ya no llaman a su verificador (local y servidor). En la
  cadena, cada `verificar_S3_bloqueN.sql` lo corre aparte un agente que no minó.
- (08/12) Hechos sin correr: guion con fp = `Motores.factor_potencia` de `TomaInversorHistorial.motor_id` (orquestador) y
  verificador reescrito por un agente auditor nuevo (27 chequeos; 24–27 nuevos: AP, uptime, datos fuera de julio, conteos
  exactos). Frágiles en la 1.ª corrida: el 13 si un hueco termina en paro y el 15 si hay reconexión con `seg_sin_red` = 0.
  Falta: «sí» → subir ambos a `/root/s3b3`, recrear y minar julio (cadena completa), correr el verificador y luego el agente B.
- (08/12) Agente B hecho: conformidad NO (ver bloque 3). Pendiente: corregir el fp en el guion (minero/orquestador) y endurecer
  el verificador (agente auditor distinto) y luego volver a minar julio con un «sí» nuevo. Después, un nuevo agente B.
- Orden original: (1) «sí» del usuario para el agente B (Opus nuevo, no escribió guion ni chequeos): verificación SOLO LECTURA de julio
  con consultas propias, incluida la red (AP-1/AP-2 por lado), y revisión de que el verificador no sea complaciente;
  (2) «aprobado» → commit; (3) revisión visual de julio en frontend y backend; (4) permisos de vistas por usuario; (5) bloque 4
  y meses siguientes, con chequeos escritos por un agente distinto del minero.
- Prompt de inicio:
  `Proyecto VERTEX. Sigue las normas del CLAUDE.md. Lee solo docs/fases/F07_implementacion/ESTADO.md, sección «S3 · bloque 3 · lecturas de 5 min de julio» y «Siguiente conversación (07/12/2026, noche)». Tarea: proponer el agente B de verificación independiente de julio y esperar mi «sí».`

## (Anterior) Siguiente conversación (07/12/2026, tarde)
- Sin commit: todo lo de arriba más bloques 1–2. Orden: evaluador de capa base de datos (opcional) → «aprobado» → bloque 3.
- Prompt de inicio:
  `Proyecto VERTEX. Sigue las normas del CLAUDE.md. Lee solo docs/fases/F07_implementacion/ESTADO.md, secciones «S3 · plan acordado» y «V030 · procedimientos y pruebas», y los archivos que lista. Tarea: bloque 3 del minado (lecturas de 5 min de julio).`

## (Anterior) Siguiente conversación (07/12/2026, noche)
- Sin commit: bloque 2 (`database/scripts/{minado,verificar}_S3_bloque2.*`), V030 + reversa 28, este `ESTADO.md`,
  `DECISIONES_CERRADAS.md` (39 reescrita, 101–110) y la línea de `database/CLAUDE.md`.
- Orden: (1) procedimientos de la V030 y sus pruebas; (2) ajustar el guion del bloque 2; (3) permiso expreso para recrear
  `VERTEX_PRUEBA`, aplicar V017–V030 y repetir bloques 1–2; (4) bloque 3.
- Prompt de inicio:
  `Proyecto VERTEX. Sigue las normas del CLAUDE.md. Lee solo docs/fases/F07_implementacion/ESTADO.md, secciones «V030 · lote vencido, cierre encadenado y órdenes SAP» y «Siguiente conversación (07/12/2026, noche)», la V030 y los procedimientos que ahí se nombran. Tarea: escribir los procedimientos de la V030 y sus pruebas.`
