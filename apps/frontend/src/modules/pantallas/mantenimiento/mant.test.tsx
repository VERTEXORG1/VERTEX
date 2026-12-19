import { construirPermisos, ContextoPermisos } from '../../auth/permisos';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { CicloCero, OrdenMant, RespuestaCargaSap, RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../../contracts/mantenimiento';
import { MantenimientoVista } from '../PantallaMantenimiento';
import { FranjaProvider, RanuraFranja } from '../franja';
import { CargaSap } from './CargaSap';
import { ceroPorDefecto, consultaFia, duracionMin, rangoHoras } from './datosMant';

const m = vi.hoisted(() => ({ subirOrdenesSap: vi.fn(), descargarPlantillaSap: vi.fn(), leerSesion: vi.fn() }));
vi.mock('./mant.service', async (orig) => ({ ...(await orig<object>()), subirOrdenesSap: m.subirOrdenesSap, descargarPlantillaSap: m.descargarPlantillaSap }));
vi.mock('../../auth/auth.service', async (orig) => ({ ...(await orig<object>()), leerSesion: m.leerSesion }));

beforeEach(() => {
  m.subirOrdenesSap.mockReset();
  m.descargarPlantillaSap.mockReset().mockResolvedValue(undefined);
  m.leerSesion.mockReset().mockReturnValue({ rol: ['TECNICO'] });
});
afterEach(cleanup);

// Cargar Excel exige EDITAR en Mantenimiento: lo tienen ADMINISTRADOR e ING_MANTENIMIENTO
const conFranja = (ui: React.ReactElement) => {
  const rol: string[] = m.leerSesion()?.rol ?? [];
  const edita = rol.some((r) => ['ADMINISTRADOR', 'ING_MANTENIMIENTO'].includes(r));
  const permisos = construirPermisos({ esAdmin: false, verCostos: true, niveles: { MANTENIMIENTO: edita ? 'EDITAR' : 'VER' } });
  return <ContextoPermisos.Provider value={permisos}><FranjaProvider><RanuraFranja />{ui}</FranjaProvider></ContextoPermisos.Provider>;
};
const botonTablero = () => screen.getByRole('button', { name: 'Tablero ▾' });
const abrirTablero = (opcion: string) => { fireEvent.click(botonTablero()); fireEvent.click(screen.getByRole('menuitem', { name: opcion })); };

const cc = (cero: string, num: number, grupo: CicloCero['grupo'], o: Partial<CicloCero> = {}): CicloCero => ({
  cero, pendientes: 0, equipoNum: num, grupo, linea: /^L(\d)$/.test(grupo) ? Number(grupo[1]) : null, caja: null, rol: null, cicloNumero: 2, cicloRomano: 'II',
  cicloInicio: '2026-07-01T05:00:00Z', diasCiclo: 30, horasCalendario: null, cadaDias: 90, horasCiclo: 300, cadaHoras: 2160, ritmoHorasDia: 10,
  sapInicio: null, vertexInicio: '2026-07-01T05:00:00Z', diasSinMedir: 0, fechaSap: '2026-09-29T05:00:00Z', fechaHoras: '2026-12-05T05:00:00Z', horasAlSap: 900, ...o,
});
const HITOS_VACIOS = { retiradoEn: null, llegadaLugarEn: null, lugar: null, esperaRepuestoMin: null, trabajoMin: null, regresoEn: null, prioridad: null };
const ord = (o: Partial<OrdenMant>): OrdenMant => ({
  intervencion_num: 1, numeroSap: null, cero: 'CERO-002', tipo: 'CORRECTIVO', columna: 'ABIERTA', lugar: null, horas: null, inicio: null, fin: null, enPeriodo: true,
  especialidad: null, sap: null, hitos: HITOS_VACIOS, ...o,
});
const DATOS: RespuestaMantenimiento = {
  corte: '2026-07-31T15:00:00Z', mesCerrado: true,
  ceros: [cc('CERO-001', 1, 'L1'), cc('CERO-002', 2, 'L1', { diasCiclo: 60, horasCiclo: 700 }), cc('CERO-021', 21, 'L2', { horasCiclo: null, cadaHoras: null, fechaHoras: null, fechaSap: null, ritmoHorasDia: null }),
    cc('CERO-050', 50, 'B1', { linea: null }), cc('CERO-060', 60, 'DISP', { linea: null })],
  ordenes: [
    ord({ intervencion_num: 1, numeroSap: '41902', columna: 'ABIERTA', lugar: 'En línea L1', inicio: '2026-07-20T10:00:00Z',
      hitos: { retiradoEn: '2026-07-20T12:10:00Z', llegadaLugarEn: '2026-07-20T12:40:00Z', lugar: 'Banco 1', esperaRepuestoMin: 1560, trabajoMin: 200, regresoEn: '2026-07-22T15:00:00Z', prioridad: 'ALTA' } }),
    ord({ intervencion_num: 3, numeroSap: '41800', tipo: 'PREVENTIVO', columna: 'CERRADA', lugar: 'Banco 2', horas: 2.5, inicio: '2026-07-05T10:00:00Z',
      hitos: { ...HITOS_VACIOS, lugar: 'Banco 2', prioridad: 'NORMAL' } }),
    ord({ intervencion_num: 2, cero: 'CERO-001', tipo: 'PREVENTIVO', columna: 'CERRADA', lugar: 'Banco 2', horas: 2.5 }),
  ],
  repuestos: [{ codigo: 'SM-01', nombre: 'Sello mecánico', tipoComponente: null, usadosMes: 4, vecesSinExistencia: null }],
  personal: [],
};
const fila = (etiqueta: string, mtbf: number | null, o: object = {}) => ({ etiqueta, horasMarcha: 100, fallas: 2, mtbf, mttr: 5, preventivoATiempo: 70, ...o });
const KPI: RespuestaKpi = {
  desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', causa: null, planta: fila('Planta', 50),
  porLinea: [fila('L1', 40)], porCero: [fila('CERO-002', 30), fila('CERO-001', null), fila('CERO-021', 10)],
  causas: [{ codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica', fallas: 3 }, { codigo: 'CORTE_ENERGIA', nombre: 'Corte de energía', fallas: 2 }],
};
const kpiVacio: RespuestaKpi = { ...KPI, planta: { etiqueta: 'Planta', horasMarcha: null, fallas: null, mtbf: null, mttr: null, preventivoATiempo: null }, porLinea: [], porCero: [], causas: [] };

describe('mapa, franja y reloj', () => {
  it('dibuja el mapa con todos los grupos; sin CERO elegido no escoge ninguno y pide elegir', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} />);
    const txt = container.querySelector('svg[aria-label="Mapa de desgaste"]')!.textContent!;
    ['L1', 'L2', 'L3', 'L4', 'L5', 'L6', 'B1', 'B2', 'DISP'].forEach((g) => expect(txt).toContain(g));
    expect(container.querySelectorAll('[data-mant]')).toHaveLength(5);
    expect(container.querySelectorAll('.marco > .mt')[0]?.textContent).toContain('5 CEROS');
    expect(container.querySelectorAll('.marco > .mt')[0]?.textContent).not.toContain('sin dibujar');
    expect(container.textContent).toContain('Elige un CERO en el mapa');
    expect(container.querySelector('svg[aria-label^="Ciclo de"]')).toBeNull();
    expect(container.querySelector('.mes')?.textContent).toContain('Mes cerrado');
    fireEvent.click(container.querySelector('[data-mant="CERO-001"]')!);
    expect(container.querySelectorAll('.marco > .mt')[1]?.textContent).toContain('CERO-001');
  });

  it('el reloj del CERO global muestra horas calendario, horas reales y el enlace «Ver equipo»', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-001" />);
    const reloj = container.querySelector('svg[aria-label="Ciclo de CERO-001"]')!.textContent!;
    expect(reloj).toContain('720 h');
    expect(reloj).toContain('DE 2.160 h');
    expect(reloj).toContain('300 / 2.160 h');
    expect(reloj).toContain('Ver equipo');
  });

  it('dibuja TODOS los CEROS (28 en DISP, 12 por renglón) y los pendientes titilan salvo el elegido', () => {
    const disp = Array.from({ length: 28 }, (_, i) => cc(`CERO-${100 + i}`, 7 + i, 'DISP', { linea: null, pendientes: i === 0 || i === 1 ? 2 : 0 }));
    const { container } = render(<MantenimientoVista datos={{ ...DATOS, ceros: [...DATOS.ceros.filter((c) => c.grupo !== 'DISP'), ...disp] }} ceroGlobal="CERO-101" />);
    const svg = container.querySelector('svg[aria-label="Mapa de desgaste"]')!;
    expect(svg.querySelectorAll('[data-mant]')).toHaveLength(4 + 28);
    const gs = [...svg.querySelectorAll('[data-mant]')].filter((g) => /^CERO-1\d\d$/.test(g.getAttribute('data-mant')!));
    expect(new Set(gs.map((g) => g.querySelector('circle')!.getAttribute('cy'))).size).toBe(3);
    expect(svg.querySelector('[data-mant="CERO-100"] .tmv text')!.textContent).toBe('100');
    expect(svg.querySelector('[data-mant="CERO-100"] .vxm-pend')).not.toBeNull();
    expect(svg.querySelector('[data-mant="CERO-101"] .vxm-pend')).toBeNull();
    expect(svg.querySelectorAll('.vxm-pend')).toHaveLength(1);
  });

  it('franja: recuadro con horas SAP y VERTEX del CERO elegido; sin CERO, «Selecciona un equipo»; subpestañas', () => {
    const { container, rerender } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    const franja = container.querySelector('.mtFranja')!;
    expect(franja.querySelectorAll('.mtCajas > div')).toHaveLength(1);
    expect(franja.textContent).not.toContain('Horas calendario al corte');
    expect(franja.querySelector('.mtCajas > div')!.getAttribute('title')).toContain('Horas calendario al corte');
    expect(franja.textContent).toContain('Selecciona un equipo');
    expect(franja.querySelector('.mtFecha button[aria-label^="Fechas:"]')).toBeTruthy();
    expect(franja.querySelector('.mtCajas button')).toBeNull();
    expect([...franja.querySelectorAll('.mtFranja .frSubs button')].map((b) => b.textContent)).toEqual(['SAP y horas', 'Tablero ▾', 'Repuestos']);
    rerender(conFranja(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />));
    const caja = container.querySelector('.mtCajas > div')!;
    expect(caja.querySelectorAll('b')).toHaveLength(1);
    expect(caja.querySelector('b')!.textContent).toBe('1.440 h SAP vs 700 h VERTEX');
  });

  it('un rango de días en el botón de fechas llama onRango con esos días y «Mes completo» con el mes', () => {
    const onRango = vi.fn();
    render(conFranja(<MantenimientoVista datos={DATOS} periodo={{ desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z' }} onRango={onRango} />));
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByRole('button', { name: /^3 de agosto/ }));
    fireEvent.click(screen.getByRole('button', { name: /^9 de agosto/ }));
    expect(onRango).toHaveBeenLastCalledWith('2026-08-03', '2026-08-09');
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByText('Mes completo'));
    expect(onRango).toHaveBeenLastCalledWith('2026-08-01', '2026-08-31');
  });

  it('horasCalendario exactas del contrato mandan sobre diasCiclo × 24', () => {
    const d = { ...DATOS, ceros: [cc('CERO-001', 1, 'L1', { diasCiclo: 20, horasCalendario: 498.3 })] };
    const { container } = render(conFranja(<MantenimientoVista datos={d} ceroGlobal="CERO-001" />));
    expect(container.querySelector('.mtCajas')!.textContent).toContain('498 h SAP');
  });

  it('sin mes cerrado no muestra «Mes cerrado»; los datos nulos salen como «—»', () => {
    const { container } = render(<MantenimientoVista datos={{ ...DATOS, mesCerrado: false }} ceroGlobal="CERO-021" />);
    expect(container.querySelector('.mes')).toBeNull();
    expect(container.querySelector('svg[aria-label="Ciclo de CERO-021"]')!.textContent).toContain('— / — h');
    expect(container.textContent).not.toMatch(/null|undefined|NaN/);
  });

  it('cargando sin datos: «Cargando…»; con fechas parciales el botón muestra las fechas y no inventa el mes', () => {
    const { container, unmount } = render(<MantenimientoVista datos={null} cargando />);
    expect(container.textContent).toContain('Cargando…');
    unmount();
    const r = render(conFranja(<MantenimientoVista datos={DATOS} periodo={{ desde: '2026-08-01T05:00:00Z', hasta: '2026-08-16T05:00:00Z' }} />));
    expect(r.container.querySelector('.mtFecha button')!.getAttribute('aria-label')).toBe('Fechas: 01/08 a 15/08');
    expect(r.container.textContent).not.toMatch(/null|undefined/);
  });
});

describe('tres datos bajo la dona y días sin medir', () => {
  it('SAP lo pide, Por horas y Ritmo h/día, con fechas de Colombia; no hay cápsula antigua', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-001" />);
    const tres = container.querySelector('.tres')!;
    expect(tres.querySelectorAll('.t')).toHaveLength(3);
    expect(tres.querySelector('.sap')!.textContent).toBe('SAP lo pide29/09/2026');
    expect(tres.querySelector('.hor')!.textContent).toBe('Por horas05/12/2026');
    expect(tres.querySelector('.rit')!.textContent).toBe('Ritmo, h/día10,0');
    expect(container.querySelector('.cap')).toBeNull();
    expect(container.querySelector('.nota[title^="Última orden"]')).toBeNull();
  });
  it('CERO sin fechas ni ritmo: tres «—»', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-021" />);
    expect([...container.querySelectorAll('.tres .t b')].map((b) => b.textContent)).toEqual(['—', '—', '—']);
  });
  it('«N días sin medir» con las fechas de la última orden y de la primera medición; singular; 0 no muestra nada', () => {
    const d = (n: number) => ({ ...DATOS, ceros: [cc('CERO-001', 1, 'L1', { diasSinMedir: n, sapInicio: '2026-09-01T05:00:00Z', vertexInicio: '2026-09-10T15:00:00Z' })] });
    const { container, rerender } = render(<MantenimientoVista datos={d(9)} ceroGlobal="CERO-001" />);
    const nota = container.querySelector('.tres + .nota')!;
    expect(nota.textContent).toBe('9 días sin medir');
    expect(nota.getAttribute('title')).toBe('Última orden 01/09, primera medición 10/09');
    rerender(<MantenimientoVista datos={d(1)} ceroGlobal="CERO-001" />);
    expect(container.querySelector('.tres + .nota')!.textContent).toBe('1 día sin medir');
    rerender(<MantenimientoVista datos={d(0)} ceroGlobal="CERO-001" />);
    expect(container.querySelector('.tres + .nota')).toBeNull();
    expect(container.textContent).not.toContain('sin medir');
  });
  it('miles con punto: 1.234 días sin medir', () => {
    const { container } = render(<MantenimientoVista datos={{ ...DATOS, ceros: [cc('CERO-001', 1, 'L1', { diasSinMedir: 1234 })] }} ceroGlobal="CERO-001" />);
    expect(container.querySelector('.tres + .nota')!.textContent).toBe('1.234 días sin medir');
  });
});

