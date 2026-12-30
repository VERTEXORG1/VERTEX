import { describe, expect, it } from 'vitest';
import { horasDeServicio, serieDe } from '../domains/gas/clima.service';

const H = 1_800_000_000 - (1_800_000_000 % 3600);
const respuesta = (presion: (number | null)[]) => ({
  hourly: {
    time: [H, H + 3600],
    temperature_2m: [25.1, 26], dew_point_2m: [18, 18.2], wind_speed_10m: [2.345, 3], shortwave_radiation: [0, 120],
    precipitation: [0, 0.4], surface_pressure: presion,
  },
});

describe('clima de GLP', () => {
  it('no guarda las horas incompletas', () => {
    const filas = horasDeServicio(respuesta([978.6, null]));
    expect(filas).toEqual([{ instante: new Date(H * 1000).toISOString(), aire_c: 25.1, rocio_c: 18, viento_ms: 2.35, sol_wm2: 0, lluvia_mm: 0, presion_hpa: 978.6 }]);
  });
  it('lanza si no llega ninguna hora completa', () => {
    expect(() => horasDeServicio(respuesta([null, null]))).toThrow();
  });
  it('arma la serie del motor y salta las filas con huecos', () => {
    const [f] = horasDeServicio(respuesta([978.6, null]));
    const s = serieDe([f, { ...f, instante: new Date((H + 3600) * 1000), sol_wm2: null }]);
    expect(s?.horas).toEqual({ [H * 1000]: [25.1, 18, 2.35, 0, 0, 978.6] });
    expect(serieDe([])).toBeNull();
  });
});
