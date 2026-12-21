import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { ClaveBanco } from '../../contracts/arbol';
import type { Momento, PeriodoUtc } from '../../contracts/momento';
import type { NodoRed } from '../../contracts/red';
import { useBackend } from '../dashboard/useBackend';
import { DESDE_INICIAL, HASTA_INICIAL, finExclusivoUtc, inicioDiaUtc } from './dash.service';
import { fetchMomento, fetchPeriodoCero } from './momento.service';

/** Selección global del árbol: la leen todas las pestañas. Nada se guarda entre sesiones. */
export interface Seleccion {
  linea: number | null;
  banco: ClaveBanco | null;
  cero: string | null;
  tramo: number | null;
}

/** Tipo de equipo: se elige, con su número, en la pestaña Dashboard (nunca en el árbol). Admite más tipos cuando la línea los tenga */
export type TipoEquipo = 'CEROS' | 'TRAMOS';
export const NOMBRE_EQUIPO: Record<TipoEquipo, string> = { CEROS: 'CERO', TRAMOS: 'Tramo' };

/** Días de Colombia (AAAA-MM-DD), ambos incluidos */
export interface RangoDias {
  desde: string;
  hasta: string;
}

/** Un periodo de hasta 62 días es común a todas las pestañas; uno más largo («periodo largo») solo vale en Dashboard, Bandeja y Mantenimiento */
export const MAX_DIAS_COMUN = 62;
/** Tope de un periodo largo (Dashboard, Bandeja y Mantenimiento) */
export const MAX_DIAS_LARGO = 365;
/** Pestañas que admiten (y comparten) un periodo largo; las demás quedan deshabilitadas mientras haya uno */
export const PESTANAS_PERIODO_LARGO: readonly string[] = ['dash', 'bandeja', 'mant'];
/** Días del rango, ambos incluidos */
export function diasDeRango(r: RangoDias): number {
  return Math.round((Date.parse(`${r.hasta}T00:00:00Z`) - Date.parse(`${r.desde}T00:00:00Z`)) / 86_400_000) + 1;
}
/** ¿El rango pasa de 62 días? */
export const esPeriodoLargo = (r: RangoDias): boolean => diasDeRango(r) > MAX_DIAS_COMUN;

export const SIN_SELECCION: Seleccion = { linea: null, banco: null, cero: null, tramo: null };

/** Equipo elegido con su tipo y el CERO digitado: lo que se guarda en la selección compartida (Dashboard) o en la local de una pestaña */
interface SelEquipo {
  s: Seleccion;
  equipo: TipoEquipo;
  fijado: string | null;
}
type Ubicacion = { linea?: number | null; banco?: ClaveBanco | null };

