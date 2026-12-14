# Auditoria de CEROS por periodo de dias Colombia completos. Uso: VX_SC=<scratch con crudo/ reg/> python auditar_ceros.py <salida> "CERO-069|2026-07-11|2026-07-15" ...
# Horas de la MAQUINA = una vez por instante aunque tenga dos motores (max seg_marcha entre motores); tambien por motor. kWh = todos los motores.
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cargar import *
import numpy as np
OUT = sys.argv[1]; COLD = pd.Timedelta(hours=-5); T = pd.Timestamp; FAR = T('2100-01-01')
tcol = lambda s: (pd.to_datetime(s) + COLD).strftime('%Y-%m-%d %H:%M') if pd.notna(s) else ''
def save(df, name): df.to_csv(f'{OUT}/{name}', sep=';', decimal=',', index=False, encoding='utf-8-sig', float_format='%.3f'); print('csv', name, len(df))
c = crudo(); mt = mapa_toma(); c['inv'] = c.toma_num.map(mt)
c['bucket'] = (c.instante - pd.Timedelta('5h05min')).dt.floor('D')
tom = c[c.toma_num.notna()].copy(); nb = len(tom)
tom = tom[tom.paquete_id == tom.groupby(['caja_num', 'toma_num', 'bucket']).paquete_id.transform('max')]
inv = rd('Inversores'); cjx = rd('Cajas'); CJC = dict(zip(cjx.caja_num, cjx.codigo)); CJS = dict(zip(cjx.caja_num, cjx.sistema_id))
F = tom.merge(inv[['inversor_num', 'posicion_en_caja']], left_on='inv', right_on='inversor_num'); F['inv'] = F.inv.astype(int)
mv = rd('Movimientos'); mv['desde'] = pd.to_datetime(mv.desde); mv['hasta'] = pd.to_datetime(mv.hasta).fillna(FAR)
eq = rd('Equipos'); eqc = dict(zip(eq.equipo_num, eq.codigo)); eqn = {v: k for k, v in eqc.items()}; mo = rd('Motores'); moc = dict(zip(mo.motor_id, mo.codigo))
F['equipo_num'] = np.nan; F['motor_id'] = np.nan
for r in mv[mv.inversor_num.isin(set(inv.inversor_num))].itertuples():
    m = (F.inv == r.inversor_num) & (F.instante >= r.desde) & (F.instante < r.hasta); F.loc[m, 'equipo_num'] = r.equipo_num; F.loc[m, 'motor_id'] = r.motor_id
F['equipo'] = F.equipo_num.map(eqc).fillna('(sin equipo)'); F['motor'] = F.motor_id.map(moc).fillna('')
F['kwh'] = F.energia_wh / 1000; F['corre'] = F.seg_marcha > 0
li = rd('LecInv'); li['instante'] = pd.to_datetime(li.instante)
paros = rd('Paros'); 
for k in ['inicio', 'fin']: paros[k] = pd.to_datetime(paros[k])
paros['fin_e'] = paros.fin.fillna(FAR); cn = dict(zip(rd('Causas').causa_id, rd('Causas').nombre))
paros['causa'] = paros.causa_id.map(cn).fillna(paros.causa_sugerida_id.map(cn).radd('sugerida: ')).fillna('SIN CAUSA')
ev = rd('Eventos'); ev['instante'] = pd.to_datetime(ev.instante)
itv = rd('Interv'); itv['ini'] = pd.to_datetime(itv.fecha_inicio).fillna(pd.to_datetime(itv.retirado_en)); itv['fi'] = pd.to_datetime(itv.fecha_fin).fillna(pd.to_datetime(itv.regreso_en)).fillna(FAR)
cb = rd('Cambios'); 
for k in ['detectado_en', 'resuelto_en']: cb[k] = pd.to_datetime(cb[k])
lt = rd('Lotes'); lt['ini'] = pd.to_datetime(lt.inicio_real); lt['fin'] = pd.to_datetime(lt.fin_real).fillna(FAR)
pr = dict(zip(rd('Productos').producto_id, rd('Productos').nombre)); fm = rd('Formatos'); fc = dict(zip(fm.formato_id, fm.ancho_cm.astype(str) + 'x' + fm.largo_cm.astype(str)))
ov = lambda a0, a1, b0, b1: max(0.0, (min(a1, b1) - max(a0, b0)).total_seconds() / 60)
def stats(g, h):
    run = g[g.corre]; return dict(horas=h, kwh=g.kwh.sum(), arranques=g.arranques.sum(), corr_prom_A=run.corr_prom.mean() / 100 if len(run) else np.nan, corr_max_A=g.corr_max.max() / 100 if len(run) else np.nan,
        frec_prom_Hz=run.frec_prom.mean() / 100 if len(run) else np.nan, frec_max_Hz=g.frec_max.max() / 100 if len(run) else np.nan, temp_max_C=g.temp_max.max() / 10)
