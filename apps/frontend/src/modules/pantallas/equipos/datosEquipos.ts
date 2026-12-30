import type { Momento } from '../../../contracts/momento';
import type { FichaEquipo, FichaMotor } from '../../../contracts/fichaEquipo';
import type { RangoDias } from '../seleccion';

/*
 * Adaptador de datos de la pestaña Equipos: lo que el boceto sacaba de arreglos de ejemplo (horas del CERO, total del
 * período) sale del momento del período (GET /api/periodo/momento). Lo demás (CEROS, cajas, puntos, inversor, sonda)
 * ya lo arma construirDatos (planta/datosPlanta.ts). Sin dato = NaN y el dibujo muestra «—».
 */
export interface ExtraEquipo {
  /** Horas en marcha del CERO en el período (Momento.ceros[].horasEnMarcha) */
  horas: number;
  /** Horas totales del período (hasta − desde) */
  totalHoras: number;
  /** GET /api/equipos/:cero/ficha del CERO elegido; null: sin dato (todo «—») */
  ficha: FichaEquipo | null;
  /** Fin (exclusivo, ISO) del período elegido: la fecha en que se pregunta dónde estaba el equipo */
  hasta: string;
  /** Días elegidos (AAAA-MM-DD, incluidos); null: sin dato */
  rango: RangoDias | null;
  /** «código · producto» del lote del CERO en el período; «—» sin lote */
  lote: string;
}

export function extraEquipo(cero: string | null, momento: Momento | null, ficha: FichaEquipo | null = null, rango: RangoDias | null = null): ExtraEquipo {
  const c = cero ? momento?.ceros.find((x) => x.codigo === cero) : null;
  const h = c?.horasEnMarcha;
  let total = NaN;
  if (momento) {
    const ms = new Date(momento.periodo.hasta).getTime() - new Date(momento.periodo.desde).getTime();
    if (Number.isFinite(ms) && ms > 0) total = ms / 3_600_000;
  }
  const l = c?.lote;
  const lote = l && (l.codigo || l.producto) ? [l.codigo, l.producto].filter(Boolean).join(' · ') : '—';
  let hasta = momento?.periodo.hasta ?? '';
  if (!hasta && rango) {
    const [a, m, d] = rango.hasta.split('-').map(Number);
    hasta = new Date(Date.UTC(a, m - 1, d + 1) + 5 * 3_600_000).toISOString();
  }
  return { horas: typeof h === 'number' ? h : NaN, totalHoras: total, ficha, hasta: hasta || new Date().toISOString(), rango, lote };
}

const MESES_MIN = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/** «del 1 al 11 de diciembre» (con artículo) o «1 al 11 de diciembre»; un solo día: «el 5 de diciembre» / «5 de diciembre» */
export function textoFechas(rango: RangoDias, articulo = true): string {
  const [a1, m1, d1] = rango.desde.split('-').map(Number);
  const [a2, m2, d2] = rango.hasta.split('-').map(Number);
  const mes = (m: number) => MESES_MIN[m - 1];
  if (a1 !== a2) return `${articulo ? 'del ' : ''}${d1} de ${mes(m1)} de ${a1} al ${d2} de ${mes(m2)} de ${a2}`;
  if (m1 !== m2) return `${articulo ? 'del ' : ''}${d1} de ${mes(m1)} al ${d2} de ${mes(m2)}`;
  if (d1 !== d2) return `${articulo ? 'del ' : ''}${d1} al ${d2} de ${mes(m2)}`;
  return `${articulo ? 'el ' : ''}${d1} de ${mes(m1)}`;
}

type Puntos = { segMarcha: number | null }[] | undefined;
/** Segundos de marcha sumados; null si ningún punto trae el dato */
function segMarcha(ps: Puntos): number | null {
  let s = 0, hay = false;
  for (const p of ps ?? []) if (typeof p.segMarcha === 'number' && Number.isFinite(p.segMarcha)) { s += p.segMarcha; hay = true; }
  return hay ? s : null;
}
/** Función del motor por su nombre: agitador (aspas), bomba (cualquier otro nombre de función) o genérico («Motor 1») */
function tipoMotor(nombre: string | null | undefined): 'agit' | 'bomba' | 'gen' {
  const t = String(nombre ?? '').trim();
  if (/agita|aspa/i.test(t)) return 'agit';
  return !t || /^motor\s*\d*$/i.test(t) ? 'gen' : 'bomba';
}

/** Rol del CERO en el período, según los segundos de marcha de sus motores (`horas`: horas en marcha del momento, respaldo) */
export function rolDe(ficha: FichaEquipo | null, doble: boolean, horas = NaN): string {
  if (!ficha) return '—';
  const ms = (ficha.seriesMotor ?? []).map((m) => ({ t: tipoMotor(m.motor), s: segMarcha(m.puntos) }));
  const datos = ms.filter((m) => m.s !== null);
  const total = datos.length ? datos.reduce((a, m) => a + (m.s as number), 0) : segMarcha(ficha.serie) ?? (Number.isFinite(horas) ? horas * 3600 : null);
  if (total === null || total <= 0) return 'Sin trabajo en estas fechas';
  if (!doble) return 'CERO principal';
  const act = datos.filter((m) => (m.s as number) > 0);
  if (act.some((m) => m.t === 'bomba')) return 'CERO principal';
  if (act.length && act.every((m) => m.t === 'agit')) return 'CERO auxiliar';
  return act.length >= 2 ? 'CERO principal' : '—';
}

