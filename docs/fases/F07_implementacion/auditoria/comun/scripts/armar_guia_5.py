"""Arma AUD/GUIA_PRUEBAS_5_LINEAS.xlsx: crudo (CSV de cada linea y de CEROS) contra lo que entrega VERTEX (comparacion/vertex_valores.csv).
Uso: python armar_guia_5.py   (sin argumentos). Las diferencias nuevas (D-17...) viven en comun/scripts/diferencias_nuevas.json."""
import csv, json, re, unicodedata
from collections import Counter
from datetime import datetime, timedelta
from pathlib import Path
from openpyxl import Workbook
from openpyxl.formatting.rule import CellIsRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter as L
from openpyxl.worksheet.datavalidation import DataValidation

AUD = Path(__file__).resolve().parent.parent.parent
SALIDA = AUD / 'GUIA_PRUEBAS_5_LINEAS.xlsx'
TARIFA = 650


def leer(ruta):
    with open(ruta, encoding='utf-8-sig', errors='replace', newline='') as f:
        return list(csv.DictReader(f, delimiter=';'))


def num(t):
    try:
        return float(str(t).replace(',', '.')) if t not in ('', None) else None
    except ValueError:
        return None


def asc(s):
    return re.sub(r'[^a-z]', '', unicodedata.normalize('NFD', str(s).lower()).encode('ascii', 'ignore').decode())


def conv(v):
    if v in ('', None):
        return None
    try:
        return float(v)
    except ValueError:
        return v


VX = {}
for r in leer(AUD / 'comparacion' / 'vertex_valores.csv'):
    cs = r['caso']
    if cs.startswith('CERO-'):
        cs = cs[:8] + '|' + r['desde']
    VX[(cs, r['contexto'], r['pestana'], r['clave'])] = conv(r['valor'])


def vx(caso, ctx, pest, clave):
    return VX.get((caso, ctx, pest, clave))


def fch(d):
    return f'{d[8:10]}/{d[5:7]}/{d[:4]}'


LINEAS = [
    dict(n=6, dir='L6_ago', caso='Línea 6 · agosto', d0='2026-08-01', d1='2026-08-31', mes='agosto'),
    dict(n=2, dir='L2_sep', caso='Línea 2 · septiembre', d0='2026-09-01', d1='2026-09-30', mes='septiembre'),
    dict(n=3, dir='L3_oct', caso='Línea 3 · octubre', d0='2026-10-01', d1='2026-10-31', mes='octubre'),
    dict(n=5, dir='L5_nov', caso='Línea 5 · noviembre', d0='2026-11-01', d1='2026-11-30', mes='noviembre'),
    dict(n=4, dir='L4_dic', caso='Línea 4 · diciembre', d0='2026-12-01', d1='2026-12-11', mes='diciembre'),
]
AZUL, GRIS, AMAR = '1F3864', 'F2F2F2', 'FFF9E5'
borde = Border(*[Side(style='thin', color='D9D9D9')] * 4)
blanco = Font(name='Calibri', bold=True, color='FFFFFF', size=11)
envolver = Alignment(wrap_text=True, vertical='top')
wb = Workbook()
P = []


def t(caso, pr, pest, mod, paso, dato, crudo, vert, tol, uni, nota='', obs=''):
    P.append(dict(caso=caso, pr=pr, pest=pest, mod=mod, paso=paso, dato=dato, crudo=crudo, vert=vert, tol=tol, uni=uni, nota=nota, obs=obs))


def veredicto(crudo, vert, tol):
    if crudo is None or vert is None:
        return 'Sin dato'
    if isinstance(crudo, (int, float)) and isinstance(vert, (int, float)):
        return 'Conforme' if abs(vert - crudo) <= (tol or 0) + 0.0001 else 'No conforme'
    return 'Conforme' if str(crudo).strip().lower() == str(vert).strip().lower() else 'No conforme'


def agrupar(eq, corte):
    o = {}
    for r in eq:
        if r['corte'] != corte or r['tipo'] != 'CERO':
            continue
        e = o.setdefault(r['equipo'], dict(kwh=0, h=0, arr=0, caja=set(), n=0, fa=[], ca=[], cm=0, t=0))
        e['kwh'] += num(r['kwh']) or 0
        e['h'] = max(e['h'], num(r['horas_marcha']) or 0)
        e['arr'] = max(e['arr'], num(r['arranques']) or 0)
        e['caja'].add(r['caja'])
        e['n'] += 1
        if num(r['frec_prom_Hz']):
            e['fa'].append(num(r['frec_prom_Hz']))
        if num(r['corr_prom_A']):
            e['ca'].append(num(r['corr_prom_A']))
        e['t'] = max(e['t'], num(r['temp_max_C']) or 0)
    return o


FMT = '%Y-%m-%d %H:%M'


def minutos_clip(desde, hasta, a, b):
    i = max(datetime.strptime(desde, FMT), a)
    z = min(datetime.strptime(hasta, FMT) if hasta else b, b)
    return max(0, (z - i).total_seconds() / 60)


