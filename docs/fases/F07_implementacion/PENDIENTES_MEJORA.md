# F07 · Pendientes de mejora (se atienden al final, uno por uno, con el usuario)

Decisión del usuario (10/12/2026): seguir avanzando y dejar las mejoras para el final. Cada punto nuevo se agrega aquí;
al terminar el avance se toman uno por uno.

| # | Fecha | Dónde | Qué mejorar | Origen |
|---|---|---|---|---|
| 1 | 10/12 | Administración › Tablas (editor de la tanda 2c, `c3/admin/EditorTabla.tsx`) | No es amigable y no se entiende qué hace cada cosa: rediseñar con el usuario (qué hacen Agregar / Editar / Guardar, ayudas, nombres en lugar de códigos, confirmación de lo guardado). Es un solo componente: arreglarlo una vez mejora todas las tablas. | Usuario, tras probar 2c-1 |
| 2 | 10/12 | Registros | No existe área «Tablas» (áreas SEG/PLA/AJU/PRO/MAN). Las acciones de Energía caen en AJU (V028:348–353), PARAMETRO_GUARDAR en PLA. Decidir si se crea el área o se deja. | Revisión 2c-1 |
| 3 | 10/12 | `sp_vx_precio_repuesto_guardar` | Audita `entidad_id` = «PreciosRepuesto» en lugar del id de la fila. | Prueba real 2c-1 |
| 4 | 10/12 | VERTEX_PRUEBA · PreciosRepuesto | Fila de prueba `precio_id` 2 (repuesto 10, junio 2026, 1 COP, fuente «base»): decidir si se deja. | Prueba real 2c-1 |
| 5 | 10/12 | MedidoresEnergia | El boceto muestra Nombre, Multiplicador y Fuente; la tabla y su SP no los tienen. Decidir si se agregan. | Revisión 2c-1 |
| 6 | 10/12 | `~/.vertex/pruebas/token.js` | Firma el token de `admin.demo`, que no existe en VERTEX_PRUEBA (los SP responden 403). | Prueba real 2c-1 |
| 7 | 10/12 | `consola/planta.test.tsx` | «Esc cierra solo el diálogo de encima» falla a veces con la suite completa (por tiempo); aislada pasa. | Revisión 2c-1 |
| 8 | 10/12 | Tablas › listas de tramo | El valor es solo el código («T01», repetido en las 6 líneas); se distingue por la etiqueta «L1 · T01». Son 120 opciones: filtrar por la línea elegida. | Revisión 2c-2 |
| 9 | 10/12 | Tablas › UbicacionesActivo | «desde» llega como medianoche UTC, no como día de Colombia (UTC−5). | Revisión 2c-2 |
| 10 | 10/12 | Tablas › Tomas | Sin editor: no hay SP por toma (tramo o activa de una toma). Necesita `sp_vx_toma_guardar` (agente 09). | Revisión 2c-2 |
| 11 | 11/12 | Tablas › lista de sectores | 60 tablas en 8 sectores: difícil de navegar. Añadir un filtro (cuadro de búsqueda por nombre o descripción de la tabla, que abra los sectores con coincidencias). | Pedido del usuario 11/12 |
| 12 | 11/12 | (HECHO 11/12, V045) `sp_vx_sonda_registrar` | No recibe @motivo: el alta de una sonda se audita sin motivo. Añadir @motivo (agente 09, «sí» aparte). | Revisión 2c-5 |
| 13 | 11/12 | (HECHO 11/12, V045) Tablas › Sondas | No hay SP para editar el alias de una sonda (solo registrar y dar de baja). Crear `sp_vx_sonda_guardar` o ampliar el registro (agente 09). | Revisión 2c-5 |
| 14 | 11/12 | (HECHO 11/12, V045) `sp_vx_umbral_inversor_guardar` | Recibe el actor en @usuario_id y no en @actor_id como los demás SP de edición. Unificar el nombre (agente 09) y quitar `actorParam` del backend. | Revisión 2c-5 |
| 15 | 11/12 | (HECHO 11/12, V045) Tablas › listas de variables | Muestran solo el código: revisar si Variables tiene un nombre legible para la etiqueta. | Revisión 2c-5 |
| 16 | 11/12 | (HECHO 11/12, commit 96a345f) SP sin @motivo: personal_guardar, repuesto_guardar, plan_mantenimiento_guardar, causa_paro_guardar | Se auditan sin motivo (el backend lo pide y no viaja, `sinMotivo`). Añadir @motivo (agente 09, «sí» aparte) y quitar `sinMotivo`. | Revisión 2c-6 |
| 17 | 11/12 | (HECHO 11/12, commit 96a345f) Tablas › PlanesMantenimiento | «vigente_hasta» aparece en Agregar aunque el POST lo descarta: ocultarlo en la fila nueva (frontend). | Revisión 2c-6 |
| 18 | 11/12 | (HECHO 11/12, commit 96a345f) Tablas › editar con un rol sin permiso | La pantalla deja intentar el guardado (p. ej. Sondas › alias con director.produccion1: 7 DENEGADO en Auditoria). Mostrar Agregar/Editar solo a ADMINISTRADOR. | Revisión pruebas 11/12 |
| 19 | 11/12 | (HECHO 11/12, commit 96a345f) Tablas › Usuarios | No hay SP para editar un usuario (nombre, correo, rol, activo): queda en solo lectura en Tablas; el alta sigue en Administración › Usuarios. Crear `sp_vx_usuario_guardar` (agente 09, «sí» aparte) y darle editor. | Revisión 2c-7 |
| 20 | 11/12 | (HECHO 11/12, commit 96a345f) Tablas › ProduccionProductos y ProduccionFormatos | No hay SP para guardarlos: quedan en solo lectura (un formato nace al guardar una capacidad o al pegar el programa). Crear `sp_vx_producto_guardar` y `sp_vx_formato_guardar` (agente 09, «sí» aparte). | Revisión 2c-8 |
| 21 | 11/12 | (HECHO 11/12, commit 96a345f) `sp_vx_capacidad_linea_formato_guardar` | Sin @motivo: se audita sin motivo (`sinMotivo`). Añadir @motivo (agente 09) como la mejora 16. | Revisión 2c-8 |
| 22 | 11/12 | (HECHO 11/12, commit 45880f7) Tablas › ProduccionProductos | No hay baja de productos: la tabla no tiene columna `activo`, así que un producto que ya no se fabrica sigue en la lista (no se borra por el historial de lotes). Migración con `activo BIT DEFAULT 1`, ajuste de `sp_vx_producto_guardar` y filtro en las listas de selección: el producto desactivado no se ofrece en altas nuevas, pero nunca se borra y sigue visible en lotes e historial (agentes 09, 08 y 07). | Revisión mejoras 16–21 |
| 23 | 11/12 | (HECHO 11/12, commit 45880f7) Administración › Usuarios | El único acceso a la gestión de usuarios (crear, restablecer clave) es el botón «Crear usuario» (`modules/c3/admin/Usuarios.tsx`), que no dice que también restablece. Botón «Gestionar usuarios» (crear y restablecer) visible arriba de la lista (agente 07). | Prueba del usuario 11/12 |
| 24 | 11/12 | Generador de minado › relevo de CERO por falla | El relevo no cierra el paro de falla del CERO que sale (3 PARO_SIN_FIN en julio: 044, 015, 026) ni la asignación de sonda (`AsignacionSondaCero.hasta`). Cerrar ambos al minuto del relevo en las etapas 40/50 del generador antes de minar agosto. | Verificador L3/L5/L6 jul |
| 25 | 11/12 | Bandeja › alerta del 30 % | La ADVERTENCIA ALTA sale igual por umbral (65 °C / 2,40 A) que por cruzar `PORCENTAJE_EVENTO`; los CEROS leves también la tienen. Distinguir «superó el 30 %» de «marca suelta» en la Bandeja. | Verificador L3/L5/L6 jul |
| 26 | 11/12 | Lotes › inicio real | El inicio real del lote queda 5 min después del programado (01/07 13:05 vs 13:00), igual en L2: sale del instante de la primera ventana de 5 min. Aceptado como convención; revisar si el usuario lo quiere exacto. `inicio_vigente`/`fin_vigente` quedan NULL. | Verificador L3/L5/L6 jul |
| 27 | 11/12 | Medidor de planta y capacidad L5 30×60 | El medidor de planta de julio solo refleja L2; la capacidad de L5 30×60 se conservó en 20 pz/min (el SP rechaza otra vigente el 01/07; la calculada era 42,44), así que el fin tentativo del lote de L5 queda largo. Corregir desde Administración › Tablas. | Minado L3/L5/L6 jul |
| 28 | 11/12 | Cálculo de estados › regla del 30 % al inicio del ciclo | `sp_vx_estados_recalcular` dispara `evento_desde` con muy pocas ventanas (una marca en la 1.ª hora ya supera el 30 %: MT-022/029, corregido en el dato con `minado_tramos/80_correccion_inicio.sql`). Plantear un mínimo de ventanas antes de aplicar la regla (cambio de procedimiento, aparte). | Verificador de tramos 11/12 |
| 29 | 12/12 | Minado mensual › CEROS en marcha por lote | En varios lotes queda en marcha 1 CERO sencillo de más que los puestos del producto (p. ej. Itria 6 en vez de 5): el cambio de lote no apaga el sobrante. Corregir en `minado_mensual/15_relevos.sql` y re-minar si se quiere exacto. |
| 30 | 12/12 | Verificador mensual | Ajustar `verificar_minado_mes.sql` a lo aceptado: CEROS giran en paros de línea, STANDBY abierto legítimo, cruce y correctivo en meses distintos. |
| 31 | 13/12 | Cálculo de estados › tramos T al recalcular | Al recalcular con @completo=1 cambia el número de tramos T (equipo 154: 35 → 1; 155: 43 → 59), igual en el viejo y en v2: la clasificación de tramos no es estable entre el cálculo incremental y el completo. Revisar la regla. | Verificador v2 13/12 |
| 32 | 13/12 | cambios_estado_listar v2 | Con @limite=5 la vieja devuelve 96 líneas y la v2 160 (probable historial con LECT_SIN_IDENT y EventosRed); confirmar al pasar el backend el día 4. | Verificador v2 13/12 |

## Día 5 frontend v2 (13/12/2026, 32.ª) — decidir al final
- Usuarios: «+ Agregar» visible pero POST responde 405 (¿ocultar?).
- Faltan en base `sp_vx_rol_guardar_v2`, `sp_vx_usuario_guardar_v2`, `sp_vx_producto_guardar_v2` (formularios Roles/Usuarios/Productos fallan).
- Red: plano «receptor de banco» siempre vacío (v2 devuelve `receptores = []`); títulos de `redSvg.ts` nombran tablas viejas.
- Consola: «Dirección Modbus» con valor por defecto 1 al crear inversor (¿sin valor inicial?); pestaña «Interrupciones» en Cambios de estado (tipo listo, sin UI); `POST …/inversor` puede dar 400 `MOTOR_REQUERIDO` (backend aún no recibe `motor_codigo`).
- Equipos: `sistema` se muestra «Línea n» si es numérico; confirmar formato real del código.
