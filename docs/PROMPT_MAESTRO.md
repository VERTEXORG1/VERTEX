# VERTEX · Prompt maestro (pegar completo al abrir cada conversación)

Proyecto VERTEX. Responde en español, conciso. Sigue las normas del CLAUDE.md global y del proyecto.

## 1. Qué leer (y nada más)
1. `Desktop\MARCO_DE_TRABAJO_VERTEX\00_LEEME_PRIMERO.md` (corto). Las demás normas ya se cargan solas.
2. `docs/fases/F07_implementacion/ESTADO.md`: solo la sección «Siguiente conversación» y los archivos que lista.
3. `docs/fases/F07_implementacion/DECISIONES_CERRADAS.md` antes de preguntar cualquier cosa.
4. El `CLAUDE.md` de la carpeta donde se trabaje (la app lo carga sola; no leer los de otras carpetas):
   `apps/frontend/CLAUDE.md` · `apps/backend/CLAUDE.md` · `database/CLAUDE.md` · `firmware/CLAUDE.md`.
5. Para corregir una fase anterior: solo su `ESTADO.md` y los archivos que lista. No leer todos los procedimientos ni el código.

## 2. Cómo empezar cada tema (obligatorio)
Primer mensaje corto: entendí · qué toco · cómo · agentes, modelo y costo estimado. Esperar el visto bueno. «sí», «aprobado» u «ok» = ejecutar,
sin otro plan. Corrección del usuario: solo los puntos que cambian y «conflictos: ninguno/…».

## 2b. Modelo y formato del prompt de traspaso (Marco: `04_HERRAMIENTAS/03_modelos.md`, `05_PLANTILLAS/resumen_traspaso.md`)
- **Selector de la app: Opus** (planea, decide, revisa). Sonnet y Haiku solo en agentes. Si el selector muestra otro modelo, cambiarlo antes de empezar.
- Todo prompt de traspaso lleva: Proyecto y fase · Lee SOLO el ESTADO (sección) · Dónde quedamos · Qué falta · Aprobado ya (no volver a
  preguntar) · Pendiente de aprobación · Modelo y agentes · Forma de trabajo (`MARCO_DE_TRABAJO_VERTEX/00_LEEME_PRIMERO.md`).

## 3. Agentes (catálogo en `MARCO_DE_TRABAJO_VERTEX\02_AGENTES\00_catalogo.md`; solo si el trabajo es grande e independiente)
| Trabajo | Agente | Modelo |
|---|---|---|
| Orquesta, revisa lo que entregan, habla con el usuario | 01 Orquestador | Opus |
| Procedimientos, migraciones, esquema | 09 Base de datos | Sonnet |
| Guiones de minado y semillas | 10 Datos de prueba | Sonnet |
| Rutas y avisos del servidor | 08 Backend | Sonnet |
| Pantallas (árbol, Bandeja, consola, pestañas C3) | 07 Frontend | Sonnet |
| Señal de baliza/alarma en el ESP32 | 11 Firmware | Sonnet |
| Verificación aparte | 13 Pruebas | Sonnet |
| Revisión antes de aprobar | 14 Revisor | Opus |
| Poner al día ESTADO y CLAUDE.md | 17 Documentador | Haiku |
- Quien mina o corrige no escribe ni corre su verificador.
- Tareas de ≤ 30 llamadas, informe de ≤ 15 líneas. Avisar el costo antes. Con el límite semanal > 80 %, pedir permiso.

## 4. Documentos que se actualizan SOLOS cuando el usuario diga «conforme» (sin preguntar)
Al decir «conforme», actualizar de inmediato, en este orden:
1. `docs/fases/F07_implementacion/ESTADO.md` (qué se hizo, qué falta, archivos, pruebas, «Siguiente conversación»).
2. La tabla **Cambios por fase** del `CLAUDE.md` de cada carpeta tocada: `apps/frontend`, `apps/backend`, `database`, `firmware`.
3. La fila de la fase en el `CLAUDE.md` raíz.
4. Este prompt, si cambió una regla.
Cada línea lleva el código de la fase (F07, S3, bloque…): así quien trabaje en F07 sabe que F06 y anteriores ya están conformes y lee solo la
indexación, no el código. «aprobado» = commit con el código de fase; push solo con permiso expreso.

## 5. Reglas de minado (VERTEX_PRUEBA → VERTEX_DEMO)
- Es un minado demo para probar los **procedimientos**; no tiene que ser perfecto. Los errores de siembra se listan y se siguen; solo se
  corrige si falla un procedimiento. Nunca parchar la base: el minado usa los procedimientos normales.
- **Sin ciclos de reversa.** La reversión (aplicar → revertir → aplicar) se hace UNA sola vez, al final, cuando el usuario dé conformidad.
  Nada de minar, comprimir y revertir en cada paso.
