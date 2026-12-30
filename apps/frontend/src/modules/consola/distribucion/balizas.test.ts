import { describe, expect, it } from 'vitest';
import type { Caja, LineaPlanta, Punto } from '../planta.types';
import { balizasDe, nodoCompleto, totalBalizas } from './balizas';

const inv = { serie: 'S', modelo: 'GA500', perfil: null, desde: '2026-12-01' };
const sonda = { rom: 'R', alias: null };
const punto = (n: number, conInversor: boolean, conSonda: boolean): Punto => ({ punto: n, conectada: true, inversor: conInversor ? inv : null, cero: conSonda ? `CERO-0${n}` : null, sonda: conSonda ? sonda : null });
const caja = (codigo: string, puntos: Punto[], extra: Partial<Caja> = {}): Caja =>
  ({ linea: 2, posicion: 1, caja: codigo, estado: 'ACTIVA', activa: true, ubicacion: null, observaciones: null, nodo: { mac: 'M', nombre: 'N', desde: '', firmware_version: null, intervalo_envio_min: 5 }, puntos_activos: puntos.length, puntos, ...extra }) as Caja;

describe('balizas (inversor asignado y sin sonda)', () => {
  const lineas: LineaPlanta[] = [
    {
      linea: 2,
      cajas: [
        caja('L2-C01', [punto(1, true, true), punto(2, true, true)]),
        caja('L2-C02', [punto(1, true, false), punto(2, true, true)]),
        caja('L2-C03', [punto(2, true, false), punto(1, true, false)]),
        caja('L2-C04', [punto(1, false, false)]),
        caja('L2-C05', [punto(1, true, false)], { nodo: null }),
        caja('L2-C06', [punto(1, true, false)], { activa: false }),
      ],
    } as LineaPlanta,
  ];

  it('solo los puntos con inversor y sin sonda, en cajas activas con nodo', () => {
    const b = balizasDe(lineas);
    expect(b.map((x) => [x.caja.caja, x.puntos])).toEqual([
      ['L2-C02', [1]],
      ['L2-C03', [1, 2]],
    ]);
    expect(totalBalizas(b)).toBe(3);
  });

  it('nodo completo cuando todos sus puntos tienen la baliza', () => {
    const [una, dos] = balizasDe(lineas);
    expect(nodoCompleto(una)).toBe(false);
    expect(nodoCompleto(dos)).toBe(true);
  });
});