DATOS = {}
# Recalculado en la base con la misma regla en todas las lineas: paros recortados al periodo, medidor, m2 de planta, CERO por mes.
CC = json.loads((AUD / 'comparacion' / 'crudo_comprobado.json').read_text(encoding='utf-8'))
for Lc in LINEAS:
    base = AUD / Lc['dir']
    caso = Lc['caso']
    n = Lc['n']
    cortes = {r['corte']: r for r in leer(base / 'cortes_linea.csv')}
    eq = leer(base / 'equipos_por_corte.csv')
    red = leer(base / 'red_por_caja.csv')
    hechos = leer(base / 'hechos.csv')
    MES = next(k for k in cortes if k.startswith('Mes '))
    d0, d1 = Lc['d0'], Lc['d1']
    sd = f'Dashboard: Desde {fch(d0)}, Hasta {fch(d1)}.'
    ce = {k: v for k, v in agrupar(eq, MES).items() if k.startswith('CERO-')}
    m = cortes[MES]
    DATOS[caso] = dict(cortes=cortes, eq=eq, hechos=hechos, MES=MES, ce=ce)
    CM = 'mes'
    E1 = sd + f' Árbol en Línea {n}. Energía y costos › Flujo de energía › Por mes › Agregar equipos.'
    k_ce, k_tr, k_li = num(m['kwh_ceros']), num(m['kwh_tramos']), num(m['kwh_total'])

    def g(pest, clave, caso=caso):
        return vx(caso, CM, pest, clave)

    t(caso, 1, 'Energía y costos', 'Línea · mes', E1, 'Total marcado (CEROS y tramos)', k_li, (g('Energía y costos', 'ceros.kwh') or 0) + (g('Energía y costos', 'tramos.kwh') or 0), 0.1, 'kWh', '', 'La pantalla suma CEROS + tramos al marcarlos (cálculo del navegador); VERTEX entrega cada parte.')
    t(caso, 1, 'Energía y costos', 'CEROS · mes', E1, 'CEROS: total', k_ce, g('Energía y costos', 'ceros.kwh'), 0.1, 'kWh')
    t(caso, 1, 'Energía y costos', 'Tramos · mes', E1, 'Tramos de correa: total', k_tr, g('Energía y costos', 'tramos.kwh'), 0.1, 'kWh')
    t(caso, 2, 'Energía y costos', 'CEROS · mes', E1, 'CEROS: cantidad', len(ce), g('Energía y costos', 'ceros.cantidad'), 0, 'equipos')
    t(caso, 2, 'Energía y costos', 'Tramos · mes', E1, 'Tramos de correa: cantidad', 20, g('Energía y costos', 'tramos.cantidad'), 0, 'equipos')
    for c, v in sorted(ce.items()):
        t(caso, 1, 'Energía y costos', 'CERO · mes', E1 + ' Abre la flecha de CEROS.', f'{c}: kWh', v['kwh'], g('Energía y costos', f'cero.{c}.kwh'), 0.1, 'kWh')
    for r in sorted((r for r in eq if r['corte'] == MES and r['tipo'] != 'CERO'), key=lambda r: r['equipo']):
        t(caso, 2, 'Energía y costos', 'Tramo · mes', E1 + ' Abre la flecha de Tramos de correa.', f"{r['equipo']} (caja {r['caja']}): kWh", num(r['kwh']), g('Energía y costos', f"tramo.{r['equipo']}.kwh"), 0.1, 'kWh')
    med = CC['medidor'][str(n)]
    t(caso, 2, 'Energía y costos', 'Línea · mes', sd + f' Energía y costos › Medidores, fila MED-L{n}.', f'MED-L{n}: kWh del mes', med, g('Energía y costos', 'medidor.primera_lectura_mes') or 0, 1, 'kWh', 'D-03', f'Crudo = suma de las semanas del medidor. Marca {med / k_li:.2f} veces lo que suman los equipos: viene de la siembra.')
    t(caso, 2, 'Energía y costos', 'Línea · mes', sd + ' Energía y costos › Costo de oportunidad › Informe mensual.', f'L{n}: kWh', k_ce, g('Energía y costos', 'informe.kwh'), 0.1, 'kWh')
    t(caso, 2, 'Energía y costos', 'Línea · mes', sd + ' Energía y costos › Costo de oportunidad › Informe mensual.', f'L{n}: Energía ($), a $ {TARIFA} el kWh', round(k_ce * TARIFA), g('Energía y costos', 'informe.energiaCop'), 100, '$')
    todos = sorted(k[:-9] for k in cortes if k.endswith(' completo'))
    t(caso, 1, 'Energía y costos', 'Producto', sd + ' Energía y costos › Por lote / producto.', 'Lotes que ofrece la lista', ' '.join(todos), g('Energía y costos', 'lotes_en_lista'), None, '', 'D-02')
    for k in sorted(cortes):
        if not k.endswith(' completo'):
            continue
        cod = k[:-9]
        c = cortes[k]
        a, z = c['desde_col'][:10], c['hasta_col'][:10]
        cx = f'lote {cod}'
        S = f'Dashboard: Desde {fch(a)}, Hasta {fch(z)}. Producción › Flujo, fila L{n}.'
        mod = f"Producto · {c['producto']}"

        def gl(pest, clave, caso=caso, cx=cx):
            return vx(caso, cx, pest, clave)

        t(caso, 1, 'Producción', mod, S, 'Lote que muestra la fila', cod, gl('Producción', 'flujo.lote'), None, '')
        t(caso, 1, 'Producción', mod, S, 'Producto', c['producto'], gl('Producción', 'flujo.producto'), None, '')
        t(caso, 1, 'Producción', mod, S, 'kWh de la línea (CEROS y tramos)', num(c['kwh_total']), gl('Producción', 'flujo.kwh'), 1, 'kWh', 'D-05')
        t(caso, 1, 'Producción', mod, S, 'm² (piezas contadas × tamaño)', num(c['m2']), gl('Producción', 'flujo.m2Total'), 100, 'm²', 'D-18' if cod == 'L4-2612-02' else '')
        t(caso, 1, 'Producción', mod, S, 'kWh / m²', num(c['kwh_por_m2']), gl('Producción', 'flujo.kwhPorM2'), 0.001, 'kWh/m²', 'D-18' if cod == 'L4-2612-02' else '')
        hp = num(c['horas_con_piezas'])
        ppm = num(c['piezas']) / (hp * 60) if hp else None
        t(caso, 2, 'Producción', mod, S, 'Piezas por minuto', ppm, gl('Producción', 'flujo.ppm'), 1.2, 'piezas/min', 'D-12')

        def ff(s):
            return f'{s[8:10]}/{s[5:7]} {s[11:16]}'

        di, dfn = gl('Producción', 'detalle.inicio'), gl('Producción', 'detalle.fin')
        t(caso, 1, 'Producción', mod, S + ' Clic en la fila › Proceso del lote.', 'Inicio → fin', f"{ff(c['desde_col'])} → {ff(c['hasta_col'])}", f'{ff(di)} → {ff(dfn)}' if di and dfn else None, None, '', 'D-18' if cod == 'L4-2612-02' else '')
        for x, v in sorted(agrupar(eq, k).items(), key=lambda z: -z[1]['kwh']):
            if not v['h']:
                continue
            d = 'D-01' if v['n'] > 1 else ''
            S2 = S + ' Clic en la fila › tabla de CEROS.'
            t(caso, 1, 'Producción', f"CERO · {c['producto']}", S2, f'{x}: kWh', v['kwh'], gl('Producción', f'detalle.{x}.kwh'), 1, 'kWh')
            t(caso, 2, 'Producción', f"CERO · {c['producto']}", S2, f'{x}: horas', v['h'], gl('Producción', f'detalle.{x}.horas'), 0.1, 'h', d)
            t(caso, 2, 'Producción', f"CERO · {c['producto']}", S2, f'{x}: arranques', v['arr'], gl('Producción', f'detalle.{x}.arranques'), 0, '', d)
    t(caso, 1, 'Producción', 'Planta · mes', sd + ' Producción › Flujo.', 'Caja «m² del mes» (todas las líneas)', CC['m2_planta'][str(n)], g('Producción', 'flujo.m2Total_planta'), 100, 'm²', 'D-04', f"Solo la Línea {n} hizo {num(m['m2']):.0f} m².")
    t(caso, 2, 'Producción', 'Línea · mes', sd + ' Producción › Lotes y cierre.', f'Lotes de L{n} en la tabla', len(todos), g('Producción', 'lotes_de_la_linea_en_tabla'), 0, 'lotes')
    DS = sd + ' Elige el CERO en el árbol. Unidad: Horas. Período: Todo.'
    mttos = [r for r in hechos if r['tipo'] == 'INTERVENCION']
    ce_d = {c: v for c, v in ce.items() if v['h'] > 0 or g('Dashboard', f'{c}.encendido_mas_evento') is not None}
    for c, v in sorted(ce_d.items()):
        t(caso, 1, 'Dashboard', 'CERO · mes', DS, f'{c}: Encendido + Evento (suma las dos)', v['h'], g('Dashboard', f'{c}.encendido_mas_evento'), 1, 'h', 'D-09' if len(v['caja']) > 1 else '')
    a = datetime.strptime(d0, '%Y-%m-%d')
    b = datetime.strptime(d1, '%Y-%m-%d') + timedelta(days=1)
    for r in mttos:
        c = r['equipo']
        hh = minutos_clip(r['desde_col'], r['hasta_col'], a, b) / 60
        mn = re.search(r'num=(\d+)', r['detalle'])
        if hh > 0 and c in ce:
            t(caso, 1, 'Dashboard', 'CERO · mes', DS + f' {c}.', f'{c}: Mantenimiento (orden {mn.group(1) if mn else ""})', round(hh, 2), g('Dashboard', f'{c}.mantenimiento'), 1, 'h')
    cm_ = max(ce, key=lambda c: ce[c]['h'])
    v = ce[cm_]
    EQ = sd + f' {cm_} en el árbol. Equipos › Resumen.'
    t(caso, 1, 'Equipos', 'CERO · mes', EQ, 'Horas en marcha · período', v['h'], vx(caso, CM, 'Equipos', f'{cm_}.horasMarcha'), 0.1, 'h', 'D-01')
    t(caso, 1, 'Equipos', 'CERO · mes', EQ, 'Energía del período', v['kwh'], vx(caso, CM, 'Equipos', f'{cm_}.energiaKwh'), 0.2, 'kWh')
    if v['fa']:
        t(caso, 2, 'Equipos', 'CERO · mes', EQ, 'Frecuencia en «Ahora» (promedio de los motores)', sum(v['fa']) / len(v['fa']), vx(caso, CM, 'Equipos', f'{cm_}.frecuenciaHz'), 0.3, 'Hz', 'D-11')
        t(caso, 2, 'Equipos', 'CERO · mes', EQ, 'Corriente en «Ahora» (promedio de los motores)', sum(v['ca']) / len(v['ca']) if v['ca'] else None, vx(caso, CM, 'Equipos', f'{cm_}.corrienteA'), 0.2, 'A', 'D-11')
    t(caso, 2, 'Equipos', 'CERO · mes', sd + f' {cm_} en el árbol. Equipos › Toma, rol y lugar.', 'Lugar vigente', ' '.join(sorted(v['caja'])), vx(caso, CM, 'Equipos', f'{cm_}.lugar'), None, '')
    MN = sd + ' Mantenimiento › Ciclo: SAP y horas. Botón del mes.'
    hb = sum(vv['h'] for vv in ce.values())
    cor = [r for r in mttos if r['equipo'] in ce and 'CORRECTIVO' in r['detalle'] and r['desde_col'][:7] == d0[:7]]
    t(caso, 1, 'Mantenimiento', 'Línea · mes', MN, f'L{n}: horas de marcha', hb, g('Mantenimiento', 'kpi.linea.horasMarcha'), 1, 'h', 'D-07')
    t(caso, 1, 'Mantenimiento', 'Línea · mes', MN, f'L{n}: fallas (órdenes correctivas del mes)', len(cor), g('Mantenimiento', 'kpi.linea.fallas'), 0, 'fallas', 'D-07')
    cerr = [r for r in cor if r['hasta_col']]
    if cerr:
        hs = [(datetime.strptime(r['hasta_col'], FMT) - datetime.strptime(r['desde_col'], FMT)).total_seconds() / 3600 for r in cerr]
        t(caso, 1, 'Mantenimiento', 'Línea · mes', MN, f'L{n}: tiempo de reparación (MTTR)', round(sum(hs) / len(hs), 2), (g('Mantenimiento', 'kpi.linea.mttr') if g('Mantenimiento', 'kpi.linea.mttr') is not None else 'vacío'), 0.5, 'h', 'D-08')
    for c, vv in sorted(ce_d.items()):
        t(caso, 2, 'Mantenimiento', 'CERO · mes', MN, f'{c}: horas de marcha', vv['h'], g('Mantenimiento', f'kpi.{c}.horasMarcha'), 1, 'h', 'D-01' if vv['n'] > 1 else '')
    BP = sd + f' Árbol en Línea {n}, CERO «todos». Bandeja › Pareto.'
    pc = {asc(k): [k, v] for k, v in CC['pareto'][str(n)].items()}
    vp = {}
    for (cs, cx_, ps, k), val in VX.items():
        if cs == caso and cx_ == CM and ps == 'Bandeja' and k.startswith('pareto.'):
            nm = k[len('pareto.'):]
            vp[asc(nm)] = (nm, val)
    for k2 in sorted(set(pc) | set(vp), key=lambda x: -((vp.get(x, ('', 0))[1]) or 0)):
        nom = vp[k2][0] if k2 in vp else pc[k2][0]
        t(caso, 1, 'Bandeja', 'Línea · mes', BP, f'{nom}: minutos', round(pc[k2][1]) if k2 in pc else 0, vp[k2][1] if k2 in vp else 0, 5, 'min', 'D-13', 'Crudo = minutos de los paros dentro del mes (los abiertos cuentan hasta fin de mes).')
    adv = [r for r in hechos if r['tipo'] == 'BANDEJA_ADVERTENCIA' and r['desde_col'][:7] == d0[:7]]
    t(caso, 2, 'Bandeja', 'Línea · mes', sd + f' Árbol en Línea {n}. Bandeja › Pendientes.', 'Casos de advertencia en el mes', len(adv), g('Bandeja', 'casos.adv'), 0, 'casos', 'D-14')
    PL = sd + f' Árbol en Línea {n}. Planta, tabla de cajas.'
    for c, vv in sorted(ce.items()):
        mov = len(vv['caja']) > 1
        t(caso, 1 if mov else 2, 'Planta', 'Línea · mes', PL, f'{c}: caja', ' '.join(sorted(vv['caja'])), g('Planta', f'caja.{c}') or 'no aparece en la línea', None, '', 'D-09' if mov or not g('Planta', f'caja.{c}') else '', 'Se compara el lugar de hoy con el del mes.' if mov else '')
    RD = sd + ' Red y nodos, tabla RSSI por nodo.'
    for r in red:
        cj = r['caja']
        t(caso, 2, 'Red y nodos', 'Caja · mes', RD, f'{cj}: RSSI promedio', num(r['rssi_prom_dbm']), g('Red y nodos', f'{cj}.rssiProm'), 0.6, 'dBm')
        t(caso, 2, 'Red y nodos', 'Caja · mes', RD, f'{cj}: RSSI mínimo', num(r['rssi_min_dbm']), g('Red y nodos', f'{cj}.rssiMin'), 0.6, 'dBm')
    t(caso, 1, 'Árbol', 'Línea · mes', 'Pie del árbol, Señales, con la línea elegida.', 'ESP32 con señal', sum(1 for r in red if (num(r['ventanas_recibidas']) or 0) > 0), g('Árbol', 'arbol.nodosConSenal'), 0, 'nodos', 'D-17' if n == 5 else 'D-16')

