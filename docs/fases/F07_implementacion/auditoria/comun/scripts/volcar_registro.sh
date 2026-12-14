#!/bin/bash
# Vuelca (solo SELECT) tablas de registro y lecturas a .psv. Uso: volcar_registro.sh <carpeta_salida>
# Variables: S CAJA_MIN CAJA_MAX EXT_A EXT_B (opcionales: CAJA_F SIS_F INV_F LEC_T para casos no contiguos)
unset SQLCMDUSER SQLCMDPASSWORD
OUT="$1"; mkdir -p "$OUT"
S=${S:-$SISTEMA_ID}; CAJA_F=${CAJA_F:-"between $CAJA_MIN and $CAJA_MAX"}; SIS_F=${SIS_F:-"= $S"}
INV="select inversor_num from v2.Inversores where caja_num $CAJA_F"; INV_F=${INV_F:-"in ($INV)"}
LEC_T=${LEC_T:-"instante>='$EXT_A' and instante<'$EXT_B'"}
dd(){ date -u -d "$1 $2" +%Y-%m-%dT%H:%M:%S; }
A1=$(dd "$EXT_A" "1 day ago"); A5=$(dd "$EXT_A" "5 day ago"); A10=$(dd "$EXT_A" "10 day ago"); B1=$(dd "$EXT_B" "1 day"); B2=$(dd "$EXT_B" "2 day"); B8=$(dd "$EXT_B" "8 day")
dump(){ sqlcmd -E -C -d VERTEX_V2 -W -s"|" -Q "set nocount on; $2" 2>&1 | sed '2d' > "$OUT/$1.psv"; echo "$1 $(wc -l < "$OUT/$1.psv")"; }
R="replace(replace(replace(cast(%s as nvarchar(400)),'|','/'),char(13),' '),char(10),' ')"
r(){ printf "$R" "$1"; }
dump Inversores "select inversor_num,caja_num,posicion_en_caja,direccion_modbus,kw,corriente_nominal_ca,corriente_programada_ca from v2.Inversores where caja_num $CAJA_F"
dump MapaToma "select codigo,num_nuevo from v2.MapaLlaves where entidad='Toma'"
dump Sondas "select sonda_id,convert(varchar(20),cast(huella_64 as binary(8)),2) hx,$(r alias) alias,estado from v2.Sondas"
dump Motores "select motor_id,codigo,$(r nombre) nombre,funcion_motor_id,potencia_kw,corriente_nominal_a,rpm_nominal from v2.Motores"
dump Equipos "select equipo_num,codigo,$(r nombre) nombre,tipo_equipo_num,sistema_id,tramo_id,activo from v2.Equipos"
dump Asignaciones "select asignacion_num,equipo_num,motor_id,sonda_id,objeto,cual,rol,desde,hasta,sistema_id from v2.AsignacionesEquipo"
dump Movimientos "select movimiento_num,equipo_num,inversor_num,ubicacion_id,rol,desde,hasta,fuente,motor_id from v2.MovimientosEquipo"
dump LecInv "select instante,inversor_num,sonda_id,equipo_num,seg_marcha,arranques,energia_wh,frec_prom_chz,frec_min_chz,frec_max_chz,corr_prom_ca,corr_max_ca,temp_motor_max_dc,estado_bits,falla_codigo,alarma_codigo,calidad,origen from v2.LecturasInversor5min where $LEC_T and inversor_num $INV_F"
dump LecNodo "select instante,caja_num,rssi_prom_dbm,rssi_min_dbm,reconexiones,seg_sin_red,causa_reinicio,piezas,obs_suma_ms,uptime_s,origen from v2.LecturasNodo5min where $LEC_T and caja_num $CAJA_F"
dump Lotes "select l.lote_id,l.codigo,l.estado,l.producto_id,l.formato_id,l.inicio_real,l.fin_real,l.inicio_vigente,l.fin_vigente,l.sistema_id from v2.ProduccionLotes l where l.sistema_id $SIS_F and l.inicio_real<'$B2' and (l.fin_real>='$A5' or l.fin_real is null)"
dump Corridas "select c.lote_id,c.tramo_id,c.numero,c.area_m2,c.inicio_real,c.fin_real,c.piezas_prom,c.m2_prom,c.horas,c.kwh,c.perdida from v2.CorridasLote c join v2.ProduccionLotes l on l.lote_id=c.lote_id where l.sistema_id $SIS_F and l.inicio_real<'$B2' and (l.fin_real>='$A5' or l.fin_real is null)"
dump Productos "select producto_id,nombre from v2.ProduccionProductos"
dump Formatos "select formato_id,ancho_cm,largo_cm,area_m2 from v2.ProduccionFormatos"
dump Paros "select paro_id,alcance,sistema_id,caja_num,tramo_id,inversor_num,equipo_num,inicio,fin,conectado,rol_cero,detiene_sistema,estado,causa_sugerida_id,causa_id,desenlace_defecto,intervencion_num,cambio_num,origen,$(r nota) nota from v2.Paros where inicio<'$B2' and (fin is null or fin>='$A1') and (sistema_id $SIS_F or caja_num $CAJA_F or inversor_num $INV_F)"
dump Causas "select causa_id,codigo,$(r nombre) nombre,grupo,planificado,es_falla from v2.CausasParo"
dump Eventos "select evento_id,tipo,inversor_num,equipo_num,instante,fin,valor_antes,valor_despues,codigo_falla_id,origen_frecuencia,origen from v2.Eventos where instante>='$A1' and instante<'$B1' and inversor_num $INV_F"
dump EventosRed "select evento_red_id,tipo,alcance,clase,sistema_id,caja_num,inversor_num,inicio,fin,duracion_min,cajas_afectadas,inversores_en_marcha,inversores_afectados,causa_reinicio,causa,reconexiones,rssi_min_dbm,origen_deteccion from v2.EventosRed"
dump Cambios "select cambio_num,equipo_num,inversor_num,inversor2_num,caja_num,tipo,detectado_en,ultima_lectura,prioridad,estado,motivo,$(r nota) nota,desde,hasta,ventanas,resuelto_en,modo_detectado from v2.CambiosEstado where (caja_num $CAJA_F or inversor_num $INV_F or inversor2_num $INV_F) and detectado_en>='$A10' and detectado_en<'$B8'"
dump Interv "select intervencion_num,equipo_num,motor_id,tipo_mantenimiento,subtipo,clase,estado,origen,prioridad,fecha_inicio,fecha_fin,retirado_en,regreso_en,trabajo_min,espera_repuesto_min,causa_id,paro_id,reinicia_ciclo,es_retroactivo,$(r motivo) motivo,$(r acciones) acciones from v2.Intervenciones where coalesce(fecha_inicio,retirado_en) <'$B2' and coalesce(fecha_fin,regreso_en,fecha_inicio)>='$A5'"
dump IntRep "select ir.intervencion_num,ir.repuesto_id,ir.cantidad_usada,ir.cantidad_programada from v2.IntervencionRepuestos ir"
dump Costos "select * from v2.CostosUnitarios"
dump Precios "select precio_id,planta_num,producto_id,formato_id,calidad_catalogo_id,desde,hasta,cop_m2,es_estimado from v2.PreciosProducto"
dump Medidor "select medidor_codigo,alcance,sistema_id,desde,hasta,kwh,fuente from v2.LecturasMedidorEnergia where sistema_id $SIS_F"
dump Cajas "select caja_num,codigo,posicion,sensor_piezas,intervalo_envio_min,sistema_id from v2.Cajas where sistema_id $SIS_F"
