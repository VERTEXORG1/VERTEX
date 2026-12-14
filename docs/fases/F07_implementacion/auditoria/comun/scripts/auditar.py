# Auditoria de una linea y un mes (parametrico por cfg.json). Calcula desde el crudo (paquetes aplanados) + tablas de registro. Solo lectura.
# Uso: VX_SC=<carpeta con crudo/ y reg/> python auditar.py <carpeta_salida>
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cargar import *
import numpy as np
OUT = sys.argv[1]; COLD = pd.Timedelta(hours=-5)
T = pd.Timestamp
CFG = json.load(open(os.environ['VX_SC'] + '/cfg.json'))
MES0, MES1 = T(CFG['mes0']), T(CFG['mes1']); MESN = CFG['mes_nombre']; LIN = CFG['linea']; DATA_END = T(CFG['data_end'])
MES0c, MES1c = MES0 + COLD, (MES1 + COLD).floor('D'); ENCOL = 'en_' + MESN
FAR = T('2100-01-01')
def tcol(s):  # UTC -> texto hora Colombia
    s = pd.to_datetime(s); return (s + COLD).dt.strftime('%Y-%m-%d %H:%M').where(s.notna(), '')
def save(df, name):
    df.to_csv(f'{OUT}/{name}', sep=';', decimal=',', index=False, encoding='utf-8-sig', float_format='%.3f'); print('csv', name, len(df))
M = {}  # metricas para CUADRES

# ---------- carga y depuracion del crudo ----------
c = crudo(); mt = mapa_toma(); c['inv'] = c.toma_num.map(mt)
cjx = rd('Cajas'); CJC = dict(zip(cjx.caja_num, cjx.codigo)); PZC = int(cjx[cjx.sensor_piezas == 1].caja_num.iloc[0])
inv = rd('Inversores'); inv['kind'] = np.where(inv.posicion_en_caja <= 2, 'CERO', 'MT')
c['bucket'] = (c.instante - pd.Timedelta('5h05min')).dt.floor('D')
tom = c[c.toma_num.notna()].copy()
n_bruto = len(tom)
tom = tom[tom.paquete_id == tom.groupby(['caja_num', 'toma_num', 'bucket']).paquete_id.transform('max')]
M['filas_crudo_bruto'] = n_bruto; M['filas_crudo_vigente'] = len(tom); M['filas_descartadas_por_paquete_superado'] = n_bruto - len(tom)
M['paquetes_extraidos'] = int(c.paquete_id.nunique())
sup = c[c.toma_num.notna()].groupby('paquete_id').size()
F = tom.merge(inv[['inversor_num', 'posicion_en_caja', 'direccion_modbus', 'kind']], left_on='inv', right_on='inversor_num')
F['inv'] = F.inv.astype(int)
sd = rd('Sondas'); F['sonda_id'] = F.sonda_rom.map(dict(zip(sd.hx, sd.sonda_id)))
alias = dict(zip(sd.sonda_id, sd.alias))
# equipo y motor por Movimientos
mv = rd('Movimientos'); mv = mv[mv.inversor_num.isin(set(inv.inversor_num))].copy()
mv['desde'] = pd.to_datetime(mv.desde); mv['hasta'] = pd.to_datetime(mv.hasta).fillna(FAR)
F['equipo_num'] = np.nan; F['motor_id'] = np.nan
for r in mv.itertuples():
    m = (F.inv == r.inversor_num) & (F.instante >= r.desde) & (F.instante < r.hasta)
    F.loc[m, 'equipo_num'] = r.equipo_num; F.loc[m, 'motor_id'] = r.motor_id
M['filas_sin_equipo'] = int(F.equipo_num.isna().sum())
F['equipo_num'] = F.equipo_num.fillna(0)
eq = rd('Equipos'); eqc = dict(zip(eq.equipo_num, eq.codigo)); eqc[0] = '(sin equipo en Movimientos)'; mo = rd('Motores'); moc = dict(zip(mo.motor_id, mo.codigo))
F['equipo'] = F.equipo_num.map(eqc); F['motor'] = F.motor_id.map(moc)
# verificacion de sonda contra Asignaciones y contra LecturasInversor5min
asg = rd('Asignaciones'); asg = asg[asg.objeto == 'sonda'].copy(); asg['desde'] = pd.to_datetime(asg.desde); asg['hasta'] = pd.to_datetime(asg.hasta).fillna(FAR)
g = F.groupby(['equipo_num', 'sonda_id']).instante.agg(['min', 'max']).reset_index(); bad = 0; badl = []
for r in g.itertuples():
    ok = asg[(asg.equipo_num == r.equipo_num) & (asg.sonda_id == r.sonda_id) & (asg.desde <= r.min) & (asg.hasta > r.max)]
    if ok.empty: bad += 1; badl.append((int(r.equipo_num), int(r.sonda_id)))