VENT = leer(AUD / 'CEROS' / 'cero_resumen.csv')
DIAS = leer(AUD / 'CEROS' / 'cero_por_dia.csv')
LINEAMES = {'2026-08': 'Línea 6 · agosto', '2026-09': 'Línea 2 · septiembre', '2026-10': 'Línea 3 · octubre', '2026-11': 'Línea 5 · noviembre', '2026-12': 'Línea 4 · diciembre'}
NOMMES = {'07': 'julio', '08': 'agosto', '09': 'septiembre', '10': 'octubre', '11': 'noviembre', '12': 'diciembre'}
VENTCASOS = []
for v in VENT:
    c = v['cero']
    a, zx = v['desde_col'][:10], v['hasta_col'][:10]
    z = (datetime.strptime(zx, '%Y-%m-%d') - timedelta(days=1)).strftime('%Y-%m-%d')
    caso = f'{c} · {a[8:10]}–{z[8:10]}/{a[5:7]}' if a[5:7] == z[5:7] else f'{c} · {a[8:10]}/{a[5:7]}–{z[8:10]}/{z[5:7]}'
    VENTCASOS.append((caso, c, a, z, v))
    cx = 'ventana'
    S = f'Dashboard: Desde {fch(a)}, Hasta {fch(z)}. {c} en el árbol (si está fuera de línea: Fuera de línea › Disponibles o Banco).'
    hm, kw = num(v['horas_maquina']), num(v['kwh_total'])
    dos = 'D-01' if int(num(v['n_motores']) or 1) > 1 else ''

    def g(pest, clave, caso=c + '|' + a):
        return vx(caso, cx, pest, clave)

    t(caso, 1, 'Dashboard', 'CERO · 5 días', S + ' Unidad: Horas. Período: Todo.', f'{c}: Encendido + Evento', hm, g('Dashboard', f'{c}.encendido_mas_evento'), 1, 'h')
    t(caso, 1, 'Equipos', 'CERO · 5 días', S + ' Equipos › Resumen.', 'Horas en marcha · período', hm, g('Equipos', f'{c}.horasMarcha'), 0.1, 'h', dos)
    t(caso, 1, 'Equipos', 'CERO · 5 días', S + ' Equipos › Resumen.', 'Energía del período', kw, g('Equipos', f'{c}.energiaKwh'), 0.2, 'kWh')
    t(caso, 1, 'Energía y costos', 'CERO · 5 días', S + ' Energía y costos › Por mes › Agregar equipos › CEROS.', f'{c}: kWh (anota si la pantalla muestra los 5 días o todo el mes)', kw, g('Energía y costos', f'cero.{c}.kwh'), 0.2, 'kWh')
    t(caso, 2, 'Energía y costos', 'CERO · 5 días', S + ' Energía y costos › Por mes › Agregar equipos › CEROS.', f'{c}: horas', hm, g('Energía y costos', f'cero.{c}.horas'), 0.2, 'h', dos)
    cand = []
    for p in v['producto_lote'].split('; '):
        mm = re.match(r'(\S+) \((.+?) \d+x\d+\) ([\d.]+) h', p)
        if mm:
            cand.append((float(mm.group(3)), mm.group(1), mm.group(2)))
    cand.sort(reverse=True)
    t(caso, 2, 'Producción', 'CERO · 5 días', S + f' Producción › Flujo, fila L{v["linea"][1:]}.', 'Producto del período (el lote con más horas en las fechas)', f'{cand[0][1]} · {cand[0][2]}' if cand else None, g('Producción', 'producto_del_periodo'), None, '', '', 'El crudo viene de las horas por lote.')
    for ms in sorted({a[:7], z[:7]}):
        lc = LINEAMES.get(ms)
        cxm = f'ventana · mes {ms}'
        NM = NOMMES[ms[5:7]]
        crudo_k, crudo_h = CC['ceros_mes'].get(f'{c}|{ms}', [0, 0])

        def gm(pest, clave, caso=c + '|' + ms + '-01', cxm=cxm):
            return vx(caso, cxm, pest, clave)

        SM = f'Dashboard: Desde 01/{ms[5:7]}/2026, Hasta fin de {NM}. {c} en el árbol.'
        o = 'Diciembre: del 1 al 11.' if ms == '2026-12' else ''
        t(caso, 2, 'Energía y costos', f'CERO · mes de {NM}', SM + ' Energía y costos › Por mes › CEROS.', f'{c}: kWh del mes de {NM}', crudo_k, gm('Energía y costos', f'cero.{c}.kwh_mes'), 0.1, 'kWh', '', o)
        t(caso, 2, 'Mantenimiento', f'CERO · mes de {NM}', SM + ' Mantenimiento › Ciclo.', f'{c}: horas de marcha de {NM}', crudo_h, gm('Mantenimiento', f'kpi.{c}.horasMarcha_mes'), 1, 'h', '', o)
        t(caso, 2, 'Dashboard', f'CERO · mes de {NM}', SM + ' Unidad: Horas. Período: Todo.', f'{c}: Encendido + Evento de {NM}', crudo_h, gm('Dashboard', f'mes.{c}.encendido_mas_evento'), 1, 'h', '', o)