interface SeleccionCtx {
  /** Selección efectiva que leen las pestañas: la local de la pestaña si la hay, si no la compartida (árbol + equipo del Dashboard) */
  seleccion: Seleccion;
  /** Solo lo que eligió el árbol: línea o banco (sin equipo) */
  seleccionArbol: Seleccion;
  /** Lo que valen para todas las pestañas: línea del árbol y equipo elegido en Dashboard */
  seleccionCompartida: Seleccion;
  /** ¿La pestaña abierta tiene una selección propia (distinta de la compartida)? */
  hayLocal: boolean;
  /** Solo el árbol: va a una línea, banco o «Todas las líneas»; borra toda selección local y el equipo del Dashboard */
  irAArbol: (destino: { linea?: number | null; banco?: ClaveBanco | null }) => void;
  /** PantallasPage avisa el cambio de pestaña: borra fecha y selección locales (con `conservar` deja la selección recién puesta por un salto) */
  cambiarPestana: (esDash: boolean, conservar?: boolean) => void;
  /** Fechas iniciales (último mes con datos) */
  rangoInicial: RangoDias;
  /** Fechas efectivas que leen las pestañas: la local de la pestaña si la hay, si no la del árbol */
  rango: RangoDias;
  /** Fechas del árbol (el «padre»): valen para todas las pestañas */
  rangoArbol: RangoDias;
  /** Cambia las fechas del árbol y borra la local */
  setRango: (desde: string, hasta: string) => void;
  /** Fechas elegidas dentro de una pestaña: temporales; null si no hay (o si igualan a las del árbol) */
  rangoLocal: RangoDias | null;
  setRangoLocal: (desde: string, hasta: string) => void;
  quitarRangoLocal: () => void;
  /** ¿Hay un periodo largo (más de 62 días) activo? Solo lo comparten Dashboard, Bandeja y Mantenimiento; `rango` ya lo trae */
  periodoLargo: boolean;
  /** ¿Ya eligió el árbol línea, banco o «Todas las líneas»? */
  lineaElegida: boolean;
  /** Tipo de equipo que muestra el Dashboard */
  equipo: TipoEquipo;
  /** Cambia el tipo de equipo y borra el número */
  elegirEquipo: (t: TipoEquipo) => void;
  /** Va a una línea, un banco o a «Todas las líneas»; borra el CERO y el tramo, y conserva el tipo de equipo solo entre líneas */
  irA: (destino: { linea?: number | null; banco?: ClaveBanco | null }) => void;
  /** CERO elegido (null: todos); `ubicacion` lo sitúa en su línea o banco. `modo`: 'fijar' (digitado: la selección automática no lo toca) o 'conservar' (mantiene el fijado actual); sin modo borra el fijado */
  elegirCero: (codigo: string | null, ubicacion?: { linea?: number | null; banco?: ClaveBanco | null }, modo?: 'fijar' | 'conservar') => void;
  /** CERO elegido digitando su número: se mantiene en cualquier período y pestaña hasta que se elija otra cosa */
  ceroFijado: string | null;
  /** Tramo elegido; con `linea` pasa a esa línea (y al tipo TRAMOS) en una sola actualización */
  elegirTramo: (numero: number | null, linea?: number) => void;
  /** Borra todo: línea o banco, equipo y fechas (vuelven a las iniciales) */
  limpiar: () => void;
  /** ¿El árbol está en las fechas iniciales (último mes con datos)? */
  enFechaInicial: boolean;
  /** `rango` en UTC; lo fija PantallasPage; null = «ahora» */
  periodo: PeriodoUtc | null;
  setPeriodo: (p: PeriodoUtc | null) => void;
  /** GET /api/periodo/momento de la línea elegida en ese período (un solo pedido por cambio de línea o período); null: sin línea o sin respuesta */
  momento: Momento | null;
  /** Pestaña Red: nodo resaltado (nodoNum) y nodos que ella publica (null = la pestaña Red no está abierta); los lee el panel «Atención» del árbol */
  redSel: number | null;
  setRedSel: (n: number | null) => void;
  redNodos: NodoRed[] | null;
  setRedNodos: (n: NodoRed[] | null) => void;
  /** Caja del tramo elegido (la publica el árbol; la usa la pestaña Red para resaltar su nodo) */
  cajaTramo: string | null;
  setCajaTramo: (c: string | null) => void;
}

const Ctx = createContext<SeleccionCtx | null>(null);

const RANGO_RESPALDO: RangoDias = { desde: DESDE_INICIAL, hasta: HASTA_INICIAL };