M['sonda_no_respaldada_por_Asignaciones'] = bad; M['sonda_no_respaldada_lista'] = badl[:10]
li = rd('LecInv'); li['instante'] = pd.to_datetime(li.instante)
x = F.merge(li, left_on=['inv', 'instante'], right_on=['inversor_num_x' if 'inversor_num_x' in F else 'inversor_num', 'instante'], how='outer', indicator=True, suffixes=('', '_li')) if False else None
L = li.rename(columns={'inversor_num': 'inv', 'seg_marcha': 'li_seg', 'energia_wh': 'li_wh', 'arranques': 'li_arr', 'frec_prom_chz': 'li_f', 'corr_prom_ca': 'li_c', 'equipo_num': 'li_eq', 'sonda_id': 'li_sonda'})
x = F.merge(L[['inv', 'instante', 'li_seg', 'li_wh', 'li_arr', 'li_f', 'li_c', 'li_eq', 'li_sonda']], on=['inv', 'instante'], how='outer', indicator=True)
M['crudo_vs_LecInv_filas'] = {'solo_crudo': int((x._merge == 'left_only').sum()), 'solo_LecInv': int((x._merge == 'right_only').sum()), 'ambos': int((x._merge == 'both').sum())}
b = x[x._merge == 'both']
M['crudo_vs_LecInv_dif'] = {'seg_marcha': int((b.seg_marcha != b.li_seg).sum()), 'energia_wh': int((b.energia_wh.fillna(-1) != b.li_wh.fillna(-1)).sum()), 'arranques': int((b.arranques != b.li_arr).sum()),
  'frec': int((b.frec_prom.fillna(-1) != b.li_f.fillna(-1)).sum()), 'corr': int((b.corr_prom.fillna(-1) != b.li_c.fillna(-1)).sum()),
  'equipo_num': int((b.equipo_num.fillna(-1) != b.li_eq.fillna(-1)).sum()), 'sonda_id': int((b.sonda_id != b.li_sonda).sum())}
Wm = lambda d: d[(d.instante >= MES0) & (d.instante < MES1)]
for k, nm in [('seg_marcha', 'seg'), ('energia_wh', 'wh')]:
    pass
M['filas_sin_equipo_detalle'] = F[F.equipo_num.isna()].groupby('inv').instante.agg(['min','max','size']).astype(str).to_dict('index')
M['mes_LecInv_kwh'] = {'total': li[(li.instante >= MES0) & (li.instante < MES1)].energia_wh.sum() / 1000}
# cadencia
F = F.sort_values(['inv', 'instante']); F['dt'] = F.groupby('inv').instante.diff().dt.total_seconds() / 60
cad = F[F.kind == 'MT'].assign(dia=lambda d: (d.instante + COLD).dt.date).groupby('dia').dt.agg(lambda s: s.mode().iloc[0] if len(s.dropna()) else np.nan)
M['cadencia_MT_dias_distintos_de_20'] = {str(k): v for k, v in cad.items() if v != 20}
M['cadencia_CERO_modo'] = float(F[F.kind == 'CERO'].dt.mode().iloc[0])
F['cad'] = np.where(F.kind == 'MT', 20, 5)
F['h_cruda'] = F.seg_marcha / 3600; F['h_corr'] = F.seg_marcha * (F.cad / 5) / 3600; F['kwh'] = F.energia_wh / 1000
F['corre'] = F.seg_marcha > 0
mtm = F[(F.kind == 'MT') & (F.corre)]
M['MT_energia_vs_potencia'] = float(F[(F.kind == 'MT') & F.corre].energia_wh.sum() / (F[(F.kind == 'MT') & F.corre].eval('pot_prom*seg_marcha/3600').sum()))
M['CERO_energia_vs_potencia'] = float(F[(F.kind == 'CERO') & F.corre].energia_wh.sum() / (F[(F.kind == 'CERO') & F.corre].eval('pot_prom*seg_marcha/3600').sum()))
M['seg_marcha_MT_valores'] = F[F.kind == 'MT'].seg_marcha.clip(upper=300).value_counts().head(3).to_dict()

# nodo vigente
_u = c.drop_duplicates(['paquete_id', 'instante']); _cad = _u.sort_values('instante').groupby('paquete_id').instante.apply(lambda s: s.diff().median())
nod = _u[(_u.num_registros == 288) | _u.paquete_id.map(_cad).le(pd.Timedelta('5min'))].copy()  # paquetes de 5 min (dia completo o parcial)
nod = nod[nod.paquete_id == nod.groupby(['caja_num', 'bucket']).paquete_id.transform('max')].sort_values(['caja_num', 'instante'])
# linea en marcha (rejilla de 20 min por MT) y piezas
mtx = F[F.kind == 'MT']
lin = mtx.groupby('instante').agg(n_run=('corre', 'sum'), n=('corre', 'size')); lin['run'] = lin.n_run > 0
pz = nod[nod.caja_num == PZC][['instante', 'piezas', 'obs_ms']].copy()
pz['slot'] = pz.instante.dt.floor('20min'); pz['linea_marcha'] = pz.slot.map(lin.run).fillna(False).astype(bool)
pz['piezas'] = pz.piezas.fillna(0)

