import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import type { ArbolData } from '../../../contracts/arbol';
import type { FichaEquipo } from '../../../contracts/fichaEquipo';
import { EquiposVista } from '../PantallaEquipos';
import { FranjaProvider, RanuraFranja } from '../franja';
import { lugaresDe, rolDe } from './datosEquipos';
import { fetchFicha } from './ficha.service';

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

const pt = (seg: number | null) => ({ t: '2026-12-01T10:00:00Z', frecuenciaHz: null, corrienteA: null, potenciaKw: null, temperaturaC: null, segMarcha: seg });
const ficha = (extra: Partial<FichaEquipo> = {}): FichaEquipo => ({
  cero: { equipoNum: 15, codigo: 'CERO-015', tienePostdata: false, rol: null }, motores: [], baliza: null,
  lugar: { vigente: null, historial: [] }, puntoHistorial: [],
  senales: { frecuenciaHz: null, corrienteA: null, potenciaKw: null, temperaturaC: null, busDcV: null, energiaKwh: null, horasMarcha: null, ultimaLectura: null },
  serie: [], mantenimiento: { plan: null, ultimaOrden: null, horasDesdeMant: null }, componentes: [], ...extra,
});
const sm = (motor: string, seg: number | null) => ({ motor, puntos: [pt(seg), pt(seg)] });

describe('fetchFicha', () => {
  it('conserva ultimas y seriesMotor del servidor', async () => {
    const ultimas = [{ motor: 'bomba', inversorNum: 1, instante: null, enMarcha: false, frecuenciaHz: null, corrienteA: null, potenciaKw: null, temperaturaC: null }];
    const seriesMotor = [sm('bomba', 10)];
    vi.stubGlobal('fetch', vi.fn(async () => ({ ok: true, status: 200, json: async () => ({ cero: { codigo: 'CERO-015' }, ultimas, seriesMotor }) })));
    const f = await fetchFicha('CERO-015', null);
    expect(f.ultimas).toEqual(ultimas);
    expect(f.seriesMotor).toEqual(seriesMotor);
  });
});

describe('rolDe', () => {
  it('1M: principal con marcha', () => expect(rolDe(ficha({ seriesMotor: [sm('bomba', 60)] }), false)).toBe('CERO principal'));
  it('2M: principal si trabajó la bomba', () => expect(rolDe(ficha({ seriesMotor: [sm('Bomba', 60), sm('Agitador (aspas)', 0)] }), true)).toBe('CERO principal'));
  it('2M: auxiliar si solo trabajó el agitador', () => expect(rolDe(ficha({ seriesMotor: [sm('Bomba', 0), sm('Agitador (aspas)', 60)] }), true)).toBe('CERO auxiliar'));
  it('sin marcha: sin trabajo; sin ficha: «—»', () => {
    expect(rolDe(ficha({ seriesMotor: [sm('Bomba', 0), sm('Agitador (aspas)', 0)] }), true)).toBe('Sin trabajo en estas fechas');
    expect(rolDe(null, false)).toBe('—');
  });
  it('nombres genéricos: los dos con marcha = principal; uno solo = «—»', () => {
    expect(rolDe(ficha({ seriesMotor: [sm('Motor 1', 5), sm('Motor 2', 5)] }), true)).toBe('CERO principal');
    expect(rolDe(ficha({ seriesMotor: [sm('Motor 1', 5), sm('Motor 2', 0)] }), true)).toBe('—');
  });
});

describe('Componentes: sondas', () => {
  it('Sondas: la actual y la anterior de cada motor, con sus fechas', () => {
    const arbol = { lineas: [{ numero: 2, ceros: [{ codigo: 'CERO-015', motores: 1, caja_codigo: null, nodo_mac: null, estado: null, lote: null, rssi: null }], tramos: [] }], fuera: [] } as unknown as ArbolData;
    const f = ficha({ sondaHistorial: [{ motor: 'Bomba', numero: '28AA', desde: '2026-10-05T15:00:00Z', hasta: null }, { motor: 'Bomba', numero: '28BB', desde: '2026-07-01T15:00:00Z', hasta: '2026-10-05T15:00:00Z' }] });
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={arbol} cero="CERO-015" ficha={f} /></FranjaProvider>);
    fireEvent.click(screen.getByText('Componentes'));
    expect([...container.querySelectorAll('.tcomp tbody tr')].map((r) => [...r.children].map((x) => x.textContent)).filter((r) => /^Sonda/.test(r[0] || ''))).toEqual([['Sonda', 'actual', '28AA', '05/10/2026'], ['Sonda anterior', 'hasta 05/10/2026', '28BB', '01/07/2026']]);
  });
});