describe('recorrido de la orden y selector de orden', () => {
  it('por defecto la orden mas reciente del CERO; las opciones traen tipo, fecha, columna y numero SAP', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />);
    const sel = container.querySelector('select[data-sel="orden"]') as HTMLSelectElement;
    expect([...sel.options].map((o) => o.textContent)).toEqual(['Correctivo · 20/07/2026 · abierta · SAP 41902', 'Preventivo · 05/07/2026 · cerrada · SAP 41800']);
    expect(sel.value).toBe('1');
    const ruta = container.querySelector('.hitos')!.textContent!;
    expect(ruta).toContain('Banco: Banco 1 · Prioridad: ALTA');
    expect(ruta).toContain('26 h');
    expect(ruta).toContain('3 h 20 min');
  });
  it('elegir otra orden cambia el recorrido; cambiar de CERO vuelve a la ultima; lo que no se registro dice «Sin registrar»', () => {
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />);
    fireEvent.change(container.querySelector('select[data-sel="orden"]')!, { target: { value: '3' } });
    const ruta = container.querySelector('.hitos')!.textContent!;
    expect(ruta).toContain('Banco: Banco 2 · Prioridad: NORMAL');
    expect(ruta).toContain('Sin registrar');
    expect(ruta).not.toContain('Banco: Banco 1');
    expect(container.querySelectorAll('.ruta li.off').length).toBe(5);
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-001" />);
    expect((container.querySelector('select[data-sel="orden"]') as HTMLSelectElement).value).toBe('2');
  });
  it('sin órdenes: «Sin órdenes»', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-021" />);
    expect(container.querySelector('.hitos')!.textContent).toContain('Sin órdenes');
    expect(container.querySelector('select[data-sel="orden"]')).toBeNull();
  });
  it('espera de repuesto 0 dice «Sin espera»', () => {
    const d = { ...DATOS, ordenes: [ord({ inicio: '2026-07-20T10:00:00Z', hitos: { ...HITOS_VACIOS, esperaRepuestoMin: 0, trabajoMin: 45 } })] };
    const { container } = render(<MantenimientoVista datos={d} ceroGlobal="CERO-002" />);
    expect(container.querySelector('.ruta')!.textContent).toContain('Sin espera');
    expect(container.querySelector('.ruta')!.textContent).toContain('45 min');
  });
});

