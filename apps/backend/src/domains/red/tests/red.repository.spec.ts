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

import { leerAgregados, leerBssid, leerUltimas } from '../red.repository';

const D = new Date('2026-07-01T05:00:00Z');
const H = new Date('2026-08-01T05:00:00Z');
beforeEach(() => { textos.length = 0; });

describe('red.repository: resumen diario', () => {
  it('agregados y BSSID validan los días con ResumenDiarioCaja', async () => {
    await leerAgregados(D, H, H, -75);
    await leerBssid(D, H);
    for (const t of textos) expect(t).toContain('FROM planta.ResumenDiarioCaja r\nWHERE r.fecha >=');
    expect(textos[0]).toContain('r.rssi_umbral = @debil');
    expect(textos[0]).toContain('l.instante >= @hoy');
    expect(textos[1]).toContain('r.bssid_distintos = 1');
  });

  it('última lectura: una búsqueda por caja', async () => {
    await leerUltimas(D, H);
    expect(textos[0]).toContain('CROSS APPLY (SELECT TOP 1');
  });
});