describe('lugaresDe', () => {
  const caja = (c: string, punto: number, desde: string, hasta: string | null) => ({ cajaCodigo: c, punto, inversorNum: 1, desde, hasta });
  const banco = (desde: string, hasta: string | null) => ({ lugar: 'Banco 1', desde, hasta });
  const f = ficha({ lugar: { vigente: null, historial: [banco('2026-06-30T05:00:00Z', null)] }, puntoHistorial: [caja('L6-C01', 1, '2026-10-03T05:00:00Z', null), caja('L6-C01', 2, '2026-10-03T05:00:00Z', null)] });
  it('banco abierto + conexión posterior: solo la caja es vigente y el banco queda cerrado', () => {
    const r = lugaresDe(f, '2026-12-12T05:00:00Z');
    expect(r.vigente?.nombre).toBe('L6-C01');
    expect(r.anteriores.map((x) => [x.nombre, x.hasta])).toEqual([['Banco 1', '2026-10-03T05:00:00Z']]);
  });
  it('«Línea 2» anotada mientras sigue conectado a una caja de la línea 2: manda la caja', () => {
    const g = ficha({ lugar: { vigente: null, historial: [banco('2026-07-10T16:00:00Z', '2026-07-11T21:00:00Z'), { lugar: 'Línea 2', desde: '2026-07-11T21:00:00Z', hasta: null }] }, puntoHistorial: [caja('L2-C08', 1, '2026-07-01T00:00:00Z', null)] });
    const r = lugaresDe(g, '2026-12-12T05:00:00Z');
    expect(r.vigente?.nombre).toBe('L2-C08');
    expect(r.anteriores.map((x) => x.nombre)).toEqual(['Banco 1']);
  });
  it('período que termina antes de la conexión: el banco es el vigente', () => {
    const r = lugaresDe(f, '2026-09-01T05:00:00Z');
    expect(r.vigente?.nombre).toBe('Banco 1');
    expect(r.anteriores).toEqual([]);
  });
  it('2M: las dos filas de la misma caja y fechas son una', () => {
    expect(lugaresDe(f, '2026-12-12T05:00:00Z').anteriores.length + 1).toBe(2);
  });
  it('si el último ya terminó no hay vigente', () => {
    const r = lugaresDe(ficha({ puntoHistorial: [caja('L6-C01', 1, '2026-10-01T05:00:00Z', '2026-11-01T05:00:00Z')] }), '2026-12-01T05:00:00Z');
    expect(r.vigente).toBeNull();
    expect(r.anteriores.length).toBe(1);
  });
});

describe('Equipos: Componentes y Baliza, rol y lugar', () => {
  const ARBOL: ArbolData = { actualizado: '2026-12-11T15:00:00Z', lineas: [{ numero: 6, nombre: 'Línea 6', ceros: [{ codigo: 'CERO-015', caja_codigo: 'L6-C01', nodo_mac: 'm', estado: 'MARCHA', lote: null, rssi: -60, rssi_ts: '2026-12-11T15:00:00Z' }], tramos: [] }], fuera: [] };
  const eqs = [{ codigo: 'CERO-015', nombre: 'x', sistema: '6', caja: 'L6-C01', punto: 1 }];
  const mot = (funcion: string, placa: string, inv: string) => ({ funcion, motorId: 1, serie: null, modelo: 'M1', marca: 'MA', placa, placaVerificada: true, desde: null, sonda: null, punto: { cajaCodigo: 'L6-C01', punto: 1, inversorNum: 1, inversor: { modelo: 'GA500', serie: inv }, desde: null } });
  const f = ficha({
    motores: [mot('BOMBA', '1.32 kW · 2.5 A · 480 V · 60 Hz · 1680 rpm', 'GA500-L6C01T1'), mot('ASPAS', '0.5 kW · 1.2 A', 'GA500-L6C01T2')],
    puntoHistorial: [{ cajaCodigo: 'L6-C01', punto: 1, inversorNum: 1, desde: '2026-10-03T05:00:00Z', hasta: null }],
    seriesMotor: [sm('Bomba', 60), sm('Aspas', 0)],
  });
  const ver = () => render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} ficha={f} rango={{ desde: '2026-12-01', hasta: '2026-12-11' }} /></FranjaProvider>);
  it('los dos motores salen con su placa, su caja y su inversor en una sola tabla', () => {
    const { container } = ver();
    fireEvent.click(screen.getByText('Componentes'));
    const t = container.textContent || '';
    expect(t).toContain('1.32 kW');
    expect(t).toContain('0.5 kW');
    expect(container.querySelectorAll('.eqder table').length).toBe(1);
    const nombres = [...container.querySelectorAll('.tcomp tbody tr')].map((r) => r.children[0].textContent);
    expect(nombres.filter((n) => /^Motor/.test(n || ''))).toEqual(['Motor de la bomba', 'Motor del agitador (aspas)']);
    expect(t).toContain('GA500-L6C01T1');
    expect(t).toContain('GA500-L6C01T2');
    expect(nombres.filter((n) => n === 'Caja').length).toBe(2);
  });
  it('la subpestaña nueva no tiene «Punto» ni «Fuente del dato» y muestra rol, fecha y lugar', () => {
    const { container } = ver();
    fireEvent.click(screen.getByText('Baliza, rol y lugar'));
    const t = container.querySelector('.eqder')?.textContent || '';
    expect(t).not.toMatch(/Punto|Fuente del dato/);
    expect(t).toContain('CERO principal');
    expect(t).toContain('1 al 11 de diciembre');
    expect(t).toContain('Línea 6, desde 03/10/2026');
    expect(t).toContain('Bomba: GA500-L6C01T1');
  });
});
