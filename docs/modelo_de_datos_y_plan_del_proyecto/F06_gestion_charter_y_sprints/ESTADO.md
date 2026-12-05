# F06 · Gestión · Charter y sprints — ESTADO

**Estado:** en revisión, **no aprobada**. Solo documentos: no se tocó ninguna base, código ni servidor; sin commit ni push.
**Conversación:** 03/12/2026. Redactado a partir de F05 (en revisión), la síntesis de energía y precio del m², las respuestas
del usuario al cuestionario de operación (sin el dato marcado como confidencial), la síntesis del charter de 3 analistas, la
síntesis de ubicación, el `CLAUDE.md` raíz, los `ESTADO.md` de E0 y F00–F04, `git log` y los hitos e issues de GitHub.

## Entregables

| Archivo | Contenido |
|---|---|
| `charter_del_proyecto.md` | Charter v0.1: propósito, alcance, interesados, indicadores, línea base con alias, supuestos, datos, hardware, objetivos, 16 sprints (S0–S15) con ficha, definición de terminado, riesgos, control de cambios y propuestas de pantallas |
| `ESTADO.md` | Este archivo |
| `../README.md` | Qué hay en la carpeta y convención de nombres |

## Decisiones tomadas al redactar (revisables)

| Decisión | Razón |
|---|---|
| Sprints S0–S15 con «código · capa · nombre»; S2 = migraciones en VERTEX_PRUEBA y S4 = señal y sesiones (ejemplos del usuario) | Regla de nombres del usuario |
| Los sprints de E0 (hitos de GitHub S1–S6) se citan como E0-S1…E0-S6 | Evitar confusión con los sprints nuevos |
| S0 = corrección de 50 GB → 10 GB (documentos y barra de espacio de la consola); bocetos de F02b/F04 quedan como registro histórico | Hay valores de 50 GB también en código (`R__sp_vx_espacio_obtener.sql`, `admin-espacio`, `consola/espacio`) |
| Minado: julio como piloto completo (S3) y agosto–noviembre mes a mes (S5); diciembre queda como mes en curso | Decisión del usuario del 03/12; reemplaza lo de F04 «julio–octubre cada 20 min» |
| Despliegue de S0, S4, S6–S10 junto con el volcado a `VERTEX_DEMO` (S11) | Las pantallas nuevas necesitan V017–V028 en el servidor |
| Tamaños en sesiones, sin fechas | Las fechas se fijan al aprobar cada sprint |
| Indicadores sin el costo confidencial de la orden de mantenimiento; hora de línea parada sin valor | Pedido del usuario |
| Nombre de la empresa y su dominio: **autorizado por el usuario el 03/12/2026** que aparezcan en el repositorio; el costo confidencial sigue prohibido | Respuesta del usuario |

## Pendientes (decisiones del usuario)

1. Aprobar el charter o corregirlo.
2. **Fase de los commits de los sprints:** propuesta cerrar F04 (marca `fase-F04`) y abrir **«F07 · implementación · plan del charter»** con commits `F07: S3 · …`.
3. Crear la marca `fase-F00` que falta (con «aprobado»).
4. GitHub (con permiso): cerrar hitos E0 «S5» y «S6» (issues ya cerrados) y crear hitos S0–S15.
5. Alias de F00–F04 (§5 del charter): aceptar o cambiar.
6. Orden de sprints y paralelos (v0.2: S0 antes de S2; S6 y pruebas de S12 en copia aparte o tras S5; S10 desde S5; S9b
   fuera de la ruta crítica).
7. Propuestas de pantallas P1–P12: cada una se aprueba por separado.

**Pendientes de terceros:** factura de energía y contadores por línea (ingenieros). Placas de los 2 motores e inversor
GA500: cerrados el 04/12 (ver F05); fotos en `docs/fases/F07_implementacion/placas_motores/`. Ya no queda ningún pendiente de placas.

## Hallazgos de la línea base

- Sin push: según la referencia local de `origin/main` (sin `git fetch`), `main` va **16 commits adelante** (de `8868803` a
  `389a54b`, incluidos V014, V015 y V016), no solo los 5 del 02/12. Confirmar con `git fetch` (con permiso) antes de S11.
