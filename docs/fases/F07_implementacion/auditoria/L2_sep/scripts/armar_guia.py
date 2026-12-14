"""Arma la guía de pruebas de la Línea 2 (septiembre 2026) con los valores crudos de los CSV de L2_sep."""
import csv
import sys
from pathlib import Path

from openpyxl import Workbook
from openpyxl.formatting.rule import CellIsRule, FormulaRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter as L
from openpyxl.worksheet.datavalidation import DataValidation

AQUI = Path(__file__).resolve().parent.parent
SALIDA = AQUI.parent / 'GUIA_PRUEBAS_L2_SEPTIEMBRE.xlsx'
HORAS_CICLO_053 = float(sys.argv[1])  # horas crudas del CERO-053 del 01/07 al 30/09
TARIFA = float(sys.argv[2])


def leer(n):
    with open(AQUI / n, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f, delimiter=';'))


def num(t):
    return float(t.replace(',', '.')) if t not in ('', None) else None


cortes = {r['corte']: r for r in leer('cortes_linea.csv')}
eq = leer('equipos_por_corte.csv')
dias = leer('cero_por_dia.csv')
red = leer('red_por_caja.csv')
MES = 'Mes septiembre 2026'

AZUL, GRIS, AMAR = '1F3864', 'F2F2F2', 'FFF9E5'
borde = Border(*[Side(style='thin', color='D9D9D9')] * 4)
blanco = Font(name='Calibri', bold=True, color='FFFFFF', size=11)
envolver = Alignment(wrap_text=True, vertical='top')
wb = Workbook()


def hoja(titulo, cab, anchos, fila_cab=1):
    ws = wb.create_sheet(titulo)
    for j, (c, a) in enumerate(zip(cab, anchos), 1):
        x = ws.cell(fila_cab, j, c)
        x.font, x.fill, x.border = blanco, PatternFill('solid', fgColor=AZUL), borde
        x.alignment = Alignment(wrap_text=True, vertical='center', horizontal='center')
        ws.column_dimensions[L(j)].width = a
    ws.row_dimensions[fila_cab].height = 32
    ws.freeze_panes = f'A{fila_cab + 1}'
    ws.sheet_view.showGridLines = False
    return ws


def fila(ws, valores, formatos=None):
    r = ws.max_row + 1
    for j, v in enumerate(valores, 1):
        c = ws.cell(r, j, v)
        c.border, c.alignment = borde, envolver
        if formatos and formatos.get(j):
            c.number_format = formatos[j]
    return r


def agrupar(corte):
    """Suma por CERO: kWh de todos sus motores; horas y arranques de la máquina (motor que más marcó)."""
    o = {}
    for r in eq:
        if r['corte'] != corte or r['tipo'] != 'CERO':
            continue
        e = o.setdefault(r['equipo'], {'kwh': 0, 'h': 0, 'arr': 0, 'caja': r['caja'], 'n': 0, 'cm': 0, 't': 0, 'fmin': 999, 'fmax': 0})
        e['kwh'] += num(r['kwh'])
        e['h'] = max(e['h'], num(r['horas_marcha']))
        e['arr'] = max(e['arr'], num(r['arranques']))
        e['n'] += 1
        e['cm'] = max(e['cm'], num(r['corr_max_A']) or 0)
        e['t'] = max(e['t'], num(r['temp_max_C']) or 0)
    return o