dias_all, res, hech, M = [], [], [], {'filas_crudo_bruto': nb, 'filas_vigentes': len(tom)}
for spec in sys.argv[2:]:
    cero, d0, d1 = spec.split('|'); en = eqn[cero]
    a = T(d0) - COLD; b = T(d1) - COLD + pd.Timedelta('1D')
    mvall = mv[(mv.equipo_num == en)]; mvc = mvall[mvall.inversor_num.notna()]; ivs = sorted(int(i) for i in set(mvc.inversor_num)); cajas = sorted(set(inv[inv.inversor_num.isin(ivs)].caja_num)); cj = cajas[-1]; sis = int(CJS[cj])
    W = F[(F.equipo_num == en) & (F.instante >= a) & (F.instante < b)].copy(); W['dia'] = (W.instante + COLD).dt.strftime('%Y-%m-%d')
    allw = F[F.inv.isin(ivs) & (F.instante >= a) & (F.instante < b)]
    # por dia
    for dia, g in W.groupby('dia'):
        for (iv, mt_), gm in g.groupby(['inv', 'motor']):
            dias_all.append(dict(cero=cero, dia_col=dia, nivel='motor', motor=mt_, inversor_num=iv, **stats(gm, gm.seg_marcha.sum() / 3600), lecturas=len(gm), lecturas_esperadas=288, minutos_sin_datos=max(0, 288 - len(gm)) * 5))
        im = g.groupby('instante').seg_marcha.max(); gi = g.groupby('instante').agg(kwh=('kwh', 'sum'), arranques=('arranques', 'sum'), corr_max=('corr_max', 'max'), frec_max=('frec_max', 'max'), temp_max=('temp_max', 'max'))
        run = g[g.corre]
        dias_all.append(dict(cero=cero, dia_col=dia, nivel='maquina', motor='+'.join(sorted(g.motor.unique())), inversor_num=np.nan, horas=im.sum() / 3600, kwh=gi.kwh.sum(), arranques=gi.arranques.sum(),
            corr_prom_A=run.corr_prom.mean() / 100 if len(run) else np.nan, corr_max_A=gi.corr_max.max() / 100 if len(run) else np.nan, frec_prom_Hz=run.frec_prom.mean() / 100 if len(run) else np.nan, frec_max_Hz=gi.frec_max.max() / 100, temp_max_C=gi.temp_max.max() / 10,
            lecturas=g.instante.nunique(), lecturas_esperadas=288, minutos_sin_datos=max(0, 288 - g.instante.nunique()) * 5))
    ni = W.groupby('instante').seg_marcha.max(); hm = ni.sum() / 3600
    hpm = {m: gm.seg_marcha.sum() / 3600 for m, gm in W.groupby('motor')}; kpm = {m: gm.kwh.sum() for m, gm in W.groupby('motor')}; apm = {m: int(gm.arranques.sum()) for m, gm in W.groupby('motor')}
    run = W[W.corre]; ndias = (b - a).days; esp = 288 * ndias
    # lotes
    lots = lt[(lt.sistema_id == sis) & (lt.ini < b) & (lt.fin > a)]
    plote = '; '.join(f'{r.codigo} ({pr.get(r.producto_id, "")} {fc.get(r.formato_id, "")}) {ov(r.ini, r.fin, a, b)/60:.1f} h' for r in lots.itertuples())
    pl = paros[(paros.alcance == 'SISTEMA') & (paros.sistema_id == sis) & (paros.inicio < b) & (paros.fin_e > a)]
    pe = paros[(paros.alcance == 'EQUIPO') & ((paros.equipo_num == en) | paros.inversor_num.isin(ivs)) & (paros.inicio < b) & (paros.fin_e > a)]
    pcx = {}
    for q in pe.itertuples(): k = f'{q.causa} ({q.estado})'; n0, m0 = pcx.get(k, (0, 0.0)); pcx[k] = (n0 + 1, m0 + ov(q.inicio, q.fin_e, a, b))
    evs = ev[ev.inversor_num.isin(ivs) & (ev.instante >= a) & (ev.instante < b)].tipo.value_counts()
    it = itv[(itv.equipo_num == en) & (itv.ini < b) & (itv.fi > a)]
    movs = mvall[((mvall.desde >= a) & (mvall.desde < b)) | ((mvall.hasta >= a) & (mvall.hasta < b))]
    otros = allw[allw.equipo_num != en]
    nota = []
    if len(movs): nota.append('cambio de conexion en el periodo: ' + '; '.join(f'{"inv " + str(int(m.inversor_num)) if m.inversor_num == m.inversor_num else "sin inversor (ubicacion " + str(m.ubicacion_id) + ")"} {tcol(m.desde)}..{tcol(m.hasta) if m.hasta != FAR else ""}' for m in movs.itertuples()))
    if len(otros): nota.append(f'{len(otros)} lecturas de sus inversores con otro equipo ({",".join(sorted(otros.equipo.unique()))}), no contadas')
    if len(W) < esp * len(ivs): nota.append(f'lecturas {len(W)} de {esp*len(ivs)} esperadas')
    res.append(dict(cero=cero, desde_col=tcol(a), hasta_col=tcol(b), dias=ndias, linea=f'L{sis}', caja=CJC[cj], lugar='; '.join(f'{CJC[inv[inv.inversor_num==i].caja_num.iloc[0]]} posicion {int(inv[inv.inversor_num==i].posicion_en_caja.iloc[0])} inv {i} motor {moc.get(mvc[mvc.inversor_num==i].motor_id.iloc[0], "")}' for i in ivs), n_motores=W.motor.nunique(),
        horas_maquina=hm, horas_por_motor='; '.join(f'{m}: {v:.3f}' for m, v in hpm.items()), kwh_total=W.kwh.sum(), kwh_por_motor='; '.join(f'{m}: {v:.3f}' for m, v in kpm.items()), arranques=int(W.arranques.sum()), arranques_por_motor='; '.join(f'{m}: {v}' for m, v in apm.items()),
        corr_prom_A=run.corr_prom.mean() / 100 if len(run) else np.nan, corr_max_A=W.corr_max.max() / 100, frec_prom_Hz=run.frec_prom.mean() / 100 if len(run) else np.nan, frec_max_Hz=W.frec_max.max() / 100, temp_max_C=W.temp_max.max() / 10,
        producto_lote=plote, eventos='; '.join(f'{k}:{v}' for k, v in evs.items()), paros_equipo='; '.join(f'{k}: {v[0]} / {v[1]:.0f} min' for k, v in sorted(pcx.items())),
        paros_linea=f'{len(pl)} / {sum(ov(q.inicio, q.fin_e, a, b) for q in pl.itertuples()):.0f} min', mantenimientos='; '.join(f'#{r.intervencion_num} {r.tipo_mantenimiento}/{r.subtipo} {r.estado}' for r in it.itertuples()),
        lecturas=len(W), lecturas_esperadas=esp * len(ivs), minutos_sin_datos=max(0, esp * len(ivs) - len(W)) * 5, nota='; '.join(nota)))
    # cuadre con LecInv
    x = W.merge(li[['inversor_num', 'instante', 'seg_marcha', 'energia_wh', 'arranques']].rename(columns={'inversor_num': 'inv', 'seg_marcha': 'l_seg', 'energia_wh': 'l_wh', 'arranques': 'l_arr'}), on=['inv', 'instante'], how='left')
    M[cero] = dict(filas=len(W), sin_fila_LecInv=int(x.l_seg.isna().sum()), dif_seg=int((x.seg_marcha != x.l_seg).sum()), dif_wh=int((x.energia_wh != x.l_wh).sum()), dif_arr=int((x.arranques != x.l_arr).sum()),
        kwh_crudo=W.kwh.sum(), kwh_LecInv=li[li.inversor_num.isin(W.inv.unique()) & (li.instante >= a) & (li.instante < b) & li.equipo_num.eq(en)].energia_wh.sum() / 1000)
    # hechos
    def H(t0, t1, tipo, inv_='', causa='', estado='', det=''): hech.append(dict(cero=cero, desde_col=tcol(t0), hasta_col=tcol(t1) if t1 is not None and t1 == t1 and t1 != FAR else '', tipo=tipo, caja=CJC[cj], inversor=inv_, equipo=cero, causa=causa, estado=estado, detalle=det))
    for q in pe.itertuples(): H(q.inicio, q.fin, 'PARO_EQUIPO', q.inversor_num, q.causa, q.estado, f'paro_id={q.paro_id}; min={ov(q.inicio, q.fin_e, a, b):.0f}; origen={q.origen}')
    for q in pl.itertuples(): H(q.inicio, q.fin, 'PARO_LINEA', '', q.causa, q.estado, f'paro_id={q.paro_id}; detiene_sistema={q.detiene_sistema}; min={ov(q.inicio, q.fin_e, a, b):.0f}')
    for q in ev[ev.inversor_num.isin(ivs) & ev.tipo.isin(['FALLA', 'ALARMA']) & (ev.instante >= a) & (ev.instante < b)].itertuples(): H(q.instante, q.fin if q.fin == q.fin else None, 'EVENTO_' + q.tipo, q.inversor_num, '', '', f'evento_id={q.evento_id}; antes={q.valor_antes}; despues={q.valor_despues}')
    for q in it.itertuples(): H(q.ini, q.fi, 'INTERVENCION', '', '', q.estado, f'num={q.intervencion_num}; {q.tipo_mantenimiento}/{q.subtipo}; clase={q.clase}')
    for q in cb[((cb.equipo_num == en) | cb.inversor_num.isin(ivs)) & (cb.detectado_en >= a - pd.Timedelta('3D')) & (cb.detectado_en < b + pd.Timedelta('3D'))].itertuples(): H(q.detectado_en, q.resuelto_en, 'BANDEJA_' + q.tipo, q.inversor_num if q.inversor_num == q.inversor_num else '', q.motivo if q.motivo == q.motivo else '', q.estado, f'cambio_num={q.cambio_num}; prioridad={q.prioridad}')
    for q in movs.itertuples():
        for t, lab in [(q.desde, 'ENTRA'), (q.hasta, 'SALE')]:
            if t != FAR and a <= t < b: H(t, None, 'CAMBIO_CONEXION_CERO', int(q.inversor_num) if q.inversor_num == q.inversor_num else '', '', '', f'{lab} inversor {q.inversor_num} ubicacion {q.ubicacion_id} (movimiento {q.movimiento_num}, fuente {q.fuente})')
    for iv in ivs:
        gi = F[(F.inv == iv) & (F.equipo_num == en) & (F.instante >= a) & (F.instante < b)].instante; full = pd.date_range(max(a, mvc[mvc.inversor_num == iv].desde.min()), min(b, mvc[mvc.inversor_num == iv].hasta.max()) - pd.Timedelta('5min'), freq='5min')
        miss = full.difference(gi)
        if len(miss):
            blk = (pd.Series(miss).diff() != pd.Timedelta('5min')).cumsum()
            for _, s in pd.Series(miss).groupby(blk): H(s.min(), s.max() + pd.Timedelta('5min'), 'HUECO_LECTURAS', iv, '', '', f'ventanas={len(s)}')
