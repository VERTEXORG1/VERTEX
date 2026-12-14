# Genera CUADRES.md desde los CSV y _metricas.json de una auditoria. Uso: VX_SC=<scratch> python cuadres.py <carpeta_salida>
import sys, os, json
import pandas as pd
D = sys.argv[1]; CFG = json.load(open(os.environ['VX_SC'] + '/cfg.json')); M = json.load(open(f'{D}/_metricas.json'))
rd = lambda n: pd.read_csv(f'{D}/{n}', sep=';', decimal=',', encoding='utf-8-sig')
CL, ER, CZ, HH, RR, CV = rd('cortes_linea.csv'), rd('equipos_por_corte.csv'), rd('cero_por_dia.csv'), rd('hechos.csv'), rd('red_por_caja.csv'), rd('cobertura_dia_caja.csv')
def n(x, d=1): return f'{x:,.{d}f}'.replace(',', 'X').replace('.', ',').replace('X', '.')
def st(d, tol=0.05): return '**Conforme**' if abs(d) <= tol else f'**NO CUADRA** (dif {n(d, 3)})'
mes = CL[CL.tipo == 'MES'].iloc[0]; lm = CL[CL.tipo == 'LOTE_EN_MES']; en = CL[CL.tipo.isin(['ENTRE_LOTES', 'ENTRE_LOTES_PARTE_EN_MES'])]
fi = M['crudo_vs_LecInv_filas']; di = M['crudo_vs_LecInv_dif']
d_cr = M['mes']['tot'] - M['mes_LecInv_kwh']['total']
d_tc = (CL.kwh_tramos + CL.kwh_ceros - CL.kwh_total).abs().max()
d_lot = lm.kwh_total.sum() + en.kwh_total.sum() - mes.kwh_total
em = ER[ER.tipo_corte == 'MES']; d_eq = em.kwh.sum() - mes.kwh_total
d_dia = CZ.kwh.sum() - mes.kwh_ceros
h_l = lm.horas_linea_marcha.sum() + en.horas_linea_marcha.sum(); dur_l = lm.duracion_h.sum() + en.duracion_h.sum()
nmt = em[em.tipo == 'MT'].equipo.nunique(); ON = max(pd.Timestamp(CFG['mes0']), pd.Timestamp(M['linea_encendida_desde_utc'])); dur_on = (pd.Timestamp(CFG['mes1']) - ON).total_seconds() / 3600
L = [f'# Cuadres L{CFG["linea"]}, {CFG["mes_nombre"]} {CFG["anio"]} (hora Colombia; mes = {CFG["mes0"].replace("T"," ")} a {CFG["mes1"].replace("T"," ")} UTC)',
 'Fuente: paquete crudo (`v2.Paquetes`), vigente = paquete mas reciente por caja, toma y dia. Scripts en `auditoria/comun/scripts/`. Cifras en kWh.', '',
 '| Cuadre | Resultado | Cifras |', '|---|---|---|',
 f'| Crudo = LecturasInversor5min | {st(d_cr)} | {n(fi["ambos"],0)} filas iguales, solo crudo {fi["solo_crudo"]}, solo LecInv {fi["solo_LecInv"]}; difs seg/energia/arranques/frec/corr/equipo/sonda = {"/".join(str(v) for v in di.values())}; mes {n(M["mes"]["tot"],3)} vs {n(M["mes_LecInv_kwh"]["total"],3)} |',
 f'| Tramos + CEROS = linea | {st(d_tc, 0.001)} | mes {n(mes.kwh_tramos)} + {n(mes.kwh_ceros)} = {n(mes.kwh_total)}; dif maxima en cualquier corte {n(d_tc,3)} |',
 f'| Lotes en el mes + entre lotes = mes | {st(d_lot)} | {n(lm.kwh_total.sum())} + {n(en.kwh_total.sum())} = {n(lm.kwh_total.sum()+en.kwh_total.sum())} vs {n(mes.kwh_total)} (tramos {n(lm.kwh_tramos.sum())}+{n(en.kwh_tramos.sum())}; CEROS {n(lm.kwh_ceros.sum())}+{n(en.kwh_ceros.sum())}) |',
 f'| Suma por equipo = linea | {st(d_eq)} | CEROS {n(em[em.tipo=="CERO"].kwh.sum())} + MT {n(em[em.tipo=="MT"].kwh.sum())} = {n(em.kwh.sum())} |',
 f'| Suma de dias = mes (CEROS) | {st(d_dia)} | {CZ.dia_col.nunique()} dias, {n(CZ.kwh.sum())} vs {n(mes.kwh_ceros)} |',
 f'| Horas | {st(h_l - mes.horas_linea_marcha, 0.01)} | marcha lotes+intervalos {n(h_l)} h vs mes {n(mes.horas_linea_marcha)} h; duracion lotes+intervalos {n(dur_l)} h vs mes {n(mes.duracion_h)} h; MT corregidas {n(mes.horas_MT_corregidas)} h = {nmt} MT x {n(dur_on)} h (linea encendida desde {M['linea_encendida_desde_utc'][5:16]} UTC) = {n(nmt*dur_on)} h (crudas por seg_marcha {n(mes.horas_MT_crudas_seg_marcha)} h) |']