# ---------------------------------------------------------------- diferencias conocidas
DIF = [
    ('D-01', 'Equipos · Producción', 'En los CEROS de dos motores las horas se suman dos veces.', 'CERO-053: 7.776 h de ciclo; 382,5 h en Solera; «Horas en marcha» 720,0', '3.888 h; 191,2 h; 711,1 h', 'Alta', 'Contar la máquina una vez por instante, como ya hace Mantenimiento.'),
    ('D-02', 'Energía y costos', 'Con septiembre elegido, «Por lote / producto» retrocede solo hasta julio y no deja elegir un lote de septiembre.', 'Lista de lotes de julio', 'Lotes L2-2608-04 a L2-2609-03', 'Alta', 'Conservar la lista del período y no cambiarla al elegir un lote.'),
    ('D-03', 'Energía › Medidores', 'El medidor muestra solo la primera lectura semanal del mes, no la suma.', 'MED-L2 sep.: 4.963 kWh; cobertura 93,2 %', '23.413,6 kWh; cobertura 19,8 %', 'Alta', 'Sumar las lecturas del mes. Aparte: el medidor sembrado da 38 % más que los equipos.'),
    ('D-04', 'Producción › Flujo', 'La caja «m² del mes» suma un solo lote por línea, no el mes.', '264.000 m² en toda la planta', 'Solo la Línea 2 hizo 246.389 m² en el mes', 'Alta', 'Sumar lo producido en el período, o cambiar el rótulo a «m² de los lotes mostrados».'),
    ('D-05', 'Producción › Flujo', 'El rótulo dice «kWh de CEROS», pero la cifra incluye los tramos.', 'Solera: 4.541 kWh', 'CEROS 1.196,7 + tramos 3.344,0 = 4.540,6', 'Media', 'Cambiar el rótulo a «kWh de la línea», o separar las dos cifras.'),
    ('D-06', 'Producción › Flujo', 'Si el lote cruza de mes y las fechas solo tocan un mes, divide los kWh de ese mes entre los m² del lote completo.', 'Cervino con fechas 02–06/09: 3.229 kWh; 0,047', '4.127 kWh; 0,061', 'Alta', 'Usar siempre los kWh del lote completo.'),
    ('D-07', 'Mantenimiento › por línea', 'La Línea 2 deja fuera al CERO-060, que falló y salió de la línea el 19/09.', 'L2: 3.725 h y 0 fallas', '4.163 h y 1 falla', 'Alta', 'Asignar horas y fallas a la línea donde estaba el equipo en ese momento.'),
    ('D-08', 'Mantenimiento › MTTR', 'Sale vacío aunque hubo un correctivo: se cerró sin fecha de regreso a línea, porque el equipo quedó disponible.', '—', '168,0 h (19/09 10:10 → 26/09 10:10)', 'Media', 'Decidir: si no regresa a línea, contar hasta el cierre de la orden.'),
    ('D-09', 'Planta · árbol · Dashboard', 'La ubicación es la de hoy, no la del período elegido.', 'L2-C09: CERO-055', 'En septiembre estaba el CERO-069 (cambió el 01/10)', 'Alta', 'Tomar la ubicación en la fecha final del período.'),
    ('D-10', 'Mantenimiento › mapa', 'Los círculos muestran un número interno y no el código del CERO. Además faltan equipos por dibujar.', '162', 'CERO-010', 'Alta', 'Se corrige con el arreglo de pantallas pendiente de tu visto bueno.'),
    ('D-11', 'Equipos › «Ahora · inversor»', 'Dice «Ahora», pero es el promedio del período y mezcla los dos motores.', '50,1 Hz · 1,5 A · 0,69 kW', 'Última lectura: 51,1 Hz · 2,0 A (bomba) y 48,6 Hz · 1,0 A (aspas)', 'Media', 'Mostrar la última lectura por motor, o cambiar el rótulo.'),
    ('D-12', 'Producción › Flujo', 'Las piezas por minuto son el promedio del período, no del lote que se muestra al lado.', 'Todo septiembre: 24', 'Solera: 32,8', 'Media', 'Calcularlas con las fechas del lote.'),
    ('D-13', 'Bandeja › Pareto', 'No cuenta el paro que empezó antes del período y siguió abierto. «Stand-by» y «Sin clasificar» tampoco cuadran; la causa de estas dos está por investigar.', 'Sin señal Wi-Fi: 5.400 min', '48.600 min (el CERO-056 estuvo todo el mes sin señal)', 'Media', 'Contar los minutos que caen dentro del período.'),
    ('D-14', 'Bandeja', 'Cada ventana de 5 minutos con sobrecarga es una advertencia distinta.', '3.225 advertencias en la Línea 2', '8 casos de advertencia en septiembre', 'Media', 'Agrupar las seguidas en un solo caso, como hace el Dashboard.'),
    ('D-15', 'Gráficas', 'Solo deja ver el mes en curso (diciembre).', 'No hay septiembre', '—', 'Informativa', 'Se prueba con la Línea 4 en diciembre.'),
    ('D-16', 'Árbol › Señales', 'ESP32 y Wi-Fi en rojo: se comparan con la hora actual y los datos llegan hasta el 12/12.', '0/50 nodos; 50 sin señal', 'Las 10 cajas de la Línea 2 transmitieron todo septiembre', 'Alta', 'Se corrige con el arreglo de pantallas pendiente de tu visto bueno.'),
]

# ---------------------------------------------------------------- pruebas
P = []  # (prioridad, pestaña, modalidad, pasos, dato, crudo, tol, unidad, nota)


def t(pr, pes, mod, paso, dato, crudo, tol, uni, nota=''):
    P.append((pr, pes, mod, paso, dato, crudo, tol, uni, nota))