- Marcas existentes: `fase-F01`, `fase-F02a`, `fase-F02b`, `fase-F03`, `opcion-A`; faltan `fase-F00` y, al cerrar, `fase-F04`.
- GitHub: 6 hitos E0 (S1–S4 cerrados; S5 y S6 abiertos con 0 issues abiertos); 30 issues de tareas de E0, 33 en total, todos
  cerrados.

## Revisión del 03/12/2026

Tres revisores independientes (solo lectura) y un corrector; charter subido a **v0.2**. Regla: se corrige lo que señalan 3/3
o 2/3; lo de uno solo, si se verificó en el repositorio como error objetivo; lo demás queda como observación no adoptada.
Respuestas del usuario aplicadas el mismo día (tomas, sedimentación, nombre de la empresa).

**Corregido**
- **Tomas (3/3 + respuesta del usuario):** 10 cajas por línea × 2 tomas = 120 tomas y 60 nodos (como V012). La proporción de
  dobles es un dato configurable; dato de prueba del minado 24 dobles + 36 simples = 84 de 120. Volumen: 0,79 GB a 12 meses,
  2,2 GB a 10 años; 4,4 GB con segunda planta; el resumen por hora no se guarda en la base (paso intermedio de la gráfica).
- **Orden de sprints (3/3):** S0 obligatorio antes de S2 y con el código (`R__sp_vx_espacio_obtener.sql` con 51.200 MB,
  `admin-espacio` y su prueba, pantalla `consola/espacio` y su prueba, `V016_retencion_pruebas.sql`). S2 incluye todos los
  procedimientos y servicios del minado y del cierre (sesiones y huérfanas, eventos y cambios de frecuencia, interrupciones,
  paros y advertencias, kWh por lote/producto/línea, puntos anómalos, exportación del archivo con huella, registro de las 4
  copias, restauración). S7–S10 quedan como pantallas y precios. Riesgo R20.
- **Restauración en S3 (2/3):** descargar desde cada copia, huella, descomprimir, reimportar en base temporal, comparar
  filas y totales; solo después purga y agosto. Terminado con cifras (4/4 copias, 0 diferencias). O3 ampliado.
- **Sedimentación (2/3 + regla del usuario):** advertencia «posible sedimentación» (pico al arrancar desde estado normal,
  umbral editable por modelo de inversor, inversor o motor) con secuencias que la refuerzan; sin minutos de reposo; indicios
  de falla también como advertencias; el usuario anota la causa. Marca «revisar antes de usar». Igual en F05 y en D6/D10.
- **Líneas (3/3):** 4 activas y 2 apagadas en supuestos, V023 y S3.
- **`VERTEX_DEMO` ≈ 41 % de 10 GB (1, verificado en F04):** restricción en §6, riesgo R19 y tarea 1 de S11 (medir, detener
  la demo, archivar y purgar `Mediciones` demo, compactar; meta < 60 % tras el volcado).
- **Energía (3/3):** O6 redefinido como cobertura (inversores medidos ÷ contador, que incluye otros consumos); indicadores
  «kWh de CEROS». S9 partido en S9a (precios estimados, en la ruta) y S9b (contadores y factura, fuera de la ruta crítica).
- **Costos con `planta_id` y `PerfilesRegistros` como una sola tabla:** en F05 (V028 y V018) y en §7.
- **Copias a correo y USB:** el usuario las hace o aprueba en cada cierre (§7, S3, S5, S14).
- **Paralelos (2/3):** sin cambios de configuración ni lecturas reales en `VERTEX_PRUEBA` durante el minado (R22).
- **Historia visible ~10 años (3/3):** historial del mes como requisito de S10, O12 (abrir cualquier mes y re-verificar
  huellas cada año), R21 (cupo de correos y Drive, vida de la USB), propuesta P13.
- **Criterios medibles (3/3):** cifras en S0, S2, S3, S4, S6, S7, S8, S10, S11, S14.
- **Otros verificados:** 16 commits sin push (no 5); «1..6» fijo en tres procedimientos y en `LINEAS` de backend y frontend
  (S2 y S6); `respaldo_nocturno.sh` guarda 7 copias en el servidor (S14); 2.ª sonda de los dobles = N; fuente del kWh NT2;
  O11 con los 2 correctores; tercera opcional; cierre de lote inmutable; eventos del inversor en el firmware de S12;
  `VERTEX_PRUEBA` y sus herramientas se conservan salvo pedido del usuario (S11); 30/33 issues; 29 tablas alteradas;
  redacción de `docs/OPERACION.md` en S0.
