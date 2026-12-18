# -*- coding: utf-8 -*-
"""Renombra objetos de base (F07 nombres claros) en database/procedures y database/scripts segun equivalencias.csv.
Uso: python aplicar_nombres.py [--aplicar]   (sin flag: solo informe, no escribe nada)
Genera database/procedures/orden_aplicacion.txt (funciones y vistas antes que procedimientos, por dependencias)."""
import csv, re, sys, glob, os
BASE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
CSV = os.path.normpath(os.path.join(BASE, '..', 'docs/fases/F07_implementacion/nombres/equivalencias.csv'))
APLICAR = '--aplicar' in sys.argv
EXTRA = {'tabla': [('v2.ProduccionLoteConsecutivo', 'produccion.ConsecutivoLote')]}  # SEQUENCE, no esta en el CSV

filas = list(csv.DictReader(open(CSV, encoding='utf-8-sig')))
mapa = {}      # clave minuscula (esquema.nombre viejo) -> (tipo, nuevo)
for f in filas: mapa[f['actual'].lower()] = (f['tipo'], f['nuevo'])
for t, l in EXTRA.items():
    for a, n in l: mapa[a.lower()] = (t, n)
sinesq = {}    # nombre sin esquema -> clave (solo sp_vx_/fn_vx_/vw_, unicos)
for k in mapa:
    esq, nom = k.split('.', 1)
    if esq == 'dbo' and re.match(r'(sp_vx_|fn_vx_|vw_)', nom): sinesq[nom] = k

alts = sorted([re.escape(k.split('.', 1)[1]) for k in mapa], key=len, reverse=True)
PAT = re.compile(r'(?<![\w.\[@#])(?:\[?(dbo|v2)\]?\.)?\[?(' + '|'.join(alts) + r')\]?(?![\w])', re.I)

def repl(m):
    esq, nom = m.group(1), m.group(2)
    if esq:
        k = (esq + '.' + nom).lower()
        if k not in mapa: return m.group(0)
    else:
        k = sinesq.get(nom.lower())
        if not k: return m.group(0)
    nuevo = mapa[k][1]
    return nuevo if nuevo != 'BORRAR' else m.group(0)

def leer(p):
    b = open(p, 'rb').read()
    if b[:2] == b'\xff\xfe': return b.decode('utf-16'), 'utf-16'
    if b[:3] == b'\xef\xbb\xbf': return b[3:].decode('utf-8'), 'utf-8-sig'
    return b.decode('utf-8'), 'utf-8'
def escribir(p, txt, enc):
    if enc == 'utf-16': open(p, 'wb').write(b'\xff\xfe' + txt.encode('utf-16-le'))
    elif enc == 'utf-8-sig': open(p, 'wb').write(b'\xef\xbb\xbf' + txt.encode('utf-8'))
    else: open(p, 'wb').write(txt.encode('utf-8'))

DEF = re.compile(r'CREATE\s+(?:OR\s+ALTER\s+)?(PROCEDURE|PROC|FUNCTION|VIEW)\s+\[?(\w+)\]?\.\[?(\w+)\]?', re.I)
archivos = sorted(glob.glob(os.path.join(BASE, 'procedures', 'R__*.sql')))
info = {}
for p in archivos:
    txt, enc = leer(p)
    defs = [(m.group(1).upper(), (m.group(2) + '.' + m.group(3)).lower()) for m in DEF.finditer(txt)]
    info[p] = (txt, enc, defs)

definidos = {d[1] for v in info.values() for d in v[2]}
print('CSV (no tabla) sin definicion en R__:', [k for k, v in mapa.items() if v[0] != 'tabla' and k not in definidos])
print('Definidos en R__ y no en CSV:', sorted(d for d in definidos if d not in mapa))