# ---------- referencias externas ----------
paros = rd('Paros'); 
for k in ['inicio', 'fin']: paros[k] = pd.to_datetime(paros[k])
paros['fin_e'] = paros.fin.fillna(FAR)
causas = rd('Causas'); cn = dict(zip(causas.causa_id, causas.nombre))
paros['causa'] = paros.causa_id.map(cn).fillna(paros.causa_sugerida_id.map(cn).radd('sugerida: ')).fillna('SIN CAUSA')
ev = rd('Eventos'); ev['instante'] = pd.to_datetime(ev.instante)
itv = rd('Interv'); itv['ini'] = pd.to_datetime(itv.fecha_inicio).fillna(pd.to_datetime(itv.retirado_en)); itv['fi'] = pd.to_datetime(itv.fecha_fin).fillna(pd.to_datetime(itv.regreso_en)).fillna(FAR)
def ov(a0, a1, b0, b1): return max(0.0, (min(a1, b1) - max(a0, b0)).total_seconds() / 60)
def grid_n(a, b, cad):  # lecturas esperadas en [a,b) en rejilla de cad minutos
    f = lambda t: int(np.ceil(((t - T('2026-01-01')).total_seconds() / 60) / cad)); return max(0, f(b) - f(a))

# ---------- cortes ----------
lt = rd('Lotes'); lt['ini'] = pd.to_datetime(lt.inicio_real); lt['fin'] = pd.to_datetime(lt.fin_real); lt = lt.sort_values('ini'); lt['fin'] = lt.fin.fillna(DATA_END + pd.Timedelta('5min'))
pr = dict(zip(rd('Productos').producto_id, rd('Productos').nombre)); fm = rd('Formatos'); fa = dict(zip(fm.formato_id, fm.area_m2)); fc = dict(zip(fm.formato_id, fm.ancho_cm.astype(str) + 'x' + fm.largo_cm.astype(str)))
lt['prod'] = lt.producto_id.map(pr); lt['fmt'] = lt.formato_id.map(fc); lt['area'] = lt.formato_id.map(fa)
L = {r.codigo: r for r in lt.itertuples()}
cortes = []  # (id, tipo, desde, hasta, producto, formato, area, en_mes)
def addc(nombre, tipo, a, b, prod='', fmt='', area=np.nan): cortes.append(dict(corte=nombre, tipo=tipo, a=a, b=b, producto=prod, formato=fmt, area=area))
TOUCH = [r.codigo for r in lt.itertuples() if r.ini < MES1 and r.fin > MES0]
PREV = [r.codigo for r in lt.itertuples() if r.fin <= MES0][-1:]; NEXT = [r.codigo for r in lt.itertuples() if r.ini >= MES1][:1]
orden = PREV + TOUCH + NEXT
for k in TOUCH:
    r = L[k]; addc(k + ' completo', 'LOTE_COMPLETO', r.ini, r.fin, r.prod, r.fmt, r.area)
for k in TOUCH:
    r = L[k]; a, b = max(r.ini, MES0), min(r.fin, MES1)
    addc(k + ' en ' + MESN, 'LOTE_EN_MES', a, b, r.prod, r.fmt, r.area)
if not PREV and L[TOUCH[0]].ini > MES0: addc(f'antes de {TOUCH[0]} (linea sin lote)', 'ENTRE_LOTES_PARTE_EN_MES', MES0, L[TOUCH[0]].ini)
for k1, k2 in zip(orden[:-1], orden[1:]):
    a, b = L[k1].fin, L[k2].ini
    if b <= a: continue
    if a >= MES0 and b <= MES1: addc(f'entre {k1} y {k2}', 'ENTRE_LOTES', a, b)
    elif b <= MES0 or a >= MES1: addc(f'entre {k1} y {k2}', 'ENTRE_LOTES_FUERA_MES', a, b)
    else:
        addc(f'entre {k1} y {k2}', 'ENTRE_LOTES_CRUZA_MES', a, b); addc(f'entre {k1} y {k2} (parte en el mes)', 'ENTRE_LOTES_PARTE_EN_MES', max(a, MES0), min(b, MES1))
