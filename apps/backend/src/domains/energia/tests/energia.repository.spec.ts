import { beforeEach, describe, expect, it, vi } from 'vitest';

const textos = vi.hoisted(() => [] as string[]);
vi.mock('mssql', () => {
  class Request {
    input() { return this; }
    async query(t: string) { textos.push(t); return { recordset: [] }; }
  }
  return { default: { Request, Int: 'int', Date: 'date', DateTime2: () => 'datetime2' } };
});
vi.mock('../../equipos/equipos.service', () => ({ errorDeBase: () => null }));

import { leerCajas, leerEnergia, leerEnergiaLotes } from '../energia.repository';

const D = new Date('2026-07-01T05:00:00Z');
const H = new Date('2026-08-01T05:00:00Z');
beforeEach(() => { textos.length = 0; });

describe('energia.repository: resumen diario', () => {
  it('las tres consultas toman días enteros del resumen y el resto de las lecturas', async () => {
    await leerEnergia(D, H, null);
    await leerCajas(D, H, null);
    await leerEnergiaLotes(D, H, H);
    expect(textos).toHaveLength(3);
    for (const t of textos) {
      expect(t).toContain('JOIN planta.ResumenDiarioEquipo r ON r.fecha = d.fecha');
      expect(t).toContain('r.lecturas_tarde = 0');
      expect(t).toContain('INTO #g');
      expect(t).toContain('li.instante >= g.a AND li.instante < g.b');
    }
    expect(textos[0]).toContain('r.instantes IS NOT NULL AND r.pot_seg IS NOT NULL');
  });
});
