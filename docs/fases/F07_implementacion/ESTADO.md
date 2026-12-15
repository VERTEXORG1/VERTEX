# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

> Aquí solo lo vigente. Todo lo anterior está en `ESTADO_HISTORICO.md`: buscar el título, nunca leerlo completo.
> Al cerrar una conversación, la sección ya cumplida se mueve al historial.

## Siguiente conversación (14/12/2026, noche) · seguir las pruebas de la guía y los ajustes por pestaña
- **Hecho y en commit (local, sin push):** tarea de fondo `sp_vx_sesiones_revisar_v2`; Energía (lotes en la caja de cada línea,
  recortados al mes, «Sin lote»); Producción · Flujo (flecha de lotes, mes en la franja, clic en la línea = elegirla como en el
  árbol, clic en vacío = todas; barra del 100 % de la línea partida por lotes; dona con gris = hecho en meses anteriores).
- **Reglas acordadas:** un lote que cruza de mes cuenta solo lo del mes; m² del cierre repartidos por piezas de 5 min; sin lote
  elegido, la línea muestra su mes completo; la caja nombra el primer lote del mes («· y N más»).
- **Cifras de control, agosto 2026:** kWh L2 17.191,7 · L3 17.211,1 · L5 17.383,6 · L6 17.030,3 (total 68.816,7);
  m² L2 253.714 · L3 254.081 · L5 249.604 · L6 253.874 (total 1.011.273). Julio: 1.032.235 m².
- **Del usuario:** ver Producción en pantalla (también en modo claro) y seguir la guía `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx`.
  - L6-ENE-01: repetir, 17.030,3 kWh. Energía por lote en agosto: L6-2607-02 da 3.323,7 (no 10.575).
  - L6-PRO-03/04/05: fechas 18/07 a 07/08 y elegir L6-2607-02 con la flecha: 10.575 kWh, 180.000 m², 0,059.
- **Por decidir (no tocar sin «sí»):**
  1. Detalle del lote (debajo del Flujo): sus m² y su avance son del lote completo; la fila cuenta solo el mes.
  2. Ese detalle podría dar horas dobles en un CERO con dos motores (CERO-003: 304 contra 152). Sin confirmar.
  3. Diferencias de la auditoría (recomendada D-01) y D-08.
  4. Push a GitHub y despliegue al servidor.
- **Arranque local:** `INICIAR_VERTEX.cmd` (carpeta del marco): servidor 3100, página 5173, base `VERTEX_V2`.
- **Archivos a leer:** esta sección; los del punto que se trabaje: `apps/frontend/src/modules/c3/{ProduccionC3.tsx,produccion/prodSvg.ts}`,
  `apps/backend/src/domains/produccion/c3.service.ts`.
- **Forma de trabajo:** cambios pequeños de pantalla los hace Opus directo; los grandes, agentes Sonnet 07 y 08 con revisión.
  Avisar y cerrar la conversación al 45–50 % de contexto.

**Avance (15/12/2026) · bloque 1 hecho, en commit `aac2ca2` (local, sin push).** Plan por bloques acordado: 1 rápido, 2 medio, 3 complejo, 4 push y despliegue.
- Barra de m² por lote continua, línea tenue entre lotes, porcentajes sin negrita. «Proceso del lote»: avance al cierre del período y parte de meses anteriores.
- CERO de doble motor: kWh, corriente y lecturas quedan por motor; las **horas de la máquina** se cuentan una vez por instante (Equipos y detalle del
  lote; CERO-003 en agosto: 735,5 h, antes 1.470). Equipos muestra la última lectura de cada motor. Las mini-gráficas de Equipos aún promedian los dos motores.
- Medidores (MED-L2 a MED-L6): suman el mes; la semana que cruza de mes se reparte por días (MED-L2 septiembre: 23.413,6 kWh).
- Árbol: la señal se mide al cierre del período elegido (`/api/arbol?hasta`); L5 en noviembre: 10/10.
- **Bloque 2:** Bandeja D-13 y D-14; comprobar D-02, D-12 y D-18. **Bloque 3:** D-09, D-07, MTTR con la baliza (acostado → vertical) y 7 de 9 correctivos
  sin registro de baliza ni regreso; qué mide el contador general. D-04, D-05 y D-06 cerradas.
- La auditoría la lleva el usuario; la guía de Excel ya no se usa. Falta ver el bloque 1 en pantalla con sesión iniciada.
- Colores (15/12): Línea 2 en amarillo `#FFEB3B` en todas las pestañas; en la dona, lo de meses anteriores en azul `#2BE0F0` (es también el color de la Línea 1: cambiarlo cuando arranque).

## (Hecha 15/12) Siguiente conversación (15/12/2026) · bloque 2: Bandeja, Equipos por motor y comprobaciones
- **Hecho:** bloque 1 (ver «Avance (15/12/2026)», justo arriba), en commit `aac2ca2`, sin push. El cambio de la Línea 2 a amarillo no pasó por las pruebas
  automáticas: correrlas una vez junto con el bloque 2. El usuario no ha dicho si ya vio Equipos y Medidores en pantalla.