for p in P:
    if p['caso'].startswith('CERO-') and p['vert'] is None and p['crudo'] == 0:
        p['vert'], p['obs'] = 0, 'VERTEX no lo muestra o deja el dato vacío: equivale a 0.'

DIF = [
    ('D-01', 'Equipos · Producción', 'En los CEROS de dos motores las horas se suman dos veces.', 'CERO-053: 7.776 h de ciclo; 382,5 h en Solera; «Horas en marcha» 720,0', '3.888 h; 191,2 h; 711,1 h', 'Alta', 'Contar la máquina una vez por instante, como ya hace Mantenimiento.', 'Detalle del lote: produccion/c3.service.ts (suma de horas por motor); resumen de Equipos'),
    ('D-02', 'Energía › Por lote / producto', 'La lista de lotes retrocede solo hasta el mes anterior y no deja elegir los lotes del mes elegido.', 'Lista de julio', 'Lotes del mes elegido', 'Alta', 'Conservar la lista del período y no cambiarla al elegir un lote.', 'energia.service.ts:139 (ventanaMeses) y leerLotes'),
    ('D-03', 'Energía › Medidores', 'El medidor muestra solo la lectura fechada el día 1 del mes, no la suma de las semanas.', 'MED-L2 sep.: 4.963 kWh', '23.413,6 kWh', 'Alta', 'Pedir las lecturas hasta el fin del mes (hoy el límite es el día 1) y sumarlas.', 'energia.service.ts:156 (límite = día 1 del último mes) y frontend energiaSvg.ts:242 (toma la primera lectura del mes)'),
    ('D-04', 'Producción › Flujo', 'La caja «m² del mes» suma un solo lote por línea, no el mes.', '264.000 m² en toda la planta', 'Solo la Línea 2 hizo 246.389 m² en el mes', 'Alta', 'Sumar lo producido en el período o cambiar el rótulo.', 'produccion/c3.service.ts (flujo.m2Total)'),
    ('D-05', 'Producción › Flujo', 'El rótulo dice «kWh de CEROS», pero la cifra incluye los tramos.', 'Solera: 4.541 kWh', 'CEROS 1.196,7 + tramos 3.344,0 = 4.540,6', 'Media', 'Cambiar el rótulo a «kWh de la línea», o separar las dos cifras.', 'frontend modules/c3/produccion (rótulo)'),
    ('D-06', 'Producción › Flujo', 'Si el lote cruza de mes y las fechas solo tocan un mes, divide los kWh de ese mes entre los m² del lote completo.', 'Cervino con 02–06/09: 0,047', '0,061', 'Alta', 'Usar siempre los kWh del lote completo.', 'produccion/c3.service.ts (m2DelLote y kWh por mes)'),
    ('D-07', 'Mantenimiento › por línea', 'La línea deja fuera al CERO que falló y salió de ella en el mes.', 'L2: 3.725 h y 0 fallas', '4.163 h y 1 falla', 'Alta', 'Asignar horas y fallas a la línea donde estaba el equipo en ese momento.', 'mantenimiento.service.ts leerKpi (agrupa por la ubicación de hoy)'),
    ('D-08', 'Mantenimiento › MTTR', 'Sale vacío aunque hubo un correctivo cerrado sin fecha de regreso a línea.', '—', '168,0 h', 'Media', 'Si no regresa a línea, contar hasta el cierre de la orden.', 'mantenimiento.service.ts leerKpi (MTTR)'),
    ('D-09', 'Planta · árbol · Dashboard', 'La ubicación es la de hoy, no la del período elegido.', 'L2-C09: CERO-055', 'En septiembre estaba el CERO-069', 'Alta', 'Tomar la ubicación en la fecha final del período.', 'periodo.service.ts leerMomento y arbol.repository.ts'),
    ('D-10', 'Mantenimiento › mapa', 'Los círculos mostraban un número interno y no el código del CERO.', '162', 'CERO-010', 'Alta', 'Ya corregida en la app (códigos y todos dibujados).', 'Corregida en la app'),
    ('D-11', 'Equipos › «Ahora · inversor»', 'Dice «Ahora», pero es el promedio del período y mezcla los dos motores.', '50,1 Hz · 1,5 A', 'Última lectura: 51,1 Hz y 48,6 Hz', 'Media', 'Mostrar la última lectura por motor, o cambiar el rótulo.', 'equipos/ficha.service.ts (senales)'),
    ('D-12', 'Producción › Flujo', 'Las piezas por minuto son el promedio del período, no del lote que se muestra al lado.', 'Todo septiembre: 24', 'Solera: 32,8', 'Media', 'Calcularlas con las fechas del lote.', 'produccion/c3.service.ts (ppm)'),
    ('D-13', 'Bandeja › Pareto', 'No cuenta el paro que empezó antes del período y siguió abierto; los minutos de «Stand-by» y «Sin clasificar» tampoco cuadran.', 'Sin señal Wi-Fi: 5.400 min', '48.600 min', 'Media', 'Contar los minutos que caen dentro del período.', 'bandeja.service.ts calcularPareto (línea 191)'),
    ('D-14', 'Bandeja', 'Cada ventana de 5 minutos con sobrecarga es una advertencia distinta.', '3.225 advertencias en la Línea 2', '8 casos', 'Media', 'Agrupar las seguidas en un solo caso, como hace el Dashboard.', 'bandeja.service.ts armarCaso / bandeja.repository.ts'),
    ('D-15', 'Gráficas', 'Solo deja ver el mes en curso (diciembre).', 'No hay septiembre', '—', 'Informativa', 'Se prueba con la Línea 4 en diciembre.', 'frontend modules/c3/graficas'),
    ('D-16', 'Árbol › Señales', 'ESP32 y Wi-Fi en rojo: se comparaban con la hora actual.', '0/50 nodos', 'Todas las cajas transmitieron', 'Alta', 'Ya corregida en la app (se compara con la fecha de los datos).', 'Corregida en la app'),
]
NUEVAS = []
extra = AUD / 'comun' / 'scripts' / 'diferencias_nuevas.json'
if extra.exists():
    NUEVAS = json.loads(extra.read_text(encoding='utf-8'))