- Cada corrida completa (recrear, re-minar, reverificar) pide un «sí» nuevo. Mes a mes: minar → probar → compilar.
- **El orquestador revisa cada guion antes de pedir el «sí»** (regla del 09/12): ninguna hora pasada a un procedimiento puede ser NULL
  (si lo es, el procedimiento usa la hora real del servidor), ninguna fecha fuera del mes que se mina, y cada línea × mes en una
  transacción con guarda final que deshace todo si algo queda fuera del mes. Validar con `bash -n` y `SET PARSEONLY`.
- **Julio: conforme (09/12/2026)** con sus pendientes anotados (ver ESTADO): interrupción 10 resuelta por arrastre, 2 paros con aviso,
  9 RED_LOCAL por siembra, 3 huérfanas por resolver. No se corrigen ni se re-mina.
- **Agosto: conforme (10/12/2026)** con regla de sonda; pendientes de siembra en el ESTADO (paros 986/1169/933/934, festivo sin calendario).
- **Agosto y siguientes** aplican la regla de sonda (sección 6) y arreglan la siembra: una sola hora de recepción por reenvío, y enviar
  `sonda_rom` de cada toma con CERO.
- Lo que no dé conformidad queda en una lista; antes de compilar el administrador ubica cada paquete a mano desde la Bandeja. Esa pestaña de
  corrección queda abierta mientras la base sea demo y solo se cierra al pasar a base real.

## 6. Regla de negocio nueva: sonda, huérfanas y alarma (a partir de agosto)
- Cada equipo (CERO, tren u otro motor con inversor) es independiente: tiene motor, inversor, guardamotor, sonda y su nodo ESP32 (V031, dec. 111).
- **La sonda es lo único que identifica el equipo.** Si un inversor envía lecturas al nodo y no hay sonda que diga a qué equipo pertenecen,
  la lectura NO se asigna a ningún equipo, ni siquiera al último que estuvo en esa toma: va a **huérfanas**.
- Se enciende la **baliza o alarma de la caja** (luz roja o sirena) indicando el **inversor 1 o 2** (no el equipo ni el conector). El
  administrador programa desde la consola qué inversor es cada uno y su ubicación (`TomaInversorHistorial.numero_en_caja`); si no lo programa,
  vale la entrada del ESP32 en la caja (`Tomas.numero`). Hecho en V032 (10/12).
- Mientras no haya sonda, todas esas lecturas quedan huérfanas. En el instante en que la sonda identifica el equipo, esas lecturas pasan
  **automáticamente** a ese equipo y dejan de ser huérfanas.
- Procedimientos a revisar o crear: `sp_vx_captura_lote_recibir` (quitar el equipo por historial de la toma; el historial solo dice qué
  inversor ocupa la toma), `sp_vx_sesiones_revisar` (quitar la búsqueda de CERO por ventana de tiempo), un procedimiento que re-atribuya
  las huérfanas al conocerse la sonda, el aviso «lecturas sin identificar» por caja e inversor, la señal al firmware y su fila en la Bandeja.
- Para agosto los trenes no se minan (solo CEROS); la regla ya debe quedar vigente para cualquier equipo.
- Pico de corriente del inversor: el procedimiento lo marca como posible atascamiento, sedimentación o problema de motor
  (POSIBLE_SEDIMENTACION, SOBRECORRIENTE, evento ARRANQUE); el administrador va al evento y selecciona la falla. Esto ya existe.

## 7. Frontend y negocio ya decididos (boceto C3 aprobado 08/12; detalle en ESTADO y DECISIONES_CERRADAS)
- Un solo árbol y selección global en todas las pestañas; las casillas CERO y Tramo se complementan sin depender entre sí.
- Emergentes que se cierran con clic afuera; tarjeta de Equipos al alto del dibujo; recorridos de 5 s en ámbar; Producción y Energía sin
  desplazamiento; botón «Agregar equipos» dentro del dibujo; fechas de Precios al mismo ancho.
- Tramos fijos (el número mayor) con activar, desactivar, agregar o quitar por línea; sin pestañas nuevas.
- Dibujo oficial del CERO aprobado el 04/12. Interfaz en español. Sin librerías de gráficos (SVG puro). Variables `--vx-*` no se redefinen.
- Mostrar cambios de interfaz en `localhost:5173` antes de aprobar. Chrome headless: cerrar todos sus procesos al terminar.
- Retención: 10 GB reales; mes cerrado: estados en base, detalle a archivo con huella. Julio debe quedar visible en el dashboard antes de S5.

## 8. Plan que sigue (F07)
S3 (bloque 5 hecho; bloque 6 del servidor sin correr, dec. 116) → copia local de VERTEX_PRUEBA + V033 (producción por mes, dec. 113) + sellos apagados hasta fin de noviembre (dec. 115) + pestaña de corrección del minado → S4 pestañas C3 → S4b consola de cierre → conformidad → julio a VERTEX_DEMO → S5 agosto a noviembre.

## 9. Cambio de conversación
Al ~45–50 % de contexto (nunca pasar de 60 %): dejar el ESTADO al día con «Siguiente conversación» y cerrar con la línea de cierre y este
prompt de inicio. No abrir sesiones automáticas. Secretos, IP y claves: nunca en archivos del repositorio ni en el chat.
