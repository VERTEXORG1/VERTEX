# Grupo 1 · bandeja, energia, graficas (revisión de nombres, 17/12/2026, sin aplicar)

Esquema = el del módulo salvo que la última columna proponga otro. «igual» = el nombre actual sin prefijo/sufijo técnico ya dice lo que hace.

| Tipo | Nombre actual | Qué hace (una línea) | Nombre propuesto o «igual» | Razón del cambio |
|---|---|---|---|---|
| procedimiento | `dbo.sp_vx_cambio_estado_clasificar_v2` | El administrador elige el motivo (retirado, sonda dañada, mantenimiento…) de un aviso de la Bandeja. | igual (`bandeja.clasificar_cambio_estado`) | |
| procedimiento | `dbo.sp_vx_evento_inversor_clasificar_v2` | Anota el motivo del operario y el origen de un evento de cambio de frecuencia. | igual (`bandeja.clasificar_evento_inversor`) | |
| procedimiento | `dbo.sp_vx_paro_clasificar_v2` | Confirma o descarta un paro propuesto. | igual (`bandeja.clasificar_paro`) | |
| procedimiento | `dbo.sp_vx_cambios_estado_detectar_v2` | Revisa cada CERO por su sonda y crea/cierra avisos (sin datos, sonda, reemplazo). | igual (`bandeja.detectar_cambios_estado`) | |
| procedimiento | `dbo.sp_vx_caso_gestionar_v2` | Gestiona un caso de la Bandeja: anotar causa, descartar, pedir revisión o asignar CERO. | igual (`bandeja.gestionar_caso`) | |
| procedimiento | `dbo.sp_vx_causa_paro_guardar_v2` | Crea o edita una causa del catálogo de causas de paro. | igual (`bandeja.guardar_causa_paro`) | |
| procedimiento | `dbo.sp_vx_cambios_estado_listar_v2` | Devuelve los cinco listados de la consola de la Bandeja (resumen, pendientes, historial, cortes, interrupciones). | `bandeja.listar_consola_bandeja` | «cambios_estado» no dice que es toda la consola de la Bandeja (también cortes e interrupciones). |
| procedimiento | `dbo.sp_vx_huerfanas_reatribuir_v2` | Cuando una sonda identifica el equipo de un inversor, pasa las ventanas huérfanas anteriores a ese equipo. | `bandeja.reatribuir_lecturas_huerfanas` | «huerfanas» solo es vago: ¿huérfanas de qué? |
| procedimiento | `dbo.sp_vx_paro_registrar_v2` | Registra a mano un paro que el sistema no propuso (y el minado). | igual (`bandeja.registrar_paro`) | |
| procedimiento | `dbo.sp_vx_interrupcion_resolver_v2` | Anota la causa de una interrupción de energía/red o bajón de tensión (queda resuelta). | igual (`bandeja.resolver_interrupcion`) | |
| procedimiento | `dbo.sp_vx_sesion_resolver_v2` | Resuelve una sesión de marcha: asociar a un CERO, descartar o asignar causa. | igual (`bandeja.resolver_sesion`) | |
| procedimiento | `dbo.sp_vx_interrupciones_revisar_v2` | Deriva de las lecturas de nodo/inversor las interrupciones de energía y red y los bajones de tensión (escribe EventosRed). | `red.detectar_interrupciones` | Pasa al módulo red (escribe `EventosRed`); «revisar» es vago, hace lo mismo que `detectar_cambios_estado`: detecta. |
| procedimiento | `dbo.sp_vx_paros_revisar_v2` | Cierra paros abiertos, propone paros de equipo/caja/planta y crea advertencias (sedimentación, recalentamiento, sobrecorriente, pico de voltaje). | `bandeja.detectar_paros_y_advertencias` | «revisar» no dice que crea paros y advertencias. |
| procedimiento | `dbo.sp_vx_sesiones_revisar_v2` | Abre, actualiza, cierra y asigna las sesiones de marcha desde las lecturas de inversor. | `bandeja.actualizar_sesiones_marcha` | «revisar» no dice que escribe `SesionesMarcha`. |
| vista | `dbo.vw_AlarmaLecturasSinIdentificar_v2` | Alarma de baliza/sirena: una fila por caja e inversor con avisos de lecturas sin identificar. | igual (`bandeja.AlarmaLecturasSinIdentificar`) | |
| vista | `dbo.vw_Bandeja_v2` | Una fila por caso de la Bandeja (avisos, paros, eventos de red, sesiones). | igual (`bandeja.Bandeja`) | |
| vista | `dbo.vw_LotesFranjaRoja_v2` | Lotes en proceso que pasaron su fin vigente sin cierre. | igual (`bandeja.LotesFranjaRoja`) | |
| tabla | `v2.CambiosEstado` | Avisos de la Bandeja (sin datos, sonda, reemplazo, advertencia, lecturas sin identificar, control resumen). | igual (`bandeja.CambiosEstado`) | |
| tabla | `v2.CasosGestion` | Gestión (causa, nota, estado) de cada caso de la Bandeja. | igual (`bandeja.CasosGestion`) | |
| tabla | `v2.CausasParo` | Catálogo de causas de paro. | igual (`bandeja.CausasParo`) | |
| tabla | `v2.Eventos` | Eventos del inversor (arranque, sobrecarga, postura, cambio de frecuencia). | `bandeja.EventosInversor` | «Eventos» solo es vago; todos son del inversor. |
| tabla | `v2.Paros` | Paros de equipo, inversor, caja, tramo, sistema o planta. | igual (`bandeja.Paros`) | |
| tabla | `v2.SesionesMarcha` | Sesiones continuas de marcha de un inversor/CERO. | igual (`bandeja.SesionesMarcha`) | |
| función | `dbo.fn_vx_energia_linea_v2` | Energía (kWh), segundos de marcha, arranques y ventanas de cada equipo con inversor de un sistema en un rango. | `energia.energia_equipos_sistema` | «linea» a secas es vago; dice qué devuelve y de qué. |
| procedimiento | `dbo.sp_vx_costo_unitario_guardar_v2` | Guarda un costo unitario con vigencia (cierra el abierto el día anterior). | igual (`energia.guardar_costo_unitario`) | |
| procedimiento | `dbo.sp_vx_medidor_guardar_v2` | Sin destino en v2: solo verifica al actor y responde error (el medidor ya no es tabla). | igual (`energia.guardar_medidor`) | Duda: sin función real, candidato a borrarse (ver informe). |
| procedimiento | `dbo.sp_vx_precio_producto_guardar_v2` | Guarda el precio de venta por m2 por producto, formato y calidad con vigencia. | igual (`produccion.guardar_precio_producto`) | Módulo: sigue a la tabla `PreciosProducto` si se mueve a produccion. |
| procedimiento | `dbo.sp_vx_tarifa_energia_guardar_v2` | Guarda la tarifa COP/kWh por planta y franja con vigencia. | `energia.guardar_tarifa_energia` | Se conserva «energia» en el nombre (la propuesta automática lo quitaba): sin él «tarifa» queda ambigua al buscar. |
| procedimiento | `dbo.sp_vx_costos_listar_v2` | Lista tarifas, precios de producto, costos unitarios, precios de repuesto y costo de oportunidad. | igual (`energia.listar_costos`) | |
| procedimiento | `dbo.sp_vx_medidor_lectura_registrar_v2` | Registra el consumo de un medidor en un periodo (reemplaza si repite el periodo). | `energia.registrar_lectura_medidor` | Orden natural en español: lectura de medidor. |
| procedimiento | `dbo.sp_vx_precios_producto_sembrar_v2` | Siembra precios PRIMERA y SEGUNDA por producto y formato sin precio vigente. | igual (`produccion.sembrar_precios_producto`) | Módulo: ver `PreciosProducto`. |
| vista | `dbo.CortesEnergia_v2` | Cortes de energía de planta (filas de EventosRed tipo ENERGIA clase planta). | `energia.CortesEnergiaPlanta` | Solo son cortes de planta, no de caja ni de sistema. |
| vista | `dbo.vw_CostoOportunidad_v2` | Paros que detienen un sistema × capacidad × área × precio = m2 y COP perdidos por mes. | igual (`energia.CostoOportunidad`) | Duda de módulo: podría ir en produccion. |
| vista | `dbo.vw_EnergiaProductoLinea_v2` | Por producto, formato, sistema y mes: lotes, kWh, horas de marcha, m2 y kWh/m2. | igual (`energia.EnergiaProductoLinea`) | |
| tabla | `v2.CostosUnitarios` | Costos unitarios y tarifas de energía con vigencia (dos formas: COSTO y TARIFA). | igual (`energia.CostosUnitarios`) | |
| tabla | `v2.LecturasMedidorEnergia` | Consumo (kWh) de cada medidor por periodo, con alcance (línea/área/planta). | igual (`energia.LecturasMedidorEnergia`) | |
| tabla | `v2.PreciosProducto` | Precio de venta por m2 por producto, formato y calidad, con vigencia. | `produccion.PreciosProducto` | Cambia de módulo: son datos del producto, no de energía (los usa también costos de oportunidad). |
| procedimiento | `dbo.sp_vx_graficas_bandas_v2` | Devuelve las bandas (lote, paro, corte) que se dibujan sobre una gráfica para un ámbito y rango. | `graficas.obtener_bandas_grafica` | «bandas» solo es vago y sin verbo. |
| procedimiento | `dbo.sp_vx_grafica_borrar_v2` | Borra una vista personal guardada de gráfica. | `graficas.borrar_vista_grafica` | Borra una vista personal, no una gráfica cualquiera. |
| procedimiento | `dbo.sp_vx_grafica_guardar_v2` | Guarda (inserta o reemplaza) la gráfica mensual SVG de una línea. | `graficas.guardar_grafica_mensual` | Distingue de las vistas personales. |
| procedimiento | `dbo.sp_vx_grafica_vista_guardar_v2` | Guarda una vista personal de gráfica (variables, ámbito, rango). | `graficas.guardar_vista_grafica` | Orden natural en español. |
| procedimiento | `dbo.sp_vx_graficas_listar_v2` | Lista las vistas personales guardadas del usuario. | `graficas.listar_vistas_grafica` | «listar» solo no dice qué; son vistas personales. |
| procedimiento | `dbo.sp_vx_graficas_objetos_v2` | Lista los objetos graficables (CEROS, cajas, líneas, tramos, plantas) y el mes de referencia. | `graficas.listar_objetos_grafica` | Falta el verbo. |
| procedimiento | `dbo.sp_vx_grafica_obtener_v2` | Devuelve la gráfica mensual (SVG descomprimido) de una línea. | `graficas.obtener_grafica_mensual` | Pareja de `guardar_grafica_mensual`. |
| procedimiento | `dbo.sp_vx_get_serie_variable_v2` | Serie temporal de una variable por motor o equipo (valor, calidad, procedencia), submuestreada. | `graficas.obtener_serie_variable` | `get_` está en inglés. |
| procedimiento | `dbo.sp_vx_graficas_series_v2` | Devuelve las series (t, variable, valor) de varias variables para un ámbito y objeto, agregadas a 5 min, hora o día. | `graficas.obtener_series_grafica` | Falta el verbo. |
| procedimiento | `dbo.sp_vx_tendencia_variable_v2` | Tendencia de una variable de un equipo por intervalos, solo con el motor encendido. | `graficas.obtener_tendencia_variable` | Falta el verbo. |
| vista | `dbo.vw_SerieCorriente_v2` | Serie de corriente del motor (CORRIENTE_MOTOR) con valor vigente. | igual (`graficas.SerieCorriente`) | |
