import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import type { CicloCero, RespuestaKpi, RespuestaMantenimiento } from '../../../contracts/mantenimiento';
import { MantenimientoVista } from '../MantenimientoC3';
import { FranjaProvider, RanuraFranja } from '../franja';
import { ceroPorDefecto, duracionMin, rangoHoras } from './datosMant';

afterEach(cleanup);

const conFranja = (ui: React.ReactElement) => <FranjaProvider><RanuraFranja />{ui}</FranjaProvider>;

const cc = (cero: string, num: number, grupo: CicloCero['grupo'], o: Partial<CicloCero> = {}): CicloCero => ({
  cero, equipoNum: num, grupo, linea: /^L(\d)$/.test(grupo) ? Number(grupo[1]) : null, caja: null, rol: null, cicloNumero: 2, cicloRomano: 'II', cicloInicio: '2026-07-01T05:00:00Z',
  diasCiclo: 30, horasCalendario: null, cadaDias: 90, horasCiclo: 300, cadaHoras: 2160, ritmoHorasDia: 10, fechaSap: '2026-09-29T05:00:00Z', fechaHoras: '2026-12-05T05:00:00Z', horasAlSap: 900, ...o,
});
const DATOS: RespuestaMantenimiento = {
  corte: '2026-07-31T15:00:00Z', mesCerrado: true,
  ceros: [cc('CERO-001', 1, 'L1'), cc('CERO-002', 2, 'L1', { diasCiclo: 60, horasCiclo: 700 }), cc('CERO-021', 21, 'L2', { horasCiclo: null, cadaHoras: null, fechaHoras: null }), cc('CERO-050', 50, 'B1', { linea: null }), cc('CERO-060', 60, 'DISP', { linea: null })],
  ordenes: [
    { intervencion_num: 1, numeroSap: '41902', cero: 'CERO-002', tipo: 'CORRECTIVO', columna: 'ABIERTA', lugar: 'En línea L1', horas: null, inicio: '2026-07-20T10:00:00Z', fin: null,
      hitos: { retiradoEn: '2026-07-20T12:10:00Z', llegadaLugarEn: '2026-07-20T12:40:00Z', lugar: 'Banco 1', esperaRepuestoMin: 1560, trabajoMin: 200, regresoEn: '2026-07-22T15:00:00Z', prioridad: 'ALTA' } },
    { intervencion_num: 2, numeroSap: null, cero: 'CERO-001', tipo: 'PREVENTIVO', columna: 'CERRADA', lugar: 'Banco 2', horas: 2.5, inicio: null, fin: null,
      hitos: { retiradoEn: null, llegadaLugarEn: null, lugar: null, esperaRepuestoMin: null, trabajoMin: null, regresoEn: null, prioridad: null } },
  ],
  repuestos: [{ codigo: 'SM-01', nombre: 'Sello mecánico', tipoComponente: null, usadosMes: 4, vecesSinExistencia: null }],
  personal: [],
};
const fila = (etiqueta: string, mtbf: number | null) => ({ etiqueta, horasMarcha: 100, fallas: 2, mtbf, mttr: 5, preventivoATiempo: 70 });
const KPI: RespuestaKpi = { mes: '2026-07', planta: fila('Planta', 50), porLinea: [fila('Línea 1', 40)], porCero: [fila('CERO-002', 30), fila('CERO-001', null), fila('CERO-021', 10)] };