const filaSap = (n: number) => ({ fila: n + 1, numeroSap: `40000${n}`, cero: `CERO-00${n}`, especialidad: (n % 2 ? 'ELECTRICA' : 'MECANICA') as 'ELECTRICA' | 'MECANICA', fechaProgramada: '2026-12-15', fechaUltima: '2026-09-01', descripcion: null });
const resp = (o: Partial<RespuestaCargaSap> = {}): RespuestaCargaSap => ({ guardado: false, encontradas: [], reconocidas: [], faltan: [], errores: [], filas: [], avisos: [], ...o });
async function subir(raiz: HTMLElement, nombre: string) {
  const input = raiz.querySelector('input[type="file"]') as HTMLInputElement;
  await act(async () => { fireEvent.change(input, { target: { files: [new File(['x'], nombre)] } }); });
}

describe('órdenes: tablero y vista SAP contra VERTEX', () => {
  const sapO = (o: Partial<OrdenMant>, s: Partial<NonNullable<OrdenMant['sap']>> = {}) => ord({
    sap: { fechaSap: '2026-09-10T05:00:00Z', fechaUltima: '2026-09-01T05:00:00Z', horasEseDia: 120.5, proyectada: false, fechaHoras: '2026-09-15T05:00:00Z', diferenciaDias: 5, ...s }, ...o,
  });
  it('tablero: cuatro columnas con su conteo y tarjetas; «Otras fechas» para las fuera de periodo; vacío -> «Ninguna»', () => {
    const d = { ...DATOS, ordenes: [...DATOS.ordenes, ord({ intervencion_num: 9, numeroSap: '999', enPeriodo: false, inicio: '2026-05-01T10:00:00Z' })] };
    const { container } = render(conFranja(<MantenimientoVista datos={d} />));
    abrirTablero('Órdenes');
    expect(container.querySelectorAll('.sec')).toHaveLength(4);
    expect(container.querySelectorAll('.ordCols .scr')).toHaveLength(4); // también las vacías
    expect([...container.querySelectorAll('.mtFranja button.frSub')].map((b) => b.textContent)).toEqual(['SAP y horas', 'Tablero ▾', 'Repuestos']);
    expect(container.textContent).toContain('41902 · Correctivo');
    expect(container.textContent).toContain('2 · Preventivo');
    expect(container.querySelector('.sepa')!.textContent).toBe('Otras fechas');
    expect(container.querySelectorAll('.ord')).toHaveLength(4);
    expect(container.textContent).toContain('Ninguna');
  });
  it('«Tablero ▾» abre la lista sin cambiar la pantalla; al elegir queda marcado y con ✓; Escape la cierra', () => {
    const { container } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    fireEvent.click(botonTablero());
    expect(screen.getAllByRole('menuitem').map((b) => b.textContent)).toEqual(['Órdenes', 'SAP contra VERTEX']);
    expect(container.querySelector('.ordCols')).toBeNull();
    expect(botonTablero().className).not.toContain(' on');
    fireEvent.click(screen.getByRole('menuitem', { name: 'SAP contra VERTEX' }));
    expect(screen.queryByRole('menu')).toBeNull();
    expect(botonTablero().className).toContain(' on');
    fireEvent.click(botonTablero());
    expect(screen.getAllByRole('menuitem').map((b) => b.textContent)).toEqual(['Órdenes', '✓ SAP contra VERTEX']);
    fireEvent.keyDown(document.body, { key: 'Escape' });
    expect(screen.queryByRole('menu')).toBeNull();
  });
  it('orden sin comparación SAP (p. ej. anulada) no sale en SAP contra VERTEX', () => {
    const d = { ...DATOS, ordenes: [ord({ intervencion_num: 7, numeroSap: '777', columna: 'CERRADA', sap: null })] };
    const { container } = render(conFranja(<MantenimientoVista datos={d} />));
    abrirTablero('SAP contra VERTEX');
    expect(container.querySelector('table')).toBeNull();
    expect(container.textContent).toContain('Aún no hay órdenes de SAP');
  });
  it('sin órdenes: ninguna tarjeta', () => {
    const { container } = render(conFranja(<MantenimientoVista datos={{ ...DATOS, ordenes: [] }} />));
    abrirTablero('Órdenes');
    expect(container.querySelectorAll('.ord')).toHaveLength(0);
  });
  it('SAP contra VERTEX: orden por fecha SAP, horas reales ese día, «estimadas» si es proyección y la diferencia en palabras', () => {
    const ordenes = [
      sapO({ intervencion_num: 1, numeroSap: '100' }, { fechaSap: '2026-09-20T05:00:00Z', diferenciaDias: -3, proyectada: true, horasEseDia: 800 }),
      sapO({ intervencion_num: 2, numeroSap: '200' }, { diferenciaDias: 5 }),
      sapO({ intervencion_num: 3, numeroSap: '300' }, { fechaSap: '2026-09-05T05:00:00Z', diferenciaDias: 0 }),
      sapO({ intervencion_num: 4, numeroSap: '400' }, { fechaSap: '2026-09-25T05:00:00Z', diferenciaDias: 1, fechaHoras: null, horasEseDia: null }),
      sapO({ intervencion_num: 5, numeroSap: '500' }, { fechaSap: '2026-09-26T05:00:00Z', diferenciaDias: -1 }),
      sapO({ intervencion_num: 6, numeroSap: '600' }, { fechaSap: '2026-09-27T05:00:00Z', diferenciaDias: null }),
      ord({ intervencion_num: 8, numeroSap: '800' }),
    ];
    const { container } = render(conFranja(<MantenimientoVista datos={{ ...DATOS, ordenes }} />));
    abrirTablero('SAP contra VERTEX');
    const filas = [...container.querySelectorAll('tbody tr')].map((tr) => [...tr.querySelectorAll('td')].map((td) => td.textContent));
    expect(filas.map((f) => f[0])).toEqual(['300', '200', '100', '400', '500', '600']);
    expect(filas[0]).toEqual(['300', 'CERO-002', '05/09/2026', '120,5 h', '15/09/2026', 'Mismo día']);
    expect(filas[1][5]).toBe('SAP 5 días antes');
    expect(filas[2].slice(3)).toEqual(['800,0 h estimadas', '15/09/2026', 'SAP 3 días después']);
    expect(filas[3]).toEqual(['400', 'CERO-002', '25/09/2026', '—', '—', 'SAP 1 día antes']);
    expect(filas[4][5]).toBe('SAP 1 día después');
    expect(filas[5][5]).toBe('—');
    expect(container.textContent).not.toMatch(/null|undefined|NaN/);
  });
  it('«Cargar hoja de repuestos» lo ven también ING_MANT_MECANICO e ING_MANT_ELECTRICO, no el TECNICO', () => {
    for (const [rol, ve] of [['TECNICO', false], ['ING_MANT_MECANICO', true], ['ING_MANT_ELECTRICO', true], ['ADMINISTRADOR', true]] as const) {
      cleanup();
      m.leerSesion.mockReturnValue({ rol: [rol] });
      render(conFranja(<MantenimientoVista datos={DATOS} />));
      fireEvent.click(screen.getByRole('button', { name: /^Repuestos/ }));
      expect(!!screen.queryByRole('menuitem', { name: 'Cargar hoja de repuestos' }), rol).toBe(ve);
      expect(screen.queryByRole('button', { name: 'Cargar hoja de repuestos' }), rol).toBeNull();
    }
  });
  it('«Cargar Excel de SAP» también lo ve quien tiene la acción cargarOrdenes sin editar Mantenimiento', () => {
    m.leerSesion.mockReturnValue({ rol: ['TECNICO'] });
    const con = (cargarOrdenes: boolean) => (
      <ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, cargarOrdenes, niveles: { MANTENIMIENTO: 'VER' } })}>
        <FranjaProvider><RanuraFranja /><MantenimientoVista datos={DATOS} /></FranjaProvider>
      </ContextoPermisos.Provider>
    );
    const { container } = render(con(true));
    fireEvent.click(botonTablero());
    expect(container.querySelector('[data-carga]')).not.toBeNull();
    cleanup();
    const sin = render(con(false));
    fireEvent.click(botonTablero());
    expect(sin.container.querySelector('[data-carga]')).toBeNull();
  });
  it('el botón «Cargar Excel de SAP» solo lo ven ADMINISTRADOR e ING_MANTENIMIENTO', () => {
    const ver = () => { cleanup(); return render(conFranja(<MantenimientoVista datos={DATOS} />)); };
    for (const [rol, ve] of [['TECNICO', false], ['AUDITOR', false], ['ADMINISTRADOR', true], ['ING_MANTENIMIENTO', true]] as const) {
      m.leerSesion.mockReturnValue({ rol: [rol] });
      const { container } = ver();
      fireEvent.click(botonTablero());
      expect(!!container.querySelector('[data-carga]'), rol).toBe(ve);
    }
    m.leerSesion.mockReturnValue(null);
    const { container } = ver();
    fireEvent.click(botonTablero());
    expect(container.querySelector('[data-carga]')).toBeNull();
  });
  it('el botón abre el panel de carga y al guardar pide recargar', async () => {
    m.leerSesion.mockReturnValue({ rol: ['ING_MANTENIMIENTO'] });
    m.subirOrdenesSap.mockImplementation(async (_f: File, c: 0 | 1) => resp({ guardado: c === 1, filas: [filaSap(1)] }));
    const onRecargar = vi.fn();
    render(conFranja(<MantenimientoVista datos={DATOS} onRecargar={onRecargar} />));
    abrirTablero('Cargar Excel');
    const dlg = screen.getByRole('dialog', { name: 'Cargar Excel de SAP' });
    await subir(dlg, 'ordenes.xlsx');
    fireEvent.click(await screen.findByRole('button', { name: 'Guardar 1 orden' }));
    await screen.findByText('1 orden guardada');
    expect(onRecargar).toHaveBeenCalledTimes(1);
  });
});

