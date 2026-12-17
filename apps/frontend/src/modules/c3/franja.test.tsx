import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

/** Las cinco pestañas con subpestañas (Bandeja, Equipos, Producción, Mantenimiento, Energía) usan el mismo grupo `frSubs`,
 *  la misma clase de botón `frSub` y la misma fila `frFila` de la franja. */
const FUENTES: Array<[string, string, string]> = [
  ['Bandeja', 'BandejaC3.tsx', 'frFila'],
  ['Equipos', 'equipos/equiposSvg.ts', 'frSubs'],
  ['Equipos (fila)', 'EquiposC3.tsx', 'eqFranja frFila'],
  ['Producción', 'ProduccionC3.tsx', 'frFila'],
  ['Mantenimiento', 'MantenimientoC3.tsx', 'frFila'],
  ['Energía', 'EnergiaC3.tsx', 'frFila'],
];

describe('franja común: subpestañas iguales', () => {
  for (const [nombre, ruta, extra] of FUENTES) {
    it(`${nombre} usa frSubs/frSub`, () => {
      const src = readFileSync(new URL(ruta, import.meta.url), 'utf8');
      if (!ruta.startsWith('EquiposC3')) {
        expect(src).toMatch(/class(Name)?="frSubs/);
        expect(src).toMatch(/frSub[ `'"$]/);
      }
      expect(src).toContain(extra);
      expect(src).not.toMatch(/\bsubc\b/);
    });
  }
});
