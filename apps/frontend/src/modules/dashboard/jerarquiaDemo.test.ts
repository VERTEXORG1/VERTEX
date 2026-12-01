import { describe, expect, it } from 'vitest';
import { codigoDeNumero, construirJerarquia, JERARQUIA_DEMO, numeroDeCodigo, resolverRuta, RUTA_BUSCADOR, textoRuta } from './jerarquiaDemo';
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
/** Línea → CEROS of each section of "Línea de esmaltado" (the "CEROS" search row aside) */
const lineas = (arbol: NodoArbol[]) =>
  Object.fromEntries(
    (esmaltado(arbol)?.hijos ?? []).filter((s) => s.nivel === 'seccion').map((s) => [s.nombre, (s.hijos ?? []).map((e) => e.cero)]),
  );

describe('árbol de equipos', () => {
  it('arma Línea 1…6 con los CEROS de GET /api/equipos y "Disponibles" al final', () => {
    const arbol = construirJerarquia([cero('CERO-021', 4), cero('CERO-011', 1), cero('CERO-030', null), cero('CERO-010', 1), cero('CERO-031', null)]);
    expect(lineas(arbol)).toEqual({
      'Línea 1': ['CERO-010', 'CERO-011'],
      'Línea 4': ['CERO-021'],
      'Disponibles': ['CERO-030', 'CERO-031'],
    });
    expect(Object.keys(lineas(arbol))).toEqual(['Línea 1', 'Línea 4', 'Disponibles']);
  });

  it('conserva las demás ramas de ejemplo y las ids de siempre', () => {
    const arbol = construirJerarquia([cero('CERO-010', 1)]);
    expect(arbol.map((a) => a.nombre)).toEqual(JERARQUIA_DEMO.map((a) => a.nombre));
    const ruta = ['linea-de-esmaltado', 'linea-de-esmaltado/linea-1', 'linea-de-esmaltado/linea-1/cero-010'];
    expect(resolverRuta(ruta, arbol)?.at(-1)?.cero).toBe('CERO-010');
    expect(textoRuta(ruta, arbol)).toBe('Línea de esmaltado › Línea 1 › CERO-010');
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

  it('"Línea de esmaltado" empieza por la fila "CEROS" del buscador, en todos los árboles', () => {
    for (const arbol of [construirJerarquia([cero('CERO-010', 1)]), construirJerarquia([]), JERARQUIA_DEMO]) {
      expect(esmaltado(arbol)?.hijos?.[0]).toMatchObject({ nombre: 'Buscar', nivel: 'buscador' });
      expect(resolverRuta(RUTA_BUSCADOR, arbol)?.at(-1)?.nivel).toBe('buscador');
    }
  });

  it('el número escrito en el buscador da el código del CERO', () => {
    expect(codigoDeNumero('18')).toBe('CERO-018');
    expect(codigoDeNumero('018')).toBe('CERO-018');
    expect(codigoDeNumero('6')).toBe('CERO-006');
    expect(codigoDeNumero('125')).toBe('CERO-125');
    expect(codigoDeNumero('')).toBeNull();
    expect(codigoDeNumero('0')).toBeNull();
    expect(codigoDeNumero('1a')).toBeNull();
    expect(numeroDeCodigo('CERO-018')).toBe('18');
  });

  it('el modo demo sigue con CERO-010…013 en Línea 1', () => {
    expect(lineas(JERARQUIA_DEMO)).toEqual({ 'Línea 1': ['CERO-010', 'CERO-011', 'CERO-012', 'CERO-013'] });
  });
});