m = cortes[MES]
ce = agrupar(MES)
SEP = 'Dashboard: Desde 01/09/2026, Hasta 30/09/2026.'
E1 = SEP + ' Energía y costos › Flujo de energía › Por mes › Agregar equipos.'
k_ce, k_tr, k_li = num(m['kwh_ceros']), num(m['kwh_tramos']), num(m['kwh_total'])
t(1, 'Energía y costos', 'Línea · mes', E1 + ' Árbol en Línea 2.', 'Total marcado (CEROS y tramos)', k_li, 0.1, 'kWh')
t(1, 'Energía y costos', 'CEROS · mes', E1, 'CEROS: total', k_ce, 0.1, 'kWh')
t(1, 'Energía y costos', 'Tramos · mes', E1, 'Tramos de correa: total', k_tr, 0.1, 'kWh')
t(2, 'Energía y costos', 'CEROS · mes', E1, 'CEROS: cantidad', len(ce), 0, 'equipos')
t(2, 'Energía y costos', 'Tramos · mes', E1, 'Tramos de correa: cantidad', 20, 0, 'equipos')
for c, v in sorted(ce.items()):
    t(1, 'Energía y costos', 'CERO · mes', E1 + ' Abre la flecha de CEROS.', f'{c}: kWh', v['kwh'], 0.1, 'kWh')
mt = sorted((r for r in eq if r['corte'] == MES and r['tipo'] != 'CERO'), key=lambda r: r['equipo'])
for i, r in enumerate(mt, 1):
    t(2, 'Energía y costos', 'Tramo · mes', E1 + ' Abre la flecha de Tramos de correa.', f"{r['equipo']} (caja {r['caja']}): kWh", num(r['kwh']), 0.1, 'kWh')
t(1, 'Energía y costos', 'Línea · mes', SEP + ' Energía y costos › Medidores.', 'MED-L2, columna SEP', 23413.6, 1, 'kWh', 'D-03')
t(2, 'Energía y costos', 'Línea · mes', SEP + ' Energía y costos › Costo de oportunidad › Informe mensual.', 'L2: kWh', k_ce, 0.1, 'kWh')
t(2, 'Energía y costos', 'Línea · mes', SEP + ' Energía y costos › Costo de oportunidad › Informe mensual.', f'L2: Energía ($), a $ {TARIFA:.0f} el kWh', round(k_ce * TARIFA), 100, '$')
t(1, 'Energía y costos', 'Producto', SEP + ' Energía y costos › Por lote / producto.', 'La lista muestra los lotes de septiembre', 'Sí', None, '', 'D-02')

PROD = [('L2-2608-04', 'Cervino blanco', '30/08/2026', '07/09/2026', 68000), ('L2-2609-01', 'Solera', '07/09/2026', '15/09/2026', 68000),
        ('L2-2609-02', 'Crosella plata', '15/09/2026', '23/09/2026', 60000), ('L2-2609-03', 'Itria gris', '23/09/2026', '01/10/2026', 72000)]
for cod, nom, a, b, _ in PROD:
    c = cortes[f'{cod} completo']
    S = f'Dashboard: Desde {a}, Hasta {b}. Producción › Flujo, fila L2.'
    mod = f'Producto · {nom}'
    t(1, 'Producción', mod, S, 'Lote y producto', f'{cod} · {nom}', None, '')
    t(1, 'Producción', mod, S, 'kWh de la línea (CEROS y tramos)', num(c['kwh_total']), 1, 'kWh', 'D-05')
    t(1, 'Producción', mod, S, 'm² (piezas contadas × tamaño)', num(c['m2']), 100, 'm²')
    t(1, 'Producción', mod, S, 'kWh / m²', num(c['kwh_por_m2']), 0.001, 'kWh/m²')
    t(2, 'Producción', mod, S, 'Piezas por minuto', num(c['piezas']) / (num(c['horas_con_piezas']) * 60), 1.2, 'piezas/min', 'D-12')
    t(1, 'Producción', mod, S + ' Clic en la fila › Proceso del lote.', 'Inicio → fin', f"{c['desde_col'][8:10]}/{c['desde_col'][5:7]} {c['desde_col'][11:16]} → {c['hasta_col'][8:10]}/{c['hasta_col'][5:7]} {c['hasta_col'][11:16]}", None, '')
    for x, v in sorted(agrupar(f'{cod} completo').items(), key=lambda z: -z[1]['kwh']):
        if not v['h']:
            continue
        d = 'D-01' if v['n'] > 1 else ''
        S2 = S + ' Clic en la fila › tabla de CEROS.'
        t(1, 'Producción', f'CERO · {nom}', S2, f'{x}: kWh', v['kwh'], 1, 'kWh')
        t(2, 'Producción', f'CERO · {nom}', S2, f'{x}: horas', v['h'], 0.1, 'h', d)
        t(2, 'Producción', f'CERO · {nom}', S2, f'{x}: arranques', v['arr'], 0, '', d)
