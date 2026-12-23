import { beforeEach, describe, expect, it, vi } from 'vitest';

const llamadas: { sp: string; e: Record<string, unknown> }[] = [];
let ultimo: Date | null = null;
let diferencias: { fecha: Date }[] = [];

vi.mock('mssql', () => {
  class Request {
    e: Record<string, unknown> = {};
    input(k: string, _t: unknown, v: unknown) { this.e[k] = v; return this; }
    async query() { return { recordset: [{ ultimo }] }; }
    async execute(sp: string) {
      llamadas.push({ sp, e: this.e });
      return { recordset: sp === 'planta.controlar_resumen_diario' ? diferencias : [] };
    }
  }
  return { default: { Request, VarChar: () => 'varchar', Int: 'int' } };
});

import { actualizarResumen, controlarResumen, iniciarResumenDiario } from '../resumenDiario.tarea';

const rangos = () => llamadas.filter((l) => l.sp === 'planta.recalcular_resumen_diario').map((l) => `${l.e.desde}..${l.e.hasta}`);

describe('resumen diario', () => {
  beforeEach(() => { llamadas.length = 0; ultimo = null; diferencias = []; });

  it('al día: recalcula solo los últimos 3 días, hoy incluido', async () => {
    ultimo = new Date('2026-12-22T00:00:00Z');
    await actualizarResumen(new Date('2026-12-22T18:00:00Z'));
    expect(rangos()).toEqual(['2026-12-20..2026-12-22']);
  });

  it('tras una parada: sigue desde el último día calculado, sin saltarse ninguno', async () => {
    ultimo = new Date('2026-12-15T00:00:00Z');
    await actualizarResumen(new Date('2026-12-22T00:01:00Z'));
    expect(rangos()).toEqual(['2026-12-15..2026-12-17', '2026-12-18..2026-12-20', '2026-12-21..2026-12-22']);
  });

  it('tabla vacía: los últimos 3 días', async () => {
    await actualizarResumen(new Date('2027-01-01T03:00:00Z'));
    expect(rangos()).toEqual(['2026-12-30..2027-01-01']);
  });

  it('control: recalcula una vez cada día que difiere', async () => {
    diferencias = ['2026-12-05', '2026-12-01', '2026-12-05'].map((f) => ({ fecha: new Date(`${f}T00:00:00Z`) }));
    expect(await controlarResumen(new Date('2026-12-22T08:00:00Z'))).toEqual(['2026-12-01', '2026-12-05']);
    const control = llamadas.filter((l) => l.sp === 'planta.controlar_resumen_diario').map((l) => `${l.e.dias} hasta ${l.e.hasta}`);
    expect(control).toEqual(['7 hasta 2026-12-21', '7 hasta 2026-12-14', '7 hasta 2026-12-07', '7 hasta 2026-11-30', '7 hasta 2026-11-23']);
    expect(rangos()).toEqual(['2026-12-01..2026-12-01', '2026-12-05..2026-12-05']);
  });

  it('no arranca en pruebas', () => { expect(iniciarResumenDiario()).toBeNull(); });
});