if not NEXT and L[TOUCH[-1]].fin < MES1: addc(f'despues de {TOUCH[-1]} (sin lote)', 'ENTRE_LOTES_PARTE_EN_MES', L[TOUCH[-1]].fin, MES1)
addc(f'Mes {MESN} {CFG["anio"]}', 'MES', MES0, MES1)
C = pd.DataFrame(cortes); C['a_col'] = tcol(C.a); C['b_col'] = tcol(C.b)
def corte_eq_rows(a, b):
    return F[(F.instante >= a) & (F.instante < b)]
rows = []
sistema = paros[(paros.alcance == 'SISTEMA')]
sist_ids = {}
for r in C.itertuples():
    d = corte_eq_rows(r.a, r.b); dm = d[d.kind == 'MT']; dc = d[d.kind == 'CERO']
    p = pz[(pz.instante >= r.a) & (pz.instante < r.b)]
    piezas = p.piezas.sum()
    pl = sistema[(sistema.inicio < r.b) & (sistema.fin_e > r.a)]
    pc = {}
    for q in pl.itertuples():
        m = ov(q.inicio, q.fin_e, r.a, r.b); k = q.causa; n0, m0 = pc.get(k, (0, 0.0)); pc[k] = (n0 + 1, m0 + m)
    sl = lin[(lin.index >= r.a) & (lin.index < r.b)]
    row = dict(corte=r.corte, tipo=r.tipo, desde_col=r.a_col, hasta_col=r.b_col, duracion_h=(r.b - r.a).total_seconds() / 3600, producto=r.producto, formato=r.formato,
        piezas=piezas if r.tipo != 'MES' else np.nan, m2=(piezas * r.area) if r.formato else np.nan,
        horas_linea_marcha=sl.run.sum() * 20 / 60, horas_con_piezas=(p.piezas > 0).sum() * 5 / 60, kwh_en_paros_linea=sum(d[(d.instante >= max(q.inicio, r.a)) & (d.instante < min(q.fin_e, r.b))].kwh.sum() for q in pl.itertuples()), horas_MT_corregidas=dm.h_corr.sum(), horas_MT_crudas_seg_marcha=dm.h_cruda.sum(),
        kwh_tramos=dm.kwh.sum(), kwh_ceros=dc.kwh.sum(), kwh_total=d.kwh.sum(), n_ceros_con_marcha=dc[dc.corre].equipo_num.nunique(),
        paros_linea_n=sum(v[0] for v in pc.values()), paros_linea_min=sum(v[1] for v in pc.values()),
        paros_linea_por_causa='; '.join(f'{k}: {v[0]} / {v[1]:.0f} min' for k, v in sorted(pc.items())),
        ventanas_sin_piezas_linea_marcha=int(((p.piezas == 0) & p.linea_marcha).sum()), ventanas_piezas_total=len(p), fuente='crudo')
    row['kwh_por_m2'] = row['kwh_total'] / row['m2'] if row['m2'] and row['m2'] == row['m2'] else np.nan
    rows.append(row)
CL = pd.DataFrame(rows)
# mes: m2 = suma de m2 de las partes en mes + piezas
mes_i = CL.index[CL.tipo == 'MES'][0]; parts = CL[CL.tipo == 'LOTE_EN_MES']
CL.loc[mes_i, 'piezas'] = pz[(pz.instante >= MES0) & (pz.instante < MES1)].piezas.sum()
CL.loc[mes_i, 'm2'] = parts.m2.sum(); CL.loc[mes_i, 'kwh_por_m2'] = CL.loc[mes_i, 'kwh_total'] / parts.m2.sum()
CL.loc[mes_i, 'producto'] = 'varios'; CL.loc[mes_i, 'formato'] = 'varios'
CL['nota_piezas'] = 'solo la caja C10 (sensor_piezas=1, nodo.piezas por ventana de 5 min); C01-C09 no tienen sensor; piezas de intervalos sin lote sin m2'
save(CL, 'cortes_linea.csv')
M['cortes'] = CL[['corte', 'tipo', 'duracion_h', 'horas_linea_marcha', 'kwh_tramos', 'kwh_ceros', 'kwh_total', 'piezas', 'm2', 'paros_linea_min']].round(3).to_dict('records')