t(1, 'Producción', 'Línea · mes', SEP + ' Producción › Flujo.', 'Caja «m² del mes»: ¿incluye los 246.389 m² que hizo la Línea 2?', 'Sí', None, '', 'D-04')
t(2, 'Producción', 'Línea · mes', SEP + ' Producción › Lotes y cierre.', 'Lotes de L2 en la tabla', 4, 0, 'lotes')
t(2, 'Producción', 'Línea · mes', SEP + ' Producción › Calendario.', 'L2 activa los 30 días', 'Sí', None, '')

DS = SEP + ' Elige el CERO en el árbol. Unidad: Horas. Período: Todo.'
for c, v in sorted(ce.items()):
    if c in ('CERO-060', 'CERO-069'):
        lugar = ' Búscalo en Fuera de línea › Disponibles.'
        nota = 'D-09'
    else:
        lugar, nota = ' Búscalo en la Línea 2.', ''
    t(1, 'Dashboard', 'CERO · mes', DS + lugar, f'{c}: Encendido + Evento (suma las dos)', v['h'], 1, 'h', nota)
for c, n in (('CERO-053', 131), ('CERO-010', 3), ('CERO-029', 4), ('CERO-039', 3), ('CERO-058', 5)):
    t(2, 'Dashboard', 'CERO · mes', DS, f'{c}: cantidad de eventos, entre paréntesis', n, 0, 'eventos')
t(1, 'Dashboard', 'CERO · mes', DS + ' CERO-060.', 'CERO-060: Mantenimiento', 168, 1, 'h')
for mo, tx in (('M-CERO-053-B', 'T1'), ('M-CERO-053-A', 'T2')):
    r = next(x for x in eq if x['corte'] == MES and x['motor'] == mo)
    g = DS + f' CERO-053, toma {tx}. Pasa el mouse por la gráfica.'
    t(2, 'Dashboard', 'CERO · mes', g + ' Botón Corriente.', f'CERO-053 {tx}: corriente más alta', num(r['corr_max_A']), 0.02, 'A')
    t(2, 'Dashboard', 'CERO · mes', g + ' Botón Frecuencia.', f'CERO-053 {tx}: frecuencia más alta', num(r['frec_max_Hz']), 0.1, 'Hz')
t(2, 'Dashboard', 'CERO · mes', DS + ' CERO-053, botón Temperatura.', 'CERO-053: temperatura más alta', ce['CERO-053']['t'], 0.1, '°C')

EQ = SEP + ' CERO-053 en el árbol. Equipos › Resumen.'
t(1, 'Equipos', 'CERO · mes', EQ, 'Horas en marcha · período', ce['CERO-053']['h'], 0.1, 'h', 'D-01')
t(1, 'Equipos', 'CERO · mes', EQ, 'Horas / ciclo, acumuladas al 12/12', 3887.6, 1, 'h', 'D-01')
t(1, 'Equipos', 'CERO · mes', EQ, 'Energía del período', ce['CERO-053']['kwh'], 0.2, 'kWh')
t(2, 'Equipos', 'CERO · mes', EQ, 'Frecuencia en «Ahora»: motor de la bomba, última lectura', 51.1, 0.1, 'Hz', 'D-11')
t(2, 'Equipos', 'CERO · mes', EQ, 'Corriente en «Ahora»: motor de la bomba, última lectura', 1.97, 0.1, 'A', 'D-11')
t(2, 'Equipos', 'CERO · mes', SEP + ' CERO-053. Equipos › Motores y sondas.', 'Motores y tomas', 'Bomba en T1 y aspas en T2', None, '')
t(2, 'Equipos', 'CERO · mes', SEP + ' CERO-053. Equipos › Toma, rol y lugar.', 'Lugar vigente', 'L2-C04', None, '')