describe('repuestos', () => {
  it('tabla con nulos como «—»', () => {
    const { container } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    fireEvent.click(screen.getByRole('button', { name: 'Repuestos' }));
    expect([...container.querySelectorAll('tbody tr td')].map((t) => t.textContent)).toEqual(['SM-01', 'Sello mecánico', '—', '4', '—']);
  });
});

describe('fiabilidad: Mes, Trimestre, Ciclo y causa', () => {
  const ultima = (f: ReturnType<typeof vi.fn>) => f.mock.calls.at(-1)![0];
  it('al abrir pide el mes del corte (Jul): rango en hora de Colombia y tendencia hasta Dic', () => {
    const onConsulta = vi.fn();
    render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" onConsulta={onConsulta} />);
    expect(ultima(onConsulta)).toEqual({ kpi: { desde: '2026-07-01T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z', causa: null }, tend: { hasta: '2026-12', causa: null } });
  });
  it('Trimestre: los tres meses que terminan en el elegido; Mes de nuevo vuelve; Ciclo: del inicio de VERTEX al corte y sin botones de mes', () => {
    const onConsulta = vi.fn();
    const d = { ...DATOS, ceros: DATOS.ceros.map((c) => (c.cero === 'CERO-002' ? { ...c, vertexInicio: '2026-06-10T15:00:00Z' } : c)) };
    const { container } = render(<MantenimientoVista datos={d} ceroGlobal="CERO-002" onConsulta={onConsulta} kpi={KPI} />);
    fireEvent.click(screen.getByRole('button', { name: 'Trimestre' }));
    expect(ultima(onConsulta).kpi).toEqual({ desde: '2026-05-01T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z', causa: null });
    fireEvent.click(screen.getByRole('button', { name: 'Mes' }));
    expect(ultima(onConsulta).kpi).toEqual({ desde: '2026-07-01T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z', causa: null });
    fireEvent.click(screen.getByRole('button', { name: 'Ciclo' }));
    expect(ultima(onConsulta).kpi).toEqual({ desde: '2026-06-10T15:00:00Z', hasta: '2026-07-31T15:00:00Z', causa: null });
    expect(container.querySelector('[data-kmes]')).toBeNull();
    expect(container.querySelector('.fia .btn.pri')!.textContent).toBe('Ciclo');
  });
  it('Ciclo sin CERO elegido no pide nada y dice «Elige un CERO»', () => {
    const onConsulta = vi.fn();
    const { container } = render(<MantenimientoVista datos={DATOS} onConsulta={onConsulta} kpi={null} />);
    fireEvent.click(screen.getByRole('button', { name: 'Ciclo' }));
    expect(ultima(onConsulta).kpi).toBeNull();
    expect(container.querySelector('.kpiM')!.textContent).toBe('Elige un CERO en el mapa para ver su ciclo');
    expect(container.querySelector('.fiaDos')).toBeNull();
  });
  it('Ciclo de un CERO sin medición (vertexInicio null): no pide y dice «Sin mediciones del CERO»', () => {
    const onConsulta = vi.fn();
    const d = { ...DATOS, ceros: DATOS.ceros.map((c) => (c.cero === 'CERO-021' ? { ...c, vertexInicio: null } : c)) };
    const { container } = render(<MantenimientoVista datos={d} ceroGlobal="CERO-021" onConsulta={onConsulta} />);
    fireEvent.click(screen.getByRole('button', { name: 'Ciclo' }));
    expect(ultima(onConsulta).kpi).toBeNull();
    expect(container.querySelector('.kpiM')!.textContent).toBe('Sin mediciones del CERO');
  });
  it('Ciclo: tarjetas del CERO elegido (no de la planta), con sus fechas, tablas de la planta y causas sin cantidades', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} />);
    expect(container.querySelector('.kpiM')!.textContent).toContain('50,0 h');
    fireEvent.click(screen.getByRole('button', { name: 'Ciclo' }));
    const t = container.querySelector('.kpiM')!.textContent!;
    expect(t).toContain('30,0 h');
    expect(t).not.toContain('50,0 h');
    expect(t).toContain('100 h de marcha, 2 fallas');
    const fia = container.querySelector('.fia')!.textContent!;
    expect(fia).toMatch(/CERO-002 · del .* al .* · 30 días/);
    expect(fia).toContain('La planta en esas mismas fechas');
    expect([...(container.querySelector('select[data-sel="causa"]') as HTMLSelectElement).options].map((o) => o.textContent)).toEqual(['Todas las fallas', 'Falla mecánica', 'Corte de energía']);
  });
  it('meses posteriores al corte deshabilitados y sin consulta', () => {
    const onConsulta = vi.fn();
    render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} onConsulta={onConsulta} />);
    expect((screen.getByRole('button', { name: 'Ago' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Jul' }) as HTMLButtonElement).disabled).toBe(false);
    const n = onConsulta.mock.calls.length;
    fireEvent.click(screen.getByRole('button', { name: 'Ago' }));
    expect(onConsulta.mock.calls.length).toBe(n);
  });
  it('mes en curso (corte dentro del mes sin cerrar) se avisa; cambiar de mes pide ese mes', () => {
    const onConsulta = vi.fn();
    const dic = { ...DATOS, corte: '2026-12-10T15:00:00Z', mesCerrado: false };
    const { container } = render(<MantenimientoVista datos={dic} ceroGlobal="CERO-002" kpi={KPI} onConsulta={onConsulta} />);
    expect(container.querySelector('.fia')!.textContent).toContain('Mes en curso');
    expect(ultima(onConsulta).kpi.desde).toBe('2026-12-01T05:00:00.000Z');
    fireEvent.click(screen.getByRole('button', { name: 'Oct' }));
    expect(ultima(onConsulta).kpi).toEqual({ desde: '2026-10-01T05:00:00.000Z', hasta: '2026-11-01T05:00:00.000Z', causa: null });
    expect(container.querySelector('.fia')!.textContent).not.toContain('Mes en curso');
  });
  it('tarjetas y tablas: horas, MTBF, MTTR, % a tiempo; el elegido primero y los 4 de menor MTBF; «—» donde falta', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} />);
    const k = container.querySelector('.kpiM')!;
    expect(k.textContent).toContain('50,0 h');
    expect(k.textContent).toContain('5,0 h');
    expect(k.textContent).toContain('70 %');
    const [lin, cer] = [...container.querySelectorAll('.fia .tabla')];
    expect(lin.querySelector('tbody td')!.textContent).toBe('L1');
    const filas = [...cer.querySelectorAll('tbody tr')].map((tr) => [...tr.querySelectorAll('td')].map((td) => td.textContent));
    expect(filas.map((f) => f[0])).toEqual(['CERO-002', 'CERO-021', 'CERO-001']);
    expect(filas[2]).toEqual(['CERO-001', '100', '2', '—', '5,0', '70%']);
    expect(cer.querySelector('tbody td')!.getAttribute('style')).toContain('--dat');
  });
  it('motivo cuando falta un dato: sin fallas, sin reparaciones y sin preventivos en el periodo', () => {
    const sin = { mtbf: null, mttr: null, preventivoATiempo: null };
    const k = { ...KPI, planta: { ...KPI.planta, ...sin }, porCero: KPI.porCero.map((f) => ({ ...f, ...sin })) };
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={k} />);
    let t = container.querySelector('.kpiM')!.textContent!;
    expect(t).toContain('Sin fallas en el mes');
    expect(t).toContain('Sin reparaciones en el mes');
    expect(t).toContain('Sin preventivos en el mes');
    fireEvent.click(screen.getByRole('button', { name: 'Trimestre' }));
    t = container.querySelector('.kpiM')!.textContent!;
    expect(t).toContain('Sin fallas en el trimestre');
    fireEvent.click(screen.getByRole('button', { name: 'Ciclo' }));
    expect(container.querySelector('.kpiM')!.textContent).toContain('Sin preventivos en el ciclo');
  });
  it('motivo mientras carga, si falla o si no hay respuesta', () => {
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi="cargando" />);
    expect(container.querySelector('.kpiM')!.textContent).toContain('Cargando…');
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi="error" />);
    expect(container.querySelector('.kpiM')!.textContent).toContain('No se pudo consultar la fiabilidad');
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={kpiVacio} />);
    expect(container.querySelector('.fia tbody td')!.textContent).toBe('—');
    expect(container.textContent).not.toMatch(/null|undefined|NaN/);
  });
  it('selector de tipo de falla: lista las causas con su conteo; elegir una la pide y mantiene la tendencia con esa causa', () => {
    const onConsulta = vi.fn();
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} onConsulta={onConsulta} />);
    const sel = container.querySelector('select[data-sel="causa"]') as HTMLSelectElement;
    expect([...sel.options].map((o) => o.textContent)).toEqual(['Todas las fallas (5)', 'Falla mecánica (3)', 'Corte de energía (2)']);
    fireEvent.change(sel, { target: { value: 'FALLA_MECANICA' } });
    expect(ultima(onConsulta)).toEqual({ kpi: { desde: '2026-07-01T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z', causa: 'FALLA_MECANICA' }, tend: { hasta: '2026-12', causa: 'FALLA_MECANICA' } });
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={{ ...KPI, causa: 'FALLA_MECANICA' }} onConsulta={onConsulta} />);
    expect((container.querySelector('select[data-sel="causa"]') as HTMLSelectElement).value).toBe('FALLA_MECANICA');
    fireEvent.change(container.querySelector('select[data-sel="causa"]')!, { target: { value: '' } });
    expect(ultima(onConsulta).kpi.causa).toBeNull();
  });
  it('tendencia: seis meses Jul-Dic con el mes elegido resaltado; cambia de métrica; cargando / error', () => {
    const tend: RespuestaTendencia = { meses: [
      { mes: '2026-07', horasMarcha: 200, fallas: 4, mtbf: 50, mttr: 3, preventivoATiempo: 80 },
      { mes: '2026-09', horasMarcha: 100, fallas: 1, mtbf: 100, mttr: null, preventivoATiempo: null },
    ] };
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} tend={tend} />);
    const g = container.querySelector('svg[aria-label="Tendencia por mes"]')!;
    expect(g.querySelectorAll('rect')).toHaveLength(2);
    expect(g.textContent).toContain('50,0');
    expect(g.textContent).toContain('100,0');
    ['Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'].forEach((mm) => expect(g.textContent).toContain(mm));
    fireEvent.click(screen.getByRole('button', { name: 'A tiempo' }));
    expect(container.querySelector('svg[aria-label="Tendencia por mes"]')!.textContent).toContain('80%');
    fireEvent.click(screen.getByRole('button', { name: 'MTTR' }));
    expect(container.querySelectorAll('svg[aria-label="Tendencia por mes"] rect')).toHaveLength(1);
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} tend="cargando" />);
    expect(container.querySelector('.fia')!.textContent).toContain('Cargando…');
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} tend="error" />);
    expect(container.querySelector('.fia')!.textContent).toContain('No se pudo consultar la tendencia');
  });
});