md = pd.DataFrame(M['medidor_filas_septiembre']); mf = md[(~md.solape) & md.crudo_kwh.notna()] if len(md) else md
if len(mf): L.append(f'| Medidor {CFG["medidor"]} | {"**Conforme**" if abs(mf.medidor_kwh.sum()/mf.crudo_kwh.sum()-1) < 0.02 else "**No cuadra**"} | {len(md)} filas (solape {int(md.solape.sum())}); filas con crudo completo: medidor {n(mf.medidor_kwh.sum())} vs crudo {n(mf.crudo_kwh.sum())} (x{n(mf.medidor_kwh.sum()/mf.crudo_kwh.sum(),3)}, dif {n(mf.medidor_kwh.sum()-mf.crudo_kwh.sum())}); medidor prorrateado al mes {n(M["medidor_sept_prorrata"])} vs mes {n(mes.kwh_total)} |')
else: L.append(f'| Medidor {CFG["medidor"]} | **Sin filas comparables** | {len(md)} filas en el periodo |')
cc = CL[CL.tipo == 'LOTE_COMPLETO']
L.append('')
L.append('Lotes completos (kWh total; parte en el mes): ' + '; '.join(f'{r.corte.replace(" completo","")} {n(r.kwh_total)} ({n(lm[lm.corte.str.startswith(r.corte.split(" ")[0])].kwh_total.sum())})' for r in cc.itertuples()))
L += ['', '## Hallazgos']
sup = M['filas_descartadas_por_paquete_superado']; ing = M['mes_ingenuo_todos_los_paquetes']
L.append(f'1. Paquetes superados: {n(sup,0)} filas descartadas por paquete mas reciente; sumar todo el crudo daria {n(ing)} en el mes vs {n(M["mes"]["tot"])} vigente ({n(ing-M["mes"]["tot"])}).')
cd = M['cadencia_MT_dias_distintos_de_20']; L.append(f'2. Cadencia MT: dias con modo distinto de 20 min: {len(cd)} ({", ".join(list(cd)[:3])}{"..." if len(cd)>3 else ""}); seg_marcha/3600 subestima horas MT: {n(mes.horas_MT_crudas_seg_marcha)} h vs {n(mes.horas_MT_corregidas)} h.')
sc = M['ventanas_sin_toma_cero_mes']; hn = M['huecos_nodo']; ci = M['dias_caja_CERO_incompletos']
L.append(f'3. Huecos: ventanas de nodo recibidas {n(RR.ventanas_recibidas.sum(),0)}/{n(RR.ventanas_esperadas.sum(),0)} (faltan {int(RR.ventanas_faltantes.sum())}); huecos de nodo {len(hn)}; bloques sin toma de CERO {len(sc)}' + (': ' + '; '.join(f'caja {a} {b[5:16]}..{c[5:16]}' for a, b, c in sc[:4]) if sc else '') + f'; dias-caja CERO incompletos {len(ci)}; MT incompletos (<72) {len(M["dias_caja_MT_incompletos_72"])}; linea encendida desde {M["linea_encendida_desde_utc"]} UTC.')
hm = HH[HH[f'en_{CFG["mes_nombre"]}'] == True]; tc = hm.tipo.value_counts().to_dict()
cam = hm[hm.tipo == 'CAMBIO_CONEXION_CERO']
L.append(f'4. Cambios de CERO / bandeja en el mes: conexion {tc.get("CAMBIO_CONEXION_CERO",0)} (ligados a cortes de senal)' + ''.join(f'; {k} {v}' for k, v in tc.items() if k.startswith('BANDEJA_')) + (f'. Ej.: {cam.iloc[0].desde_col} {cam.iloc[0].equipo} {cam.iloc[0].detalle[:60]}' if len(cam) else '.'))
L.append(f'5. Paros de linea en el mes: {int(mes.paros_linea_n)} / {n(mes.paros_linea_min,0)} min, {n(mes.kwh_en_paros_linea)} kWh en paro; paros de equipo {tc.get("PARO_EQUIPO",0)}; eventos falla {tc.get("EVENTO_FALLA",0)}, alarma {tc.get("EVENTO_ALARMA",0)}; intervenciones {tc.get("INTERVENCION",0)}; eventos de red {tc.get("EVENTO_RED",0)}.')
L.append(f'6. Filas sin equipo en Movimientos: {M["filas_sin_equipo"]}; sondas no respaldadas por Asignaciones: {M["sonda_no_respaldada_por_Asignaciones"]}; piezas del mes (caja con sensor): {n(mes.piezas,0) if mes.piezas==mes.piezas else "s/d"}.')
open(f'{D}/CUADRES.md', 'w', encoding='utf-8').write('\n'.join(L) + '\n'); print('\n'.join(L))