MN = SEP + ' Mantenimiento › Ciclo: SAP y horas. Botón Sep.'
hb = sum(v['h'] for v in ce.values())
t(1, 'Mantenimiento', 'Línea · mes', MN, 'L2: horas de marcha', hb, 1, 'h', 'D-07')
t(1, 'Mantenimiento', 'Línea · mes', MN, 'L2: fallas', 1, 0, 'fallas', 'D-07')
t(1, 'Mantenimiento', 'CERO · mes', MN, 'CERO-060: horas de marcha', ce['CERO-060']['h'], 1, 'h')
t(1, 'Mantenimiento', 'CERO · mes', MN, 'CERO-060: fallas', 1, 0, 'fallas')
t(1, 'Mantenimiento', 'CERO · mes', MN, 'CERO-060: tiempo de reparación (MTTR)', 168, 0.5, 'h', 'D-08')
t(1, 'Mantenimiento', 'CERO · mes', MN + ' CERO-053 en el árbol.', 'CERO-053: horas reales de marcha al 30/09', HORAS_CICLO_053, 1, 'h')
t(2, 'Mantenimiento', 'CERO · mes', SEP + ' CERO-060 en el árbol. Mantenimiento › Ciclo.', 'Retiro de la línea', '19/09 10:10', None, '')
t(2, 'Mantenimiento', 'CERO · mes', SEP + ' CERO-060 en el árbol. Mantenimiento › Ciclo.', 'Llega al banco', '19/09 10:40', None, '')
t(2, 'Mantenimiento', 'CERO · mes', SEP + ' Mantenimiento › Órdenes.', 'Orden 9, CERO-060: horas de trabajo', 484 / 60, 0.1, 'h')
t(1, 'Mantenimiento', 'Línea · mes', SEP + ' Mantenimiento › Ciclo, mapa de desgaste.', 'Los círculos muestran el código del CERO', 'Sí', None, '', 'D-10')

BP = SEP + ' Árbol en Línea 2, CERO «todos». Bandeja › Pareto.'
for causa, mi, n in (('Cambio de formato', 720, ''), ('Cambio de referencia', 45, ''), ('Falta de esmalte', 155, ''), ('Falla mecánica', 85, ''),
                     ('Falla eléctrica (290 de la línea + 10.100 del CERO-060)', 10390, ''), ('Sin señal Wi-Fi', 48600, 'D-13'),
                     ('Stand-by de producción', 95090, 'D-13')):
    t(1 if mi < 11000 else 2, 'Bandeja', 'Línea · mes', BP, f'{causa}: minutos', mi, 5, 'min', n)
t(2, 'Bandeja', 'Línea · mes', SEP + ' Árbol en Línea 2. Bandeja › Pendientes.', 'Casos de advertencia en septiembre', 8, 0, 'casos', 'D-14')

PL = SEP + ' Árbol en Línea 2. Planta, tabla de cajas.'
lugares = {}
for r in eq:
    if r['corte'] == MES and r['tipo'] == 'CERO':
        lugares.setdefault(r['caja'], []).append(r['equipo'])
for cj in sorted(lugares):
    x = 'CERO-043 (desde el 19/09; antes CERO-060)' if cj == 'L2-C01' else ' y '.join(sorted(set(lugares[cj])))
    t(1 if cj in ('L2-C01', 'L2-C09') else 2, 'Planta', 'Línea · mes', PL, f'{cj}: CERO montado al 30/09', x, None, '', 'D-09' if cj == 'L2-C09' else '')
t(2, 'Planta', 'Línea · mes', SEP + ' Planta, franja de arriba.', 'Líneas activas', 4, 0, 'de 6')

RD = SEP + ' Red y nodos, tabla RSSI por nodo.'
AHORA = dict(zip([f'L2-C{i:02d}' for i in range(1, 11)], (-72, -66, -60, -61, -69, -53, -59, -62, -54, -65)))
for r in red:
    t(2, 'Red y nodos', 'Caja · mes', RD, f"{r['caja']}: RSSI promedio", num(r['rssi_prom_dbm']), 0.6, 'dBm')
    t(2, 'Red y nodos', 'Caja · mes', RD, f"{r['caja']}: RSSI mínimo", num(r['rssi_min_dbm']), 0.6, 'dBm')
    t(2, 'Red y nodos', 'Caja · mes', RD, f"{r['caja']}: RSSI ahora (30/09 23:55)", AHORA[r['caja']], 0.6, 'dBm')
t(1, 'Red y nodos', 'Línea · mes', SEP + ' Red y nodos, esquema.', 'Se ven completas las 10 cajas de cada una de las 6 líneas', 'Sí', None, '', 'D-16')
t(1, 'Árbol', 'Línea · mes', 'Pie del árbol, Señales, con Línea 2 elegida.', 'ESP32 con señal', 10, 0, 'nodos', 'D-16')

