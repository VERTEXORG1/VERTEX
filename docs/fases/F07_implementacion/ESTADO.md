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

## Archivos tocados
- Este `ESTADO.md`; `boceto_C3/` (nuevo); F05 y F06 `ESTADO.md`, `diccionario_de_datos.md`, `migraciones_en_papel.md` y
  `charter_del_proyecto.md` (preguntas cerradas el 04/12).
