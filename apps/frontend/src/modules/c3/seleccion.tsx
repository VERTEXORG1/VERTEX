import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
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

export const SIN_SELECCION: Seleccion = { linea: null, banco: null, cero: null, tramo: null };

interface SeleccionCtx {
  seleccion: Seleccion;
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
  /** ¿Ya eligió línea, banco o «Todas las líneas»? */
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
  /** `rango` en UTC; lo fija C3Page; null = «ahora» */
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
  const [seleccion, setSeleccion] = useState<Seleccion>(inicial);
  // Sin fecha elegida en el árbol (null) valen las iniciales, que C3Page conoce al llegar la última lectura
  const [elegido, setRangoE] = useState<RangoDias | null>(null);
  const rangoArbol = elegido ?? rangoInicial;
  const enFechaInicial = rangoArbol.desde === rangoInicial.desde && rangoArbol.hasta === rangoInicial.hasta;
  const [local, setLocalE] = useState<RangoDias | null>(null);
  // Una fecha local igual a la del árbol no cuenta como local
  const rangoLocal = local && !(local.desde === rangoArbol.desde && local.hasta === rangoArbol.hasta) ? local : null;
  const rango = rangoLocal ?? rangoArbol;
  const [todas, setTodas] = useState(false);
  const [ceroFijado, setCeroFijado] = useState<string | null>(null);
  const lineaElegida = todas || !!seleccion.linea || !!seleccion.banco;
  const setRango = useCallback((desde: string, hasta: string) => {
    setRangoE((a) => (a?.desde === desde && a.hasta === hasta ? a : { desde, hasta }));
    setLocalE(null); // si cambia la fecha del árbol, manda el árbol
  }, []);
  // Cada cambio de fecha local hace que el CERO elegido se busque en esas fechas (una sola vez por cambio)
  const [cambio, setCambio] = useState(0);
  const [atendido, setAtendido] = useState(0);
  const setRangoLocal = useCallback((desde: string, hasta: string) => {
    setLocalE((a) => (a && a.desde === desde && a.hasta === hasta ? a : { desde, hasta }));
    setCambio((n) => n + 1);
  }, []);
  const quitarRangoLocal = useCallback(() => {
    setLocalE(null);
  }, []);
  const [equipo, setEquipo] = useState<TipoEquipo>(inicial.tramo && !inicial.cero ? 'TRAMOS' : 'CEROS');
  const [periodo, setPeriodoE] = useState<PeriodoUtc | null>(null);
  const setPeriodo = useCallback((p: PeriodoUtc | null) => setPeriodoE((a) => (a?.desde === p?.desde && a?.hasta === p?.hasta ? a : p)), []);
  const [redSel, setRedSel] = useState<number | null>(null);
  const [redNodos, setRedNodos] = useState<NodoRed[] | null>(null);
  const [cajaTramo, setCajaTramo] = useState<string | null>(null);
  const lineaMom = seleccion.linea;
  const est = useBackend(lineaMom ? `mom|${lineaMom}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchMomento(lineaMom!, periodo, s));
  const momento = est.status === 'data' ? est.data : null;

  const irA = useCallback((d: { linea?: number | null; banco?: ClaveBanco | null }) => {
    setSeleccion({ linea: d.linea ?? null, banco: d.banco ?? null, cero: null, tramo: null });
    setCeroFijado(null);
    setTodas(!d.linea && !d.banco);
    if (!d.linea) setEquipo('CEROS'); // solo las líneas tienen tramos
  }, []);
  const elegirEquipo = useCallback((t: TipoEquipo) => {
    setSeleccion((s) => ({ ...s, cero: null, tramo: null }));
    setCeroFijado(null);
    setEquipo(t);
  }, []);
  const elegirCero = useCallback((codigo: string | null, u?: { linea?: number | null; banco?: ClaveBanco | null }, modo?: 'fijar' | 'conservar') => {
    if (modo !== 'conservar') setCeroFijado(modo === 'fijar' ? codigo : null);
    setSeleccion((s) => ({
      linea: u ? (u.linea ?? null) : s.linea,
      banco: u ? (u.banco ?? null) : s.banco,
      cero: codigo,
      // El tramo se conserva solo dentro de la misma línea
      tramo: !u || (u.linea ?? null) === s.linea ? s.tramo : null,
    }));
    if (codigo) setEquipo('CEROS');
  }, []);
  const elegirTramo = useCallback((numero: number | null, linea?: number) => {
    setSeleccion((s) => (linea ? { linea, banco: null, cero: null, tramo: numero } : { ...s, tramo: numero }));
    if (linea) setTodas(false);
    if (numero) {
      setEquipo('TRAMOS');
      setCeroFijado(null);
    }
  }, []);
  const limpiar = useCallback(() => {
    setSeleccion(SIN_SELECCION);
    setCeroFijado(null);
    setTodas(false);
    setEquipo('CEROS');
    setRangoE(null);
    setLocalE(null);
  }, []);

  // Al cambiar la fecha local con un CERO elegido: el CERO se queda y el árbol pasa a la línea (o banco) donde trabajó en esas fechas
  const consulta = cambio !== atendido && rangoLocal && equipo === 'CEROS' && seleccion.cero ? { cero: seleccion.cero, desde: inicioDiaUtc(rangoLocal.desde), hasta: finExclusivoUtc(rangoLocal.hasta) } : null;
  const estCero = useBackend(consulta ? `cero|${cambio}|${consulta.cero}|${consulta.desde}|${consulta.hasta}` : null, (sg) => fetchPeriodoCero(consulta!.cero, { desde: consulta!.desde, hasta: consulta!.hasta }, sg));
  const { cero: ceroSel, linea: lineaSel, banco: bancoSel } = seleccion;
  useEffect(() => {
    if (cambio === atendido) return;
    if (!consulta) return setAtendido(cambio); // nada que ubicar (sin CERO, o la fecha local ya no existe)
    if (estCero.status === 'error') return setAtendido(cambio);
    if (estCero.status !== 'data') return;
    setAtendido(cambio);
    const ep = estCero.data?.enPeriodo;
    const lin = ep ? ep.linea ?? ep.lugarLinea ?? null : null;
    const ban = ep && !lin ? ep.banco ?? null : null;
    if (ceroSel && (lin || ban) && (lin !== lineaSel || (!lin && ban !== bancoSel))) elegirCero(ceroSel, lin ? { linea: lin } : { banco: ban }, 'conservar');
  }, [cambio, atendido, consulta, estCero, ceroSel, lineaSel, bancoSel, elegirCero]);

  const valor = useMemo(
    () => ({ rango, rangoArbol, setRango, rangoLocal, setRangoLocal, quitarRangoLocal, lineaElegida, equipo, elegirEquipo, seleccion, rangoInicial, irA, elegirCero, ceroFijado, elegirTramo, limpiar, enFechaInicial, periodo, setPeriodo, momento, redSel, setRedSel, redNodos, setRedNodos, cajaTramo, setCajaTramo }),
    [rango, rangoArbol, setRango, rangoLocal, setRangoLocal, quitarRangoLocal, lineaElegida, equipo, elegirEquipo, seleccion, rangoInicial, irA, elegirCero, ceroFijado, elegirTramo, limpiar, enFechaInicial, periodo, setPeriodo, momento, redSel, redNodos, cajaTramo],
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
