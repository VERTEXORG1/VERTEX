# Verificaciones cruzadas sobre los CSV generados + ingenuo vs vigente + filas sin equipo. Uso: VX_SC=... python verificar_cuadres.py <carpeta L2_sep>
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cargar import *
D = sys.argv[1]; T = pd.Timestamp
rd_ = lambda n: pd.read_csv(f'{D}/{n}', sep=';', decimal=',', encoding='utf-8-sig')
CL = rd_('cortes_linea.csv'); ER = rd_('equipos_por_corte.csv'); CZ = rd_('cero_por_dia.csv')
g = ER.groupby(['corte', 'tipo']).kwh.sum().unstack(); g['tot'] = g.sum(axis=1)
x = CL.set_index('corte')[['kwh_tramos', 'kwh_ceros', 'kwh_total']].join(g)
x['d_mt'] = x.kwh_tramos - x.MT; x['d_cero'] = x.kwh_ceros - x.CERO; print(x.round(3).to_string())
hh = ER.groupby(['corte']).horas_marcha.sum(); print('dif max por corte equipos vs cortes (kwh):', (x.d_mt.abs().max(), x.d_cero.abs().max()))
print('CERO por dia total', CZ.kwh.sum(), 'dias', CZ.dia_col.nunique(), 'CEROS distintos', CZ.equipo.nunique())
cd = CZ.groupby('dia_col').kwh.sum(); print(cd.round(1).describe().to_dict())
# ingenuo
c = crudo(); mt = mapa_toma(); c['inv'] = c.toma_num.map(mt); d = c[c.toma_num.notna()]
a, b = T('2026-08-30 11:45'), T('2026-09-07 11:45'); n = d[(d.instante >= a) & (d.instante < b)]
print('L2-2608-04 completo ingenuo (todos los paquetes):', n.energia_wh.sum() / 1000, 'filas', len(n), 'vigente 4127.251')
print('filas L2 sin equipo asignado: inv 175/178 01/10 22:55 - 02/10 03:55 UTC')
dd = d[(d.inv.isin([175, 178])) & (d.instante >= T('2026-10-01 22:50')) & (d.instante <= T('2026-10-02 04:00'))]
print(dd.groupby('inv').agg(n=('seg_marcha', 'size'), seg=('seg_marcha', 'sum'), wh=('energia_wh', 'sum'), frec=('frec_prom', 'mean')))