CC = 'Dashboard: Desde 17/09/2026, Hasta 21/09/2026. CERO-060 en Fuera de línea › Disponibles.'
d60 = [r for r in dias if r['equipo'] == 'CERO-060' and '2026-09-17' <= r['dia_col'] <= '2026-09-21']
h60, k60 = sum(num(r['horas_marcha']) for r in d60), sum(num(r['kwh']) for r in d60)
t(1, 'Dashboard', 'CERO · 5 días', CC, 'CERO-060: Encendido + Evento', h60, 1, 'h')
t(1, 'Dashboard', 'CERO · 5 días', CC, 'CERO-060: Mantenimiento (19/09 10:10 a 21/09 24:00)', 61.83, 1, 'h')
t(1, 'Equipos', 'CERO · 5 días', CC + ' Equipos › Resumen.', 'CERO-060: energía del período', k60, 0.2, 'kWh')
t(1, 'Energía y costos', 'CERO · 5 días', CC + ' Energía y costos › Por mes › Agregar equipos › CEROS.', 'CERO-060: kWh. Anota si la pantalla muestra los 5 días o todo el mes', k60, 0.2, 'kWh')

# ---------------------------------------------------------------- hoja de inicio
ws0 = wb.active
ws0.title = 'Empieza aquí'
ws0.sheet_view.showGridLines = False
ws0.column_dimensions['A'].width = 30
ws0.column_dimensions['B'].width = 18
ws0.column_dimensions['C'].width = 18
ws0.column_dimensions['D'].width = 18
ws0.column_dimensions['E'].width = 18
ws0.column_dimensions['F'].width = 22
ws0['A1'] = 'Guía de pruebas · Línea 2 · septiembre de 2026'
ws0['A1'].font = Font(name='Calibri', size=18, bold=True, color=AZUL)
ws0['A2'] = 'Compara lo que muestra VERTEX con el dato crudo que enviaron las cajas.'
pasos = [
    'Abre http://localhost:5173 e inicia sesión.',
    'Ve a la hoja «Pruebas». Filtra Prioridad = 1 para empezar por lo importante.',
    'Para poder poner fechas, elige primero un CERO en el árbol. Las fechas solo se cambian en el Dashboard y valen para todas las pestañas.',
    'Haz lo que dice «Qué hacer» y escribe el número en «Lo que viste» (celda amarilla). El resultado sale solo.',
    'Si el dato es un texto, elige tu veredicto en la lista. Tu veredicto siempre manda sobre el automático.',
    'Si hay un código D en «Nota», ya encontré esa diferencia: está explicada en la hoja «Diferencias halladas».',
]
for i, x in enumerate(pasos, 4):
    ws0.cell(i, 1, f'{i - 3}. {x}').alignment = envolver
    ws0.merge_cells(start_row=i, start_column=1, end_row=i, end_column=6)
    ws0.row_dimensions[i].height = 32
r0 = 11
ws0.cell(r0, 1, 'Horas de Colombia. Tolerancias: 0,1 kWh si la pantalla da decimales y 1 kWh si redondea; 1 h en el Dashboard.').font = Font(italic=True, color='595959')

# ---------------------------------------------------------------- hoja de pruebas
cab = ['ID', 'Prioridad', 'Pestaña', 'Modalidad', 'Qué hacer', 'Dato que debes mirar', 'Valor crudo', 'Tolerancia', 'Unidad', 'Lo que viste', 'Tu veredicto', 'Resultado', 'Observación', 'Nota']
ws = hoja('Pruebas', cab, [8, 10, 17, 22, 52, 40, 20, 11, 11, 16, 18, 18, 34, 8])
pref = {'Energía y costos': 'ENE', 'Producción': 'PRO', 'Dashboard': 'DAS', 'Equipos': 'EQU', 'Mantenimiento': 'MAN', 'Bandeja': 'BAN', 'Planta': 'PLA', 'Red y nodos': 'RED', 'Árbol': 'ARB'}
cont = {}
for pr, pes, mod, paso, dato, crudo, tol, uni, nota in P:
    cont[pes] = cont.get(pes, 0) + 1
    r = ws.max_row + 1
    fmt = None
    if isinstance(crudo, float):
        fmt = '#,##0.000' if uni == 'kWh/m²' else '#,##0.00' if uni == 'A' else '#,##0.0'
    elif isinstance(crudo, int):
        fmt = '#,##0'
    res = f'=IF(K{r}<>"",K{r},IF(J{r}="","Pendiente",IF(AND(ISNUMBER(J{r}),ISNUMBER(G{r})),IF(ABS(J{r}-G{r})<=H{r}+0.0001,"Conforme","No conforme"),"Elige veredicto")))'
    fila(ws, [f'{pref[pes]}-{cont[pes]:02d}', pr, pes, mod, paso, dato, crudo, tol, uni, None, None, res, None, nota], {7: fmt, 10: fmt})
    for c in 'JKM':
        ws[f'{c}{r}'].fill = PatternFill('solid', fgColor=AMAR)
        ws[f'{c}{r}'].font = Font(color='0000FF')
    ws[f'G{r}'].font = Font(bold=True)
    if nota:
        ws[f'N{r}'].hyperlink = f"#'Diferencias halladas'!A{int(nota[2:]) + 1}"
        ws[f'N{r}'].font = Font(color='0563C1', underline='single')
