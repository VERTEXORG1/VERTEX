# Coordinación entre cuentas · F07 paso al esquema de 66 tablas (alcance completo)

- **Cuenta A (aplicación de escritorio) · orquestador Opus:** revisión final de toda entrega, migraciones del núcleo, único
  que aplica cambios en `VERTEX_V2` y `VERTEX_PRUEBA`, une ramas con «aprobado» del usuario.
- **Cuenta B (terminal, `CLAUDE_CONFIG_DIR=~\.claude-cuenta-b`) · coordinador Opus:** reparte su tarea entre agentes Sonnet
  por carpeta (tabla del `CLAUDE.md` del marco), hace la primera revisión (`SET PARSEONLY`, horas NULL, fechas fuera del
  mes, transacción con guarda) y deja la entrega para A. Nunca aplica en la base, nunca hace commit en `main`, nunca toca
  archivos tomados por A.
- Las dos siguen el mismo marco: `CLAUDE.md` global y del marco, `00_LEEME_PRIMERO.md`, memoria del proyecto (copiada a B
  el 12/12; si A guarda una memoria nueva, se copia a B) y protocolo normal: plan corto y «sí» del usuario antes de lanzar
  agentes o ejecutar. Quien escribe código no escribe ni corre sus pruebas (agente aparte).
- Al terminar una tarea, B escribe su informe abajo y el usuario avisa a A con «B terminó».

## Decisiones cerradas (usuario, 12/12/2026)
- **Alcance completo:** esquema de 66 tablas (`ESQUEMA_67_TABLAS.md`) con cambio de llaves guid → smallint/int.
  Base de diseño: B de rendimiento (resumen diario, llaves cortas, compresión) + reglas de A en catálogos (FK compuestas,
  UNIQUE, UNIQUE filtrados, CHECK); FK en lecturas sin índice. `IX_LectInv5_toma` se conserva (lo usa
  `sp_vx_huerfanas_reatribuir` por nombre).
- **Usuarios y Roles conservan guid.**
- **Mapa de llaves permanente** (`MapaLlaves`: entidad, guid viejo, número nuevo, nombre de tabla viejo): restaura archivos
  sellados sin romper su huella y lee `Auditoria.entidad` vieja, que no se renombra.
- **Destino de las tablas sin destino (revisado con datos y usos, 12/12; sigue en 66, ninguna tabla nueva):**
  - Cubiertas sin cambios: UsuarioAreas → Permisos.seccion (cada usuario ve solo su área; verificar el filtro en todas
    las pestañas del backend); EstadoTramos → BloquesEstado; EstadoCiclos → CiclosMotor; ProduccionTramos → CorridasLote;
    ProduccionLoteConsecutivo sigue como SEQUENCE.
  - Cubiertas agregando campos: AvisosLecturasSinIdentificar → CambiosEstado/Bandeja (+ caja_num, inversor_num, ventanas,
    resuelto_en); CompilacionesMensuales → ArchivosDetalle (+ estado de compilación y purga, parametros_hash);
    GraficasMensuales → GraficasGuardadas (+ tipo, svg_comprimido); ResumenMensualToma → consulta sobre
    ResumenDiarioEquipo (+ inversor_num, último contador, fallas, alarmas, bus_dc_min); ProduccionTramoCajas → consulta
    sobre ResumenDiarioCaja (+ piezas, m2, perdida, obstruido_s); AsignacionNodoCaja → Cajas, historial de cambio de
    ESP32 (mac, firmware, quién, cuándo) en Auditoria.
  - **Se elimina AutorizacionesOperacion** (usuario: VERTEX mide, no autoriza ni frena operaciones); se quita su uso en
    `sp_vx_registrar_intervencion` y `sp_vx_restablecer_demo`.
- **Base paralela `VERTEX_V2`** (copia de `VERTEX_PRUEBA`); `VERTEX_PRUEBA` queda intacta como referencia y vuelta atrás.
- **Dos controles automáticos por dominio** (el usuario solo recibe una línea por dominio):
  1. Equivalencia: resultados clave de julio–agosto (horas por estado, paros, kWh y costo por equipo y lote,
     mantenimiento, totales por pestaña) guardados de `VERTEX_PRUEBA` antes de migrar y comparados con `VERTEX_V2`.
  2. Reglas de lógica sobre `VERTEX_V2`: 1.440 min por equipo y día, nada negativo ni fuera de su mes, equipo en una sola
     caja/línea a la vez, horas encendidas ≤ horas con lecturas, total de pestaña = suma de filas, kWh del lote = suma
     por equipo. Si la equivalencia difiere, deciden las reglas (dato viejo malo → se anota corregido; nuevo malo → se
     corrige la migración).

