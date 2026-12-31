import { describe, expect, it } from 'vitest';
import { claveDe, horaColombia, llamadas, type Tramo, type Vigente } from '../../scripts/anotar-gas';

const C = '2026-12-28T10:00';
const t = horaColombia(C);
const vacio = (mas: Partial<Vigente> = {}): Vigente => ({ lecturas: [], estados: [], descargues: [], ...mas });
const tramo = (mas: Partial<Tramo>): Tramo => ({ id: 1, equipo: 'GLP-T2', estado: 1, inicio: t - 36e5, fin: null, tipoEvento: null, contraparte: null, consumoM3h: null, porcentaje: null, caudalGalH: null, descargueId: null, ...mas });
const recibe = (mas: Partial<Tramo>) => tramo({ estado: 3, tipoEvento: 'RECIBE_LIQUIDO', contraparte: 'GLP-T5', ...mas });
const x = (e: object, v = vacio()) => llamadas({ cuando: C, ...e }, v) as any[];

describe('anotar-gas: evento a llamadas', () => {
  it('hora de Colombia', () => expect(new Date(t).toISOString()).toBe('2026-12-28T15:00:00.000Z'));
  it('lectura: una por tanque', () => {
    const L = x({ tipo: 'lectura', real: { T2: [50, 51, 90], T3: [60, null, 91] }, mag: { T3: 62 }, origen: 'operario' });
    expect(L.map((c) => c.equipo)).toEqual(['GLP-T2', 'GLP-T3']);
    expect(L[1].datos).toMatchObject({ origen: 'CHAT', nivelIzq: 60, nivelDer: null, magnatel: 62, delOperario: true });
  });
  it('corrección de lectura y sin fila vigente', () => {
    const e = { tipo: 'lectura', corrige: true, real: { T2: [50, 51, 90] } };
    const previa = { id: 7, equipo: 'GLP-T2', instante: t, nivelIzq: 40, nivelDer: 51, magnatel: null, presionPsi: 90, temperaturaC: null, estimado: false, soloCompara: false, delOperario: false };
    expect(x(e, vacio({ lecturas: [previa] }))[0]).toMatchObject({ que: 'corregirLectura', id: 7 });
    expect(x(e, vacio({ lecturas: [{ ...previa, nivelIzq: 50 }] }))).toEqual([]);
    expect(() => x(e)).toThrow(/corregir/);
  });
  it('lectura con temperatura, y corrección que cambia la hora', () => {
    expect(x({ tipo: 'lectura', real: { T2: [50, 51, 90] }, temp: { T2: 9.5 } })[0].datos.temperaturaC).toBe(9.5);
    const previa = { id: 7, equipo: 'GLP-T2', instante: t + 24e4, nivelIzq: 50, nivelDer: 51, magnatel: null, presionPsi: 90, temperaturaC: null, estimado: false, soloCompara: false, delOperario: false };
    const [c] = x({ tipo: 'lectura', corrige: '2026-12-28T10:04', real: { T2: [50, 51, 90] } }, vacio({ lecturas: [previa] }));
    expect(c).toMatchObject({ que: 'corregirLectura', id: 7 });
    expect(c.datos.instante.getTime()).toBe(t);
  });
  it('pase con la bomba de un tanque a otro', () =>
    expect(x({ tipo: 'pase', a: ['T3'], desde: 'T2' })[0]).toMatchObject({ equipo: 'GLP-T3', datos: { tipoEvento: 'RECIBE_LIQUIDO', contraparte: 'GLP-T2' } }));
  it('equipo reducido y corrección', () => {
    const e = { tipo: 'equipo', equipo: 'Atomizador 65', estado: 'reducido', pct: 50, m3: 301 };
    expect(x(e)[0]).toMatchObject({ equipo: 'ATOM-65', datos: { estado: 1, consumoM3h: 150.5 } });
    expect(x({ ...e, corrige: true }, vacio({ estados: [tramo({ equipo: 'ATOM-65', inicio: t })] }))[0]).toMatchObject({ que: 'corregirEstado', id: 1 });
    expect(() => x({ ...e, corrige: true })).toThrow(/corregir/);
  });
  it('paro: apaga y vuelve como estaba', () => {
    const L = x({ tipo: 'paro', equipo: 'Horno 4', hasta: '2026-12-28T12:00' }, vacio({ estados: [tramo({ equipo: 'HORNO-4', consumoM3h: 80 })] }));
    expect(L.map((c) => [c.datos.estado, c.datos.consumoM3h])).toEqual([[2, null], [1, 80]]);
    expect(L[1].datos.inicio.getTime()).toBe(t + 72e5);
  });
  it('vapor: solo lo que cambia', () => {
    const L = x({ tipo: 'vapor', a: ['T2', 'T3'] }, vacio({ estados: [tramo({})] }));
    expect(L.map((c) => [c.equipo, c.datos.estado])).toEqual([['GLP-T3', 1]]);
  });
  it('recircula: abre y termina', () => {
    const L = x({ tipo: 'recircula', a: ['T3'] }, vacio({ estados: [tramo({ estado: 3, tipoEvento: 'RECIRCULA' })] }));
    expect(L.map((c) => c.que)).toEqual(['corregirEstado', 'estado']);
    expect(L[0].datos.fin.getTime()).toBe(t);
  });
  it('pase desde T5 y desde la cisterna', () => {
    expect(x({ tipo: 'pase', a: ['T2'] })[0].datos).toMatchObject({ estado: 3, tipoEvento: 'RECIBE_LIQUIDO', contraparte: 'GLP-T5' });
    const v = vacio({ descargues: [{ id: 3, inicio: t - 36e5, fin: null, galones: 15000, propanoPct: 80 }], estados: [recibe({ id: 2, equipo: 'GLP-T5', contraparte: 'GLP-CIS', descargueId: 3 })] });
    const [c] = x({ tipo: 'pase', a: ['T2'], desde: 'cisterna' }, v);
    expect(c).toMatchObject({ que: 'corregirDescargue', id: 3, datos: { galones: 15000 } });
    expect(JSON.parse(c.datos.destinos).map((d: any) => d.equipo)).toEqual(['GLP-T5', 'GLP-T2']);
    expect(() => x({ tipo: 'pase', a: ['T2'], desde: 'cisterna' })).toThrow(/descargue/);
  });
  it('cierre a la hora de una lectura va un segundo después', () => {
    const v = vacio({ estados: [recibe({})] });
    expect(x({ tipo: 'cierre', a: ['T2'] }, v)[0].datos.fin.getTime()).toBe(t);
    expect(x({ tipo: 'cierre', a: ['T2'] }, { ...v, porLeer: [{ instante: t, equipo: 'GLP-T3' }] })[0].datos.fin.getTime()).toBe(t + 1000);
  });
  it('cisterna: abre, completa sin borrar y termina', () => {
    const [a, l, t5] = x({ tipo: 'cisterna', nivel: 90.5, galones: 15000, t5: 50 });
    expect(a).toMatchObject({ que: 'descargue', datos: { galones: 15000, destinos: '[{"equipo":"GLP-T5"}]' } });
    expect(l).toMatchObject({ equipo: 'GLP-CIS', datos: { nivelIzq: 90.5 } });
    expect(t5).toMatchObject({ equipo: 'GLP-T5', datos: { soloCompara: true } });
    const v = vacio({ descargues: [{ id: 3, inicio: t - 36e5, fin: null, galones: 15000, propanoPct: null }], estados: [recibe({ equipo: 'GLP-T5', contraparte: 'GLP-CIS', descargueId: 3 })] });
    const L = x({ tipo: 'cisterna', nivel: 0, propano: 80, otros: ['T2'], termina: true }, v);
    expect(L.map((c) => c.que)).toEqual(['corregirEstado', 'corregirDescargue']);
    expect(L[1].datos).toMatchObject({ galones: 15000, propanoPct: 80, destinos: null, fin: new Date(t) });
  });
  it('cisterna vacía: guarda la presión sin nivel', () => {
    const L = x({ tipo: 'cisterna', nivel: 0, psi: 50, termina: true });
    expect(L.find((c) => c.que === 'lectura')).toMatchObject({ equipo: 'GLP-CIS', datos: { nivelIzq: null, presionPsi: 50 } });
  });
  it('clave estable: no depende del id ni del orden', () => {
    const k = claveDe({ id: 1, tipo: 'cierre', a: ['T2'] }, t, 'GLP-T2', 'x');
    expect(claveDe({ a: ['T2'], tipo: 'cierre', id: 9, anotado: C }, t, 'GLP-T2', 'x')).toBe(k);
    expect(claveDe({ tipo: 'cierre', a: ['T2'] }, t, 'GLP-T3', 'x')).not.toBe(k);
    expect(k).toMatch(/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/);
  });
});