DIF += [tuple(x[:8]) for x in NUEVAS]

res_p = [veredicto(p['crudo'], p['vert'], p['tol']) for p in P]
ESTADO = {}
for d in DIF:
    did = d[0]
    ESTADO[did] = {}
    for Lc in LINEAS:
        caso = Lc['caso']
        pr_ = [(p, r) for p, r in zip(P, res_p) if p['caso'] == caso and p['nota'] == did]
        if did in ('D-10', 'D-16'):
            e = 'Corregida'
        elif did == 'D-15':
            e = 'No aplica' if Lc['n'] == 4 else 'Vigente'
        elif pr_:
            e = 'Vigente' if any(r == 'No conforme' for _, r in pr_) else 'No se vio en esta línea'
        else:
            e = 'Sin comprobar: mírala en pantalla'
        if did in ('D-02', 'D-05', 'D-06', 'D-11'):
            e = 'Vista en la Línea 2; mírala en pantalla' if Lc['n'] != 2 else 'Vigente'
        ESTADO[did][caso] = e
for x in NUEVAS:
    for k, v in x[8].items():
        ESTADO[x[0]][k] = v


def hoja(titulo, cab, anchos):
    ws = wb.create_sheet(titulo)
    for j, (c, a) in enumerate(zip(cab, anchos), 1):
        x = ws.cell(1, j, c)
        x.font, x.fill, x.border = blanco, PatternFill('solid', fgColor=AZUL), borde
        x.alignment = Alignment(wrap_text=True, vertical='center', horizontal='center')
        ws.column_dimensions[L(j)].width = a
    ws.row_dimensions[1].height = 32
    ws.freeze_panes = 'A2'
    ws.sheet_view.showGridLines = False
    return ws


