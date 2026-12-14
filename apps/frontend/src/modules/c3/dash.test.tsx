import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import type { ResumenRespuesta, SeriesRespuesta } from '../../contracts/series';
import { DashboardC3 } from './DashboardC3';
import { DashCabecera } from './DashCabecera';
import { useDashEstado } from './dashEstado';
import { diaColombia, finExclusivoUtc, inicioDiaUtc, sumarDias } from './dash.service';
import { SeleccionProvider } from './seleccion';
import { DEST } from './dashComun';

const H = { ENCENDIDO: 100, APAGADO: 50, EVENTO: 10, MANTENIMIENTO: 4 };
const RESUMEN: ResumenRespuesta = {
  cero: 'CERO-011', desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', primer_dato: '2026-07-02T10:00:00Z', horas: H,
  ciclos: [{ numero: 1, romano: 'I', inicio: '2026-07-02T10:00:00Z', fin: '2026-08-01T05:00:00Z', completo: false, horas: H }],
  info: { estado: 'ENCENDIDO', producto: 'Esmalte blanco', lote: 'L-1', linea: 1, caja_codigo: 'L1-C01', doble: true, inversores: [], caja_num: 1, sondas: [{ alias: 'S1', estado: 'OK', funcion: 'MOTOR', desde: '2026-07-01T00:00:00Z' }] },
  bloques: [
    { n: 1, estado: 'APAGADO', inicio: '2026-07-02T10:00:00Z', fin: '2026-07-02T12:30:00Z', minutos: 150 },
    { n: 2, estado: 'ENCENDIDO', inicio: '2026-07-02T12:30:00Z', fin: '2026-07-02T20:30:00Z', minutos: 480 },
  ],
  bloques_total: 2,
  ubicacion: { ubicacion_codigo: null, ubicacion_nombre: null, linea: 1, caja_codigo: 'L1-C01', caja_posicion: 1 },
};
const SERIE: SeriesRespuesta = {
  cero: 'CERO-011', variable: 'corr', nombre: 'Corriente', unidad: 'A', desde: RESUMEN.desde, hasta: RESUMEN.hasta, paso_min: 60, agregacion: 'max', fuente: 'inversor', inversor_num: 11,
  inversores: [{ inversor_num: 11, posicion_en_caja: 1, inversor_serie: 'GA-1', funcion: 'IMPELLER', caja_num: 1 }, { inversor_num: 12, posicion_en_caja: 2, inversor_serie: 'GA-2', funcion: 'ASPAS', caja_num: 1 }],
  aviso: 'Aviso del backend', nominal: 4.5, umbral_min: null, umbral_max: 5, 
  puntos: [{ t: '2026-07-02T12:00:00Z', v: 3.2 }, { t: '2026-07-02T13:00:00Z', v: 4.1 }],
  eventos: [{ instante: '2026-07-02T14:00:00Z', fin: null, tipo: 'FALLA', codigo_falla_id: 3 }],
};
const cero = (n: number, caja: string | null) => ({ codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: null, estado: 'EN_MARCHA', lote: null, rssi: -60, rssi_ts: null });
const ARBOL: ArbolData = {
  actualizado: '2026-12-09T15:00:00Z',
  lineas: [{ numero: 1, nombre: 'Línea 1', ceros: [cero(11, 'L1-C01')], tramos: [{ numero: 1, activo: true, caja_codigo: 'L1-C01', nodo_mac: null }] }],
  fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cero(60, null)] }],
};