describe('acciones y ayudas', () => {
  it('«Ver equipo →» entrega el CERO y su línea; un banco entrega el banco', () => {
    const onIr = vi.fn();
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" onIr={onIr} />);
    fireEvent.click(screen.getByLabelText('Ver equipo CERO-002'));
    expect(onIr).toHaveBeenLastCalledWith({ cero: 'CERO-002', linea: 1, banco: null });
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-050" onIr={onIr} />);
    fireEvent.keyDown(container.querySelector('[data-eq="CERO-050"]')!, { key: 'Enter' });
    expect(onIr).toHaveBeenLastCalledWith({ cero: 'CERO-050', linea: null, banco: 'BANCO_1' });
  });
  it('ayudas de datos', () => {
    expect(ceroPorDefecto(DATOS.ceros, null)).toBeNull();
    expect(ceroPorDefecto(DATOS.ceros, 'CERO-999')).toBeNull();
    expect(ceroPorDefecto(DATOS.ceros, 'CERO-050')).toBe('CERO-050');
    expect(rangoHoras(DATOS.ceros)).toEqual([300, 700]);
    expect(rangoHoras([])).toBeNull();
    expect(duracionMin(200)).toBe('3 h 20 min');
    expect(duracionMin(null)).toBe('—');
    expect(consultaFia('tri', 5, 2026, null, null, '').kpi).toEqual({ desde: '2026-10-01T05:00:00.000Z', hasta: '2027-01-01T05:00:00.000Z', causa: null });
  });
});

