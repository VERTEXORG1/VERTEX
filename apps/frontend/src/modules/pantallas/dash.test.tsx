import { useEffect, useState } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento, PeriodoUtc } from '../../contracts/momento';
import type { ClaveBanco } from '../../contracts/arbol';
import type { ResumenRespuesta, SeriesRespuesta } from '../../contracts/series';
import { PantallaDashboard } from './PantallaDashboard';
import { DashCabecera } from './DashCabecera';
import { useDashEstado } from './dashEstado';
import { diaColombia, finExclusivoUtc, inicioDiaUtc, sumarDias } from './dash.service';
import { CajaEquipo } from './CajaEquipo';
import { SIN_SELECCION, SeleccionProvider, useSeleccion } from './seleccion';
import type { TipoEquipo } from './seleccion';
import { publicarMotores } from './motores';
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

const ceroM = (n: number, caja: string, activoEnPeriodo: boolean, num: number) => ({ equipo_num: num, codigo: `CERO-0${n}`, caja_num: 1, cajaCodigo: caja, activoEnPeriodo, lote: n === 11 ? { codigo: 'LT-9', producto: 'Barniz mate' } : null, horasEnMarcha: activoEnPeriodo ? 12.5 : 0, ultimaLectura: null });
const momentoCon = (desde: string, hasta: string, ceros: ReturnType<typeof ceroM>[]): Momento => ({
  periodo: { desde, hasta, esAhora: false },
  linea: { sistema_id: 1, codigo: 'L1', activaPorCalendario: true },
  lote: { codigo: 'LT-9', producto: 'Barniz mate', inicio: null, fin: null }, lotes: [],
  ceros,
  // La caja C02 va primero en el orden de cajas (orden 1), luego C01 (2) y C03 (3)
  cajas: [
    { caja_num: 2, codigo: 'L1-C02', orden: 1, esSensorPiezas: false, activaEnPeriodo: true, cerosActivos: 1 },
    { caja_num: 1, codigo: 'L1-C01', orden: 2, esSensorPiezas: false, activaEnPeriodo: true, cerosActivos: 1 },
    { caja_num: 3, codigo: 'L1-C03', orden: 3, esSensorPiezas: false, activaEnPeriodo: true, cerosActivos: 1 },
  ],
});
/** Respuesta del momento según el período pedido: del 16 de julio en adelante el CERO-021 ya no trabaja y el primero activo pasa a ser el CERO-011; «nadie» = ninguno trabajó */
let nadie = false;
const momentoPara = (url: string): Momento => {
  const q = new URL(url, 'http://x').searchParams;
  const desde = q.get('desde') ?? '2026-07-01T05:00:00Z', hasta = q.get('hasta') ?? '2026-08-01T05:00:00Z';
  const tarde = desde.startsWith('2026-07-16');
  return momentoCon(desde, hasta, [
    ceroM(11, 'L1-C01', !nadie, 11), ceroM(12, 'L1-C01', false, 12), ceroM(21, 'L1-C02', !nadie && !tarde, 21), ceroM(31, 'L1-C03', !nadie, 31),
  ]);
};
const ARBOL_M: ArbolData = {
  ...ARBOL,
  lineas: [{ ...ARBOL.lineas[0], ceros: [cero(11, 'L1-C01'), cero(12, 'L1-C01'), cero(21, 'L1-C02'), cero(31, 'L1-C03')], tramos: [{ numero: 1, activo: false, caja_codigo: 'L1-C01', nodo_mac: null }, { numero: 2, activo: true, caja_codigo: 'L1-C02', nodo_mac: null }] }],
  fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cero(61, null), cero(60, null)] }],
};
const ARBOL_2: ArbolData = { ...ARBOL, lineas: [{ ...ARBOL.lineas[0], ceros: [cero(11, 'L1-C01'), cero(12, 'L1-C01')] }] };