export function SeleccionProvider({ children, inicial = SIN_SELECCION, rangoInicial = RANGO_RESPALDO }: { children: ReactNode; inicial?: Seleccion; rangoInicial?: RangoDias }) {
  // Compartida (árbol + equipo del Dashboard) y local (de la pestaña abierta; null si no hay)
  const [{ comp, loc }, setE] = useState<{ comp: SelEquipo; loc: SelEquipo | null }>({
    comp: { s: inicial, equipo: inicial.tramo && !inicial.cero ? 'TRAMOS' : 'CEROS', fijado: null },
    loc: null,
  });
  const [arbolSel, setArbolSel] = useState({ linea: inicial.linea, banco: inicial.banco });
  const seleccionArbol = useMemo<Seleccion>(() => ({ ...arbolSel, cero: null, tramo: null }), [arbolSel]);
  const ef = loc ?? comp;
  const seleccion = ef.s;
  const equipo = ef.equipo;
  const ceroFijado = ef.fijado;
  const seleccionCompartida = comp.s;
  const enDash = useRef(true); // en Dashboard se escribe en la compartida; en las demás pestañas, en la local
  const escribir = useCallback((f: (p: SelEquipo) => SelEquipo) => {
    // 20/12 (usuario): el equipo (CERO o tramo) elegido en cualquier pestaña vale en todas, igual que la línea: siempre se escribe en la compartida
    setE(({ comp: c, loc: l }) => ({ comp: f(l ?? c), loc: null }));
  }, []);
  // Sin fecha elegida en el árbol (null) valen las iniciales, que PantallasPage conoce al llegar la última lectura
  const [elegido, setRangoE] = useState<RangoDias | null>(null);
  const rangoArbol = elegido ?? rangoInicial;
  const enFechaInicial = rangoArbol.desde === rangoInicial.desde && rangoArbol.hasta === rangoInicial.hasta;
  const [local, setLocalE] = useState<RangoDias | null>(null);
  // Una fecha local igual a la del árbol no cuenta como local
  const rangoLocal = local && !(local.desde === rangoArbol.desde && local.hasta === rangoArbol.hasta) ? local : null;
  // Periodo largo (> 62 días): propio de Dashboard, Bandeja y Mantenimiento; no pasa a la fecha común de las demás pestañas
  const [largo, setLargoE] = useState<RangoDias | null>(null);
  const rango = largo ?? rangoLocal ?? rangoArbol;
  const [todas, setTodas] = useState(false);
  const lineaElegida = todas || !!arbolSel.linea || !!arbolSel.banco;
  const setRango = useCallback((desde: string, hasta: string) => {
    setRangoE((a) => (a?.desde === desde && a.hasta === hasta ? a : { desde, hasta }));
    setLocalE(null); // si cambia la fecha del árbol, manda el árbol
    setLargoE(null);
  }, []);
  // Cada cambio de fecha local hace que el CERO elegido se busque en esas fechas (una sola vez por cambio)
  const [cambio, setCambio] = useState(0);
  const [atendido, setAtendido] = useState(0);
  const [conArbol, setConArbol] = useState(false); // la consulta usa las fechas del árbol (se quitó la fecha local con un CERO compartido)
  const setRangoLocal = useCallback((desde: string, hasta: string) => {
    if (esPeriodoLargo({ desde, hasta })) {
      setLargoE((a) => (a && a.desde === desde && a.hasta === hasta ? a : { desde, hasta }));
      setLocalE(null);
      return;
    }
    setLargoE(null); // un periodo corto vuelve a ser común a todas las pestañas
    setLocalE((a) => (a && a.desde === desde && a.hasta === hasta ? a : { desde, hasta }));
    setCambio((n) => n + 1);
    setConArbol(false);
  }, []);
  const quitarRangoLocal = useCallback(() => {
    setLocalE(null);
  }, []);
  const [periodo, setPeriodoE] = useState<PeriodoUtc | null>(null);
  const setPeriodo = useCallback((p: PeriodoUtc | null) => setPeriodoE((a) => (a?.desde === p?.desde && a?.hasta === p?.hasta ? a : p)), []);
  const [redSel, setRedSel] = useState<number | null>(null);
  const [redNodos, setRedNodos] = useState<NodoRed[] | null>(null);
  const [cajaTramo, setCajaTramo] = useState<string | null>(null);
  const lineaMom = seleccion.linea;
  const est = useBackend(lineaMom ? `mom|${lineaMom}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchMomento(lineaMom!, periodo, s));
  const momento = est.status === 'data' ? est.data : null;

  const aIrA = (p: SelEquipo, d: Ubicacion): SelEquipo => ({ s: { linea: d.linea ?? null, banco: d.banco ?? null, cero: null, tramo: null }, fijado: null, equipo: d.linea ? p.equipo : 'CEROS' }); // solo las líneas tienen tramos
  const aCero = (p: SelEquipo, codigo: string | null, u?: Ubicacion, modo?: 'fijar' | 'conservar'): SelEquipo => ({
    s: {
      linea: u ? (u.linea ?? null) : p.s.linea,
      banco: u ? (u.banco ?? null) : p.s.banco,
      cero: codigo,
      // El tramo se conserva solo dentro de la misma línea
      tramo: !u || (u.linea ?? null) === p.s.linea ? p.s.tramo : null,
    },
    equipo: codigo ? 'CEROS' : p.equipo,
    fijado: modo === 'conservar' ? p.fijado : modo === 'fijar' ? codigo : null,
  });
  const irAArbol = useCallback((d: Ubicacion) => {
    setArbolSel({ linea: d.linea ?? null, banco: d.banco ?? null });
    setTodas(!d.linea && !d.banco);
    setE(({ comp: c }) => ({ comp: aIrA(c, d), loc: null }));
  }, []);
  // 20/12 (usuario): la línea es una sola para toda la app: elegirla en cualquier pestaña la cambia en todas y en el árbol
  const irA = irAArbol;
  const elegirEquipo = useCallback((t: TipoEquipo) => escribir((p) => ({ s: { ...p.s, cero: null, tramo: null }, fijado: null, equipo: t })), [escribir]);
  const elegirCero = useCallback((codigo: string | null, u?: Ubicacion, modo?: 'fijar' | 'conservar') => escribir((p) => aCero(p, codigo, u, modo)), [escribir]);
  const elegirTramo = useCallback(
    (numero: number | null, linea?: number) =>
      escribir((p) => ({
        s: linea ? { linea, banco: null, cero: null, tramo: numero } : { ...p.s, tramo: numero },
        equipo: numero ? 'TRAMOS' : p.equipo,
        fijado: numero ? null : p.fijado,
      })),
    [escribir],
  );
  const limpiar = useCallback(() => {
    setE({ comp: { s: SIN_SELECCION, equipo: 'CEROS', fijado: null }, loc: null });
    setArbolSel({ linea: null, banco: null });
    setTodas(false);
    setRangoE(null);
    setLocalE(null);
    setLargoE(null);
  }, []);
  // Cambio de pestaña: borra la fecha local y la selección local en el mismo paso; con un CERO compartido, lo reubica con las fechas del árbol
  const ultimo = useRef({ rangoLocal, cero: comp.s.cero, tipo: comp.equipo });
  ultimo.current = { rangoLocal, cero: comp.s.cero, tipo: comp.equipo };
  const cambiarPestana = useCallback((esDash: boolean, conservar = false) => {
    enDash.current = esDash;
    const u = ultimo.current;
    if (!conservar && !esDash && u.rangoLocal && u.cero && u.tipo === 'CEROS') {
      setConArbol(true);
      setCambio((n) => n + 1);
    }
    // 19/12: la fecha elegida en una pestaña vale para todas: al cambiar de pestaña pasa a ser la fecha común
    if (u.rangoLocal) { const r = u.rangoLocal; setRangoE((a) => (a?.desde === r.desde && a.hasta === r.hasta ? a : r)); }
    setLocalE(null);
    if (!conservar) setE(({ comp: c }) => ({ comp: c, loc: null }));
  }, []);

  // Al cambiar la fecha local con un CERO elegido: el CERO se queda y la pestaña pasa a la línea (o banco) donde trabajó en esas fechas.
  // Al quitarse (conArbol) se corrige la compartida, para que la línea valga en todas las pestañas
  const quien = conArbol ? comp : ef;
  const consulta = cambio !== atendido && (rangoLocal || conArbol) && quien.equipo === 'CEROS' && quien.s.cero ? { cero: quien.s.cero, desde: inicioDiaUtc(rango.desde), hasta: finExclusivoUtc(rango.hasta) } : null;
  const estCero = useBackend(consulta ? `cero|${cambio}|${consulta.cero}|${consulta.desde}|${consulta.hasta}` : null, (sg) => fetchPeriodoCero(consulta!.cero, { desde: consulta!.desde, hasta: consulta!.hasta }, sg));
  const { cero: ceroSel, linea: lineaSel, banco: bancoSel } = quien.s;
  useEffect(() => {
    if (cambio === atendido) return;
    const fin = () => {
      setAtendido(cambio);
      setConArbol(false);
    };
    if (!consulta) return fin(); // nada que ubicar (sin CERO, o la fecha local ya no existe)
    if (estCero.status === 'error') return fin();
    if (estCero.status !== 'data') return;
    fin();
    const ep = estCero.data?.enPeriodo;
    const lin = ep ? ep.linea ?? ep.lugarLinea ?? null : null;
    const ban = ep && !lin ? ep.banco ?? null : null;
    if (!ceroSel || !(lin || ban) || (lin === lineaSel && (!!lin || ban === bancoSel))) return;
    const u = lin ? { linea: lin } : { banco: ban };
    setE(({ comp: c }) => ({ comp: aCero(c, ceroSel, u, 'conservar'), loc: null }));
  }, [cambio, atendido, consulta, estCero, conArbol, ceroSel, lineaSel, bancoSel]);

  const valor = useMemo(
    () => ({ rango, rangoArbol, setRango, rangoLocal, setRangoLocal, quitarRangoLocal, periodoLargo: !!largo, lineaElegida, equipo, elegirEquipo, seleccion, seleccionArbol, seleccionCompartida, hayLocal: !!loc, irAArbol, cambiarPestana, rangoInicial, irA, elegirCero, ceroFijado, elegirTramo, limpiar, enFechaInicial, periodo, setPeriodo, momento, redSel, setRedSel, redNodos, setRedNodos, cajaTramo, setCajaTramo }),
    [rango, rangoArbol, setRango, rangoLocal, setRangoLocal, quitarRangoLocal, largo, lineaElegida, equipo, elegirEquipo, seleccion, seleccionArbol, seleccionCompartida, loc, irAArbol, cambiarPestana, rangoInicial, irA, elegirCero, ceroFijado, elegirTramo, limpiar, enFechaInicial, periodo, setPeriodo, momento, redSel, redNodos, cajaTramo],
  );
  return <Ctx.Provider value={valor}>{children}</Ctx.Provider>;
}

export function useSeleccion(): SeleccionCtx {
  const v = useContext(Ctx);
  if (!v) throw new Error('useSeleccion fuera de SeleccionProvider');
  return v;
}

/** Mes completo de un día (AAAA-MM-DD); si es el mes de las fechas iniciales (último con datos), termina donde termina esa regla */
export function mesDeDia(dia: string, inicial: RangoDias): RangoDias {
  const [a, m] = dia.split('-').map(Number);
  const mes = dia.slice(0, 7);
  if (inicial.desde.slice(0, 7) === mes) return { desde: inicial.desde, hasta: inicial.hasta };
  const ultimo = new Date(Date.UTC(a, m, 0)).getUTCDate();
  return { desde: `${mes}-01`, hasta: `${mes}-${String(ultimo).padStart(2, '0')}` };
}

export const NOMBRE_BANCO: Record<ClaveBanco, string> = { BANCO_1: 'Banco 1', BANCO_2: 'Banco 2', DISPONIBLES: 'Disponibles' };

/** «Línea 1 › CERO-011 › Tramo 3» (vacío si no hay selección) */
export function textoSeleccion(s: Seleccion): string {
  const p: string[] = [];
  if (s.linea) p.push(`Línea ${s.linea}`);
  if (s.banco) p.push(NOMBRE_BANCO[s.banco]);
  if (s.cero) p.push(s.cero);
  if (s.tramo && s.linea) p.push(`Tramo ${s.tramo}`);
  return p.join(' › ');
}

const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];

/** «Enero 1 al 15», «Enero 5» (un día) o «01/07/2026 al 10/08/2026» si cruza de mes */
export function textoRango(r: RangoDias): string {
  const [a1, m1, d1] = r.desde.split('-').map(Number);
  const [a2, m2, d2] = r.hasta.split('-').map(Number);
  if (a1 !== a2 || m1 !== m2) return [r.desde, r.hasta].map((x) => x.split('-').reverse().join('/')).join(' al ');
  return d1 === d2 ? `${MESES[m1 - 1]} ${d1}` : `${MESES[m1 - 1]} ${d1} al ${d2}`;
}

/** Partes de la ruta del árbol: fechas y línea o banco. El equipo se elige en la pestaña */
export function partesRuta(r: RangoDias, s: Seleccion): string[] {
  // Cruza meses del mismo año: «01/09 al 04/12/2026» (el año una sola vez)
  const [a1, m1] = r.desde.split('-');
  const [a2, m2] = r.hasta.split('-');
  const dm = (x: string) => x.split('-').reverse().slice(0, 2).join('/');
  const p = [a1 === a2 && m1 !== m2 ? `${dm(r.desde)} al ${r.hasta.split('-').reverse().join('/')}` : textoRango(r)];
  if (s.linea) p.push(`Línea ${s.linea}`);
  if (s.banco) p.push(NOMBRE_BANCO[s.banco]);
  return p;
}