describe('panel de carga del Excel de SAP', () => {
  const abrir = (p: { onCerrar?: () => void; onGuardado?: () => void } = {}) => render(<CargaSap onCerrar={p.onCerrar ?? (() => {})} onGuardado={p.onGuardado ?? (() => {})} />);

  it('antes de elegir archivo: la tabla de la plantilla con dos filas de ejemplo, sin letreros, y el enlace', () => {
    const { container } = abrir();
    expect([...container.querySelectorAll('th')].map((x) => x.textContent)).toEqual(['Orden', 'Equipo', 'Fecha programada', 'Fecha última orden', 'Tipo', 'Descripción']);
    expect(container.querySelectorAll('tbody tr')).toHaveLength(2);
    expect(container.textContent).not.toMatch(/obligatoria|opcional/);
    fireEvent.click(screen.getByRole('button', { name: 'Descargar plantilla' }));
    expect(m.descargarPlantillaSap).toHaveBeenCalledTimes(1);
  });
  it('un archivo que no es .xlsx no se envía', async () => {
    const { container } = abrir();
    await subir(container, 'ordenes.csv');
    expect(screen.getByRole('alert').textContent).toBe('Elige un archivo .xlsx');
    expect(m.subirOrdenesSap).not.toHaveBeenCalled();
  });
  it('faltan columnas: nombra TODAS y lo que encontró; no hay botón de guardar', async () => {
    m.subirOrdenesSap.mockResolvedValue(resp({ faltan: ['Fecha programada', 'Fecha de la última orden', 'Tipo de orden (eléctrico o mecánico)'], encontradas: ['Orden', 'Equipo'] }));
    const { container } = abrir();
    await subir(container, 'a.xlsx');
    const a = await screen.findByText(/No se cargó nada\. Faltan:/);
    expect(a.textContent).toBe('No se cargó nada. Faltan: Fecha programada, Fecha de la última orden, Tipo de orden (eléctrico o mecánico).');
    expect(container.textContent).toContain('Encontré: Orden, Equipo.');
    expect(screen.queryByRole('button', { name: /Guardar/ })).toBeNull();
    expect(m.subirOrdenesSap).toHaveBeenCalledWith(expect.any(File), 0);
  });
  it('faltan columnas y no se encontró ninguna: «ninguna columna»', async () => {
    m.subirOrdenesSap.mockResolvedValue(resp({ faltan: ['Número de orden SAP'] }));
    const { container } = abrir();
    await subir(container, 'a.xlsx');
    await screen.findByText(/Encontré:/);
    expect(container.textContent).toContain('Encontré: ninguna columna.');
  });
  it('errores por fila: cada uno con «Fila N: motivo»; sin fila (límite de 2000) sin prefijo; no guarda', async () => {
    m.subirOrdenesSap.mockResolvedValue(resp({ errores: [
      { fila: 3, motivo: 'El equipo «MT-4» no se reconoce como un CERO (ej. CERO-009).' },
      { fila: 7, motivo: 'El número SAP 40001 ya existe en VERTEX.' },
      { fila: null, motivo: 'El archivo tiene más de 2000 filas con datos.' },
    ], filas: [filaSap(1)] }));
    const { container } = abrir();
    await subir(container, 'a.xlsx');
    await screen.findByText('No se cargó nada. Corrige estas filas:');
    expect([...container.querySelectorAll('.csErr li')].map((l) => l.textContent)).toEqual([
      'Fila 3: El equipo «MT-4» no se reconoce como un CERO (ej. CERO-009).', 'Fila 7: El número SAP 40001 ya existe en VERTEX.', 'El archivo tiene más de 2000 filas con datos.',
    ]);
    expect(screen.queryByRole('button', { name: /Guardar/ })).toBeNull();
    expect(container.querySelector('table')).toBeNull();
  });
  it('vista previa correcta: tabla con fechas dd/mm/aaaa y tipo; «Guardar 2 órdenes» confirma con confirmar=1 y muestra avisos', async () => {
    const onGuardado = vi.fn();
    m.subirOrdenesSap.mockImplementation(async (_f: File, c: 0 | 1) => resp({ guardado: c === 1, filas: [filaSap(1), filaSap(2)], avisos: c === 1 ? [{ cero: 'CERO-001', detalle: 'Orden SAP 400001: diferencia de 40 días' }] : [] }));
    const { container } = abrir({ onGuardado });
    await subir(container, 'a.xlsx');
    await screen.findByRole('button', { name: 'Guardar 2 órdenes' });
    const f = [...container.querySelectorAll('tbody tr')].map((tr) => [...tr.querySelectorAll('td')].map((td) => td.textContent));
    expect(f).toEqual([['400001', 'CERO-001', '15/12/2026', '01/09/2026', 'Eléctrico', ''], ['400002', 'CERO-002', '15/12/2026', '01/09/2026', 'Mecánico', '']]);
    expect(onGuardado).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole('button', { name: 'Guardar 2 órdenes' }));
    await screen.findByText('2 órdenes guardadas');
    expect(m.subirOrdenesSap).toHaveBeenLastCalledWith(expect.any(File), 1);
    expect(m.subirOrdenesSap).toHaveBeenCalledTimes(2);
    expect(onGuardado).toHaveBeenCalledTimes(1);
    expect(container.querySelector('.csErr')!.textContent).toBe('CERO-001: Orden SAP 400001: diferencia de 40 días');
    expect(container.querySelector('table')).toBeNull();
  });
  it('si al confirmar la base rechaza (guardado=false con errores), muestra los errores y no avisa que guardó', async () => {
    const onGuardado = vi.fn();
    m.subirOrdenesSap.mockImplementation(async (_f: File, c: 0 | 1) => (c === 0 ? resp({ filas: [filaSap(1)] }) : resp({ errores: [{ fila: 2, motivo: 'El número SAP 400001 ya existe (fila 2).' }] })));
    const { container } = abrir({ onGuardado });
    await subir(container, 'a.xlsx');
    fireEvent.click(await screen.findByRole('button', { name: 'Guardar 1 orden' }));
    await screen.findByText('No se cargó nada. Corrige estas filas:');
    expect(container.textContent).toContain('Fila 2: El número SAP 400001 ya existe (fila 2).');
    expect(container.textContent).not.toContain('guardada');
    expect(onGuardado).not.toHaveBeenCalled();
  });
  it('error del servidor se muestra; archivo sin órdenes lo dice', async () => {
    m.subirOrdenesSap.mockRejectedValueOnce(new Error('El archivo no es un Excel .xlsx. Ábralo en Excel y guárdelo como .xlsx.'));
    const { container } = abrir();
    await subir(container, 'a.xlsx');
    expect((await screen.findByRole('alert')).textContent).toContain('no es un Excel .xlsx');
    m.subirOrdenesSap.mockResolvedValueOnce(resp());
    await subir(container, 'b.xlsx');
    await screen.findByText('El archivo no trae órdenes.');
    expect(screen.queryByRole('alert')).toBeNull();
  });
  it('elegir otro archivo descarta la respuesta anterior (la más nueva manda)', async () => {
    let soltarA!: (r: RespuestaCargaSap) => void;
    m.subirOrdenesSap.mockImplementationOnce(() => new Promise((r) => { soltarA = r; }));
    m.subirOrdenesSap.mockResolvedValueOnce(resp({ errores: [{ fila: 2, motivo: 'del segundo' }] }));
    const { container } = abrir();
    await subir(container, 'a.xlsx');
    await subir(container, 'b.xlsx');
    await screen.findByText('Fila 2: del segundo');
    await act(async () => { soltarA(resp({ errores: [{ fila: 9, motivo: 'del primero' }] })); });
    expect(container.textContent).not.toContain('del primero');
    expect(within(container).getByText('Fila 2: del segundo')).toBeTruthy();
  });
  it('«Cerrar» tras guardar llama onCerrar', async () => {
    const onCerrar = vi.fn();
    m.subirOrdenesSap.mockImplementation(async (_f: File, c: 0 | 1) => resp({ guardado: c === 1, filas: [filaSap(1)] }));
    const { container } = abrir({ onCerrar });
    await subir(container, 'a.xlsx');
    fireEvent.click(await screen.findByRole('button', { name: 'Guardar 1 orden' }));
    await waitFor(() => expect(screen.getByText('1 orden guardada')).toBeTruthy());
    fireEvent.click(screen.getAllByRole('button', { name: 'Cerrar' }).at(-1)!);
    expect(onCerrar).toHaveBeenCalled();
  });
});