ult = ws.max_row
ws.auto_filter.ref = f'A1:N{ult}'
ws.freeze_panes = 'C2'
dv = DataValidation(type='list', formula1='"Conforme,No conforme,No se puede probar"', allow_blank=True)
ws.add_data_validation(dv)
dv.add(f'K2:K{ult}')
for texto, color in (('Conforme', 'C6EFCE'), ('No conforme', 'FFC7CE'), ('No se puede probar', 'D9D9D9'), ('Elige veredicto', 'FFEB9C')):
    ws.conditional_formatting.add(f'L2:L{ult}', CellIsRule(operator='equal', formula=[f'"{texto}"'], fill=PatternFill('solid', bgColor=color)))

# resumen en la hoja de inicio
r0 = 13
for j, x in enumerate(['Pestaña', 'Pruebas', 'Conforme', 'No conforme', 'No se puede probar', 'Pendiente o sin veredicto'], 1):
    c = ws0.cell(r0, j, x)
    c.font, c.fill, c.border, c.alignment = blanco, PatternFill('solid', fgColor=AZUL), borde, Alignment(wrap_text=True, horizontal='center', vertical='center')
for pes in pref:
    r = ws0.max_row + 1
    rango, resu = f'Pruebas!$C$2:$C${ult}', f'Pruebas!$L$2:$L${ult}'
    vals = [pes, f'=COUNTIF({rango},A{r})'] + [f'=COUNTIFS({rango},A{r},{resu},"{e}")' for e in ('Conforme', 'No conforme', 'No se puede probar')] + [f'=B{r}-C{r}-D{r}-E{r}']
    for j, v in enumerate(vals, 1):
        ws0.cell(r, j, v).border = borde
r = ws0.max_row + 1
for j in range(1, 7):
    c = ws0.cell(r, j, 'Total' if j == 1 else f'=SUM({L(j)}{r0 + 1}:{L(j)}{r - 1})')
    c.font, c.border, c.fill = Font(bold=True), borde, PatternFill('solid', fgColor=GRIS)

# ---------------------------------------------------------------- diferencias
wd = hoja('Diferencias halladas', ['Nota', 'Dónde', 'Qué pasa', 'Muestra la pantalla', 'Dato crudo', 'Importancia', 'Arreglo propuesto'], [8, 26, 52, 36, 36, 13, 48])
for d in DIF:
    fila(wd, d)

# ---------------------------------------------------------------- cuadre línea
wl = hoja('Línea por producto y mes', ['Corte', 'Desde', 'Hasta', 'Horas', 'Piezas', 'm²', 'kWh tramos', 'kWh CEROS', 'kWh línea', 'kWh / m²', 'CEROS usados', 'Min. de paro de línea'], [34, 17, 17, 10, 13, 13, 13, 13, 13, 11, 10, 13])
F = {4: '#,##0.00', 5: '#,##0', 6: '#,##0.0', 7: '#,##0.0', 8: '#,##0.0', 9: '#,##0.0', 10: '0.000', 11: '0', 12: '#,##0'}
orden = [f'{c[0]} en septiembre' for c in PROD]
orden = [orden[0], 'entre L2-2608-04 y L2-2609-01', orden[1], 'entre L2-2609-01 y L2-2609-02', orden[2], 'entre L2-2609-02 y L2-2609-03', orden[3]]


def fila_corte(k, nombre):
    c = cortes[k]
    r = wl.max_row + 1
    m2 = num(c['m2'])
    fila(wl, [nombre, c['desde_col'], c['hasta_col'], num(c['duracion_h']), num(c['piezas']), m2, num(c['kwh_tramos']), num(c['kwh_ceros']), f'=G{r}+H{r}', f'=I{r}/F{r}' if m2 else None, int(num(c['n_ceros_con_marcha'])), num(c['paros_linea_min'])], F)
    return r


