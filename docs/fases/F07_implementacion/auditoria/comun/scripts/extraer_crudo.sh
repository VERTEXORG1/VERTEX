#!/bin/bash
# Extrae (solo SELECT) el paquete crudo aplanado: una fila por ventana x toma, una caja a la vez, MAXDOP 1.
# Uso: extraer_crudo.sh <carpeta_salida>   con CAJA_MIN CAJA_MAX EXT_A EXT_B   (o JOBS="caja|desde|hasta caja|desde|hasta ...")
unset SQLCMDUSER SQLCMDPASSWORD
OUT="$1"; mkdir -p "$OUT"
H="paquete_id|caja_num|num_registros|paq_recibido|instante|rssi_prom|rssi_min|canal|reconex|seg_sin_red|cola|latencia|t_nodo|v_alim|piezas|obs_ms|uptime|toma_num|sonda_rom|seg_marcha|arranques|muestras|estado_bits|falla_bits|frec_ref|frec_prom|frec_min|frec_max|corr_prom|corr_min|corr_max|pot_prom|energia_wh|temp_prom|temp_max|calidad|falla_cod|alarma_cod|kwh_cont|horas_oper"
if [ -z "$JOBS" ]; then JOBS=""; for c in $(seq $CAJA_MIN $CAJA_MAX); do JOBS="$JOBS $c|$EXT_A|$EXT_B"; done; fi
for J in $JOBS; do
 c=${J%%|*}; r=${J#*|}; A=${r%%|*}; B=${r#*|}
 PA=$(date -u -d "$A 1 day ago" +%Y-%m-%dT%H:%M:%S)
 echo "$H" > "$OUT/crudo_$c.psv"
 sqlcmd -E -C -d VERTEX_V2 -h -1 -W -s"|" -Q "set nocount on;
select p.paquete_id,p.caja_num,p.num_registros,convert(varchar(19),p.recibido_en,126),convert(varchar(19),w.instante,126),
 w.rssi_prom,w.rssi_min,w.canal,w.reconex,w.seg_sin_red,w.cola,w.lat,w.tnodo,w.valim,w.piezas,w.obs,w.uptime,
 t.toma_num,t.sonda_rom,t.seg_marcha,t.arranques,t.muestras,t.estado_bits,t.falla_bits,t.frec_ref,t.frec_prom,t.frec_min,t.frec_max,t.corr_prom,t.corr_min,t.corr_max,t.pot_prom,t.energia_wh,t.temp_prom,t.temp_max,t.calidad,t.falla_cod,t.alarma_cod,t.kwh_cont,t.horas_oper
from v2.Paquetes p
cross apply openjson(cast(decompress(p.contenido_comprimido) as nvarchar(max))) with (
 instante datetime2 '\$.instante', rssi_prom int '\$.nodo.rssi_prom_dbm', rssi_min int '\$.nodo.rssi_min_dbm', canal int '\$.nodo.canal',
 reconex int '\$.nodo.reconexiones', seg_sin_red int '\$.nodo.seg_sin_red', cola int '\$.nodo.cola', lat int '\$.nodo.latencia_ms',
 tnodo int '\$.nodo.t_nodo_c', valim int '\$.nodo.v_alim_mv', piezas bigint '\$.nodo.piezas', obs bigint '\$.nodo.obs_suma_ms', uptime bigint '\$.nodo.uptime_s',
 tomas nvarchar(max) '\$.tomas' as json) w
outer apply openjson(w.tomas) with (toma_num int '\$.toma_num', sonda_rom varchar(20) '\$.sonda_rom', seg_marcha int '\$.seg_marcha', arranques int '\$.arranques', muestras int '\$.muestras',
 estado_bits int '\$.estado_bits', falla_bits int '\$.falla_bits', frec_ref int '\$.frec_ref_chz', frec_prom int '\$.frec_prom_chz', frec_min int '\$.frec_min_chz', frec_max int '\$.frec_max_chz',
 corr_prom int '\$.corr_prom_ca', corr_min int '\$.corr_min_ca', corr_max int '\$.corr_max_ca', pot_prom int '\$.pot_prom_w', energia_wh int '\$.energia_wh',
 temp_prom int '\$.temp_motor_prom_dc', temp_max int '\$.temp_motor_max_dc', calidad int '\$.calidad', falla_cod int '\$.falla_codigo', alarma_cod int '\$.alarma_codigo',
 kwh_cont bigint '\$.kwh_contador_dkwh', horas_oper bigint '\$.horas_oper_contador') t
where p.caja_num=$c and json_value(cast(decompress(p.contenido_comprimido) as nvarchar(max)),'\$[0].instante') between '$PA' and '$B'
  and w.instante >= '$A' and w.instante < '$B'
OPTION (MAXDOP 1)" >> "$OUT/crudo_$c.psv"
 echo "caja $c $(wc -l < "$OUT/crudo_$c.psv")"
done