# ---------- equipos por corte ----------
def agg_eq(d, a, b, extra):
    out = []
    for (iv, en), g in d.groupby(['inv', 'equipo_num']):
        run = g[g.corre]; r0 = g.iloc[0]; cadm = r0.cad
        exp = sum(grid_n(max(a, m.desde), min(b, m.hasta), cadm) for m in mv[(mv.inversor_num == iv) & (mv.equipo_num == en)].itertuples())
        e = ev[(ev.inversor_num == iv) & (ev.instante >= a) & (ev.instante < b)].tipo.value_counts()
        pe = paros[(paros.alcance == 'EQUIPO') & (paros.inversor_num == iv) & (paros.inicio < b) & (paros.fin_e > a)]
        pcx = {}
        for q in pe.itertuples():
            k = f'{q.causa} ({q.estado})'; n0, m0 = pcx.get(k, (0, 0.0)); pcx[k] = (n0 + 1, m0 + ov(q.inicio, q.fin_e, a, b))
        it = itv[(itv.equipo_num == en) & (itv.ini < b) & (itv.fi > a)]
        out.append(dict(**extra, caja=CJC.get(int(r0.caja_num), ''), inversor_num=iv, posicion_inversor=int(r0.posicion_en_caja), modbus=int(r0.direccion_modbus), tipo=r0.kind,
            equipo=r0.equipo, motor=r0.motor, sonda_id=int(r0.sonda_id), sonda_alias=alias.get(r0.sonda_id, ''), sonda_rom=r0.sonda_rom,
            horas_marcha=g.h_corr.sum(), horas_marcha_crudas=g.h_cruda.sum(), kwh=g.kwh.sum(), arranques=g.arranques.sum(),
            corr_prom_A=run.corr_prom.mean() / 100 if len(run) else np.nan, corr_max_A=run.corr_max.max() / 100 if len(run) else np.nan,
            frec_prom_Hz=run.frec_prom.mean() / 100 if len(run) else np.nan, frec_min_Hz=run[run.frec_min > 0].frec_min.min() / 100 if len(run) else np.nan, frec_max_Hz=run.frec_max.max() / 100 if len(run) else np.nan,
            temp_max_C=g.temp_max.max() / 10, eventos='; '.join(f'{k}:{v}' for k, v in e.items()),
            paros_por_causa='; '.join(f'{k}: {v[0]} / {v[1]:.0f} min' for k, v in sorted(pcx.items())), mantenimientos=len(it),
            lecturas=len(g), lecturas_esperadas=exp, minutos_sin_datos=max(0, exp - len(g)) * cadm))
    return out
er = []
for r in C.itertuples():
    if r.tipo == 'LOTE_EN_MES': continue
    er += agg_eq(corte_eq_rows(r.a, r.b), r.a, r.b, dict(corte=r.corte, tipo_corte=r.tipo, desde_col=r.a_col, hasta_col=r.b_col))
for r in C[C.tipo == 'LOTE_EN_MES'].itertuples():
    er += agg_eq(corte_eq_rows(r.a, r.b), r.a, r.b, dict(corte=r.corte, tipo_corte=r.tipo, desde_col=r.a_col, hasta_col=r.b_col))
ER = pd.DataFrame(er); save(ER, 'equipos_por_corte.csv')

# ---------- CERO por dia ----------
dm_ = F[(F.instante >= MES0) & (F.instante < MES1) & (F.kind == 'CERO')].copy(); dm_['dia'] = (dm_.instante + COLD).dt.date
cz = []
for dia in sorted(dm_.dia.unique()):
    a = T(str(dia)) - COLD; b = a + pd.Timedelta('1D')
    cz += agg_eq(dm_[dm_.dia == dia], a, b, dict(dia_col=str(dia)))
CZ = pd.DataFrame(cz).drop(columns=['tipo', 'mantenimientos'], errors='ignore'); save(CZ, 'cero_por_dia.csv')

# ---------- red ----------
ON = MES0 if PREV else max(MES0, c.instante.min()); NESP = int((MES1 - ON) / pd.Timedelta('5min')); M['ventanas_esperadas_nodo'] = NESP; M['linea_encendida_desde_utc'] = str(ON)
nm = nod[(nod.instante >= MES0) & (nod.instante < MES1)].copy(); rr = []
for cj, g in nod[(nod.instante >= MES0 - pd.Timedelta('1D')) & (nod.instante < MES1)].groupby('caja_num'):
    gm = g[(g.instante >= MES0)]
    reinicios = int((g.uptime.diff() < 0).loc[gm.index].sum())
    rr.append(dict(caja=CJC.get(int(cj), ''), rssi_prom_dbm=gm.rssi_prom.mean(), rssi_min_dbm=gm.rssi_min.min(), ventanas_rssi_prom_menor_m75=int((gm.rssi_prom < -75).sum()),
        ventanas_rssi_min_menor_m75=int((gm.rssi_min < -75).sum()), reconexiones=int(gm.reconex.sum()), ventanas_con_reconexion=int((gm.reconex > 0).sum()), reinicios_por_uptime=reinicios,
        segundos_sin_red=int(gm.seg_sin_red.sum()), ventanas_recibidas=len(gm), ventanas_esperadas=NESP, ventanas_faltantes=NESP - len(gm), ultima_lectura_col=tcol(pd.Series([gm.instante.max()])).iloc[0],
        piezas_mes=gm.piezas.sum() if gm.piezas.notna().any() else np.nan))
RR = pd.DataFrame(rr); save(RR, 'red_por_caja.csv')

