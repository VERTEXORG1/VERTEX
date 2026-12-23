import { beforeEach, describe, expect, it, vi } from 'vitest';

// Repositorio real con mssql simulado.
const bd = vi.hoisted(() => ({ textos: [] as string[] }));
vi.mock('mssql', () => {
  class Request {
    input() { return this; }
    async query(texto: string) {
      bd.textos.push(texto);
      return { recordset: [{ equipo_num: 1, codigo: 'CERO-001', linea: null, seg: '7200' }] }; // SUM(bigint) llega como texto
    }
  }
  const sql = { Request, Date: 'Date', DateTime2: () => 'dt2', Int: 'int', NVarChar: () => 'nv', MAX: 'max' };
  return { default: sql, ...sql };
});
vi.mock('../../equipos/equipos.service', () => ({ errorDeBase: () => null }));
vi.mock('../../admin-planta/admin-planta.db', () => ({ traducir: (e: unknown) => e }));

import { leerHorasMes } from '../mantenimiento.repository';
import { FILA_EXACTA } from '../../../shared/resumenDiario';

beforeEach(() => { bd.textos = []; });

describe('horas de marcha', () => {
  it('una sola consulta por rango, con los días del resumen y los bordes de las lecturas; seg numérico', async () => {
    const r = await leerHorasMes(new Date('2026-07-01T05:00:00Z'), new Date('2026-09-01T05:00:00Z'));
    expect(r).toEqual([{ equipo_num: 1, codigo: 'CERO-001', linea: null, seg: 7200 }]);
    expect(bd.textos).toHaveLength(1);
    expect(bd.textos[0]).toContain(FILA_EXACTA);
    expect(bd.textos[0]).toContain('red.LecturasInversor5Min');
  });
});
