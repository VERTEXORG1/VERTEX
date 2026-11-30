import { describe, expect, it } from 'vitest';
import { construirJerarquia, JERARQUIA_DEMO, resolverRuta, textoRuta } from './jerarquiaDemo';
import type { NodoArbol } from './jerarquiaDemo';
import type { EquipoArbol } from './equipos.service';

const cero = (codigo: string, linea: number | null): EquipoArbol => ({
  codigo,
  nombre: codigo,
  linea,
  caja: linea ? `L${linea}-C01` : null,
  toma: linea ? 1 : null,
});

const esmaltado = (arbol: NodoArbol[]) => arbol.find((a) => a.nombre === 'Línea de esmaltado');
/** Línea → CEROS of each section of "Línea de esmaltado" */
const lineas = (arbol: NodoArbol[]) =>
  Object.fromEntries(
    (esmaltado(arbol)?.hijos ?? []).map((s) => [s.nombre, (s.hijos?.[0]?.hijos ?? []).map((e) => e.cero)]),
  );

describe('árbol de equipos', () => {
  it('arma Línea 1…6 con los CEROS de GET /api/equipos y "Sin línea" al final', () => {
    const arbol = construirJerarquia([cero('CERO-021', 4), cero('CERO-011', 1), cero('CERO-030', null), cero('CERO-010', 1)]);
    expect(lineas(arbol)).toEqual({
      'Línea 1': ['CERO-010', 'CERO-011'],
      'Línea 4': ['CERO-021'],
      'Sin línea': ['CERO-030'],
    });
    expect(Object.keys(lineas(arbol))).toEqual(['Línea 1', 'Línea 4', 'Sin línea']);
  });

  it('conserva las demás ramas de ejemplo y las ids de siempre', () => {
    const arbol = construirJerarquia([cero('CERO-010', 1)]);
    expect(arbol.map((a) => a.nombre)).toEqual(JERARQUIA_DEMO.map((a) => a.nombre));
    const ruta = ['linea-de-esmaltado', 'linea-de-esmaltado/linea-1', 'linea-de-esmaltado/linea-1/ceros', 'linea-de-esmaltado/linea-1/ceros/cero-010'];
    expect(resolverRuta(ruta, arbol)?.at(-1)?.cero).toBe('CERO-010');
    expect(textoRuta(ruta, arbol)).toBe('Línea de esmaltado › Línea 1 › CEROS › CERO-010');
    // CERO-010 keeps its example components; its Motor has sensors
    const c010 = resolverRuta(ruta, arbol)?.at(-1);
    expect(c010?.hijos?.map((h) => [h.nombre, !!h.sensores])).toEqual([
      ['Motor', true],
      ['Poleas', false],
      ['Correas', false],
    ]);
  });

  it('un CERO que cambió de línea deja de estar en la ruta guardada', () => {
    const arbol = construirJerarquia([cero('CERO-010', 2)]);
    expect(resolverRuta(['linea-de-esmaltado', 'linea-de-esmaltado/linea-1'], arbol)).toBeNull();
    expect(lineas(arbol)).toEqual({ 'Línea 2': ['CERO-010'] });
  });

  it('el modo demo sigue con CERO-010…013 en Línea 1', () => {
    expect(lineas(JERARQUIA_DEMO)).toEqual({ 'Línea 1': ['CERO-010', 'CERO-011', 'CERO-012', 'CERO-013'] });
  });
});