# ---------- cobertura ----------
F['dia'] = (F.instante + COLD).dt.date; cov = []
tlist = F[(F.instante >= MES0) & (F.instante < MES1)]
for (cj, k, dia), g in tlist.groupby(['caja_num', 'kind', 'dia']):
    a = T(str(dia)) - COLD; b = a + pd.Timedelta('1D'); inv_act = g.inv.nunique()
    cov.append(dict(dia_col=str(dia), caja=CJC.get(int(cj), ''), tipo=k, ventanas_esperadas_288=288, ventanas_con_datos=g.instante.nunique(), pct_288=100 * g.instante.nunique() / 288,
       ventanas_esperadas_72=72, pct_72=100 * g.instante.nunique() / 72, inversores_con_datos=inv_act, tomas_ventana_presentes=len(g), minutos_cadencia=int(g.cad.iloc[0]),
       horas_marcha_crudas=g.h_cruda.sum(), horas_marcha_corregidas=g.h_corr.sum(), kwh=g.kwh.sum(), fuente='crudo (= LecturasInversor5min, fila a fila)'))
CV = pd.DataFrame(cov); save(CV, 'cobertura_dia_caja.csv')
M['cobertura_resumen'] = CV.groupby('tipo').agg(min_pct288=('pct_288', 'min'), media_pct288=('pct_288', 'mean'), min_pct72=('pct_72', 'min'), dias_caja=('pct_288', 'size')).round(2).to_dict('index')
M['dias_caja_CERO_incompletos'] = CV[(CV.tipo == 'CERO') & (CV.ventanas_con_datos < 288)][['dia_col', 'caja', 'ventanas_con_datos']].to_dict('records')
M['dias_caja_MT_incompletos_72'] = CV[(CV.tipo == 'MT') & (CV.ventanas_con_datos < 72)][['dia_col', 'caja', 'ventanas_con_datos']].to_dict('records')

# ---------- hechos ----------
H = []; SP0, SP1 = L[TOUCH[0]].ini, L[TOUCH[-1]].fin
def addh(a, b, tipo, caja='', inv_='', equipo='', causa='', estado='', detalle=''):
    H.append(dict(a=a, b=b, tipo=tipo, caja=caja, inversor=inv_, equipo=equipo, causa=causa, estado=estado, detalle=detalle))
cj_of = dict(zip(inv.inversor_num, inv.caja_num)); cod = lambda n: CJC.get(int(n), '') if n == n and n is not None else ''
eq_at = lambda iv, t: (mv[(mv.inversor_num == iv) & (mv.desde <= t) & (mv.hasta > t)].equipo_num.map(eqc).iloc[0] if len(mv[(mv.inversor_num == iv) & (mv.desde <= t) & (mv.hasta > t)]) else '')
for q in paros[(paros.inicio < SP1) & (paros.fin_e > SP0)].itertuples():
    ivn = q.inversor_num if q.inversor_num == q.inversor_num else None
    addh(q.inicio, q.fin, 'PARO_LINEA' if q.alcance == 'SISTEMA' else 'PARO_EQUIPO', cod(q.caja_num) if q.caja_num == q.caja_num else '', int(ivn) if ivn else '', eqc.get(q.equipo_num, ''), q.causa, q.estado,
         f'paro_id={q.paro_id}; alcance={q.alcance}; rol={q.rol_cero}; detiene_sistema={q.detiene_sistema}; origen={q.origen}; min={ov(q.inicio, q.fin_e, SP0, SP1):.0f}')
for q in ev[(ev.tipo.isin(['FALLA', 'ALARMA'])) & (ev.instante >= SP0) & (ev.instante < SP1)].itertuples():
    addh(q.instante, q.fin if q.fin == q.fin else pd.NaT, 'EVENTO_' + q.tipo, cod(cj_of.get(q.inversor_num)), int(q.inversor_num), eq_at(q.inversor_num, q.instante), '', '', f'evento_id={q.evento_id}; antes={q.valor_antes}; despues={q.valor_despues}; codigo_falla={q.codigo_falla_id}')
for q in itv[(itv.ini < SP1 + pd.Timedelta('1D')) & (itv.fi > SP0)].itertuples():
    addh(q.ini, q.fi if q.fi != FAR else pd.NaT, 'INTERVENCION', '', '', eqc.get(q.equipo_num, ''), '', q.estado, f'num={q.intervencion_num}; {q.tipo_mantenimiento}/{q.subtipo}; clase={q.clase}; en_ventana_corte={SP0 <= q.ini < SP1}')
