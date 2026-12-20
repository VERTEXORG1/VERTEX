import { describe, expect, it } from 'vitest';
import { diaCol, diaColIso, mesCol } from './tiempo';

describe('comun/tiempo', () => {
  it('fin a las 00:00 Colombia (05:00Z) ya es el día nuevo; un minuto antes, el anterior', () => {
    expect(diaCol(Date.parse('2026-12-01T05:00:00Z'))).toBe('2026-12-01');
    expect(diaCol(Date.parse('2026-12-01T04:59:00Z'))).toBe('2026-11-30');
    expect(diaCol(Date.parse('2026-12-01T05:00:00Z') - 60_000)).toBe('2026-11-30');
  });
  it('mes de Colombia en el cambio de año y en periodo futuro', () => {
    expect(mesCol(Date.parse('2027-01-01T04:59:59Z'))).toBe('2026-12');
    expect(mesCol(Date.parse('2027-01-01T05:00:00Z'))).toBe('2027-01');
    expect(mesCol(Date.parse('2099-06-15T12:00:00Z'))).toBe('2099-06');
  });
  it('diaColIso devuelve vacío sin dato o con fecha inválida', () => {
    expect(diaColIso(null)).toBe('');
    expect(diaColIso(undefined)).toBe('');
    expect(diaColIso('')).toBe('');
    expect(diaColIso('basura')).toBe('');
    expect(diaColIso('2026-07-01T03:00:00Z')).toBe('2026-06-30');
  });
});