def fila(ws, vals, fm=None):
    r = ws.max_row + 1
    for j, v in enumerate(vals, 1):
        c = ws.cell(r, j, v)
        c.border, c.alignment = borde, envolver
        if fm and fm.get(j):
            c.number_format = fm[j]
    return r


cab = ['ID', 'Prioridad', 'Caso', 'Pestaña', 'Modalidad', 'Qué hacer', 'Dato que debes mirar', 'Valor crudo', 'VERTEX entrega (auditoría)', 'Diferencia', 'Tolerancia', 'Unidad',
       'Resultado de la auditoría', 'Lo que viste', 'Tu veredicto', 'Resultado final', 'Observación', 'Nota']
ws = hoja('Pruebas', cab, [11, 9, 22, 17, 20, 50, 40, 16, 16, 12, 10, 9, 15, 14, 16, 15, 34, 8])
pref = {'Energía y costos': 'ENE', 'Producción': 'PRO', 'Dashboard': 'DAS', 'Equipos': 'EQU', 'Mantenimiento': 'MAN', 'Bandeja': 'BAN', 'Planta': 'PLA', 'Red y nodos': 'RED', 'Árbol': 'ARB'}
casos_orden = [Lc['caso'] for Lc in LINEAS] + [x[0] for x in VENTCASOS]
cod_caso = {Lc['caso']: f'L{Lc["n"]}' for Lc in LINEAS}
for caso, c, a, z, v in VENTCASOS:
    cod_caso[caso] = 'C' + c[-3:] + a[5:7] + a[8:10]
P.sort(key=lambda p: (casos_orden.index(p['caso']), p['pr'], list(pref).index(p['pest'])))
res_p = [veredicto(p['crudo'], p['vert'], p['tol']) for p in P]
cont = {}
for p in P:
    k = (p['caso'], p['pest'])
    cont[k] = cont.get(k, 0) + 1
    r = ws.max_row + 1
    fmt = '#,##0.000' if p['uni'] == 'kWh/m²' else '#,##0.00' if p['uni'] in ('A', 'veces') else '#,##0.0' if isinstance(p['crudo'], float) else '#,##0'
    J = f'=IF(AND(ISNUMBER(H{r}),ISNUMBER(I{r})),I{r}-H{r},"")'
    M = f'=IF(OR(H{r}="",I{r}=""),"Sin dato",IF(AND(ISNUMBER(H{r}),ISNUMBER(I{r})),IF(ABS(I{r}-H{r})<=K{r}+0.0001,"Conforme","No conforme"),IF(H{r}=I{r},"Conforme","No conforme")))'
    Pf = f'=IF(O{r}<>"",O{r},IF(AND(ISNUMBER(N{r}),ISNUMBER(H{r})),IF(ABS(N{r}-H{r})<=K{r}+0.0001,"Conforme","No conforme"),M{r}))'
    fila(ws, [f'{cod_caso[p["caso"]]}-{pref[p["pest"]]}-{cont[k]:02d}', p['pr'], p['caso'], p['pest'], p['mod'], p['paso'], p['dato'], p['crudo'], p['vert'], J, p['tol'], p['uni'], M, None, None, Pf, p['obs'], p['nota']], {8: fmt, 9: fmt, 10: fmt, 14: fmt})
    for c in 'NOQ':
        ws[f'{c}{r}'].fill = PatternFill('solid', fgColor=AMAR)
        ws[f'{c}{r}'].font = Font(color='0000FF')
    ws[f'H{r}'].font = Font(bold=True)
    if p['nota']:
        ws[f'R{r}'].hyperlink = f"#'Diferencias halladas'!A{int(p['nota'][2:]) + 1}"
        ws[f'R{r}'].font = Font(color='0563C1', underline='single')