cb = rd('Cambios'); 
for k in ['detectado_en', 'ultima_lectura', 'desde', 'hasta', 'resuelto_en']: cb[k] = pd.to_datetime(cb[k])
for q in cb[(cb.detectado_en >= SP0 - pd.Timedelta('10D')) & (cb.detectado_en < SP1 + pd.Timedelta('1D'))].itertuples():
    ivn = q.inversor_num if q.inversor_num == q.inversor_num else None
    addh(q.detectado_en, q.resuelto_en if hasattr(q, 'resuelto_en') else pd.NaT, 'BANDEJA_' + q.tipo, cod(cj_of.get(ivn)) if ivn else (cod(q.caja_num) if q.caja_num == q.caja_num else ''), int(ivn) if ivn else '', eqc.get(q.equipo_num, ''), q.motivo if q.motivo == q.motivo else '', q.estado, f'cambio_num={q.cambio_num}; prioridad={q.prioridad}; ultima_lectura={q.ultima_lectura}')
# cortes de senal: huecos del nodo y ventanas sin tomas
gaps = []
for cj, g in nod.groupby('caja_num'):
    g = g[(g.instante >= SP0 - pd.Timedelta('1D')) & (g.instante < SP1 + pd.Timedelta('1D'))].sort_values('instante'); d = g.instante.diff()
    for i in np.where(d > pd.Timedelta('5min'))[0]:
        gaps.append((cj, g.instante.iloc[i - 1] + pd.Timedelta('5min'), g.instante.iloc[i], 'HUECO_NODO'))
    sin = g[~g.instante.isin(F[(F.caja_num == cj) & (F.kind == 'CERO')].instante)]
    if len(sin):
        blk = (sin.instante.diff() != pd.Timedelta('5min')).cumsum()
        for _, s in sin.groupby(blk): gaps.append((cj, s.instante.min(), s.instante.max() + pd.Timedelta('5min'), 'VENTANAS_SIN_TOMAS'))
for cj, a, b, tp in gaps:
    addh(a, b, 'CORTE_SENAL', cod(cj), '', '', '', '', f'{tp.replace("VENTANAS_SIN_TOMAS","VENTANAS_SIN_TOMA_CERO (nodo si reporta)")}; ventanas={(b - a) / pd.Timedelta("5min"):.0f}')
    for q in mv[mv.inversor_num.isin(inv[inv.caja_num == cj].inversor_num)].itertuples():
        for t, lab in [(q.desde, 'ENTRA'), (q.hasta, 'SALE')]:
            if t != FAR and a - pd.Timedelta('1h') <= t <= b + pd.Timedelta('1h'):
                addh(t, pd.NaT, 'CAMBIO_CONEXION_CERO', cod(cj), int(q.inversor_num), eqc.get(q.equipo_num, ''), '', '', f'{lab} equipo en inversor {int(q.inversor_num)} (movimiento {q.movimiento_num}, fuente {q.fuente}) durante corte {tcol(pd.Series([a])).iloc[0]}..{tcol(pd.Series([b])).iloc[0]}')
for q in rd('EventosRed').itertuples():
    t = pd.to_datetime(q.inicio)
    if t < SP1 and (pd.to_datetime(q.fin) if q.fin == q.fin else FAR) > SP0: addh(t, pd.to_datetime(q.fin), 'EVENTO_RED', cod(q.caja_num), '', '', q.causa if q.causa == q.causa else '', '', f'{q.tipo}/{q.alcance}/{q.clase}; min={q.duracion_min}')
HH = pd.DataFrame(H); HH['a'] = pd.to_datetime(HH.a); HH['b'] = pd.to_datetime(HH.b); HH = HH.sort_values('a'); HH['desde_col'] = tcol(HH.a); HH['hasta_col'] = tcol(HH.b); HH[ENCOL] = (HH.a < MES1) & (HH.a.fillna(MES0) >= MES0) | ((HH.a < MES0) & (HH.b.fillna(MES0) > MES0))
HH = HH.drop(columns=['a', 'b'])[['desde_col', 'hasta_col', ENCOL, 'tipo', 'caja', 'inversor', 'equipo', 'causa', 'estado', 'detalle']]; save(HH, 'hechos.csv')
M['hechos_por_tipo'] = HH.tipo.value_counts().to_dict()

# ---------- cuadres ----------
def sums(a, b):
    d = F[(F.instante >= a) & (F.instante < b)]; return dict(mt=d[d.kind == 'MT'].kwh.sum(), cero=d[d.kind == 'CERO'].kwh.sum(), tot=d.kwh.sum())