const MOMENTO = {
  periodo: { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', esAhora: false },
  linea: { id: 'g1', codigo: 'L1', activaPorCalendario: true },
  lote: { codigo: 'LT-9', producto: 'Barniz mate', inicio: null, fin: null }, lotes: [],
  ceros: [
    { ceroId: 'a', codigo: 'CERO-011', cajaId: 'x', cajaCodigo: 'L1-C01', activoEnPeriodo: true, lote: { codigo: 'LT-9', producto: 'Barniz mate' }, horasEnMarcha: 12.5, ultimaLectura: null },
    { ceroId: 'b', codigo: 'CERO-012', cajaId: 'x', cajaCodigo: 'L1-C01', activoEnPeriodo: false, lote: null, horasEnMarcha: 0, ultimaLectura: null },
  ],
  cajas: [{ cajaId: 'x', codigo: 'L1-C01', orden: 1, esSensorPiezas: false, activaEnPeriodo: true, cerosActivos: 1 }],
};
const ARBOL_2: ArbolData = { ...ARBOL, lineas: [{ ...ARBOL.lineas[0], ceros: [cero(11, 'L1-C01'), cero(12, 'L1-C01')] }] };

function Montaje({ inicial, arbol = ARBOL, linea = null }: { inicial: string | null; arbol?: ArbolData; linea?: number | null }) {
  const d = useDashEstado();
  return (
    <SeleccionProvider inicial={{ linea, banco: null, cero: inicial, tramo: null }}>
      <DashCabecera d={d} necesitaCero={!inicial} />
      <DashboardC3 d={d} arbol={arbol} />
    </SeleccionProvider>
  );
}

let llamadas: string[];
let conLinea = false;
let custom: ResumenRespuesta | null = null;
const LINEA: NonNullable<ResumenRespuesta['linea_tiempo']> = [['APAGADO', 0, 5000], ['EVENTO', 5000, 5005], ['ENCENDIDO', 5005, 20000], ['APAGADO', 20000, 20001], ['ENCENDIDO', 20001, 43000], ['MANTENIMIENTO', 43000, 44640]];
beforeEach(() => {
  llamadas = [];
  conLinea = false;
  custom = null;
  vi.stubGlobal('fetch', vi.fn(async (url: string) => {
    llamadas.push(String(url));
    const cuerpo = String(url).includes('/api/series') ? SERIE : String(url).includes('/api/periodo/momento') ? MOMENTO : custom ? custom : conLinea ? { ...RESUMEN, linea_tiempo: LINEA } : RESUMEN;
    return { ok: true, status: 200, json: async () => cuerpo } as Response;
  }));
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

/** Ancho angular de un path de sector (M x y A r r 0 g 1 x y …): de su punto inicial al final sobre el arco exterior */
const anchoGrados = (d: string) => {
  const n = d.match(/-?\d+(\.\d+)?/g)!.map(Number);
  const ang = (x: number, y: number) => (Math.atan2(x - 100, 100 - y) * 180) / Math.PI;
  return ((((ang(n[7], n[8]) - ang(n[0], n[1])) % 360) + 360) % 360);
};
const montarCon = async (resumen: ResumenRespuesta) => {
  custom = resumen;
  render(<Montaje inicial="CERO-011" />);
  await waitFor(() => expect(document.querySelector('[data-aro="interno"]')).toBeTruthy());
};

describe('fechas de Colombia → UTC', () => {
  it('inicio del día = 05:00Z y «hasta» exclusivo = 05:00Z del día siguiente', () => {
    expect(inicioDiaUtc('2026-07-01')).toBe('2026-07-01T05:00:00Z');
    expect(finExclusivoUtc('2026-07-31')).toBe('2026-08-01T05:00:00Z');
    expect(finExclusivoUtc('2026-12-31')).toBe('2027-01-01T05:00:00Z');
  });
  it('día de Colombia de un instante UTC y suma de días', () => {
    expect(diaColombia('2026-07-02T03:00:00Z')).toBe('2026-07-01');
    expect(diaColombia('2026-07-02T05:00:00Z')).toBe('2026-07-02');
    expect(sumarDias('2026-07-31', -6)).toBe('2026-07-25');
  });
});

describe('pestaña Dashboard', () => {
  it('aro interno: línea de tiempo con raya mínima de 1,2° en la mitad interna y aro externo intacto', async () => {
    const externo = async () => {
      render(<Montaje inicial="CERO-011" />);
      await waitFor(() => expect(screen.getByText('Esmalte blanco')).toBeTruthy());
      await waitFor(() => expect(document.querySelector('svg[role="img"]')).toBeTruthy());
      const out = Array.from(document.querySelectorAll('svg[role="img"] path')).filter((p) => /A97 /.test(p.getAttribute('d') ?? '')).map((p) => p.getAttribute('d'));
      const svg = document.querySelector('svg[role="img"]');
      cleanup();
      return { out, svg };
    };
    const sin = await externo();
    expect(sin.out.length).toBeGreaterThan(0);
    conLinea = true;
    render(<Montaje inicial="CERO-011" />);
    await waitFor(() => expect(document.querySelector('[data-aro="interno"]')).toBeTruthy());
    const raya = document.querySelector('[data-raya="EVENTO"]')!;
    expect(raya.querySelector('title')!.textContent).toMatch(/Evento: \d\d\/\d\d \d\d:\d\d – \d\d\/\d\d \d\d:\d\d/);
    expect(raya.getAttribute('fill')).toBe(DEST.EVENTO[1]);
    expect(document.querySelector('[data-raya="MANTENIMIENTO"]')).toBeTruthy();
    expect(anchoGrados(raya.getAttribute('d')!)).toBeGreaterThanOrEqual(1.19);
    expect(screen.getByText(/Evento \(1\)/)).toBeTruthy();
    const con = Array.from(document.querySelectorAll('svg[role="img"] path')).filter((p) => /A97 /.test(p.getAttribute('d') ?? '')).map((p) => p.getAttribute('d'));
    expect(con).toEqual(sin.out);
  });

  it('aro interno: dos meses proporcionales a su tiempo (julio 31/41, agosto 10/41)', async () => {
    await montarCon({ ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-08-11T05:00:00Z', ciclos: [], linea_tiempo: [['ENCENDIDO', 0, 59040]] });
    const meses = Array.from(document.querySelectorAll('[data-mes]'));
    expect(meses.map((m) => m.getAttribute('data-mes'))).toEqual(['2026-07', '2026-08']);
    expect(Math.abs(anchoGrados(meses[0].getAttribute('d')!) - 271.2)).toBeLessThan(1.5);
    expect(Math.abs(anchoGrados(meses[1].getAttribute('d')!) - 86.8)).toBeLessThan(1.5);
    expect(meses[0].querySelector('title')!.textContent).toMatch(/^Julio 2026 · 0 eventos · 0 h en evento · 0 h mantenimiento$/);
    expect(document.querySelectorAll('[data-muesca]')).toHaveLength(1);
    const nombres = Array.from(document.querySelectorAll('svg[role="img"] text[class*="dbmes"]')).map((x) => x.textContent);
    expect(nombres).toEqual(['Julio', '10 días de agosto']);
  });

  it('aro interno: con solo julio no hay muescas y se escribe «Julio»', async () => {
    await montarCon({ ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', ciclos: [], linea_tiempo: [['ENCENDIDO', 0, 44640]] });
    expect(document.querySelectorAll('[data-muesca]')).toHaveLength(0);
    expect(Array.from(document.querySelectorAll('text[class*="dbmes"]')).map((x) => x.textContent)).toEqual(['Julio']);
  });

  it('aro interno: 10 eventos de 5 min cada 15 min se agrupan en una raya', async () => {
    const ev = Array.from({ length: 10 }, (_, i) => ['EVENTO', 1000 + 15 * i, 1005 + 15 * i] as const);
    await montarCon({ ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z', ciclos: [], linea_tiempo: [['ENCENDIDO', 0, 1000], ...ev.map((e) => [...e] as ['EVENTO', number, number]), ['ENCENDIDO', 1150, 43200]] });
    const rayas = document.querySelectorAll('[data-raya="EVENTO"]');
    expect(rayas).toHaveLength(1);
    expect(rayas[0].getAttribute('data-n')).toBe('10');
    expect(rayas[0].querySelector('title')!.textContent).toMatch(/^10 eventos: .* · 50 min en evento$/);
  });

  it('aro interno: un evento aislado mide al menos 1,2° y ocupa los radios 64–69', async () => {
    await montarCon({ ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z', ciclos: [], linea_tiempo: [['ENCENDIDO', 0, 1000], ['EVENTO', 1000, 1005], ['ENCENDIDO', 1005, 43200]] });
    const d = document.querySelector('[data-raya="EVENTO"]')!.getAttribute('d')!;
    expect(anchoGrados(d)).toBeGreaterThanOrEqual(1.19);
    expect(d).toContain('A69 69');
    expect(d).toContain('A64 64');
  });

  it('aro externo: la porción de Evento mide al menos 6°', async () => {
    const h = { ENCENDIDO: 3000, APAGADO: 480, EVENTO: 2, MANTENIMIENTO: 0 };
    await montarCon({ ...RESUMEN, horas: h, ciclos: [{ ...RESUMEN.ciclos[0], horas: h }], linea_tiempo: [['ENCENDIDO', 0, 1000], ['EVENTO', 1000, 1120], ['ENCENDIDO', 1120, 43000]] });
    const ev = Array.from(document.querySelectorAll('svg[role="img"] path')).find((p) => /A97 /.test(p.getAttribute('d') ?? '') && p.getAttribute('fill') === DEST.EVENTO[1])!;
    expect(anchoGrados(ev.getAttribute('d')!)).toBeGreaterThanOrEqual(5.99);
  });

  it('sin CERO muestra el aviso y no consulta al backend', () => {
    render(<Montaje inicial={null} />);
    expect(screen.getAllByText('Elige un CERO en el árbol').length).toBeGreaterThan(0);
    expect(llamadas).toHaveLength(0);
  });

  it('con CERO consulta con el rango de julio en UTC y pinta las cuatro tarjetas', async () => {
    render(<Montaje inicial="CERO-011" />);
    await waitFor(() => expect(screen.getByText('Esmalte blanco')).toBeTruthy());
    const res = llamadas.find((u) => u.includes('/api/dashboard/resumen'))!;
    expect(res).toContain('cero=CERO-011');
    expect(res).toContain('desde=2026-07-01T05%3A00%3A00Z');
    expect(res).toContain('hasta=2026-08-01T05%3A00%3A00Z');
    expect(llamadas.some((u) => u.includes('/api/series') && u.includes('var=corr'))).toBe(true);
    expect(screen.getByText('L1-C01 · T1 + T2')).toBeTruthy();
    expect(screen.getByText('Resumen del período (2)')).toBeTruthy();
    await waitFor(() => expect(screen.getByText('Aviso del backend')).toBeTruthy());
    expect(screen.getByText('Ubicación de equipos')).toBeTruthy();
    expect(screen.getByText(/CERO-011 en L1-C01 · Línea 1/)).toBeTruthy();
    // horas de la leyenda
    expect(screen.getByText('100 h')).toBeTruthy();
  });

  it('con línea elegida pide el momento y el mapa pone punto verde solo a los CEROS activos en el período', async () => {
    render(<Montaje inicial="CERO-011" arbol={ARBOL_2} linea={1} />);
    await waitFor(() => expect(document.querySelector('[data-cero="CERO-011"]')?.getAttribute('data-activo')).toBe('true'));
    expect(llamadas.filter((u) => u.includes('/api/periodo/momento'))).toHaveLength(1);
    expect(llamadas.find((u) => u.includes('/api/periodo/momento'))).toContain('linea=1');
    const fill = (c: string) => document.querySelector(`[data-cero="${c}"] circle:not([class])`)?.getAttribute('fill');
    expect(fill('CERO-011')).toBe('#5FE29A');
    expect(document.querySelector('[data-cero="CERO-012"]')?.getAttribute('data-activo')).toBe('false');
    expect(fill('CERO-012')).not.toBe('#5FE29A');
    // El banco (otra ubicación) no tiene dato del período: nunca verde
    expect(fill('CERO-060')).not.toBe('#5FE29A');
  });

  it('la dona muestra el producto del lote y el encendido del período, no los del resumen', async () => {
    render(<Montaje inicial="CERO-011" linea={1} />);
    await waitFor(() => expect(screen.getByText('Barniz mate')).toBeTruthy());
    expect(screen.queryByText('Esmalte blanco')).toBeNull();
    const estado = screen.getAllByText('Estado')[0].parentElement?.textContent ?? '';
    expect(estado).toContain('Encendido');
    expect(estado).not.toContain('h en marcha');
  });

  it('la tabla muestra la hora de Colombia (UTC−5)', async () => {
    render(<Montaje inicial="CERO-011" />);
    await waitFor(() => expect(screen.getByText('Resumen del período (2)')).toBeTruthy());
    const celdas = Array.from(document.querySelectorAll('tbody tr')).map((tr) => tr.textContent);
    expect(celdas.some((t) => t!.includes('07:30') && t!.includes('15:30'))).toBe(true);
  });

  it('selector de toma si hay dos tomas; elegir T2 vuelve a consultar con inversor_num=12', async () => {
    render(<Montaje inicial="CERO-011" />);
    const grupo = await screen.findByRole('group', { name: 'Toma' });
    fireEvent.click(within(grupo).getByText(/^T2/));
    await waitFor(() => expect(llamadas.some((u) => u.includes('inversor_num=12'))).toBe(true));
  });

  it('cambiar de variable consulta la nueva variable', async () => {
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    fireEvent.click(screen.getByRole('radio', { name: 'Temperatura' }));
    await waitFor(() => expect(llamadas.some((u) => u.includes('var=temp'))).toBe(true));
  });

  it('clic en un CERO del plano lo elige en la selección global', async () => {
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    fireEvent.click(document.querySelector('[data-cero="CERO-060"]')!);
    await waitFor(() => expect(llamadas.some((u) => u.includes('cero=CERO-060'))).toBe(true));
  });

  it('un error del backend se muestra en la tarjeta', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => ({ ok: false, status: 404, json: async () => ({ mensaje: 'CERO sin datos en el rango' }) }) as Response));
    render(<Montaje inicial="CERO-011" />);
    await waitFor(() => expect(screen.getAllByText('CERO sin datos en el rango').length).toBeGreaterThan(0));
  });

  it('«Hasta» anterior a «Desde» muestra el mensaje y no consulta', async () => {
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    fireEvent.change(screen.getByLabelText('Hasta'), { target: { value: '2026-06-01' } });
    expect(screen.getByText(/igual o posterior/)).toBeTruthy();
  });

  it('sin CERO las fechas están deshabilitadas; con CERO el rango con datos va del primer dato a hoy y avisa si se sale', async () => {
    const { unmount } = render(<Montaje inicial={null} />);
    expect((screen.getByLabelText('Desde') as HTMLInputElement).disabled).toBe(true);
    unmount();
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    await waitFor(() => expect((screen.getByLabelText('Desde') as HTMLInputElement).min).toBe('2026-07-02'));
    fireEvent.change(screen.getByLabelText('Desde'), { target: { value: '2026-06-01' } });
    expect(screen.getByText(/Fuera del rango con datos \(02\/07\/2026 – /)).toBeTruthy();
  });

  it('el plano pinta todos los CEROS de cada caja, los sin caja de la línea y los 10 de Disponibles', async () => {
    const ceros = (...n: number[]) => n.map((x) => cero(x, null));
    const grande: ArbolData = {
      actualizado: ARBOL.actualizado,
      lineas: [{ numero: 1, nombre: 'Línea 1', ceros: [cero(11, 'L1-C01'), cero(14, 'L1-C01'), cero(22, 'L1-C01'), cero(37, 'L1-C02'), cero(35, null)], tramos: [{ numero: 1, activo: true, caja_codigo: 'L1-C01', nodo_mac: null }] }],
      fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: ceros(60, 61, 62, 63, 64, 65, 66, 67, 68, 69) }],
    };
    render(<Montaje inicial={null} arbol={grande} />);
    for (const n of [11, 14, 22, 37, 35, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69]) expect(document.querySelector(`[data-cero="CERO-0${n}"]`), `CERO-0${n}`).toBeTruthy();
    expect(screen.getByText('s/c')).toBeTruthy();
  });

  it('la dona con un solo ciclo no escribe fechas de corte y el globo de Sonda sigue', async () => {
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    const dona = screen.getByRole('img', { name: /Ciclos entre mantenimientos/ });
    expect(dona.querySelector('text')?.textContent ?? '').not.toMatch(/\d{2}\/\d{2}\/\d{4}/);
    expect(dona.querySelector('line title')).toBeNull();
    expect(screen.getByText('Sonda').getAttribute('title')).toContain('Sonda S1 · MOTOR · OK');
  });

  it('con dos ciclos: clic en un segmento elige el ciclo y se escriben las fechas del corte', async () => {
    const dos: ResumenRespuesta = { ...RESUMEN, ciclos: [
      { numero: 1, romano: 'I', inicio: '2026-07-02T10:00:00Z', fin: '2026-07-15T05:00:00Z', completo: true, horas: H },
      { numero: 2, romano: 'II', inicio: '2026-07-16T05:00:00Z', fin: '2026-08-01T05:00:00Z', completo: false, horas: H },
    ] };
    vi.stubGlobal('fetch', vi.fn(async (url: string) => ({ ok: true, status: 200, json: async () => (String(url).includes('/api/series') ? SERIE : dos) }) as Response));
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    const dona = screen.getByRole('img', { name: /Ciclos entre mantenimientos/ });
    expect(dona.querySelectorAll('text[class*="dbdf"]')).toHaveLength(0);
    fireEvent.click(dona.querySelector('g[data-ciclo="1"]')!);
    await waitFor(() => expect(dona.querySelectorAll('text[class*="dbdf"]')).toHaveLength(2));
    expect(Array.from(dona.querySelectorAll('text[class*="dbdf"]')).map((t) => t.textContent)).toEqual(['15/07/2026', '16/07/2026']);
  });

  it('modo Detalle: pide solo los últimos 14 días del período y dibuja con desplazamiento', async () => {
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Aviso del backend');
    fireEvent.click(screen.getByRole('button', { name: 'Detalle' }));
    await waitFor(() => expect(llamadas.some((u) => u.includes('/api/series') && u.includes('desde=2026-07-18T05%3A00%3A00Z') && u.includes('hasta=2026-08-01T05%3A00%3A00Z'))).toBe(true));
    await waitFor(() => expect(document.querySelector('svg[data-detalle="si"]')).toBeTruthy());
    expect(screen.getByRole('button', { name: 'Detalle' }).getAttribute('aria-pressed')).toBe('true');
    fireEvent.click(screen.getByRole('button', { name: 'Resumen' }));
    await waitFor(() => expect(document.querySelector('svg[data-detalle="si"]')).toBeNull());
  });
});
