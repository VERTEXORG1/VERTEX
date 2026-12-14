import { inicioMes, sumarMeses, MAX_DIAS } from '../energia/energia.service';
import * as repo from './red.repository';
import { activaPorCalendario } from '../periodo/periodo.service';
import { RSSI_DEBIL, type EstadoNodo, type Interrupcion, type NodoRed, type PuntoAcceso, type RespuestaRedC3 } from './red.types';

const H = 3_600_000;
const DIA_MS = 86_400_000;
const VENTANA_MS = 300_000;
const SIN_SENAL_MS = 15 * 60_000;
const OFFSET_H = 5;

export class ErrorRed extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export interface EntradaRed { desde?: unknown; hasta?: unknown }

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorRed(400, `«${nombre}» debe ser una fecha ISO.`);
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  const [a, m, d] = valor.slice(0, 10).split('-').map(Number);
  const dia = new Date(Date.UTC(a, m - 1, d));
  if (Number.isNaN(f.getTime()) || dia.getUTCMonth() !== m - 1 || dia.getUTCDate() !== d) throw new ErrorRed(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

async function resolverPeriodo(entrada: EntradaRed, ahora: Date) {
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) {
    const ult = await repo.leerUltimaLectura();
    const ini = inicioMes(ult ?? ahora);
    return { desde: ini, hasta: sumarMeses(ini, 1) };
  }
  if (!d || !h) throw new ErrorRed(400, 'Indique «desde» y «hasta» juntos, o ninguno para el mes de la última lectura.');
  if (h.getTime() <= d.getTime()) throw new ErrorRed(400, '«hasta» debe ser posterior a «desde».');
  if ((h.getTime() - d.getTime()) / DIA_MS > MAX_DIAS) throw new ErrorRed(400, `El período no puede pasar de ${MAX_DIAS} días.`);
  return { desde: d, hasta: h };
}

const normBssid = (b: string | null | undefined): string | null => (b ? b.replace(/[^0-9a-f]/gi, '').toUpperCase() : null);
const num = (v: unknown): number | null => (v === null || v === undefined ? null : Number(v));
const redondeo = (v: number, d = 1): number => Math.round(v * 10 ** d) / 10 ** d;
const diaColombia = (f: Date): string => new Date(f.getTime() - OFFSET_H * H).toISOString().slice(0, 10);

/** Ventanas de 5 min que caben en la intersección de [a,b) con las asignaciones. */
function ventanasEsperadas(asigs: { desde: Date; hasta: Date | null }[], a: Date, b: Date): number {
  let ms = 0;
  for (const x of asigs) {
    const ini = Math.max(x.desde.getTime(), a.getTime());
    const fin = Math.min(x.hasta ? x.hasta.getTime() : Infinity, b.getTime());
    if (fin > ini) ms += fin - ini;
  }
  return Math.floor(ms / VENTANA_MS);
}

