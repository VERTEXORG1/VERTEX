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