nombres = dict((c[0], c[1]) for c in PROD)
ini = None
for k in orden:
    n = 'Cambio: ' + k if k.startswith('entre') else f"{nombres[k[:10]]} ({k[:10]}), parte de septiembre"
    r = fila_corte(k, n)
    ini = ini or r
fin = r
r = fila(wl, ['SUMA de productos y cambios', None, None] + [f'=SUM({L(j)}{ini}:{L(j)}{fin})' for j in range(4, 10)] + [None, None, f'=SUM(L{ini}:L{fin})'], F)
rm = fila_corte(MES, 'MES completo, calculado aparte')
rd = fila(wl, ['Diferencia (debe ser 0)', None, None] + [f'=ROUND({L(j)}{r}-{L(j)}{rm},1)' for j in range(4, 10)] + [None, None, f'=L{r}-L{rm}'], F)
for q in (r, rm, rd):
    for j in range(1, 13):
        wl.cell(q, j).font, wl.cell(q, j).fill = Font(bold=True), PatternFill('solid', fgColor=GRIS)
wl.cell(wl.max_row + 2, 1, 'Lotes completos (para comparar con Producción)').font = Font(bold=True, color=AZUL)
for cod, nom, *_ in PROD:
    fila_corte(f'{cod} completo', f'{nom} ({cod}), completo')

# ---------------------------------------------------------------- equipos por corte
we = hoja('CEROS y tramos por corte', ['Corte', 'Tipo', 'Equipo', 'Motor', 'Caja', 'Toma', 'Horas en marcha', 'kWh', 'Arranques', 'Corriente prom. (A)', 'Corriente máx. (A)', 'Frecuencia prom. (Hz)', 'Temp. máx. (°C)'], [30, 9, 12, 16, 10, 8, 12, 12, 11, 13, 13, 13, 11])
for r in eq:
    if r['corte'].startswith('entre') and 'sept' not in r['corte'] and r['corte'] not in orden:
        continue
    fila(we, [r['corte'], 'CERO' if r['tipo'] == 'CERO' else 'Tramo', r['equipo'], r['motor'], r['caja'], f"T{r['posicion_inversor']}"] + [num(r[k]) for k in ('horas_marcha', 'kwh', 'arranques', 'corr_prom_A', 'corr_max_A', 'frec_prom_Hz', 'temp_max_C')],
         {7: '#,##0.0', 8: '#,##0.0', 9: '0', 10: '0.00', 11: '0.00', 12: '0.0', 13: '0.0'})
we.auto_filter.ref = f'A1:M{we.max_row}'

wc = hoja('CEROS por día', ['Día', 'Equipo', 'Motor', 'Caja', 'Horas en marcha', 'kWh', 'Arranques', 'Corriente prom. (A)', 'Corriente máx. (A)', 'Frecuencia prom. (Hz)', 'Temp. máx. (°C)'], [12, 12, 16, 10, 12, 12, 11, 13, 13, 13, 11])
for r in dias:
    fila(wc, [r['dia_col'], r['equipo'], r['motor'], r['caja']] + [num(r[k]) for k in ('horas_marcha', 'kwh', 'arranques', 'corr_prom_A', 'corr_max_A', 'frec_prom_Hz', 'temp_max_C')],
         {5: '0.0', 6: '#,##0.0', 7: '0', 8: '0.00', 9: '0.00', 10: '0.0', 11: '0.0'})
wc.auto_filter.ref = f'A1:K{wc.max_row}'

wp = hoja('Paros de línea', ['Desde', 'Hasta', 'Minutos', 'Causa'], [18, 18, 11, 28])
for r in leer('hechos.csv'):
    if r['tipo'] == 'PARO_LINEA' and r['en_septiembre'] == 'True':
        fila(wp, [r['desde_col'], r['hasta_col'], int(r['detalle'].split('min=')[1]), r['causa']])
x = wp.max_row
fila(wp, ['Total', None, f'=SUM(C2:C{x})', None])
for j in range(1, 5):
    wp.cell(x + 1, j).font = Font(bold=True)

for w in wb.worksheets:
    w.page_setup.orientation = 'landscape'
    w.page_setup.fitToWidth, w.page_setup.fitToHeight = 1, 0
    w.sheet_properties.pageSetUpPr.fitToPage = True
wb.move_sheet('Diferencias halladas', offset=0)
wb.save(SALIDA)
print(SALIDA.name, 'pruebas', len(P), 'prioridad 1:', sum(1 for p in P if p[0] == 1), 'horas L2', round(hb, 1), '060', round(h60, 2), round(k60, 2))
