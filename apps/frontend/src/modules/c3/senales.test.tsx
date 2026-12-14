import { afterEach, describe, expect, it } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import type { ArbolData, CeroArbol, LineaArbol } from '../../contracts/arbol';
import { Senales } from './Senales';
import { SeleccionProvider } from './seleccion';
import type { Seleccion } from './seleccion';

afterEach(cleanup);

const HASTA = '2026-12-09T15:00:00Z';
const cero = (n: number, caja: string, min = 1): CeroArbol => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: null, estado: 'EN_MARCHA', lote: null, rssi: -60, rssi_ts: new Date(Date.parse(HASTA) - min * 60000).toISOString(),
});
const linea = (numero: number, ceros: CeroArbol[], o: Partial<LineaArbol> = {}): LineaArbol => ({ numero, nombre: `Línea ${numero}`, ceros, tramos: [], ...o });
const arbol = (lineas: LineaArbol[], o: Partial<ArbolData> = {}): ArbolData => ({ actualizado: HASTA, datosHasta: HASTA, lineas, fuera: [], ...o });
const montar = (a: ArbolData, sel?: Partial<Seleccion>, ahora = Date.parse(HASTA)) =>
  render(<SeleccionProvider inicial={{ linea: null, banco: null, cero: null, tramo: null, ...sel }}><Senales arbol={a} ahora={ahora} /></SeleccionProvider>);
const fila = (n: string) => screen.getByText(n).parentElement!;

describe('Señales del árbol', () => {
  it('planta: Energía neutra «4/6 líneas», nombres sin clase roja, solo el número en rojo si hay fallas', () => {
    const ls = [1, 2, 3, 4, 5, 6].map((n) => linea(n, [cero(n, `L${n}-C01`, n === 3 ? 60 : 1), cero(n + 10, `L${n}-C02`)], n > 4 ? { apagada: true } : {}));
    montar(arbol(ls));
    expect(fila('Energía').querySelector('b')!.textContent).toBe('4/6 líneas');
    expect(fila('ESP32').querySelector('b')!.textContent).toBe('1 con falla');
    expect(fila('Wi-Fi').querySelector('b')!.textContent).toBe('1 sin señal');
    // el nombre y el ícono no llevan clase de alarma; la clase roja solo cuelga de la fila para colorear el número (b)
    ['Energía', 'ESP32', 'Wi-Fi', 'CERO en marcha'].forEach((n) => expect(screen.getByText(n).className).toBe(''));
    expect(fila('Energía').className).not.toContain('mal');
    expect(fila('ESP32').className).toContain('mal');
  });

  it('línea apagada: «apagada» neutro en las tres y sin falla; un banco: textos neutros', () => {
    montar(arbol([linea(2, [cero(2, 'L2-C01', 600)], { apagada: true, nodos: 10, nodosConSenal: 0 })]), { linea: 2 });
    ['Energía', 'ESP32', 'Wi-Fi'].forEach((n) => { expect(fila(n).querySelector('b')!.textContent).toBe('apagada'); expect(fila(n).className).not.toContain('mal'); });
    cleanup();
    montar(arbol([], { fuera: [{ clave: 'BANCO_1', nombre: 'Banco 1', ceros: [] }] }), { banco: 'BANCO_1' });
    expect(['Energía', 'ESP32', 'Wi-Fi'].map((n) => fila(n).querySelector('b')!.textContent)).toEqual(['sin energía', 'sin nodo', 'sin comunicación']);
    expect(document.querySelector('[class*="mal"]')).toBeNull();
  });

  it('la señal se mide contra datosHasta, no contra el navegador; datos viejos muestran «datos hasta»', () => {
    const ahora = Date.parse(HASTA) + 3 * 3600_000;
    montar(arbol([linea(1, [cero(1, 'L1-C01')])]), null as never, ahora);
    expect(fila('ESP32').querySelector('b')!.textContent).toBe('1/1 nodos');
    expect(screen.getByTestId('datos-hasta').textContent).toContain('datos hasta 09/12 10:00');
  });

  it('energía en rojo solo si una línea encendida tiene 0 nodos con señal', () => {
    montar(arbol([linea(1, [], { nodos: 10, nodosConSenal: 0 }), linea(2, [], { nodos: 10, nodosConSenal: 10 })]));
    expect(fila('Energía').querySelector('b')!.textContent).toBe('1 sin energía');
    expect(fila('ESP32').querySelector('b')!.textContent).toBe('10 con falla');
  });
});

describe('fetchArbol', () => {
  it('conserva datosHasta de la respuesta', async () => {
    const { fetchArbol } = await import('./arbol.service');
    const original = globalThis.fetch;
    globalThis.fetch = (async () => new Response(JSON.stringify({ lineas: [], fuera: [], datosHasta: HASTA }), { status: 200 })) as typeof fetch;
    try {
      expect((await fetchArbol()).datosHasta).toBe(HASTA);
    } finally {
      globalThis.fetch = original;
    }
  });
});