export interface LugarCero {
  tipo: 'caja' | 'lugar';
  /** código de la caja, o banco / ubicación */
  nombre: string;
  desde: string | null;
  /** fin efectivo: el del registro, o el inicio del siguiente si se solapan; null = abierto */
  hasta: string | null;
}

const ms = (iso: string | null | undefined, vacio: number): number => {
  const t = iso ? Date.parse(iso) : NaN;
  return Number.isNaN(t) ? vacio : t;
};

/** Dónde estuvo el CERO hasta `hastaIso` (exclusivo): cajas conectadas y ubicaciones, una fila por tramo; sin solapes */
export function lugaresDe(ficha: FichaEquipo | null, hastaIso: string): { vigente: LugarCero | null; anteriores: LugarCero[] } {
  if (!ficha) return { vigente: null, anteriores: [] };
  const corte = ms(hastaIso, Infinity);
  const lista: LugarCero[] = [];
  const vistos = new Set<string>();
  for (const x of ficha.puntoHistorial) {
    const k = `${x.cajaCodigo}|${x.desde}|${x.hasta}`;
    if (vistos.has(k)) continue;
    vistos.add(k);
    lista.push({ tipo: 'caja', nombre: x.cajaCodigo, desde: x.desde, hasta: x.hasta });
  }
  for (const x of ficha.lugar.historial) lista.push({ tipo: 'lugar', nombre: x.lugar || '—', desde: x.desde, hasta: x.hasta });
  const ini = (x: LugarCero) => ms(x.desde, -Infinity), fin = (x: LugarCero) => ms(x.hasta, Infinity);
  const cajas = lista.filter((x) => x.tipo === 'caja');
  // «Línea 2» anotada mientras está conectado a una caja de esa línea: repite la conexión
  const repetida = (x: LugarCero) => {
    const n = x.tipo === 'lugar' ? /^Línea (\d+)$/i.exec(x.nombre)?.[1] : null;
    return !!n && cajas.some((k) => k.nombre.startsWith(`L${n}-`) && ini(k) <= ini(x) && fin(k) > ini(x));
  };
  const o = lista.filter((x) => ini(x) < corte && !repetida(x)).sort((a, b) => ini(a) - ini(b));
  // Un lugar termina cuando el CERO se conecta después a una caja (el banco puede haber quedado abierto)
  o.forEach((x, i) => {
    const sig = o.slice(i + 1).find((k) => k.tipo === 'caja' && ini(k) > ini(x));
    if (sig && fin(x) > ini(sig)) x.hasta = sig.desde;
  });
  // La conexión manda sobre la ubicación, como en el árbol
  const abiertos = o.filter((x) => fin(x) >= corte).reverse();
  const vig = abiertos.find((x) => x.tipo === 'caja') ?? abiertos[0] ?? null;
  return { vigente: vig, anteriores: o.filter((x) => x !== vig).reverse() };
}

/** Fecha corta (dd/mm/aaaa) de un instante ISO; sin dato «—» */
export function fechaCorta(iso: string | null | undefined): string {
  if (!iso) return '—';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '—' : d.toLocaleDateString('es-CO', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'America/Bogota' });
}

/** «dd/mm hh:mm» (Colombia) */
export function fechaHoraCorta(iso: string | null | undefined): string {
  const t = iso ? Date.parse(iso) : NaN;
  if (Number.isNaN(t)) return '—';
  const c = new Date(t - 5 * 3_600_000).toISOString();
  return `${c.slice(8, 10)}/${c.slice(5, 7)} ${c.slice(11, 16)}`;
}

/** Motor de la ficha por pieza: «imp» = motor grande (IMPELLER/BOMBA), «aspa» = motor del agitador (ASPA/AGITADOR) */
export function motorDe(ficha: FichaEquipo | null, rol: 'imp' | 'aspa'): FichaMotor | null {
  const ms = ficha?.motores ?? [];
  if (rol === 'aspa') return ms.find((m) => /ASPA|AGITA/i.test(m.funcion)) ?? null;
  return ms.find((m) => !/ASPA|AGITA/i.test(m.funcion)) ?? null;
}

/** «Marca modelo» del motor o «—» */
export function modeloMotor(m: FichaMotor | null): string {
  const t = [m?.marca, m?.modelo].filter((x) => x && String(x).trim()).join(' ');
  return t || '—';
}

/** Días enteros desde un instante hasta ahora; NaN sin dato */
export function diasDesde(iso: string | null | undefined): number {
  if (!iso) return NaN;
  const t = new Date(iso).getTime();
  return Number.isFinite(t) ? Math.max(0, Math.floor((Date.now() - t) / 86_400_000)) : NaN;
}

/** Valor numérico o NaN (el dibujo muestra «—» con NaN) */
export const num = (v: number | null | undefined): number => (typeof v === 'number' && Number.isFinite(v) ? v : NaN);
