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

## Archivos tocados
- (ninguno todavía)