M['mes'] = sums(MES0, MES1)
M['mes_ingenuo_todos_los_paquetes'] = float(c[(c.toma_num.notna()) & (c.instante >= MES0) & (c.instante < MES1)].energia_wh.sum() / 1000)
M['paros_sistema_solapados_entre_si'] = int((sistema.sort_values('inicio').inicio.values[1:] < sistema.sort_values('inicio').fin_e.values[:-1]).sum())
M['ventanas_sin_toma_cero_mes'] = [(cj, str(a), str(b)) for cj, a, b, tp in gaps if MES0 <= a < MES1]
M['huecos_nodo'] = [(int(cj), str(a), str(b)) for cj, a, b, tp in gaps if tp == 'HUECO_NODO']
M['por_tipo'] = {r.tipo + '|' + r.corte: dict(mt=r.kwh_tramos, cero=r.kwh_ceros, tot=r.kwh_total) for r in CL.itertuples()}
inm = CL[CL.tipo.isin(['LOTE_EN_MES', 'ENTRE_LOTES', 'ENTRE_LOTES_PARTE_EN_MES'])]
M['suma_lotes_en_mes'] = CL[CL.tipo == 'LOTE_EN_MES'][['kwh_tramos', 'kwh_ceros', 'kwh_total']].sum().to_dict(); M['suma_entre_lotes_en_mes'] = CL[CL.tipo.isin(['ENTRE_LOTES', 'ENTRE_LOTES_PARTE_EN_MES'])][['kwh_tramos', 'kwh_ceros', 'kwh_total']].sum().to_dict()
M['suma_horas_lotes_entre'] = float(inm.horas_linea_marcha.sum()); M['horas_mes'] = float(CL[CL.tipo == 'MES'].horas_linea_marcha.iloc[0])
mm = ER[(ER.tipo_corte == 'MES')]; M['suma_por_cero_mes'] = float(mm[mm.tipo == 'CERO'].kwh.sum()); M['suma_por_mt_mes'] = float(mm[mm.tipo == 'MT'].kwh.sum())
M['suma_cero_por_dia'] = float(CZ.kwh.sum()); M['dias'] = int(CZ.dia_col.nunique())
M['lecinv_mes_por_tipo'] = {}
li2 = li[(li.instante >= MES0) & (li.instante < MES1)].merge(inv[['inversor_num', 'kind']], on='inversor_num'); M['lecinv_mes_por_tipo'] = (li2.groupby('kind').energia_wh.sum() / 1000).to_dict()
M['lecinv_entre_lotes'] = float(sum(li[(li.instante >= r.a) & (li.instante < r.b)].energia_wh.sum() for r in C[C.tipo.isin(['ENTRE_LOTES', 'ENTRE_LOTES_PARTE_EN_MES'])].itertuples()) / 1000)
# medidor
md = rd('Medidor'); md = md[md.medidor_codigo == CFG['medidor']].copy(); md['d0'] = pd.to_datetime(md.desde); md['d1'] = pd.to_datetime(md.hasta); md = md.sort_values('d0')
md['solape_con_anterior'] = md.d0 < md.d1.shift()
rows_m = []
for r in md.itertuples():
    a = r.d0 - COLD; b = r.d1 - COLD  # dias de Colombia 00:00 -> UTC
    cob = (F.instante.min() <= a) and (F.instante.max() >= b - pd.Timedelta('20min'))
    cr = F[(F.instante >= a) & (F.instante < b)].kwh.sum() if cob else np.nan
    rows_m.append(dict(desde=str(r.desde), hasta=str(r.hasta), medidor_kwh=r.kwh, crudo_kwh=cr, ratio=r.kwh / cr if cr == cr else np.nan, solape=bool(r.solape_con_anterior), dias=(r.d1 - r.d0).days))
MD = pd.DataFrame(rows_m); M['medidor_filas_septiembre'] = MD[(MD.desde >= (MES0c - pd.Timedelta('8D')).strftime('%Y-%m-%d')) & (MD.desde < (MES1c + pd.Timedelta('8D')).strftime('%Y-%m-%d'))].round(3).to_dict('records')
dias_med = md[(md.d0 >= MES0c) & (md.d1 <= MES1c)]
M['medidor_sept_filas_completas'] = float(dias_med.kwh.sum()); M['medidor_sept_dias'] = int((dias_med.d1 - dias_med.d0).dt.days.sum())
# prorrata del medidor al mes completo
tot = 0.0
for r in md.itertuples():
    ov_d = max(0, (min(r.d1, MES1c) - max(r.d0, MES0c)).days)
    if ov_d: tot += r.kwh * ov_d / max(1, (r.d1 - r.d0).days)
M['medidor_sept_prorrata'] = tot
# contadores del inversor: kWh contador vs energia_wh (opcional) omitido
def clean(o):
    if isinstance(o, dict): return {str(k): clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)): return [clean(v) for v in o]
    if isinstance(o, (np.floating, float)): return None if o != o else round(float(o), 3)
    if isinstance(o, (np.integer,)): return int(o)
    return o
json.dump(clean(M), open(f'{OUT}/_metricas.json', 'w'), indent=1, ensure_ascii=False)
print(json.dumps(clean(M), indent=1, ensure_ascii=False, default=str)[:9000])