ult = ws.max_row
ws.auto_filter.ref = f'A1:R{ult}'
ws.freeze_panes = 'C2'
dv = DataValidation(type='list', formula1='"Conforme,No conforme,No se puede probar"', allow_blank=True)
ws.add_data_validation(dv)
dv.add(f'O2:O{ult}')
for texto, color in (('Conforme', 'C6EFCE'), ('No conforme', 'FFC7CE'), ('Sin dato', 'D9D9D9'), ('No se puede probar', 'D9D9D9')):
    for col in 'MP':
        ws.conditional_formatting.add(f'{col}2:{col}{ult}', CellIsRule(operator='equal', formula=[f'"{texto}"'], fill=PatternFill('solid', bgColor=color)))

ws0 = wb.active
ws0.title = 'Empieza aquí'
ws0.sheet_view.showGridLines = False
for col, a in zip('ABCDEFG', (38, 12, 14, 14, 14, 18, 16)):
    ws0.column_dimensions[col].width = a
ws0['A1'] = 'Guía de pruebas · 5 líneas y 7 ventanas de CERO'
ws0['A1'].font = Font(name='Calibri', size=18, bold=True, color=AZUL)
ws0['A2'] = 'Compara lo que muestra VERTEX con el dato crudo que enviaron las cajas. La columna «VERTEX entrega» ya trae lo que calcula el programa; tú confirmas que la pantalla muestra lo mismo.'
ws0['A2'].alignment = envolver
ws0.merge_cells('A2:G2')
ws0.row_dimensions[2].height = 32
pasos = ['Abre http://localhost:5173 e inicia sesión.',
         'Ve a la hoja «Pruebas». Filtra la columna «Caso» (una línea o una ventana de CERO) y Prioridad = 1 para empezar por lo importante.',
         'Elige primero un CERO de la línea en el árbol; solo así el Dashboard deja poner fechas. Las fechas se cambian en el Dashboard y valen para todas las pestañas. Cada fila dice qué fechas poner.',
         'Haz lo que dice «Qué hacer» y escribe el número que ves en «Lo que viste» (celda amarilla). Si coincide con el crudo dentro de la tolerancia, sale «Conforme».',
         'Si el dato es un texto, elige tu veredicto en la lista. Tu veredicto siempre manda sobre el automático.',
         '«Resultado de la auditoría» compara el crudo con lo que calcula VERTEX. «Sin dato» significa que no se pudo obtener uno de los dos valores; no es un error.',
         'Si hay un código D en «Nota», esa diferencia está explicada en la hoja «Diferencias halladas», con su estado en cada línea.']
for i, x in enumerate(pasos, 4):
    ws0.cell(i, 1, f'{i - 3}. {x}').alignment = envolver
    ws0.merge_cells(start_row=i, start_column=1, end_row=i, end_column=7)
    ws0.row_dimensions[i].height = 34
ws0.cell(12, 1, 'Horas de Colombia. Tolerancias: 0,1 kWh si la pantalla da decimales y 1 kWh si redondea; 1 h en el Dashboard.').font = Font(italic=True, color='595959')


def rng(c):
    return f'Pruebas!${c}$2:${c}${ult}'


def resumen(r0, titulo, items, colref):
    ws0.cell(r0, 1, titulo).font = Font(bold=True, color=AZUL, size=13)
    for j, x in enumerate([titulo.split(' ')[-1], 'Pruebas', 'Conforme', 'No conforme', 'Sin dato', 'Pendientes de mirar en pantalla'], 1):
        c = ws0.cell(r0 + 1, j, x)
        c.font, c.fill, c.border, c.alignment = blanco, PatternFill('solid', fgColor=AZUL), borde, Alignment(wrap_text=True, horizontal='center', vertical='center')
    ws0.row_dimensions[r0 + 1].height = 32
    for k in items:
        r = ws0.max_row + 1
        vals = [k, f'=COUNTIF({rng(colref)},A{r})'] + [f'=COUNTIFS({rng(colref)},A{r},{rng("P")},"{e}")' for e in ('Conforme', 'No conforme', 'Sin dato')] + [f'=SUMPRODUCT(({rng(colref)}=A{r})*({rng("N")}="")*({rng("O")}=""))']
        for j, v in enumerate(vals, 1):
            ws0.cell(r, j, v).border = borde
    r = ws0.max_row + 1
    a = r0 + 2
    for j in range(1, 7):
        c = ws0.cell(r, j, 'Total' if j == 1 else f'=SUM({L(j)}{a}:{L(j)}{r - 1})')
        c.font, c.border, c.fill = Font(bold=True), borde, PatternFill('solid', fgColor=GRIS)
    return r


fin = resumen(14, 'Resumen por Caso', casos_orden, 'C')
fin = resumen(fin + 2, 'Resumen por Pestaña', list(pref), 'D')

casos_l = [Lc['caso'] for Lc in LINEAS]
wd = hoja('Diferencias halladas', ['Nota', 'Dónde', 'Qué pasa', 'Muestra la pantalla', 'Dato crudo', 'Importancia', 'Arreglo propuesto', 'Causa exacta'] + [f'Línea {Lc["n"]} · {Lc["mes"]}' for Lc in LINEAS], [8, 24, 50, 30, 30, 12, 44, 44] + [14] * 5)
for d in DIF:
    r = fila(wd, list(d) + [ESTADO[d[0]][c] for c in casos_l])
    for j in range(9, 14):
        wd.cell(r, j).alignment = Alignment(horizontal='center', vertical='top')
for texto, color in (('Vigente', 'FFC7CE'), ('Corregida', 'C6EFCE'), ('No aplica', 'D9D9D9')):
    wd.conditional_formatting.add(f'I2:M{wd.max_row}', CellIsRule(operator='equal', formula=[f'"{texto}"'], fill=PatternFill('solid', bgColor=color)))