export async function leerRedC3(entrada: EntradaRed, ahora: Date = new Date()): Promise<RespuestaRedC3> {
  const { desde, hasta } = await resolverPeriodo(entrada, ahora);
  // Referencia = fin de los datos: min(hasta, ahora, última lectura del período). Sin lecturas: min(hasta, ahora).
  const ultimas = await repo.leerUltimas(desde, hasta);
  const topeMs = Math.min(hasta.getTime(), ahora.getTime());
  const maxLect = ultimas.reduce((m, u) => Math.max(m, u.instante.getTime()), -Infinity);
  const fin = new Date(ultimas.length ? Math.min(topeMs, maxLect) : topeMs);
  const hoyDesde = new Date(Math.max(desde.getTime(), fin.getTime() - DIA_MS));
  const sem = new Date(fin.getTime() - 7 * DIA_MS);

  const [nodosDb, asigs, aggs, bssids, apsDb, recDb, interDb, calDb] = await Promise.all([
    repo.leerNodos(hasta), repo.leerAsignaciones(desde, hasta), repo.leerAgregados(desde, hasta, hoyDesde, RSSI_DEBIL),
    repo.leerBssid(desde, hasta), repo.leerAps(), repo.leerReceptores(), repo.leerInterrupciones(sem, fin),
    repo.leerCalendarioLineas(desde, hasta),
  ]);
  // Linea apagada = filas no ACTIVA del calendario cubren todo [desde, hasta) (misma regla que /api/periodo).
  const lineasApagadas = [1, 2, 3, 4, 5, 6].filter((n) => !activaPorCalendario((calDb ?? []).filter((c) => Number(c.linea) === n), desde, hasta));

  const apPorBssid = new Map<string, string>();
  for (const a of apsDb) { const b = normBssid(a.bssid); if (b) apPorBssid.set(b, a.nombre); }
  const asigPorNodo = new Map<number, { desde: Date; hasta: Date | null }[]>();
  for (const a of asigs) (asigPorNodo.get(a.caja_num) ?? asigPorNodo.set(a.caja_num, []).get(a.caja_num)!).push(a);
  const aggPorNodo = new Map(aggs.map((a) => [a.caja_num, a]));
  const ultPorNodo = new Map(ultimas.map((u) => [u.caja_num, u]));
  const bssidPorNodo = new Map<number, { b: string; n: number }>();
  for (const f of bssids) {
    const b = normBssid(f.bssid)!;
    const cur = bssidPorNodo.get(f.caja_num);
    if (!cur || Number(f.n) > cur.n) bssidPorNodo.set(f.caja_num, { b, n: Number(f.n) });
  }

  let sumRecHoy = 0;
  let sumEspHoy = 0;
  const lineasPorAp = new Map<string, Set<number>>();
  const nodos: NodoRed[] = nodosDb.map((n) => {
    const agg = aggPorNodo.get(n.caja_num);
    const ult = ultPorNodo.get(n.caja_num);
    const asg = asigPorNodo.get(n.caja_num);
    const bss = bssidPorNodo.get(n.caja_num)?.b ?? null;
    const rssiAhora = ult ? num(ult.rssi_prom_dbm) : null;
    const hayRecientes = ult !== undefined && ult.instante.getTime() >= fin.getTime() - SIN_SENAL_MS;
    const estado: EstadoNodo = !hayRecientes ? 'sin' : rssiAhora !== null && rssiAhora < RSSI_DEBIL ? 'debil' : 'ok';
    const esperadas = asg ? ventanasEsperadas(asg, desde, fin) : null;
    if (asg) {
      sumEspHoy += ventanasEsperadas(asg, hoyDesde, fin);
      sumRecHoy += Number(agg?.recibidas_hoy ?? 0);
    }
    if (bss && n.linea !== null) (lineasPorAp.get(bss) ?? lineasPorAp.set(bss, new Set()).get(bss)!).add(n.linea);
    const hay = !!agg && Number(agg.recibidas) > 0;
    return {
      nodoNum: n.caja_num,
      nombre: n.nombre ?? `ND-${n.caja_num}`,
      tipo: n.tipo,
      linea: n.linea,
      caja: n.caja,
      cajaPosicion: n.posicion,
      ap: bss ? (apPorBssid.get(bss) ?? null) : null,
      rssiAhora,
      ultimaLectura: ult ? ult.instante.toISOString() : null,
      estado,
      cola: ult ? num(ult.cola) : null,
      rssiProm: hay && agg!.rssi_prom !== null ? redondeo(Number(agg!.rssi_prom)) : null,
      rssiMin: hay ? num(agg!.rssi_min) : null,
      ventanasBajo: hay ? num(agg!.bajo) : null,
      ventanasRecibidas: hay ? Number(agg!.recibidas) : 0,
      ventanasEsperadas: esperadas,
      reconexiones: hay ? num(agg!.reconexiones) : null,
      reinicios: hay ? num(agg!.reinicios) : null,
    };
  });
  nodos.sort((a, b) => (a.linea ?? 99) - (b.linea ?? 99) || (a.cajaPosicion ?? 99) - (b.cajaPosicion ?? 99) || a.nodoNum - b.nodoNum);

  const aps: PuntoAcceso[] = apsDb.map((a) => {
    const b = normBssid(a.bssid);
    return { nombre: a.nombre, bssid: a.bssid, lado: a.lado ?? null, lineas: b ? [...(lineasPorAp.get(b) ?? [])].sort((x, y) => x - y) : [] };
  });

  const interrupciones: Interrupcion[] = interDb.map((i) => ({
    clase: i.clase, inicio: i.inicio.toISOString(), fin: i.fin ? i.fin.toISOString() : null,
    duracionMin: num(i.duracion_min), linea: i.linea, cajasAfectadas: num(i.cajas_afectadas),
  }));

  const dias7: string[] = [];
  for (let k = 6; k >= 0; k--) dias7.push(diaColombia(new Date(fin.getTime() - 1 - k * DIA_MS)));

  const debiles = nodos.filter((n) => n.estado === 'debil').length;
  const sinSenal = nodos.filter((n) => n.estado === 'sin').length;
  return {
    desde: desde.toISOString(),
    hasta: hasta.toISOString(),
    resumen: {
      nodos: nodos.length,
      conSenal: nodos.length - sinSenal,
      debiles,
      sinSenal,
      ventanasHoyPct: sumEspHoy > 0 ? redondeo((sumRecHoy / sumEspHoy) * 100) : null,
    },
    aps,
    nodos,
    receptores: recDb.map((r) => ({ nodo: r.nodo, lugar: r.lugar ?? null, balizaReferencia: r.baliza ?? null })),
    interrupciones,
    dias7,
    lineasApagadas,
  };
}