- **Nombre de la empresa (pregunta cerrada):** autorizado por el usuario el 03/12/2026; la síntesis lo marca como fuente
  pública y se conserva el código de planta `CI-CUC`.

**Observaciones no adoptadas (un solo revisor, sin error objetivo verificado)**
- ~~Precio del m² con promedio o mediana~~: cerrado el 04/12 (sin promedios; precio por producto; IVA 19 %).
- S7 y S8 desde S3 en vez de S5.
- Conservar varios respaldos de Drive hasta terminar S5 en vez de borrar el anterior.
- Definir si diciembre se mina día a día hasta S11.
- Baliza en el CERO frente a «la menor tecnología posible en el CERO»: requisitos de golpe y lavado en el piloto (S13).
- F05 y F06 fuera de `docs/fases/`: moverlas al aprobarlas o anotar la excepción en el `CLAUDE.md` raíz.
- Lista cerrada de capas para el nombre de los sprints.
- Entrega del informe Wi-Fi a TI (formato y destinatario): queda «con permiso del usuario» en S4.

## Preguntas para el usuario

**Todas cerradas el 04/12** con respuestas ya dadas por el usuario:
1. Precio del m²: sin promedio ni mediana; precio por producto, formato y calidad con vigencia. IVA 19 %.
2. Líneas apagadas: 2, alternativas por periodo (L1, L2, L5…; hoy L3 y L5); sin pareja fija.
3. Copias del minado: correo y USB simuladas; reales al pasar a `VERTEX_DEMO`.
4. `VERTEX_PRUEBA`: se borra tras volcar a `VERTEX_DEMO` si julio queda conforme; las herramientas se conservan.
5. Pantallas: las del boceto C3 (04/12) reemplazan P1–P13 del §14.

## Cómo corregir esta fase

Leer solo este `ESTADO.md` y `charter_del_proyecto.md`; si cambia algo de datos, leer también el `ESTADO.md` de F05. Cambiar el
charter, subir su versión y anotarlo aquí. Al aprobar: marcar F05 y F06 en el `CLAUDE.md` raíz (con «sí»), commit
`F06: …` con «aprobado» y marca `fase-F06`. Sin push sin permiso.

- **Conciliación con C3 aplicada (04/12/2026), pendiente de aprobación.** Charter a v0.3: sprints S0–S11 ajustados al informe `docs/fases/F07_implementacion/conciliacion_C3_F05_F06.md` (S4 = Red y nodos completa; S6 con subpestañas de configuración de Administración; calendario de líneas pasa de S6 a S7; S7 con cierre de lote, 5 variables, edición reautenticada, productos/precios editables; S8 con Descartar, MTBF/MTTR en pantalla, prioridad y Confirmar revisión; S9a con 3 calidades e IVA 19 %; **S10 no se recorta** y suma la pestaña Gráficas solo del administrador). §14 pasa a «mapa P → pestaña C3»; §13 dice que las pantallas aprobadas son las del boceto C3; se retiró la variante «resumen por hora en la base». Plan por horas 2.160 h. F05 y F06 siguen sin aprobar.

- **05/12: aplicado `sin_huecos_minado.md` al charter (sigue en revisión, NO aprobado).** Cambiado: S3/S5 (minado sin huecos: qué se mina, qué es supuesto demo, qué queda vacío; ya no «no se minan baliza, postura, motores de tramo»); S4 (bloque «Diagnóstico» de la ficha del nodo y receptor de banco); S6 (**Administración › Tablas**, 60 tablas por 8 sectores, auditoría área «Tablas», áreas sin Transporte; reemplaza «Configuración»); S7 (5 columnas del Programa del mes obligatorias); S8 (desenlace A/B/C, caso «cambio de frecuencia», postdata, baliza y postura en Equipos); S9a (`CostosUnitarios` y `PreciosRepuesto` vacíos, «sin precio»); S9b (subpestaña Energía › Medidores con medidores supuestos); S10 (Dashboard solo lectura, ámbito «Tramo»); S12 (tarea: estudio GA500 del origen de la referencia de frecuencia); S13 (receptor y baliza fija de banco, prueba de alcance 8–10 m); S15 (tramos ya en tablas, 20 por línea, sin lecturas, fuera del Dashboard); V024 y fuentes de datos; R9 cerrado; «Fotos de placa (pendientes)» quitado.