wl = hoja('Línea por producto y mes', ['Caso', 'Corte', 'Desde', 'Hasta', 'Horas', 'Piezas', 'm²', 'kWh tramos', 'kWh CEROS', 'kWh línea', 'kWh / m²', 'CEROS usados', 'Min. de paro de línea'], [22, 36, 17, 17, 10, 13, 13, 13, 13, 13, 11, 10, 13])
F = {5: '#,##0.00', 6: '#,##0', 7: '#,##0.0', 8: '#,##0.0', 9: '#,##0.0', 10: '#,##0.0', 11: '0.000', 12: '0', 13: '#,##0'}
for Lc in LINEAS:
    D = DATOS[Lc['caso']]
    cortes = D['cortes']
    caso = Lc['caso']

    def fc(k, nombre, caso=caso, cortes=cortes):
        c = cortes[k]
        r = wl.max_row + 1
        m2 = num(c['m2'])
        fila(wl, [caso, nombre, c['desde_col'], c['hasta_col'], num(c['duracion_h']), num(c['piezas']), m2, num(c['kwh_tramos']), num(c['kwh_ceros']), f'=H{r}+I{r}', f'=J{r}/G{r}' if m2 else None, int(num(c['n_ceros_con_marcha']) or 0), num(c['paros_linea_min'])], F)
        return r

    ini = None
    ks = [k for k in cortes if (' en ' in k or k.startswith('entre') or k.startswith('antes')) and not k.startswith('Mes')]
    ks.sort(key=lambda k: cortes[k]['desde_col'])
    for k in ks:
        r = fc(k, k)
        ini = ini or r
    fin_ = r
    rs = fila(wl, [caso, 'SUMA de productos y cambios', None, None] + [f'=SUM({L(j)}{ini}:{L(j)}{fin_})' for j in range(5, 11)] + [None, None, f'=SUM(M{ini}:M{fin_})'], F)
    rm = fc(D['MES'], 'MES completo, calculado aparte')
    rd = fila(wl, [caso, 'Diferencia (debe ser 0)', None, None] + [f'=ROUND({L(j)}{rs}-{L(j)}{rm},1)' for j in range(5, 11)] + [None, None, f'=M{rs}-M{rm}'], F)
    for q in (rs, rm, rd):
        for j in range(1, 14):
            wl.cell(q, j).font, wl.cell(q, j).fill = Font(bold=True), PatternFill('solid', fgColor=GRIS)
    for k in sorted(k for k in cortes if k.endswith(' completo')):
        fc(k, f'{k[:-9]} completo (lote entero)')
we = hoja('CEROS y tramos por corte', ['Caso', 'Corte', 'Tipo', 'Equipo', 'Motor', 'Caja', 'Toma', 'Horas en marcha', 'kWh', 'Arranques', 'Corriente prom. (A)', 'Corriente máx. (A)', 'Frecuencia prom. (Hz)', 'Temp. máx. (°C)'], [22, 30, 9, 12, 16, 10, 8, 12, 12, 11, 13, 13, 13, 11])
for Lc in LINEAS:
    for r in DATOS[Lc['caso']]['eq']:
        fila(we, [Lc['caso'], r['corte'], 'CERO' if r['tipo'] == 'CERO' else 'Tramo', r['equipo'], r['motor'], r['caja'], f"T{r['posicion_inversor']}"] + [num(r[k]) for k in ('horas_marcha', 'kwh', 'arranques', 'corr_prom_A', 'corr_max_A', 'frec_prom_Hz', 'temp_max_C')], {8: '#,##0.0', 9: '#,##0.0', 10: '0', 11: '0.00', 12: '0.00', 13: '0.0', 14: '0.0'})
we.auto_filter.ref = f'A1:N{we.max_row}'
wc = hoja('CEROS por día', ['Caso', 'Día', 'Equipo', 'Motor', 'Caja', 'Horas en marcha', 'kWh', 'Arranques', 'Corriente prom. (A)', 'Corriente máx. (A)', 'Frecuencia prom. (Hz)', 'Temp. máx. (°C)'], [22, 12, 12, 16, 10, 12, 12, 11, 13, 13, 13, 11])
FD = {6: '0.0', 7: '#,##0.0', 8: '0', 9: '0.00', 10: '0.00', 11: '0.0', 12: '0.0'}
for Lc in LINEAS:
    for r in leer(AUD / Lc['dir'] / 'cero_por_dia.csv'):
        if num(r['horas_marcha']) is None:
            continue
        fila(wc, [Lc['caso'], r['dia_col'], r['equipo'], r['motor'], r['caja'], num(r['horas_marcha']), num(r['kwh']), num(r['arranques']), num(r['corr_prom_A']), num(r['corr_max_A']), num(r['frec_prom_Hz']), num(r['temp_max_C'])], FD)
for caso, c, a, z, v in VENTCASOS:
    for r in DIAS:
        if r['cero'] == c and a <= r['dia_col'] <= z and r['nivel'] == 'motor':
            fila(wc, [caso, r['dia_col'], c, r['motor'], v['caja'], num(r['horas']), num(r['kwh']), num(r['arranques']), num(r['corr_prom_A']), num(r['corr_max_A']), num(r['frec_prom_Hz']), num(r['temp_max_C'])], FD)
wc.auto_filter.ref = f'A1:L{wc.max_row}'
wp = hoja('Paros de línea', ['Caso', 'Desde', 'Hasta', 'Minutos', 'Causa'], [22, 18, 18, 11, 28])
for Lc in LINEAS:
    ini = wp.max_row + 1
    for r in DATOS[Lc['caso']]['hechos']:
        en = next(k for k in r if k.startswith('en_'))
        if r['tipo'] == 'PARO_LINEA' and r[en] == 'True':
            mm = re.search(r'min=(\d+)', r['detalle'])
            fila(wp, [Lc['caso'], r['desde_col'], r['hasta_col'], int(mm.group(1)) if mm else None, r['causa']])
    fila(wp, [Lc['caso'], 'Total', None, f'=SUM(D{ini}:D{wp.max_row})', None])
    for j in range(1, 6):
        wp.cell(wp.max_row, j).font = Font(bold=True)
for w in wb.worksheets:
    w.page_setup.orientation = 'landscape'
    w.page_setup.fitToWidth, w.page_setup.fitToHeight = 1, 0
    w.sheet_properties.pageSetUpPr.fitToPage = True
wb.move_sheet('Diferencias halladas', offset=0)
wb.save(SALIDA)
cc = Counter((p['caso'], r) for p, r in zip(P, res_p))
for caso in casos_orden:
    print(caso, {r: cc[(caso, r)] for r in ('Conforme', 'No conforme', 'Sin dato')})
print('total', len(P))
json.dump([dict(p, res=r) for p, r in zip(P, res_p)], open(AUD / 'comparacion' / 'pruebas_resultado.json', 'w', encoding='utf-8'), ensure_ascii=False, default=str)
