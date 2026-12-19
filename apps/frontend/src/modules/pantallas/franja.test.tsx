import { describe, expect, it } from 'vitest';

/** Fuentes como texto (Vite, sin node:fs, para que tsc -b no pida los tipos de Node) */
const TEXTOS = import.meta.glob(['./*.tsx', './equipos/*.ts'], { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

/** Las cinco pestañas con subpestañas (Bandeja, Equipos, Producción, Mantenimiento, Energía) usan el mismo grupo `frSubs`,
 *  la misma clase de botón `frSub` y la misma fila `frFila` de la franja. */
const FUENTES: Array<[string, string, string]> = [
  ['Bandeja', 'PantallaBandeja.tsx', 'frFila'],
  ['Equipos', 'equipos/equiposSvg.ts', 'frSubs'],
  ['Equipos (fila)', 'PantallaEquipos.tsx', 'eqFranja frFila'],
  ['Producción', 'PantallaProduccion.tsx', 'frFila'],
  ['Mantenimiento', 'PantallaMantenimiento.tsx', 'frFila'],
  ['Energía', 'PantallaEnergia.tsx', 'frFila'],
];

describe('franja común: subpestañas iguales', () => {
  for (const [nombre, ruta, extra] of FUENTES) {
    it(`${nombre} usa frSubs/frSub`, () => {
      const src = TEXTOS[`./${ruta}`] ?? '';
      expect(src, `no se leyó ${ruta}`).not.toBe('');
      if (!ruta.startsWith('PantallaEquipos')) {
        expect(src).toMatch(/class(Name)?="frSubs/);
        expect(src).toMatch(/frSub[ `'"$]/);
      }
      expect(src).toContain(extra);
      expect(src).not.toMatch(/\bsubc\b/);
    });
  }
});
