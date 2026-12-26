# VERTEX · estudio de las 68 tablas de VERTEX_V2 (local, 26/12/2026, solo lectura)
Detalle por tabla: `estudio_base.md` (misma carpeta). Aqui: lado backend, tiempos y decision.
Tiempos = SQL en local (no incluyen red ni navegador). No medido en el servidor.

## Tablas: 68 -> 66
| Decision | Tabla | Nota |
|---|---|---|
| Quitar | sistema.EquivalenciasLlaves (3 MB) | Solo la lee red.recibir_lote_ventanas_5min. Dispositivo: 60/60 codigos = 'NODO-'+mac, que ya es la alternativa del procedimiento. Toma: 240 filas toma_num -> inversor_num; firmware y backend no envian toma_num. |
| Unir | sistema.TareasProgramadas -> seguridad.Auditoria (0,2 MB) | La escriben compilar_mes y ejecutar_purga; ningun lector. |
| Limpiar | red.PaquetesRecibidos (342 MB) | Purga a 14 dias, conservando el ultimo paquete de cada caja (lecturasPrueba.ts lee MAX(recibido_en)) + REBUILD. |
| Dejar de alimentar | planta.BloquesEstado clase R (~35 MB) | Ninguna pantalla la lee; sale con la purga de cada mes. T se conserva. |
| Dejar | 64 tablas restantes | Todas con uso, salvo las notas de abajo. |
- mantenimiento.PersonalIntervencion: nadie la escribe (la lee la grafica de horas-hombre). RepuestosIntervencion: su procedimiento no lo llama el backend.
- Sin llamador en backend: vistas planta.ResumenMensualEquipo y bandeja.Bandeja; procedimientos bandeja.registrar_paro y mantenimiento.guardar_repuestos_intervencion.

## Tiempos (ms) y variantes probadas (mismas filas y valores)
| Consulta | Hoy | Variante | Cambio |
|---|---|---|---|
| Grafica planta, 12 dias, por dia (corr, pot) | 10.984 | 252 | R__graficas.obtener_series_grafica: agregar directo, sin copiar cada lectura a @li |
| Grafica L2, noviembre | 3.408 | 83 | igual |
| Grafica L2, 12 dias dic | 655-1.700 | 100 | igual |
| Ficha, jul-dic (4 consultas) | ~2.200 | ~1.150 | leer una vez por IX_LectInv5_equipo a #temp (ficha.repository.ts) |
| Ficha, noviembre | ~620 | ~300 | igual |
| Bandeja, jul-dic (2 consultas principales) | ~1.830 | ~870 | lotes, corridas y precios a #temp (bandeja.repository.ts) |
| Auditoria, primera vez | 2.349 (luego 140) | sin probar | paginar antes de abrir el JSON |
Resto de pantallas de un mes: 35-420 ms repetidas; primera apertura hasta ~1.060 (Energia).
La prueba de graficas cubre corr y pot por dia. Al hacerlo: probar las 17 variables, hora y 5 min, y los ambitos C, K, T.
