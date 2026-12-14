# Calcula la configuracion de una auditoria desde la base (solo SELECT). Uso: config.py <linea> <mes0_utc> <mes1_utc> <carpeta_scratch>
# Escribe <scratch>/cfg.json e imprime variables de shell (eval). mes = dia 1 05:00Z a dia 1 siguiente 05:00Z (Colombia UTC-5).
import sys, os, json, subprocess, datetime as dt
L, M0, M1, SC = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
env = {k: v for k, v in os.environ.items() if k not in ('SQLCMDUSER', 'SQLCMDPASSWORD')}
def sq(q):
    r = subprocess.run(['sqlcmd', '-E', '-C', '-d', 'VERTEX_V2', '-h', '-1', '-W', '-s', '|', '-Q', 'set nocount on;' + q], env=env, capture_output=True, text=True, encoding='cp850')
    return [l.split('|') for l in r.stdout.strip().splitlines() if l.strip()]
P = lambda s: dt.datetime.fromisoformat(s)
f = lambda d: d.strftime('%Y-%m-%dT%H:%M:%S')
c0, c1 = sq(f'select min(caja_num),max(caja_num) from v2.Cajas where sistema_id={L}')[0]
lastinv = sq(f'select max(inversor_num) from v2.Inversores where caja_num={c1}')[0][0]
data_end = P(sq(f"select convert(varchar(19),max(instante),126) from v2.LecturasInversor5min where inversor_num={lastinv}")[0][0])
lots = [(r[0], P(r[1]), P(r[2]) if len(r) > 2 and r[2] not in ('', 'NULL') else None) for r in sq(f"select codigo,convert(varchar(19),inicio_real,126),isnull(convert(varchar(19),fin_real,126),'') from v2.ProduccionLotes where sistema_id={L} order by inicio_real")]
m0, m1, DE = P(M0), P(M1), data_end + dt.timedelta(minutes=5)
fe = lambda l: l[2] or DE
touch = [l for l in lots if l[1] < m1 and fe(l) > m0]
prev = [l for l in lots if fe(l) <= m0]; nxt = [l for l in lots if l[1] >= m1]
ea = (prev[-1][2] if prev else touch[0][1]) - dt.timedelta(days=1)
eb = max([fe(touch[-1])] + ([nxt[0][1]] if nxt else [])) + dt.timedelta(days=1)
ea = ea.replace(hour=0, minute=0, second=0); eb = min(eb, DE)
meses = ['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre']
mn = meses[(m0 - dt.timedelta(hours=5)).month - 1]
cfg = dict(linea=L, sistema_id=L, caja_min=int(c0), caja_max=int(c1), mes0=f(m0), mes1=f(m1), mes_nombre=mn, anio=(m0 - dt.timedelta(hours=5)).year, data_end=f(data_end),
           ext_a=f(ea), ext_b=f(eb), medidor=f'MED-L{L}', lotes_toca=[l[0] for l in touch], lote_previo=prev[-1][0] if prev else None, lote_siguiente=nxt[0][0] if nxt else None)
os.makedirs(SC, exist_ok=True); json.dump(cfg, open(f'{SC}/cfg.json', 'w'), indent=1)
for k in ('sistema_id', 'caja_min', 'caja_max', 'ext_a', 'ext_b', 'mes0', 'mes1'): print(f'export {k.upper()}="{cfg[k]}"')
