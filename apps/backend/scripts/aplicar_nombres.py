"""Reemplaza nombres viejos de objetos de base por los nuevos (equivalencias.csv). Uso: python aplicar_nombres.py <dir>..."""
import csv, re, sys, pathlib
CSV = pathlib.Path(__file__).resolve().parents[3] / 'docs/fases/F07_implementacion/nombres/equivalencias.csv'
filas = [r for r in csv.DictReader(open(CSV, encoding='utf-8')) if r['nuevo'] != 'BORRAR']
mapa = {}
for r in filas:
    esq, nom = r['actual'].split('.')
    mapa[nom] = (esq, r['nuevo'])
nombres = sorted(mapa, key=len, reverse=True)
alt = '|'.join(re.escape(n) for n in nombres)
# con prefijo (con o sin corchetes)
pref = re.compile(r'(?:\[?(?:dbo|v2)\]?\.)\[?(' + alt + r')\]?(?![A-Za-z0-9_])')
# sin prefijo: solo procedimientos, funciones y vistas (nombres distintivos)
dist = [n for n in nombres if re.match(r'(sp_vx_|fn_vx_|vw_)', n)]
bare = re.compile(r'(?<![A-Za-z0-9_.])(' + '|'.join(re.escape(n) for n in dist) + r')(?![A-Za-z0-9_])')
tot = 0; cambiados = []
for d in sys.argv[1:]:
    for p in pathlib.Path(d).rglob('*.ts'):
        t = p.read_text(encoding='utf-8'); o = t
        t = pref.sub(lambda m: mapa[m.group(1)][1], t)
        t = bare.sub(lambda m: mapa[m.group(1)][1], t)
        if t != o:
            p.write_text(t, encoding='utf-8', newline=''); cambiados.append(str(p))
print(len(cambiados), 'archivos'); print('\n'.join(cambiados))