DZ = pd.DataFrame(dias_all); save(DZ, 'cero_por_dia.csv'); RS = pd.DataFrame(res); save(RS, 'cero_resumen.csv')
HH = pd.DataFrame(hech).sort_values(['cero', 'desde_col']); save(HH, 'hechos.csv')
chk = DZ[DZ.nivel == 'maquina'].groupby('cero')[['horas', 'kwh', 'arranques']].sum().join(RS.set_index('cero')[['horas_maquina', 'kwh_total', 'arranques']], rsuffix='_r')
M['dias_vs_resumen'] = {k: dict(dif_horas=r.horas - r.horas_maquina, dif_kwh=r.kwh - r.kwh_total, dif_arr=r.arranques - r.arranques_r) for k, r in chk.iterrows()}
mot = DZ[DZ.nivel == 'motor'].groupby('cero').kwh.sum(); M['kwh_motores_vs_total'] = {k: float(mot[k] - RS.groupby('cero').kwh_total.sum()[k]) for k in mot.index}
json.dump(M, open(f'{OUT}/_metricas.json', 'w'), indent=1, default=lambda o: float(o))
f = lambda x, d=1: f'{x:,.{d}f}'.replace(',', 'X').replace('.', ',').replace('X', '.')
L = ['# Cuadres CEROS (5 dias Colombia completos por CERO; hora Colombia)', 'Fuente: paquete crudo vigente (mas reciente por caja, toma y dia). Horas de maquina = una vez por instante (max seg_marcha entre motores); kWh = todos los motores.', '', '| CERO | Periodo | Horas maquina | kWh | Arranques | Crudo = LecInv | Dias = resumen | Nota |', '|---|---|---|---|---|---|---|---|']
for r in RS.itertuples():
    m = M[r.cero]; d = M['dias_vs_resumen'][r.cero]
    L.append(f'| {r.cero} ({r.linea} {r.caja}) | {r.desde_col[:10]}..{(pd.Timestamp(r.hasta_col)-pd.Timedelta("1D")).strftime("%Y-%m-%d")} | {f(r.horas_maquina)} (motores: {r.horas_por_motor}) | {f(r.kwh_total)} | {r.arranques} | filas {m["filas"]}, sin LecInv {m["sin_fila_LecInv"]}, dif seg/wh/arr {m["dif_seg"]}/{m["dif_wh"]}/{m["dif_arr"]}; kWh {f(m["kwh_crudo"],3)} vs {f(m["kwh_LecInv"],3)} | dif h {f(d["dif_horas"],3)}, kWh {f(d["dif_kwh"],3)} | {r.nota or "-"} |')
L += ['', f'Paquetes superados descartados: {nb - len(tom):,} filas de {nb:,}.', 'Detalle de paros, eventos, mantenimiento, producto y lote en `cero_resumen.csv` y `hechos.csv`.']
open(f'{OUT}/CUADRES.md', 'w', encoding='utf-8').write('\n'.join(L) + '\n'); print('\n'.join(L))