/** Lo que hace PantallasPage al montar: el tipo de equipo y el período salen del árbol */
function Arranque({ equipo, periodo }: { equipo?: TipoEquipo; periodo?: PeriodoUtc }) {
  const { elegirEquipo, setPeriodo, setRangoLocal } = useSeleccion();
  useEffect(() => {
    if (equipo) elegirEquipo(equipo);
    if (periodo) setPeriodo(periodo);
  }, [equipo, periodo, elegirEquipo, setPeriodo]);
  const otro = () => setPeriodo({ desde: '2026-07-16T05:00:00Z', hasta: '2026-08-01T05:00:00Z' });
  return (
    <>
      <button type="button" onClick={otro}>otro período</button>
      <button type="button" onClick={() => { setRangoLocal('2026-07-16', '2026-07-31'); otro(); }}>otro período local</button>
    </>
  );
}
function Interior({ arbol }: { arbol: ArbolData }) {
  const d = useDashEstado();
  return (
    <>
      <DashCabecera d={d} arbol={arbol} />
      <PantallaDashboard d={d} arbol={arbol} />
    </>
  );
}
/** Lo que el árbol y la pestaña ven, y botones que hacen lo que PantallasPage y el árbol */
function Sonda() {
  const { seleccion, rangoArbol, rangoLocal, setRangoLocal, cambiarPestana, irA } = useSeleccion();
  return (
    <>
      <output data-testid="sonda">{JSON.stringify({ linea: seleccion.linea, banco: seleccion.banco, cero: seleccion.cero, tramo: seleccion.tramo, arbol: rangoArbol, local: rangoLocal })}</output>
      <button type="button" onClick={() => setRangoLocal('2026-07-01', '2026-07-15')}>sonda fecha 1-15</button>
      <button type="button" onClick={() => setRangoLocal('2026-06-01', '2026-06-30')}>sonda fecha junio</button>
      <button type="button" onClick={() => cambiarPestana(true)}>sonda cambia pestaña</button>
      <button type="button" onClick={() => irA({})}>sonda todas</button>
    </>
  );
}
const sonda = () => JSON.parse(screen.getByTestId('sonda').textContent!) as { linea: number | null; banco: string | null; cero: string | null; tramo: number | null; arbol: { desde: string; hasta: string }; local: { desde: string; hasta: string } | null };
function Montaje({ inicial, arbol = ARBOL, linea = null, banco = null, equipo, periodo, conSonda = false }: { inicial: string | null; arbol?: ArbolData; linea?: number | null; banco?: ClaveBanco | null; equipo?: TipoEquipo; periodo?: PeriodoUtc; conSonda?: boolean }) {
  return (
    <SeleccionProvider inicial={{ linea, banco, cero: inicial, tramo: null }}>
      {conSonda && <Sonda />}
      <Arranque equipo={equipo} periodo={periodo} />
      <Interior arbol={arbol} />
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
  nadie = false;
  vi.stubGlobal('fetch', vi.fn(async (url: string) => {
    llamadas.push(String(url));
    const cuerpo = String(url).includes('/api/series') ? SERIE : String(url).includes('/api/periodo/momento') ? momentoPara(String(url)) : custom ? custom : conLinea ? { ...RESUMEN, linea_tiempo: LINEA } : RESUMEN;
    return { ok: true, status: 200, json: async () => cuerpo } as Response;
  }));
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

const montarCon = async (resumen: ResumenRespuesta) => {
  custom = resumen;
  render(<Montaje inicial="CERO-011" />);
  await waitFor(() => expect(document.querySelector('svg[role="img"] path')).toBeTruthy());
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
  // Punto inicial y final (ángulo en grados) del borde exterior de una porción
  const angulos = (d: string) => {
    const [, x0, y0, x1, y1] = d.match(/^M([\d.-]+) ([\d.-]+)A[\d.]+ [\d.]+ 0 \d 1 ([\d.-]+) ([\d.-]+)/)!.map(Number);
    return [[x0, y0], [x1, y1]].map(([x, y]) => ((Math.atan2(x - 100, 100 - y) * 180) / Math.PI + 360) % 360);
  };
  const porciones = (color: string) => Array.from(document.querySelectorAll('svg[role="img"] path'))
    .filter((p) => p.getAttribute('fill') === color && p.getAttribute('d')!.includes('A97 97')).map((p) => angulos(p.getAttribute('d')!));
  const CON_MTTO = {
    ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z',
    mantenimientos: [{ inicio: '2026-07-04T05:00:00Z', fin: '2026-07-05T05:00:00Z' }],
    previo: { inicio: '2026-07-01T05:00:00Z', fin: '2026-07-05T05:00:00Z', horas: { ...H, MANTENIMIENTO: 24 } },
    ciclos: [{ ...RESUMEN.ciclos[0], numero: 1, romano: 'I', inicio: '2026-07-05T05:00:00Z', fin: '2026-07-31T05:00:00Z', completo: false }],
    linea_tiempo: [['ENCENDIDO', 0, 4320], ['MANTENIMIENTO', 4320, 5760], ['ENCENDIDO', 5760, 20000], ['EVENTO', 20000, 20300], ['APAGADO', 20300, 43200]],
  } as typeof RESUMEN;

  it('un solo aro cortado por mes: julio y agosto, estados agrupados y nombres por fuera', async () => {
    await montarCon({ ...RESUMEN, desde: '2026-07-01T05:00:00Z', hasta: '2026-08-11T05:00:00Z', ciclos: [], previo: { inicio: '2026-07-01T05:00:00Z', fin: '2026-08-11T05:00:00Z', horas: H }, linea_tiempo: [['ENCENDIDO', 0, 30000], ['EVENTO', 30000, 30005], ['ENCENDIDO', 30005, 59040]] });
    const meses = Array.from(document.querySelectorAll('[data-pieza="mes"]'));
    expect(meses.map((m) => m.getAttribute('data-mes'))).toEqual(['2026-07', '2026-08']);
    expect(meses[0].querySelectorAll('path')).toHaveLength(2);
    expect(meses[0].querySelector('title')!.textContent).toMatch(/^Julio 2026 · Encendido .* h, Apagado 0 h, Evento 0,1 h$/);
    expect(document.querySelectorAll('[data-corte]')).toHaveLength(1);
    expect(document.querySelector('[data-inicio] title')!.textContent).toMatch(/^Inicio: 0?1\/0?7\/2026$/);
    expect(Array.from(document.querySelectorAll('svg[role="img"] text[class*="dbmes"]')).map((x) => x.textContent)).toEqual(['Julio', 'Agosto']);
    expect(document.querySelector('[data-aro]')).toBeNull();
    expect(screen.getByText(/Evento \(1\)/)).toBeTruthy();
  });

  it('con solo julio no hay cortes, solo la línea de inicio, y se escribe «Julio»', async () => {
    await montarCon({ ...RESUMEN, ciclos: [], previo: { inicio: '2026-07-01T05:00:00Z', fin: '2026-08-01T05:00:00Z', horas: H }, linea_tiempo: [['ENCENDIDO', 0, 44640]] });
    expect(document.querySelectorAll('[data-corte]')).toHaveLength(0);
    expect(document.querySelectorAll('[data-inicio]')).toHaveLength(1);
    expect(Array.from(document.querySelectorAll('text[class*="dbmes"]')).map((x) => x.textContent)).toEqual(['Julio']);
  });

  it('«Todo»: el inicio cae en 270°, el mantenimiento es una pieza naranja con su raya y las fechas a los lados', async () => {
    await montarCon(CON_MTTO);
    const [[a]] = porciones(DEST.ENCENDIDO[1]);
    expect(Math.abs(a - 270 - 0.8)).toBeLessThan(0.1);
    const mt = porciones(DEST.MANTENIMIENTO[1]);
    expect(mt).toHaveLength(1);
    const dona = screen.getByRole('img', { name: /Ciclos entre mantenimientos/ });
    expect(Array.from(dona.querySelectorAll('text[class*="dbdf"]')).map((t) => t.textContent)).toEqual(['04/07/2026', '05/07/2026']);
    expect(dona.querySelectorAll('[data-pieza="mantenimiento"]')).toHaveLength(1);
    // Un solo mantenimiento: ni números ni botones, y las piezas no se eligen
    expect(dona.querySelector('[data-ciclo]')).toBeNull();
    expect(dona.querySelector('text[class*="dbrom"]')).toBeNull();
    expect(screen.queryByRole('button', { name: 'I' })).toBeNull();
  });

  it('dos ciclos: números opuestos y con la inclinación de las fechas; el ciclo elegido arranca en 270° y cierra con su mantenimiento', async () => {
    await montarCon({ ...CON_MTTO,
      mantenimientos: [...CON_MTTO.mantenimientos!, { inicio: '2026-07-18T05:00:00Z', fin: '2026-07-19T05:00:00Z' }],
      ciclos: [{ ...CON_MTTO.ciclos[0], fin: '2026-07-19T05:00:00Z', completo: true }, { ...CON_MTTO.ciclos[0], numero: 2, romano: 'II', inicio: '2026-07-19T05:00:00Z' }],
      linea_tiempo: [['ENCENDIDO', 0, 4320], ['MANTENIMIENTO', 4320, 5760], ['ENCENDIDO', 5760, 24480], ['MANTENIMIENTO', 24480, 25920], ['APAGADO', 25920, 43200]] } as typeof RESUMEN);
    const dona = screen.getByRole('img', { name: /Ciclos entre mantenimientos/ });
    const rom = Array.from(dona.querySelectorAll('text[class*="dbrom"]'));
    expect(rom.map((x) => x.textContent)).toEqual(['I', 'II']);
    const num = (e: Element, a: string) => Number(e.getAttribute(a));
    expect(num(rom[0], 'x') + num(rom[1], 'x')).toBeCloseTo(200, 1);
    expect(num(rom[0], 'y') + num(rom[1], 'y')).toBeCloseTo(200, 1);
    const giro = (e: Element) => Number(e.getAttribute('transform')!.match(/rotate\(([\d.-]+)/)![1]);
    const f = Array.from(dona.querySelectorAll('text[class*="dbdf"]')).map(giro);
    expect(giro(rom[0])).toBeCloseTo(giro(rom[1]), 1);
    // Paralelo al eje medio de las dos rayas
    expect(Math.abs(Math.sin(((giro(rom[0]) - (f[0] + f[2]) / 2) * Math.PI) / 90))).toBeLessThan(0.01);
    fireEvent.click(screen.getByRole('button', { name: 'I' }));
    await waitFor(() => expect(dona.querySelector('[data-pieza][data-ciclo]')).toBeNull());
    expect(Math.abs(porciones(DEST.ENCENDIDO[1])[0][0] - 270)).toBeLessThan(0.1);
    const [[a, b]] = porciones(DEST.MANTENIMIENTO[1]);
    expect(a).toBeLessThan(270);
    expect(Math.abs(b - 270)).toBeLessThan(0.1);
    expect(Array.from(dona.querySelectorAll('text[class*="dbdf"]')).map((t) => t.textContent)).toEqual(['18/07/2026', '19/07/2026']);
  });

  it('sin CERO muestra el aviso y no consulta al backend', () => {
    render(<Montaje inicial={null} />);
    expect(screen.getAllByText('Elige un equipo').length).toBeGreaterThan(0);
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
    expect(screen.queryByText(/L1-C01 · T1/)).toBeNull(); // «Línea» dice solo la línea
    expect(screen.getAllByText('Línea 1').some((e) => e.tagName === 'DD')).toBe(true);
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

  it('selector de punto si hay dos puntos; elegir T2 vuelve a consultar con inversor_num=12', async () => {
    render(<Montaje inicial="CERO-011" />);
    const grupo = await screen.findByRole('group', { name: 'Punto' });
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

  it('la cabecera no tiene campos Desde/Hasta: muestra la ruta del árbol y, sin línea, el botón «Elige equipo»', () => {
    render(<Montaje inicial={null} />);
    expect(screen.queryByLabelText('Desde')).toBeNull();
    expect(screen.queryByLabelText('Hasta')).toBeNull();
    const ruta = screen.getByLabelText(/^Ruta:/);
    expect(ruta.textContent).not.toContain('Elige una línea');
    expect(screen.getByRole('button', { name: 'Elige equipo' })).toBeTruthy();
    expect(document.body.textContent).not.toMatch(/falta elegir/i);
  });

  it('con CEROS en una línea la ruta termina en el desplegable del número («CERO 021 ▾») y no repite «CEROS»', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" />);
    await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    const ruta = screen.getByLabelText(/^Ruta:/);
    expect(ruta.textContent).toContain('Línea 1');
    expect(ruta.textContent).not.toContain('CEROS');
    expect(ruta.textContent).not.toContain('Elige un equipo');
  });

  it('elige solo el primer CERO activo en el orden de cajas (C02 va antes que C01) y el inactivo no se puede elegir', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" />);
    const b = await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    await waitFor(() => expect(llamadas.some((u) => u.includes('cero=CERO-021'))).toBe(true));
    fireEvent.click(b);
    const lista = screen.getByRole('listbox');
    const ops = within(lista).getAllByRole('option');
    expect(ops.map((o) => o.textContent)).toEqual(['C02CERO 021', 'C01CERO 011', 'C01CERO 012sin trabajo', 'C03CERO 031']);
    expect(ops.map((o) => o.querySelector('span')!.textContent)).toEqual(['CERO 021', 'CERO 011', 'CERO 012', 'CERO 031']);
    const inactivo = within(lista).getByRole('option', { name: /CERO 012/ }) as HTMLButtonElement;
    expect(inactivo.disabled).toBe(true);
    fireEvent.click(inactivo);
    expect(screen.getByRole('button', { name: 'CERO elegido: CERO 021' })).toBeTruthy();
    // uno activo sí se elige y la lista se cierra
    fireEvent.click(within(lista).getByRole('option', { name: /CERO 031/ }));
    await screen.findByRole('button', { name: 'CERO elegido: CERO 031' });
    expect(screen.queryByRole('listbox')).toBeNull();
  });

  it('en el desplegable se cambia de CERO a Tramo y de vuelta; la lista sigue abierta y elige el primero activo', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} />);
    fireEvent.click(await screen.findByRole('button', { name: 'CERO elegido: CERO 021' }));
    expect(screen.getByRole('button', { name: 'CERO' }).getAttribute('aria-pressed')).toBe('true');
    fireEvent.click(screen.getByRole('button', { name: 'Tramo' }));
    await screen.findByRole('button', { name: 'Tramo elegido: Tramo 2' });
    expect(within(screen.getByRole('listbox')).getAllByRole('option')).toHaveLength(2);
    fireEvent.click(screen.getByRole('button', { name: 'CERO' }));
    await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    expect(within(screen.getByRole('listbox')).getAllByRole('option')).toHaveLength(4);
  });

  it('el listado de CEROS marca 1M o 2M junto al número', async () => {
    const conMot: ArbolData = { ...ARBOL_M, lineas: [{ ...ARBOL_M.lineas[0], ceros: ARBOL_M.lineas[0].ceros.map((c) => ({ ...c, motores: c.codigo === 'CERO-021' ? 2 : 1 })) }] };
    publicarMotores(conMot);
    render(<Montaje inicial={null} arbol={conMot} linea={1} />);
    const b = await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    expect(b.textContent).toContain('2M');
    fireEvent.click(b);
    expect(within(screen.getByRole('listbox')).getAllByRole('option').map((o) => o.textContent)).toEqual(['C02CERO 0212M', 'C01CERO 0111M', 'C01CERO 0121Msin trabajo', 'C03CERO 0311M']);
    publicarMotores({ actualizado: '', lineas: [], fuera: [] });
  });

  it('Esc cierra la lista sin llegar a window (PantallasPage limpiaría la selección)', async () => {
    const enWindow = vi.fn();
    window.addEventListener('keydown', enWindow);
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" />);
    fireEvent.click(await screen.findByRole('button', { name: /CERO elegido/ }));
    fireEvent.keyDown(screen.getByRole('listbox'), { key: 'Escape' });
    expect(screen.queryByRole('listbox')).toBeNull();
    expect(enWindow).not.toHaveBeenCalled();
    window.removeEventListener('keydown', enWindow);
  });

  it('un cambio de período que deja inactivo al CERO elegido elige el primer activo del nuevo período', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" periodo={{ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' }} />);
    await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    fireEvent.click(screen.getByText('otro período'));
    await screen.findByRole('button', { name: 'CERO elegido: CERO 011' });
  });

  it('con fecha local se conserva el CERO elegido aunque en esas fechas no figure como activo', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" periodo={{ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' }} />);
    await screen.findByRole('button', { name: 'CERO elegido: CERO 021' });
    fireEvent.click(screen.getByText('otro período local'));
    fireEvent.click(screen.getByRole('button', { name: 'CERO elegido: CERO 021' }));
    await waitFor(() => expect((screen.getByRole('option', { name: /CERO 021/ }) as HTMLButtonElement).disabled).toBe(true));
    expect(screen.getByRole('button', { name: 'CERO elegido: CERO 021' })).toBeTruthy();
  });

  it('si ningún CERO trabajó en las fechas no elige ninguno y lo dice en la caja', async () => {
    nadie = true;
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="CEROS" />);
    const caja = await screen.findByRole('button', { name: 'Ningún equipo trabajó en estas fechas' });
    expect(caja.textContent).toContain('Sin equipos'); // letrero corto; la frase larga queda en aria-label y title
    expect(caja.getAttribute('title')).toBe('Ningún equipo trabajó en estas fechas');
    fireEvent.click(caja);
    expect(screen.getByRole('button', { name: 'Tramo' })).toBeTruthy(); // se puede pasar a tramos
    expect(screen.queryByRole('button', { name: /CERO elegido/ })).toBeNull();
    expect(llamadas.some((u) => u.includes('/api/dashboard/resumen'))).toBe(false);
  });

  it('línea apagada (ningún CERO trabajó y sin tramos activos): el botón dice «Apagada» y abre el buscador por número', async () => {
    nadie = true;
    const apagada: ArbolData = { ...ARBOL_M, lineas: [{ ...ARBOL_M.lineas[0], tramos: ARBOL_M.lineas[0].tramos.map((t) => ({ ...t, activo: false })) }] };
    render(<Montaje inicial={null} arbol={apagada} linea={1} equipo="CEROS" />);
    const caja = await screen.findByRole('button', { name: 'Ningún equipo trabajó en estas fechas' });
    expect(caja.textContent).toContain('Apagada');
    fireEvent.click(caja);
    expect(screen.queryByRole('listbox')).toBeNull();
    expect(screen.getByLabelText('Digita el CERO')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Tramo' }));
    expect(screen.getByLabelText('Digita el tramo')).toBeTruthy();
  });

  it('en un banco elige el primer CERO (todos son elegibles) y respeta uno ya elegido', async () => {
    const { unmount } = render(<Montaje inicial={null} arbol={ARBOL_M} banco="DISPONIBLES" equipo="CEROS" />);
    await screen.findByRole('button', { name: 'CERO elegido: CERO 060' });
    expect(llamadas.some((u) => u.includes('/api/periodo/momento'))).toBe(false);
    fireEvent.click(screen.getByRole('button', { name: /CERO elegido/ }));
    expect(screen.queryByRole('button', { name: 'Tramo' })).toBeNull(); // un banco no tiene tramos
    expect(within(screen.getByRole('listbox')).getAllByRole('option').every((o) => !(o as HTMLButtonElement).disabled)).toBe(true);
    unmount();
    render(<Montaje inicial="CERO-061" arbol={ARBOL_M} banco="DISPONIBLES" />);
    await screen.findByRole('button', { name: 'CERO elegido: CERO 061' });
  });

  it('con Tramos lista los tramos de la línea (el inactivo atenuado), elige el primero activo y el dashboard avisa que no tiene datos', async () => {
    render(<Montaje inicial={null} arbol={ARBOL_M} linea={1} equipo="TRAMOS" />);
    const b = await screen.findByRole('button', { name: 'Tramo elegido: Tramo 2' });
    expect(screen.getByText('El dashboard aún no tiene datos de tramos')).toBeTruthy();
    expect(screen.queryByText('Elige un equipo')).toBeNull();
    fireEvent.click(b);
    const t1 = within(screen.getByRole('listbox')).getByRole('option', { name: /Tramo 1/ }) as HTMLButtonElement;
    expect(t1.disabled).toBe(true);
    expect(llamadas.some((u) => u.includes('/api/dashboard/resumen'))).toBe(false);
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

  it('con dos ciclos: clic en una pieza elige el ciclo y se escriben las fechas del mantenimiento', async () => {
    const dos: ResumenRespuesta = { ...RESUMEN, previo: { inicio: '2026-07-02T10:00:00Z', fin: '2026-07-15T05:00:00Z', horas: H }, ciclos: [
      { numero: 1, romano: 'I', inicio: '2026-07-15T05:00:00Z', fin: '2026-07-20T05:00:00Z', completo: true, horas: H },
      { numero: 2, romano: 'II', inicio: '2026-07-20T05:00:00Z', fin: '2026-08-01T05:00:00Z', completo: false, horas: H },
    ], mantenimientos: [{ inicio: '2026-07-13T15:00:00Z', fin: '2026-07-15T05:00:00Z' }],
    linea_tiempo: [['APAGADO', 0, 1500], ['ENCENDIDO', 1500, 18000], ['MANTENIMIENTO', 18000, 20000], ['ENCENDIDO', 20000, 44640]] };
    vi.stubGlobal('fetch', vi.fn(async (url: string) => ({ ok: true, status: 200, json: async () => (String(url).includes('/api/series') ? SERIE : dos) }) as Response));
    render(<Montaje inicial="CERO-011" />);
    await screen.findByText('Esmalte blanco');
    const dona = screen.getByRole('img', { name: /Ciclos entre mantenimientos/ });
    const fechas = () => Array.from(dona.querySelectorAll('text[class*="dbdf"]')).map((t) => t.textContent);
    expect(fechas()).toEqual(['13/07/2026', '15/07/2026']);
    fireEvent.click(dona.querySelector('g[data-ciclo="1"]')!);
    await waitFor(() => expect(dona.querySelector('g[data-ciclo]')).toBeNull());
    expect(screen.getByRole('button', { name: 'II' }).className).toMatch(/on/);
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


describe('caja «Todas las líneas»: el CERO o el tramo se digita', () => {
  const tr = (n: number, activo = true) => ({ numero: n, activo, caja_codigo: null, nodo_mac: null });
  const ARBOL_T: ArbolData = {
    actualizado: ARBOL.actualizado,
    lineas: [
      { numero: 1, nombre: 'Línea 1', ceros: [cero(11, 'L1-C01'), cero(51, 'L1-C01')], tramos: [tr(1), tr(2)] },
      { numero: 2, nombre: 'Línea 2', ceros: [cero(41, 'L2-C01')], tramos: [tr(1), tr(2), tr(3)] },
    ],
    fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cero(18, null), cero(60, null)] }],
  };
  /** CERO-051 figura en la Línea 1 del árbol pero solo trabajó en la 2; `compuerta` retiene los momentos */
  let compuerta: Promise<void> | null = null;
  let fallan = false;
  let sinRed = false;
  /** Respuesta de GET /api/periodo/cero según el CERO y el período pedido; null = 404 */
  const sinLugar: { linea: number | null; lineas: number[]; lugarLinea: number | null; banco: string | null } = { linea: null, lineas: [], lugarLinea: null, banco: null };
  const respuestaCero = (cero: string, desde: string | null) => {
    const julio = !!desde && desde.startsWith('2026-07');
    const ep = (e: Partial<typeof sinLugar>) => (desde ? { ...sinLugar, ...e } : null);
    if (cero === 'CERO-041') return { cero, ultimo: { dia: '2026-07-20', linea: 2 }, enPeriodo: ep({ linea: 2, lineas: [2] }) };
    // Trabajó en la línea 2 en junio y en la 1 en julio
    if (cero === 'CERO-051') return { cero, ultimo: { dia: '2026-06-10', linea: 2 }, enPeriodo: ep(julio ? { linea: 1, lineas: [1] } : { linea: 2, lineas: [2] }) };
    // Último trabajo en julio; en julio 1–15 no trabajó y estaba en el Banco 1
    if (cero === 'CERO-052') return { cero, ultimo: { dia: '2026-06-10', linea: 2 }, enPeriodo: ep(julio ? { banco: 'BANCO_1' } : { linea: 2, lineas: [2] }) };
    if (cero === 'CERO-018') return { cero, ultimo: null, enPeriodo: ep({ banco: 'DISPONIBLES' }) };
    if (cero === 'CERO-019') return { cero, ultimo: null, enPeriodo: ep({ lugarLinea: 1 }) };
    return null;
  };
  beforeEach(() => {
    compuerta = null;
    fallan = false;
    sinRed = false;
    vi.stubGlobal('fetch', vi.fn(async (url: string) => {
      llamadas.push(String(url));
      if (String(url).includes('/api/periodo/cero')) {
        if (sinRed) throw new TypeError('red');
        if (compuerta) await compuerta;
        const q = new URL(String(url), 'http://x').searchParams;
        const r = respuestaCero(q.get('cero')!, q.get('desde'));
        return { ok: !!r, status: r ? 200 : 404, json: async () => r ?? { mensaje: 'No existe' } } as Response;
      }
      if (String(url).includes('/api/periodo/momento')) {
        if (compuerta) await compuerta;
        if (fallan) return { ok: false, status: 500, json: async () => ({ mensaje: 'caído' }) } as Response;
        const l = Number(new URL(String(url), 'http://x').searchParams.get('linea'));
        const m = momentoPara(String(url));
        return { ok: true, status: 200, json: async () => ({ ...m, ceros: l === 2 ? [ceroM(41, 'L2-C01', true, 41), ceroM(51, 'L2-C01', true, 51)] : [ceroM(11, 'L1-C01', true, 11), ceroM(51, 'L1-C01', false, 51)] }) } as Response;
      }
      return { ok: true, status: 200, json: async () => (String(url).includes('/api/series') ? SERIE : RESUMEN) } as Response;
    }));
  });
  const abrir = async () => {
    render(<Montaje inicial={null} arbol={ARBOL_T} />);
    fireEvent.click(await screen.findByRole('button', { name: 'Elige equipo' }));
    return screen.getByLabelText('Digita el CERO') as HTMLInputElement;
  };
  const digitar = (el: HTMLElement, v: string) => {
    fireEvent.change(el, { target: { value: v } });
    fireEvent.keyDown(el, { key: 'Enter' });
  };
  const ruta = () => screen.getByLabelText(/^Ruta:/).getAttribute('aria-label');

  it('sin línea: fecha › selector «Línea» › botón; el panel abre con foco en la casilla y sin lista de CEROS', async () => {
    const c = await abrir();
    expect(document.activeElement).toBe(c);
    expect(screen.queryByRole('listbox')).toBeNull();
    expect(screen.getByRole('button', { name: /^Línea: Línea$/ })).toBeTruthy();
  });

  const abrirS = async () => {
    render(<Montaje inicial={null} arbol={ARBOL_T} conSonda periodo={{ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' }} />);
    fireEvent.click(await screen.findByRole('button', { name: 'Elige equipo' }));
    return screen.getByLabelText('Digita el CERO') as HTMLInputElement;
  };

  it('CERO con último trabajo en el mes inicial: el árbol marca la línea; las fechas no cambian', async () => {
    const c = await abrirS();
    digitar(c, '41');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 041' });
    expect(ruta()).toContain('Línea 2');
    expect(sonda()).toMatchObject({ linea: 2, cero: 'CERO-041', arbol: { desde: '2026-07-01', hasta: '2026-07-31' }, local: null });
  });

  it('CERO que trabajó en otro mes: la fecha no cambia; se ubica en la línea del período elegido', async () => {
    const c = await abrirS();
    digitar(c, 'CERO-051');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 051' });
    // En junio estaba en la línea 2; en julio (el período elegido), en la 1
    expect(sonda()).toMatchObject({ linea: 1, cero: 'CERO-051', local: null, arbol: { desde: '2026-07-01', hasta: '2026-07-31' } });
    expect(ruta()).toContain('Línea 1');
  });

  it('cambio de fecha con CERO elegido: el CERO se queda y la caja y el árbol pasan a la línea donde trabajó en esas fechas', async () => {
    const c = await abrirS();
    digitar(c, '51');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 051' });
    expect(sonda().linea).toBe(1);
    fireEvent.click(screen.getByRole('button', { name: 'sonda fecha junio' }));
    await waitFor(() => expect(sonda().linea).toBe(2));
    expect(sonda()).toMatchObject({ cero: 'CERO-051', local: { desde: '2026-06-01', hasta: '2026-06-30' }, arbol: { desde: '2026-07-01', hasta: '2026-07-31' } });
    expect(ruta()).toContain('Línea 2');
    expect(screen.getByRole('button', { name: 'CERO elegido: CERO 051' })).toBeTruthy();
  });

  it('sin trabajo en esas fechas: caja y árbol pasan a donde estaba (banco), sin cambiar la fecha', async () => {
    const c = await abrirS();
    digitar(c, '52');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 052' });
    await waitFor(() => expect(sonda()).toMatchObject({ linea: null, banco: 'BANCO_1', cero: 'CERO-052', local: null }));
    expect(ruta()).toContain('Banco 1');
    fireEvent.click(screen.getByRole('button', { name: 'sonda fecha 1-15' }));
    await waitFor(() => expect(sonda().local).toEqual({ desde: '2026-07-01', hasta: '2026-07-15' }));
    expect(sonda()).toMatchObject({ banco: 'BANCO_1', cero: 'CERO-052' });
  });
  it('CERO que nunca trabajó: no cambia la fecha; va a su banco o a la línea donde estaba', async () => {
    const c = await abrirS();
    digitar(c, '018');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 018' });
    expect(sonda()).toMatchObject({ linea: null, banco: 'DISPONIBLES', local: null, arbol: { desde: '2026-07-01', hasta: '2026-07-31' } });
    expect(ruta()).toContain('Disponibles');
    cleanup();
    const c2 = await abrirS();
    digitar(c2, '019');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 019' });
    expect(sonda()).toMatchObject({ linea: 1, banco: null, local: null });
  });

  it('CERO inexistente (404): error corto bajo la casilla que se borra al escribir; no elige nada', async () => {
    const c = await abrirS();
    digitar(c, '99');
    expect((await screen.findByRole('alert')).textContent).toBe('No existe el CERO 99');
    expect(sonda()).toMatchObject({ linea: null, cero: null });
    fireEvent.change(c, { target: { value: '9' } });
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('fallo de red: aviso corto y no elige nada', async () => {
    sinRed = true;
    const c = await abrirS();
    digitar(c, '41');
    expect((await screen.findByRole('alert')).textContent).toBe('No se pudo consultar el CERO');
    expect(sonda()).toMatchObject({ linea: null, cero: null });
  });

  it('mientras responde no hay envíos dobles, y si se cierra el panel no elige nada', async () => {
    let soltar!: () => void;
    compuerta = new Promise<void>((r) => { soltar = r; });
    const c = await abrirS();
    digitar(c, '41');
    fireEvent.keyDown(c, { key: 'Enter' });
    expect(llamadas.filter((u) => u.includes('/api/periodo/cero')).length).toBe(1);
    fireEvent.keyDown(c, { key: 'Escape' });
    soltar();
    await new Promise((r) => setTimeout(r, 30));
    expect(sonda()).toMatchObject({ linea: null, cero: null });
  });

  it('al cambiar de pestaña la fecha elegida pasa a ser la común y la línea y el CERO se quedan; «Todas las líneas» borra el CERO', async () => {
    const c = await abrirS();
    digitar(c, '51');
    await screen.findByRole('button', { name: 'CERO elegido: CERO 051' });
    fireEvent.click(screen.getByRole('button', { name: 'sonda fecha 1-15' }));
    await waitFor(() => expect(sonda().local).not.toBeNull());
    fireEvent.click(screen.getByRole('button', { name: 'sonda cambia pestaña' }));
    expect(sonda()).toMatchObject({ linea: 1, cero: 'CERO-051', local: null, arbol: { desde: '2026-07-01', hasta: '2026-07-15' } });
    fireEvent.click(screen.getByRole('button', { name: 'sonda todas' }));
    expect(sonda()).toMatchObject({ linea: null, banco: null, cero: null });
    expect(await screen.findByRole('button', { name: 'Elige equipo' })).toBeTruthy();
  });
  it('tramo con línea: pasa a esa línea con el tramo elegido', async () => {
    await abrir();
    fireEvent.click(screen.getByRole('button', { name: 'Tramo' }));
    fireEvent.change(screen.getByLabelText('Línea'), { target: { value: '2' } });
    digitar(screen.getByPlaceholderText('Digita el tramo'), '3');
    await screen.findByRole('button', { name: 'Tramo elegido: Tramo 3' });
    expect(ruta()).toContain('Línea 2');
  });

  it('tramo fuera de rango o sin línea: errores cortos', async () => {
    await abrir();
    fireEvent.click(screen.getByRole('button', { name: 'Tramo' }));
    const t = screen.getByPlaceholderText('Digita el tramo');
    digitar(t, '2');
    expect((await screen.findByRole('alert')).textContent).toBe('Elige la línea');
    fireEvent.change(t, { target: { value: '9' } });
    expect(screen.queryByRole('alert')).toBeNull();
    fireEvent.change(screen.getByLabelText('Línea'), { target: { value: '2' } });
    expect(screen.queryByRole('alert')).toBeNull(); // elegir la línea no busca sola
    fireEvent.click(screen.getByRole('button', { name: 'Buscar' }));
    expect((await screen.findByRole('alert')).textContent).toBe('Hay tramos del 1 al 3');
  });

  it('lupa: deshabilitada sin dato y habilitada con él, en CEROS y en TRAMOS; en CEROS la casilla «Línea» es solo marca de agua', async () => {
    const c = await abrir();
    const lupa = () => screen.getByRole('button', { name: 'Buscar' }) as HTMLButtonElement;
    expect(lupa().disabled).toBe(true);
    expect(c.placeholder).toBe('N.º del CERO');
    expect(screen.queryByLabelText('Línea')).toBeNull();
    fireEvent.change(c, { target: { value: '41' } });
    expect(lupa().disabled).toBe(false);
    fireEvent.click(screen.getByRole('button', { name: 'Tramo' }));
    expect(lupa().disabled).toBe(true);
    const t = screen.getByPlaceholderText('Digita el tramo');
    fireEvent.change(t, { target: { value: '2' } });
    expect(lupa().disabled).toBe(true); // falta la línea
    fireEvent.change(screen.getByLabelText('Línea'), { target: { value: '2' } });
    expect(lupa().disabled).toBe(false);
    fireEvent.change(t, { target: { value: '' } });
    expect(lupa().disabled).toBe(true);
  });

  it('el CERO digitado se mantiene al montar otra caja con una línea donde otro CERO sí trabajó', async () => {
    const P = { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' };
    function Remonta() {
      const [k, setK] = useState(0);
      return (
        <>
          <button type="button" onClick={() => setK((n) => n + 1)}>remontar caja</button>
          <CajaEquipo key={k} arbol={ARBOL_T} />
        </>
      );
    }
    render(
      <SeleccionProvider inicial={SIN_SELECCION}>
        <Sonda />
        <Arranque periodo={P} />
        <Remonta />
      </SeleccionProvider>,
    );
    fireEvent.click(await screen.findByRole('button', { name: 'Elige equipo' }));
    digitar(screen.getByLabelText('Digita el CERO'), '19'); // sin caja; está en la línea 1, donde trabajó CERO-011
    await screen.findByRole('button', { name: 'CERO elegido: CERO 019' });
    fireEvent.click(screen.getByRole('button', { name: 'remontar caja' }));
    await waitFor(() => expect(llamadas.filter((u) => u.includes('/api/periodo/momento')).length).toBeGreaterThan(0));
    await new Promise((r) => setTimeout(r, 50));
    expect(sonda()).toMatchObject({ linea: 1, cero: 'CERO-019' });
    expect(screen.getByRole('button', { name: 'CERO elegido: CERO 019' })).toBeTruthy();
  });

  it('Esc cierra el panel sin llegar a window y clic fuera también', async () => {
    const enWindow = vi.fn();
    window.addEventListener('keydown', enWindow);
    const c = await abrir();
    fireEvent.keyDown(c, { key: 'Escape' });
    expect(screen.queryByLabelText('Digita el CERO')).toBeNull();
    expect(enWindow).not.toHaveBeenCalled();
    window.removeEventListener('keydown', enWindow);
    fireEvent.click(screen.getByRole('button', { name: 'Elige equipo' }));
    fireEvent.click(document.body);
    expect(screen.queryByLabelText('Digita el CERO')).toBeNull();
  });
});
