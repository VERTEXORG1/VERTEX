# E0 · Semestre 2026: plan, pruebas y entrega final

> **Etapa cerrada** (entregada y sustentada en noviembre de 2026). Movido desde el `CLAUDE.md` raíz el 28/11/2026; leer solo si hay que corregir algo de esta etapa.

## Plan y tablero
- **Objetivo general:** capturar automáticamente las horas de funcionamiento de un motor (por ejemplo, el de un equipo CERO), iniciando con el CERO-010 como prototipo.
- **Fuente del plan:** Taller Inception §6.2, DERS §06 y Proyecto Integrador §25 (`docs/*.docx`, versión del 30–31/10/2026). Las fechas y los responsables son de planificación, no un registro de ejecución.
- **3 fases y 6 sprints** (30 tareas, 5 por sprint):

| Fase | Sprint | Fechas | Tareas |
|---|---|---|---|
| 1 · Levantamiento y estructura del negocio | S1 Contexto y objetivos | 06/08–28/08/2026 | 1–5 |
| | S2 Requisitos y reglas | 29/08–20/09 | 6–10 |
| 2 · Base de datos demo y dashboard | S3 Base de datos | 21/09–08/10 | 11–15 |
| | S4 Dashboard en modo demo | 09/10–25/10 | 16–20 |
| 3 · Integración, seguridad y cierre | S5 API, conexión y acceso | 26/10–12/11 | 21–25 |
| | S6 Pruebas, documentación y aceptación | 13/11–30/11 | 26–30 |

- **Entregable (hasta el 30/11/2026):** aceptación del dashboard, conexión frontend → API → base de datos y visualización por fechas, con la base demo `VERTEX_DEMO` (654.470 registros del CERO-010) y acceso por roles.
- **Evolución futura (sin tareas ni fechas en el tablero):** Etapa A, prototipo y piloto físico en el CERO-010 de la Línea 6; Etapa B, expansión (demás equipos, consumo por lote, SAP/MPR). Fuera del semestre: captura física, despliegue en la Línea 6, consumo por lote, SAP/MPR, Directorio Activo y respaldos.
- **Tablero** ([Planificación VERTEX](https://github.com/orgs/VERTEXORG1/projects/2)), reorganizado el 31/10/2026:
  - un issue por tarea, con el título "T<n> – <nombre>"; el asignado es el responsable principal y el apoyo va por nombre en el cuerpo;
  - milestone por sprint ("S1 – …" a "S6 – …"), etiqueta "Fase 1" a "Fase 3", iteraciones S1–S6 y campos Fase, Inicio y Fin con las fechas de plan;
  - estados Todo / In progress / Done (no hay "Pendiente"); al 31/10, 1–20 cerradas según el plan, 21–25 en progreso y 26–30 por hacer;
  - las notas de cierre citan solo commits o archivos reales; si no hay evidencia, "fecha real: [PENDIENTE]". Nunca se añaden coautorías sin confirmación;
  - la etiqueta "Evolución futura" marca #3 (caja de instrumentación, cerrado) y #6 (despliegue en la Línea 6, abierto, sin milestone ni fechas);
  - la correspondencia tarea ↔ issue, el reparto y la matriz están en `docs/EQUIPO.md`.

## Entregable de pruebas (`docs/entregables_pruebas/`, ejecutado el 11/11/2026)
- Siete carpetas (la 7 es el informe de pruebas, `7_Informe_de_pruebas/`, en git desde el 18/11/2026) con la organización de las plantillas de la docente (copias de PLASEA, que no se modifica):
  - 1, pruebas unitarias;
  - 2, aceptación;
  - 3, fichas funcionales;
  - 4, Lighthouse;
  - 5, matriz de criterios;
  - 6, guía de ejecución.
  
  Cada carpeta de capturas lleva su `LEEME.md`. Lista y decisiones: `00_Lista_de_pruebas_aprobada.md`.
- Solo lo ejecutado, sin pendientes ni defectos:
  - 31 PU (106 escenarios, todos PASS);
  - 20 CP (todos A);
  - 4 LH (todos A);
  - 7 CA (dictamen APROBADO, 100 %).
- **Numeración única documento ↔ evidencia**:
  - CB-001…CB-106 y CN-001…CN-097: unitarias, caja blanca y caja negra;
  - CN-098…CN-130: aceptación;
  - CP-RFnn-Xnn: nombre de las capturas funcionales;
  - LH-01…LH-04;
  - CA-01…CA-07.
- Fuera de alcance:
  - RF-09 y RF-10 (usuarios, contraseñas, roles y auditoría): potestad de TI; solo se usa la cuenta demo;
  - RF-05, RF-07, RF-11 y RF-12: sin implementación en el semestre.
- Docente: Prof. Jover Alonso; formato: Prof. Nataly Duque Páez. "Ejecutó" = integrante asignado, nunca Claude.
- Herramientas y generadores, fuera del repo, en `Desktop\VisorVERTEX`:
  - trazador, `puppeteer-core` y `lighthouse`;
  - `trazador\empaquetar.py` numera y copia la evidencia;
  - `trazador\generar_docs.py` arma los .docx.
- La base de pruebas `VERTEX_PRUEBAS` (copia de `VERTEX_DEMO`) y su `.bak` se borraron al terminar.
- Lighthouse dejó tres observaciones que no cambian el estado A:
  - contraste de grises pequeños (#757575 sobre #F5F5F5, #90A4AE sobre blanco);
  - botones del árbol de 16–22 px en escritorio;
  - SEO 83: sin meta description, y `/robots.txt` devuelve `index.html`.

## Entrega final (`docs/entrega_final/`, 30/11/2026)
- Plantillas de la docente (zip "Material propuesto entrega final"): guía de proyecto de aula, diapositivas (10), póster A1, DERS (IEEE 830) y rúbrica. Rellenadas el 17–18/11/2026 y aprobadas por el usuario el 18/11/2026.
- Archivos: `Guia_Proyecto_Aula_VERTEX.docx`, `Diapositivas_Sustentacion_VERTEX.pptx`, `Poster_VERTEX.pptx` y `DERS_VERTEX_actualizado.docx` (el original `docs/DERS_VERTEX.docx` no se tocó), cada uno con su PDF, y `Matriz_Rubrica_Evidencias.md`. Paquete para la docente: `docs/VERTEX_Entrega_Final.zip` (carpetas 1–5; los `.zip` no se versionan).
- Título único: "VERTEX: monitoreo de horas y estados de los motores de los equipos CERO". Metodología: enfoque ágil iterativo e incremental (Larman y Basili, 2003), 3 fases y 6 sprints. 4 objetivos específicos.
- Normas: impersonal, sin pendientes, trabajo futuro (Etapa A/B) en futuro, lo tomado de internet en negrilla, APA 7 al final, sin estilos "Título N" en Word. **Nada del hardware del prototipo** (componentes, batería, presupuesto) en los entregables; solo "en la Etapa A se instalará un dispositivo de captura que enviará lecturas reales a `VERTEX_REAL`".
- Generadores y material de trabajo en `.trabajo/` (excluido en `.git/info/exclude`, no se versiona): `gen/guia.py`, `diapositivas.py`, `poster.py`, `ders.py` y `ders_diagramas.py` (python-docx / python-pptx; ejecutar con `python -P -E`), `ESTADO.md` y `datos.md`.