- **Bloque 2, aprobado por el usuario; nada programado todavía:**
  1. **Pareto de la Bandeja (D-13).** `calcularPareto` (`bandeja.service.ts`) solo cuenta paros que empiezan dentro del período y ya terminaron. Arreglo: contar
     los minutos dentro del período, también de los que vienen de antes o siguen abiertos (tope: la hora actual).
     Hallado en la base: el CERO de doble motor guarda **un paro por motor** con las mismas horas (CERO-039: paros 1920 y 1921), a veces uno confirmado y
     otro propuesto; por eso sus minutos salen dobles y además en «Sin clasificar». Contar una vez por CERO y, si uno está clasificado, manda esa causa.
  2. **Sobrecargas (D-14).** Cada lectura de 5 min es un evento sin fin en `v2.Eventos` (8.217 en septiembre, toda la planta). Agrupar las seguidas del mismo
     inversor en un caso con inicio y fin. Con cortes de 15 min el CERO-069 pasa de 2.060 a 129 y el CERO-060 de 278 a 22. Los tramos (MT) reportan cada
     20 min: con 15 min no se agrupan. Los «8 casos» de la auditoría eran la lista esperada del minado, no salen de agrupar.
     **Por decidir con el usuario:** el corte (propuesta: 60 min).
  3. **Mini-gráficas de Equipos:** una línea por motor en los CEROS dobles (hoy promedian los dos). `equipos/ficha.repository.ts` (SERIE_SELECT) y `equiposSvg.ts`.
  4. **Comprobar si siguen:** D-02 (lista de lotes en Energía), D-12 (piezas/min), D-18 (lote en curso, L4 en diciembre).
- **Después:** bloque 3 (D-09, D-07, MTTR con la baliza y los 7 correctivos sin registro) y bloque 4 (push y despliegue, con permiso expreso).
- **Por decidir:** el paro doble de un CERO de doble motor, ¿se ve como un solo caso en «Pendientes»?; qué mide el contador general de cada línea.
- **Normas nuevas:** color, grosor o texto: sin pruebas ni capturas. No cancelar lecturas de ningún motor: solo las horas de la máquina van una vez.
- **Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`). El sitio pide la contraseña del usuario.
- **Archivos a leer:** esta sección y «Avance (15/12/2026)»; para 1 y 2, `apps/backend/src/domains/bandeja/{bandeja.service.ts,bandeja.repository.ts}`.

## Siguiente conversación (16/12/2026) · ver el bloque 2 en pantalla y bloque 3
- **Protocolo obligatorio (usuario, 15/12):** antes de leer código o lanzar agentes, primer mensaje corto: entendí · qué toco · cómo · agentes, modelo y
  costo estimado; esperar el «sí». Opus no lee archivos completos ni programa bloques: solo encarga, revisa el diff y corre la prueba final. Código:
  un Sonnet por carpeta. Un cambio de pocas líneas con el contexto ya cargado sí lo hace Opus, avisándolo.
- **Bloque 2 hecho y aprobado el 15/12, commit `87f5cf6`, sin push:**
  - Bandeja: el Pareto cuenta los minutos dentro del período (también paros previos o abiertos), una vez por CERO; paro de doble motor = un caso
    («2 motores»); sobrecargas agrupadas con `SOBRECARGA_CORTE_MIN` = 60 (V085 aplicada en `VERTEX_V2` local; se edita en la consola, 5 a 1440).
    Septiembre: 8.245 lecturas → 2.943 casos; los MT casi no se agrupan porque sus lecturas altas están separadas por horas.
  - Equipos: una línea y un valor por motor en las mini-gráficas (`seriesMotor`), el segundo en violeta; horas de la serie una vez por instante.
  - D-18: el lote en curso cuenta piezas desde su hora de inicio (L4-2612-02: 21.305 m², antes 23.439) y el detalle dice «en curso».
  - D-02 y D-12 comprobadas: resueltas.
- **Documentos (15/12):** historial separado en `ESTADO_HISTORICO.md` y `CAMBIOS.md` por carpeta; normas del marco unificadas.
- **Bloque 3 (15/12), commit `5a4b36d`, sin push:** solo errores de cálculo, por decisión del usuario. D-07: horas y fallas por línea según dónde estaba el CERO en
  ese momento (septiembre L2: 4.162,8 h y 1 falla). D-09: con período pasado, el árbol usa la ubicación del cierre (L2-C09: CERO-069 en septiembre,
  CERO-055 hoy). 424 pruebas del backend pasan. Falta verlo en pantalla.
- **Fallas de línea completa (15/12), sin commit:** Mantenimiento por línea también cuenta los paros con falla sin equipo, en la línea del paro. Planta y suma
  de líneas coinciden de julio a diciembre (septiembre 19 = 19; L2: 5 fallas, MTBF 832,6 h).
- **Descartado:** los 7 correctivos sin regreso son del minado y se dejan así; el MTTR calcula bien (retiro a regreso) y solo cuenta los que lo tienen.
- **Siguiente:** bloque 4: push y despliegue, con permiso expreso (llevar V085).
- **Mejoras anotadas:** «Anotar causa» de la Bandeja solo avisa, no guarda (al programarla, guardar en los paros de los dos motores); la gráfica de un caso
  en un CERO doble mezcla las lecturas de los dos motores.
- **Mejoras (paros de línea):** mostrar las horas paradas por línea en Mantenimiento; comprobar que el registro real de un paro pida el equipo o tramo
  que lo causó (en los 60 paros demo está vacío, es del minado y se deja).
- **Por decidir:** qué mide el contador general de cada línea.
- **Archivos a leer:** solo esta sección. D-07 y D-09: hoja «Diferencias halladas» de `auditoria/GUIA_PRUEBAS_5_LINEAS.xlsx` (solo esas dos filas).
