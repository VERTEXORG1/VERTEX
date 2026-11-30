import type { CeroId } from './donutSimulation';
import { CERO_OPTIONS } from './donutSimulation';
import type { EquipoArbol } from './equipos.service';

// ═══════════════════════════════════════════════════════════════════
//  ⚠ DEMO — plant hierarchy of the equipment tree
// ═══════════════════════════════════════════════════════════════════
// Área → Sección → Grupo → Equipo → Componente. "Línea de esmaltado" is
// built from GET /api/equipos (the CEROS with readings, under the line of
// the box they are connected to today; "Sin línea" when they are in no
// outlet). The other areas are example branches defined here; change
// names or add branches in `definicion`. Demo mode (Cloudflare, no backend)
// keeps the fixed list CERO-010…013 in Línea 1. Only the CERO equipment
// has data (`cero`), and only their Motor has sensors (`sensores`).
// ═══════════════════════════════════════════════════════════════════

export type NivelArbol = 'area' | 'seccion' | 'grupo' | 'equipo' | 'componente';

export interface NodoArbol {
  /** Unique in the whole tree: the parent's id plus the name, e.g. "semielaborados/pasta" */
  id: string;
  nombre: string;
  nivel: NivelArbol;
  /** Equipment with data in the backend: its dbo.EquiposCero.codigo */
  cero?: CeroId;
  /** Component with sensors: shows its equipment's dashboard */
  sensores?: boolean;
  hijos?: NodoArbol[];
}

type Definicion = Omit<NodoArbol, 'id' | 'hijos'> & { hijos?: Definicion[] };

const area = (nombre: string, hijos: Definicion[]): Definicion => ({ nombre, nivel: 'area', hijos });
const seccion = (nombre: string, hijos: Definicion[]): Definicion => ({ nombre, nivel: 'seccion', hijos });
const grupo = (nombre: string, hijos: Definicion[]): Definicion => ({ nombre, nivel: 'grupo', hijos });
const equipo = (nombre: string, hijos: Definicion[], cero?: CeroId): Definicion => ({ nombre, nivel: 'equipo', hijos, cero });
const componente = (nombre: string, sensores?: boolean): Definicion => ({ nombre, nivel: 'componente', sensores });

/** Equipment with data: the CEROs, whose Motor has sensors */
const ceroEquipo = (codigo: CeroId, extra: Definicion[] = []) =>
  equipo(codigo, [componente('Motor', true), ...extra], codigo);

/** CERO-010 keeps its example components */
const COMPONENTES_EXTRA: Record<string, Definicion[]> = {
  'CERO-010': [componente('Poleas'), componente('Correas')],
};

const grupoCeros = (codigos: string[]) =>
  grupo('CEROS', codigos.map((c) => ceroEquipo(c, COMPONENTES_EXTRA[c])));

/**
 * Sections of "Línea de esmaltado": Línea 1…6 with the CEROS connected to
 * each one (lines without CEROS are left out) and "Sin línea" at the end.
 * null: demo mode, the fixed CERO-010…013 in Línea 1.
 */
function seccionesEsmaltado(equipos: EquipoArbol[] | null): Definicion[] {
  if (!equipos) return [seccion('Línea 1', [grupoCeros([...CERO_OPTIONS])])];
  const porLinea = new Map<number | null, string[]>();
  for (const e of [...equipos].sort((a, b) => a.codigo.localeCompare(b.codigo))) {
    const linea = e.linea ?? null;
    porLinea.set(linea, [...(porLinea.get(linea) ?? []), e.codigo]);
  }
  const lineas = [...porLinea.keys()].filter((l): l is number => l !== null).sort((a, b) => a - b);
  const secciones = lineas.map((l) => seccion(`Línea ${l}`, [grupoCeros(porLinea.get(l) ?? [])]));
  const sinLinea = porLinea.get(null);
  if (sinLinea) secciones.push(seccion('Sin línea', [grupoCeros(sinLinea)]));
  return secciones;
}

/** The five areas, in this order */
const definicion = (equipos: EquipoArbol[] | null): Definicion[] => [
  area('Semielaborados', [
    seccion('Pasta', [
      grupo('Molinos', [
        equipo('Molino 1', [componente('Motor'), componente('Poleas'), componente('Correas')]),
        equipo('Molino 2', [componente('Motor')]),
      ]),
      grupo('Agitadores', [equipo('Agitador 1', [componente('Motor')])]),
    ]),
    seccion('Esmalte', [grupo('Molinos de esmalte', [equipo('Molino E1', [componente('Motor')])])]),
  ]),
  // Example branch with generic names: rename freely
  area('Prensas', [seccion('Prensado', [grupo('Prensas hidráulicas', [equipo('Prensa 1', [componente('Motor')])])])]),
  area('Línea de esmaltado', seccionesEsmaltado(equipos)),
  // Example branches with generic names: rename freely
  area('Hornos de cocción', [seccion('Cocción', [grupo('Hornos de rodillos', [equipo('Horno 1', [componente('Motor')])])])]),
  area('Selección y empaque', [
    seccion('Clasificación', [grupo('Líneas de selección', [equipo('Clasificadora 1', [componente('Motor')])])]),
  ]),
];

/** "Línea de esmaltado" → "linea-de-esmaltado" */
const slug = (nombre: string) =>
  nombre
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');

function construir(definiciones: Definicion[], padre: string): NodoArbol[] {
  return definiciones.map(({ hijos, ...d }) => {
    const id = padre ? `${padre}/${slug(d.nombre)}` : slug(d.nombre);
    return { ...d, id, hijos: hijos?.length ? construir(hijos, id) : undefined };
  });
}

/**
 * The tree with its ids, from the CEROS of GET /api/equipos. Ids depend only
 * on the names, so a saved route stays valid while its CERO keeps its line.
 */
export function construirJerarquia(equipos: EquipoArbol[] | null): NodoArbol[] {
  return construir(definicion(equipos), '');
}

/** Demo mode (no backend): the fixed CERO-010…013 */
export const JERARQUIA_DEMO: NodoArbol[] = construirJerarquia(null);

/**
 * Nodes of a route (ids from the root down). null when some id is not a
 * child of the previous node, e.g. a saved route whose branch no longer exists.
 */
export function resolverRuta(ruta: string[], arbol: NodoArbol[] = JERARQUIA_DEMO): NodoArbol[] | null {
  const nodos: NodoArbol[] = [];
  let opciones = arbol;
  for (const id of ruta) {
    const n = opciones.find((o) => o.id === id);
    if (!n) return null;
    nodos.push(n);
    opciones = n.hijos ?? [];
  }
  return nodos;
}

/** Route as text: "Semielaborados › Pasta › Molinos" ('' without a route) */
export function textoRuta(ruta: string[], arbol: NodoArbol[] = JERARQUIA_DEMO) {
  return (resolverRuta(ruta, arbol) ?? []).map((n) => n.nombre).join(' › ');
}