## Plan de 5 días (+ despliegue el 6.º con «sí»)
| Día | Cuenta A | Cuenta B |
|---|---|---|
| 1 | Foto de equivalencia y reglas de lógica (agente verificador aparte); crear `VERTEX_V2`; migración del núcleo (Sistemas, Tramos, Cajas, Inversores, Equipos, Motores, Sondas, Variables, TiposEquipo) + `MapaLlaves` | Seguridad y Configuración (Parametros, Permisos, Usuarios con guid), resumen diario (equipo y caja, recálculo de 3 días, control nocturno → Bandeja) y guardado configurable (crudo N días, cortes del detalle, M meses) |
| 2 | Procedimientos de Lecturas, Eventos y Minado (SQL dinámico a mano: `minado_accion`, `minado_revisar`, `fn_vx_minado_filas`, `restauracion_comparar`; `retencion_umbral_guardar` lo hace B el día 1) y 39 triggers | Procedimientos de Planta y Equipos (91 objetos, 60 alto) |
| 3 | Producción y Energía y Retención + controles del dominio | Mantenimiento e historiales (8 → 2) + controles del dominio |
| 4 | Frontend: 8 pestañas y 13 pantallas del administrador | Backend: ~70 rutas, 38 `sql.UniqueIdentifier`, 9 regex uuid, `admin-tablas` |
| 5 | Controles completos, conformidad, verificación aparte | Pruebas en pantalla, correcciones, documentación |
| 6 | Despliegue al servidor con respaldo previo, solo con «sí» del usuario | — |

Supuestos: usuario disponible 10–12 h/día para aprobar; si la cuota de alguna cuenta se agota o hay más vueltas de
revisión, el plan pasa a 7–8 días.

## Reglas para no chocar
- **Numeración de migraciones:** A usa V049–V069; B usa V070–V089. Procedimientos: cada cuenta solo los de su dominio del día.
- **Turno de base (equipo de 7,7 GB, un solo SQL Server con tope de 3 GB):** trabajo pesado (migraciones, reconstrucciones,
  recálculos, controles) solo la cuenta del turno. Mañana: A aplica. Tarde: B prueba en `VERTEX_V2` lo que A ya revisó.
  Fuera de su turno, cada cuenta solo hace `SELECT` livianos al catálogo y código. Turno actual: **A**. Cuenta B sin cuota hasta lun 14/12 03:00 (límite semanal); al volver, coordinar en Sonnet y Opus solo para revisar.
- **Carpeta:** punto de partida en `main` = commit `405c445` (12/12). B trabaja en su worktree propio
  `MARCO_DE_TRABAJO_VERTEX\06_PROYECTO_B`, rama `f07-cuenta-b`, creado por B desde `405c445`
  (`git -C 06_PROYECTO worktree add ..\06_PROYECTO_B -b f07-cuenta-b 405c445`). B hace commits solo en su rama; nunca en
  `main` ni push. A une la rama con «aprobado» del usuario.
- Pruebas en navegador: una cuenta a la vez; cerrar Chrome al terminar.

## Tareas
| # | Tarea | Dueña | Estado | Entrega |
|---|---|---|---|---|
| 1 | Inventario de dependencias | B | hecha 12/12 | `INVENTARIO_DEPENDENCIAS.md` |
| 2 | Limpieza de espacio V048 | A | aplicada 12/12 (−400 MB, conteos iguales) | `V048__espacio_lecturas_nodo_y_crudo.sql` |
| 3 | Día 1 · Foto de equivalencia, reglas de lógica, `VERTEX_V2`, núcleo + `MapaLlaves` | A | hecha 12/12: V049–V051 aplicadas en `VERTEX_V2` (21 tablas v2, 2.174 llaves; 76 tomas vacías excluidas); foto en `database/tests/equivalencia/foto`; reglas sobre `VERTEX_PRUEBA` sin errores reales (4 falsos positivos a ajustar) | migraciones V049–V051 |
| 4 | Día 1 · Seguridad y Configuración, resumen diario, guardado configurable | **A** (B sin cuota hasta lun 14/12 03:00; su borrador V075 en `06_PROYECTO_B` se usó como referencia) | hecha 12/12: V070–V079 + 11 procedimientos `_v2` aplicados en `VERTEX_V2` (32 tablas v2); resumen 20.102 días-equipo / 6.517 días-caja, 0 diferencias, días cerrados = 1.440 min; usuario sin área no ve nada (solo ADMINISTRADOR ve todo) | migraciones V070–V079 y procedimientos `_v2` |

## Archivos tomados
- A: `ESTADO.md`, `COORDINACION.md` (salvo «Informes de B»), migraciones V049–V069, procedimientos del núcleo.
- B: migraciones V070–V089, procedimientos de Seguridad y Configuración, resumen diario y guardado configurable.

## Informes de B
**12/12/2026 · Tarea 1 hecha (solo lectura)** → `INVENTARIO_DEPENDENCIAS.md`. Dos agentes Sonnet, revisado por B.
- Base: 235 objetos (bajo 24, medio 56, alto 155); vista puente basta en 21, parcial 33, no 162 (incluye 39 triggers).
- Backend: ~70 rutas, 13 pantallas del administrador (3 altas: Tablas, consola de planta, producción); 38
  `sql.UniqueIdentifier`, 9 regex de uuid.
- SQL dinámico que el catálogo no ve: `minado_accion` (19 tablas), `restauracion_comparar`, `minado_revisar` y
  `minado_filas` (fallan en silencio), `retencion_umbral_guardar` (perdería auditoría).
- Decisiones del usuario: cerradas arriba (12/12).