describe('Mantenimiento (reproducción del boceto con datos reales)', () => {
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

  it('usa el CERO global y muestra el reloj con fechas de Colombia y la cápsula SAP', () => {
    const { container } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-001" />);
    const reloj = container.querySelector('svg[aria-label="Ciclo de CERO-001"]')!.textContent!;
    expect(reloj).toContain('720 h');
    expect(reloj).toContain('DE 2.160 h');
    expect(reloj).toContain('300 / 2.160 h');
    const cap = container.querySelector('.cap')!.textContent!;
    expect(cap).toContain('SAP pide el preventivo el 29/09');
    expect(cap).toContain('10,0 h/día');
    expect(cap).toContain('05/12');
    expect(cap).toContain('el calendario llega antes que el desgaste');
  });

  it('dibuja TODOS los CEROS (28 en DISP, 12 por renglón), con el número de 3 cifras del CERO y pendientes titilando salvo el elegido', () => {
    const disp = Array.from({ length: 28 }, (_, i) => cc(`CERO-${100 + i}`, 7 + i, 'DISP', { linea: null, pendientes: i === 0 || i === 1 ? 2 : 0 }));
    const { container } = render(<MantenimientoVista datos={{ ...DATOS, ceros: [...DATOS.ceros.filter((c) => c.grupo !== 'DISP'), ...disp] }} ceroGlobal="CERO-101" />);
    const svg = container.querySelector('svg[aria-label="Mapa de desgaste"]')!;
    expect(svg.querySelectorAll('[data-mant]')).toHaveLength(4 + 28);
    expect(container.querySelectorAll('.marco > .mt')[0]?.textContent).not.toContain('sin dibujar');
    const gs = [...svg.querySelectorAll('[data-mant]')].filter((g) => /^CERO-1\d\d$/.test(g.getAttribute('data-mant')!));
    const cxs = gs.map((g) => Number(g.querySelector('circle')!.getAttribute('cx')));
    const ys = new Set(gs.map((g) => g.querySelector('circle')!.getAttribute('cy')));
    expect(Math.max(...cxs) + 27).toBeLessThanOrEqual(Number(svg.getAttribute('viewBox')!.split(' ')[2]));
    expect(ys.size).toBe(3);
    expect(svg.querySelector('[data-mant="CERO-100"] .tmv text')!.textContent).toBe('100');
    expect(svg.querySelector('[data-mant="CERO-100"] .vxm-pend')).not.toBeNull();
    expect(svg.querySelector('[data-mant="CERO-101"] .vxm-pend')).toBeNull(); // elegido: aro cian, sin titilar
    expect(svg.querySelectorAll('.vxm-pend')).toHaveLength(1);
  });

  it('franja: tres cajas con las horas del CERO elegido y subpestañas con su propio clic; sin CERO, «—»', () => {
    const { container, rerender } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    const franja = container.querySelector('.mtFranja')!;
    expect(franja.querySelectorAll('.mtCajas > div')).toHaveLength(1);
    expect(franja.textContent).toContain('Horas calendario al corte');
    expect(franja.textContent).toContain('Selecciona un equipo');
    expect(franja.querySelector('.mtCajas [aria-label^="Mes:"]')).toBeTruthy();
    rerender(conFranja(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />));
    const caja = container.querySelector('.mtCajas > div')!;
    expect(caja.textContent).toContain('1.440 h SAP');
    expect(caja.textContent).toContain('700 h VERTEX');
    expect(caja.textContent).not.toContain('Lo que llegue primero');
    expect(container.querySelector('.vxMant .strip')).toBeNull();
    fireEvent.click(screen.getByText('Órdenes'));
    expect(container.textContent).toContain('41902 · CORRECTIVO');
  });

  it('sin mes cerrado no muestra la franja «Mes cerrado»; nulos salen como «—»', () => {
    const { container } = render(<MantenimientoVista datos={{ ...DATOS, mesCerrado: false }} ceroGlobal="CERO-021" />);
    expect(container.querySelector('.mes')).toBeNull();
    const cap = container.querySelector('.cap')!.textContent!;
    expect(cap).toContain('—');
    expect(cap).not.toContain('llega antes');
    expect(container.querySelector('svg[aria-label="Ciclo de CERO-021"]')!.textContent).toContain('— / — h');
  });

  it('la tabla de hitos sale de la última orden del CERO; sin órdenes, «—»', () => {
    const { container, rerender } = render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />);
    const tb = container.querySelector('.plano table')!.textContent!;
    expect(tb).toContain('26 h');
    expect(tb).toContain('3 h 20 min');
    expect(tb).toContain('ALTA');
    rerender(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-021" />);
    const celdas = Array.from(container.querySelectorAll('.plano tbody tr td:nth-child(2)')).map((t) => t.textContent);
    expect(celdas.every((t) => t === '—')).toBe(true);
  });

  it('órdenes: cuatro columnas con sus tarjetas; vacía → aviso', () => {
    const { container, rerender } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    fireEvent.click(screen.getByText('Órdenes'));
    expect(container.querySelectorAll('.sec')).toHaveLength(4);
    expect(container.textContent).toContain('41902 · CORRECTIVO');
    expect(container.textContent).toContain('2 · PREVENTIVO');
    expect(container.textContent).not.toContain('Sin órdenes de mantenimiento minadas');
    rerender(conFranja(<MantenimientoVista datos={{ ...DATOS, ordenes: [] }} />));
    expect(container.textContent).toContain('Sin órdenes de mantenimiento minadas');
  });

  it('repuestos: tabla con nulos como «—»', () => {
    const { container } = render(conFranja(<MantenimientoVista datos={DATOS} />));
    fireEvent.click(screen.getByText('Repuestos'));
    const celdas = Array.from(container.querySelectorAll('tbody tr td')).map((t) => t.textContent);
    expect(celdas).toEqual(['SM-01', 'Sello mecánico', '—', '4', '—']);
  });

  it('fiabilidad: pide el mes del corte, cambia de mes y muestra las tablas con «—» donde falta', () => {
    const onMes = vi.fn();
    const dic = { ...DATOS, corte: '2026-12-10T15:00:00Z', mesCerrado: false };
    const { container } = render(<MantenimientoVista datos={dic} ceroGlobal="CERO-002" kpi={KPI} onMes={onMes} />);
    expect(onMes).toHaveBeenLastCalledWith('2026-12');
    const [, porCero] = Array.from(container.querySelectorAll('.plano:last-of-type .tabla'));
    expect(porCero.textContent).toContain('CERO-002 (elegido)');
    expect(porCero.textContent).toContain('CERO-021');
    expect(container.querySelector('.kpiM')!.textContent).toContain('50,0 h');
    fireEvent.click(screen.getByText('Oct'));
    expect(onMes).toHaveBeenLastCalledWith('2026-10');
    expect(container.textContent).toContain('Cómo se calcula');
  });

  it('meses posteriores al corte deshabilitados y sin consulta', () => {
    const onMes = vi.fn();
    render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" kpi={KPI} onMes={onMes} />);
    expect((screen.getByText('Ago') as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByText('Jul') as HTMLButtonElement).disabled).toBe(false);
    fireEvent.click(screen.getByText('Ago'));
    expect(onMes).toHaveBeenLastCalledWith('2026-07');
  });

  it('«Programar orden SAP» solo avisa', () => {
    render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" />);
    fireEvent.click(screen.getByText('Programar orden SAP'));
    expect(screen.getByRole('status').textContent).toContain('Aviso');
  });

  it('«Ver equipo →» entrega el CERO y su línea', () => {
    const onIr = vi.fn();
    render(<MantenimientoVista datos={DATOS} ceroGlobal="CERO-002" onIr={onIr} />);
    fireEvent.click(screen.getByText('Ver equipo →'));
    expect(onIr).toHaveBeenCalledWith({ cero: 'CERO-002', linea: 1, banco: null });
  });

  it('ayudas de datos', () => {
    expect(ceroPorDefecto(DATOS.ceros, null)).toBeNull();
    expect(ceroPorDefecto(DATOS.ceros, 'CERO-999')).toBeNull();
    expect(ceroPorDefecto(DATOS.ceros, 'CERO-050')).toBe('CERO-050');
    expect(rangoHoras(DATOS.ceros)).toEqual([300, 700]);
    expect(rangoHoras([])).toBeNull();
    expect(duracionMin(200)).toBe('3 h 20 min');
    expect(duracionMin(null)).toBe('—');
  });

  it('con fechas parciales el selector de mes muestra las fechas y no inventa el mes del corte', () => {
    const { container } = render(conFranja(<MantenimientoVista datos={DATOS} ym={null} texto="01/08 a 15/08" />));
    const sel = container.querySelector('.mtMes button')!;
    expect(sel.getAttribute('aria-label')).toBe('Mes: en 01/08 a 15/08');
    expect(container.textContent).not.toMatch(/null|undefined/);
  });
});

