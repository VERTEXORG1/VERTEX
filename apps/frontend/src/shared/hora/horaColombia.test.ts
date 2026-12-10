import { describe, expect, it } from 'vitest';
import {
  colombiaAUtc,
  formatearDiaMes,
  formatearFecha,
  formatearFechaHora,
  formatearHora,
  horaDelDiaColombia,
} from './horaColombia';

describe('horaColombia', () => {
  it('muestra un instante UTC en hora de Colombia', () => {
    expect(formatearFechaHora('2026-07-01T19:00:00Z')).toBe('01/07/2026 14:00');
    expect(formatearHora('2026-07-01T19:00:00Z')).toBe('14:00');
    expect(formatearFecha('2026-07-01T19:00:00Z')).toBe('01/07/2026');
    expect(formatearDiaMes('2026-07-01T19:00:00Z')).toBe('01/07');
  });
  it('cruza el día hacia atrás y no usa horario de verano', () => {
    expect(formatearFechaHora('2026-01-01T03:30:00Z')).toBe('31/12/2025 22:30');
    expect(formatearFechaHora(Date.UTC(2026, 11, 10, 5, 0))).toBe('10/12/2026 00:00');
    expect(horaDelDiaColombia('2026-07-01T04:00:00Z')).toBe(23);
  });
  it('valores vacíos o inválidos dan «—»', () => {
    expect(formatearFechaHora(null)).toBe('—');
    expect(formatearHora('basura')).toBe('—');
  });
  it('convierte la hora de Colombia a UTC (+5 h)', () => {
    expect(colombiaAUtc('2026-07-01T14:00')).toBe('2026-07-01T19:00:00.000Z');
    expect(colombiaAUtc('')).toBeNull();
  });
});