# --- nuevo nombre de archivo: esquema.nombre del primer objeto que no sea BORRAR
destino = {}   # ruta vieja -> (nueva ruta | None si se borra)
usados = set()
for p, (txt, enc, defs) in info.items():
    nuevos = [mapa[d[1]][1] for d in defs if d[1] in mapa]
    vivos = [n for n in nuevos if n != 'BORRAR']
    if defs and not vivos: destino[p] = None; continue
    if not vivos: print('SIN OBJETOS RECONOCIDOS:', os.path.basename(p)); destino[p] = p; continue
    nom = 'R__' + vivos[0] + '.sql'
    while nom in usados: nom = nom[:-4] + '_2.sql'
    usados.add(nom); destino[p] = os.path.join(BASE, 'procedures', nom)
renombres = {os.path.basename(p)[:-4]: os.path.basename(d)[:-4] for p, d in destino.items() if d and d != p}
for p, d in destino.items():
    if d is None: print('SE BORRA archivo:', os.path.basename(p))

# --- reemplazo
def reemplazar(txt):
    for v, n in sorted(renombres.items(), key=lambda x: -len(x[0])): txt = txt.replace(v, n)
    return PAT.sub(repl, txt)
for p, (txt, enc, defs) in info.items():
    if destino[p] is None: continue
    nuevo = reemplazar(txt)
    d = destino[p]
    if APLICAR:
        escribir(d, nuevo, enc)
        if d != p: os.remove(p)
    info[p] = (nuevo, enc, defs)
for p, d in destino.items():
    if d is None and APLICAR: os.remove(p)

scripts = [s for s in glob.glob(os.path.join(BASE, 'scripts', '*.sql'))]
for s in scripts:
    txt, enc = leer(s); nuevo = reemplazar(txt)
    if nuevo != txt:
        print('scripts cambia:', os.path.basename(s))
        if APLICAR: escribir(s, nuevo, enc)

# --- orden: funciones y vistas por dependencias, luego procedimientos
objs = []   # (tipo, archivo nuevo, nombres definidos nuevos, texto nuevo)
for p, (txt, enc, defs) in info.items():
    if destino[p] is None: continue
    tipos = {d[0] for d in defs}
    nombres = [mapa[d[1]][1].lower() for d in defs if d[1] in mapa and mapa[d[1]][1] != 'BORRAR']
    rango = 0 if tipos & {'FUNCTION'} else (1 if 'VIEW' in tipos else 2)
    objs.append([rango, os.path.basename(destino[p]), set(nombres), txt])
fv = [o for o in objs if o[0] < 2]; sp = [o for o in objs if o[0] == 2]
def deps(o, grupo):
    r = set()
    for q in grupo:
        if q is o: continue
        if any(re.search(r'(?<![\w.])' + re.escape(n) + r'(?![\w])', o[3], re.I) for n in q[2]): r.add(q[1])
    return r
orden, hechos, pend = [], set(), list(fv)
while pend:
    prog = False
    for o in list(pend):
        dd = deps(o, fv)
        if dd <= hechos: orden.append(o[1]); hechos.add(o[1]); pend.remove(o); prog = True
    if not prog:
        print('CICLO entre funciones/vistas:', [o[1] for o in pend]); orden += [o[1] for o in pend]; break
orden += sorted(o[1] for o in sp)
if APLICAR:
    open(os.path.join(BASE, 'procedures', 'orden_aplicacion.txt'), 'w', encoding='utf-8').write('\n'.join(orden) + '\n')
print('archivos finales:', len(orden), '| funciones+vistas primero:', len(fv))

# --- barrido
BAR = re.compile(r'sp_vx_|fn_vx_|vw_\w*_v2|\bv2\.', re.I)
for carpeta in ('procedures', 'scripts'):
    for p in glob.glob(os.path.join(BASE, carpeta, '*')):
        if not p.lower().endswith(('.sql', '.sh', '.ps1', '.cjs')): continue
        if p.endswith('aplicar_nombres.py'): continue
        try: txt, _ = leer(p)
        except Exception: continue
        if not APLICAR and carpeta == 'procedures': txt = info.get(p, (txt,))[0]
        for i, l in enumerate(txt.splitlines(), 1):
            if BAR.search(l): print('RESTO', os.path.basename(p), i, l.strip()[:140])
