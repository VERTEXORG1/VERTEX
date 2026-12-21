import { beforeEach, describe, expect, it, vi } from 'vitest';

// Repositorio real con mssql simulado: cada consulta devuelve filas segun los parametros.
const bd = vi.hoisted(() => ({ llamadas: [] as { texto: string; p: Record<string, unknown> }[], cerrados: new Set<string>() }));
vi.mock('mssql', () => {
  class Request {
    p: Record<string, unknown> = {};
    input(k: string, _t: unknown, v: unknown) { this.p[k] = v; return this; }
    async query(texto: string) {
      bd.llamadas.push({ texto, p: this.p });
      if (texto.includes('ArchivosMensuales')) return { recordset: [{ cerrado: bd.cerrados.has((this.p.mes as Date).toISOString().slice(0, 10)) ? 1 : 0 }] };
      // 1 hora por dia de rango; el CERO 1 cambia de linea en cada tramo (linea = mes del inicio)
      const dias = ((this.p.mes_hasta as Date).getTime() - (this.p.mes_desde as Date).getTime()) / 86_400_000;
      return { recordset: [
        { equipo_num: 1, codigo: 'CERO-001', linea: ((this.p.mes_desde as Date).getUTCMonth() % 2) + 1, seg: dias * 3600 },
        { equipo_num: 2, codigo: 'CERO-002', linea: 3, seg: dias * 1800 },
      ] };
    }
  }
  const sql = { Request, Date: 'Date', DateTime2: () => 'dt2', Int: 'int', NVarChar: () => 'nv', MAX: 'max' };
  return { default: sql, ...sql };
});
vi.mock('../../equipos/equipos.service', () => ({ errorDeBase: () => null }));
vi.mock('../../admin-planta/admin-planta.db', () => ({ traducir: (e: unknown) => e }));

import { leerHorasMes, tramosPorMes, vaciarCacheHoras } from '../mantenimiento.repository';

const D = (s: string) => new Date(s);
const consultasHoras = () => bd.llamadas.filter((l) => l.texto.includes('red.LecturasInversor5Min'));

beforeEach(() => { bd.llamadas = []; bd.cerrados = new Set(); vaciarCacheHoras(); });

describe('horas por mes: troceo y cache', () => {
  it('parte el rango en meses de Colombia (05:00 UTC) y marca solo los completos', () => {
    const t = tramosPorMes(D('2026-07-17T05:00:00Z'), D('2026-09-01T05:00:00Z'));
    expect(t.map((x) => [x.desde.toISOString(), x.hasta.toISOString(), x.mes])).toEqual([
      ['2026-07-17T05:00:00.000Z', '2026-08-01T05:00:00.000Z', null],
      ['2026-08-01T05:00:00.000Z', '2026-09-01T05:00:00.000Z', '2026-08-01'],
    ]);
  });

  it('suma los tramos por CERO y linea igual que una sola consulta', async () => {
    const r = await leerHorasMes(D('2026-07-01T05:00:00Z'), D('2026-09-01T05:00:00Z'));
    expect(consultasHoras()).toHaveLength(2);
    const c2 = r.find((x) => x.equipo_num === 2)!;
    expect(c2.seg).toBe(62 * 1800); // 31 + 31 dias
    expect(r.filter((x) => x.equipo_num === 1).map((x) => [x.linea, x.seg]).sort()).toEqual([[1, 31 * 3600], [2, 31 * 3600]]);
  });

  it('un mes cerrado se guarda y no se vuelve a consultar; el mes abierto y las puntas siempre', async () => {
    bd.cerrados.add('2026-08-01');
    const d = D('2026-07-17T05:00:00Z'), h = D('2026-09-10T05:00:00Z');
    const a = await leerHorasMes(d, h);
    expect(consultasHoras()).toHaveLength(3);
    bd.llamadas = [];
    const b = await leerHorasMes(d, h);
    expect(consultasHoras()).toHaveLength(2); // agosto sale de la cache
    expect(b).toEqual(a);
  });

  it('la cache no pasa de 24 entradas', async () => {
    for (let m = 0; m < 30; m++) bd.cerrados.add(new Date(Date.UTC(2020 + Math.floor(m / 12), m % 12, 1)).toISOString().slice(0, 10));
    await leerHorasMes(D('2020-01-01T05:00:00Z'), D('2022-07-01T05:00:00Z')); // 30 meses completos
    bd.llamadas = [];
    await leerHorasMes(D('2022-06-01T05:00:00Z'), D('2022-07-01T05:00:00Z')); // el ultimo sigue guardado
    expect(consultasHoras()).toHaveLength(0);
    await leerHorasMes(D('2020-01-01T05:00:00Z'), D('2020-02-01T05:00:00Z')); // el primero ya se expulso
    expect(consultasHoras()).toHaveLength(1);
  });
});
