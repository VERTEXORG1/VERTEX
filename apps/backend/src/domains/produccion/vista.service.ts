import * as repo from './vista.repository';
import { lecturasPeriodo } from './lecturasMemoria';
import * as energia from '../energia/energia.repository';
import type { FilaCalendario, FilaCeroLote, FilaCierre, VistaFilaLote, FilaLoteMes, FilaPiezas, FilaTramoM2 } from './vista.repository';
import type {
  Calendario, DetalleLote, EstadoCalendario, FilaFlujo, FilaLote, FilaPrograma, Flujo, LoteFlujo, LoteMes, M2Calidades, Programa,
  RespuestaProduccion, TramoCalendario,
} from './vista.types';

/** Tope del período pedido (días). */
export const MAX_DIAS_VISTA = 62;
/** Colombia = UTC-5 (sin horario de verano): el mes de la planta empieza a las 05:00 UTC. */
const OFFSET_H = 5;
const H = 3_600_000;
const DIA_MS = 86_400_000;
const ESTADOS: EstadoCalendario[] = ['ACTIVA', 'PARO_PROGRAMADO', 'APAGADA_PROGRAMA'];

export class ErrorProduccion extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorProduccion(400, `«${nombre}» debe ser una fecha ISO.`);
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  const [a, m, d] = valor.slice(0, 10).split('-').map(Number);
  const dia = new Date(Date.UTC(a, m - 1, d));
  // Rechaza días inexistentes (31 de febrero), que Date acepta desplazándolos
  if (Number.isNaN(f.getTime()) || dia.getUTCMonth() !== m - 1 || dia.getUTCDate() !== d) throw new ErrorProduccion(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

/** Inicio (UTC) del mes de Colombia que contiene `f`. */
export function inicioMes(f: Date): Date {
  const c = new Date(f.getTime() - OFFSET_H * H);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth(), 1, OFFSET_H));
}
const sumarMes = (inicio: Date): Date => {
  const c = new Date(inicio.getTime() - OFFSET_H * H);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth() + 1, 1, OFFSET_H));
};
/** 'AAAA-MM' del mes de Colombia al que pertenece el inicio de mes `inicio`. */
const claveMes = (inicio: Date): string => new Date(inicio.getTime() - OFFSET_H * H).toISOString().slice(0, 7);
/** Fecha de medianoche UTC (columna date de la base) del mes cuyo inicio es `inicio`. */
const fechaMes = (inicio: Date): Date => new Date(`${claveMes(inicio)}-01T00:00:00Z`);

/** `referencia` = inicio del último lote ≤ ahora: sin período se usa su mes (Colombia); sin lotes, el mes en curso. */
export function resolverPeriodo(entrada: { desde?: unknown; hasta?: unknown }, ahora: Date, referencia?: Date | null) {
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) {
    const ini = inicioMes(referencia ?? ahora);
    return { desde: ini, hasta: sumarMes(ini) };
  }
  if (!d || !h) throw new ErrorProduccion(400, 'Indique «desde» y «hasta» juntos, o ninguno para el mes en curso.');
  if (h.getTime() <= d.getTime()) throw new ErrorProduccion(400, '«hasta» debe ser posterior a «desde».');
  if ((h.getTime() - d.getTime()) / DIA_MS > MAX_DIAS_VISTA) throw new ErrorProduccion(400, `El período no puede pasar de ${MAX_DIAS_VISTA} días.`);
  return { desde: d, hasta: h };
}

const iso = (d: Date | null | undefined): string | null => (d ? d.toISOString() : null);
const num = (v: unknown): number | null => (v === null || v === undefined ? null : Number(v));
const suma = (xs: (number | null)[]): number | null => {
  const v = xs.filter((x): x is number => x !== null);
  return v.length ? v.reduce((a, b) => a + b, 0) : null;
};
const razon = (a: number | null, b: number | null): number | null => (a === null || b === null || b === 0 ? null : a / b);
const ini = (l: VistaFilaLote): Date | null => l.inicio_real ?? l.inicio_prog;
const fin = (l: VistaFilaLote): Date | null => l.fin_real ?? l.fin_prog;

function solape(l: VistaFilaLote, desde: Date, hasta: Date): number {
  const i = ini(l);
  if (!i) return 0;
  const f = fin(l);
  const a = Math.max(i.getTime(), desde.getTime());
  const b = Math.min(f ? f.getTime() : hasta.getTime(), hasta.getTime());
  return Math.max(0, b - a);
}

/** Estado del calendario que más tiempo cubre [desde,hasta); sin filas = ACTIVA (empate: el primero de ACTIVA, PARO, APAGADA). */
export function estadoDominante(filas: FilaCalendario[], linea: number, desde: Date, hasta: Date): EstadoCalendario {
  const t: Record<string, number> = {};
  for (const c of filas.filter((x) => x.linea === linea)) {
    const a = Math.max(c.desde.getTime(), desde.getTime());
    const b = Math.min(c.hasta ? c.hasta.getTime() : hasta.getTime(), hasta.getTime());
    if (b > a) t[c.estado] = (t[c.estado] ?? 0) + (b - a);
  }
  let mejor: EstadoCalendario = 'ACTIVA';
  let max = 0;
  for (const e of ESTADOS) if ((t[e] ?? 0) > max) { max = t[e]; mejor = e; }
  return mejor;
}

export function recortarCalendario(filas: FilaCalendario[], iniMes: Date, finMes: Date): TramoCalendario[] {
  return filas
    .map((c) => ({
      linea: c.linea,
      desde: new Date(Math.max(c.desde.getTime(), iniMes.getTime())),
      hasta: new Date(c.hasta ? Math.min(c.hasta.getTime(), finMes.getTime()) : finMes.getTime()),
      estado: c.estado as EstadoCalendario,
      motivo: c.motivo,
    }))
    .filter((c) => c.hasta.getTime() > c.desde.getTime())
    .sort((a, b) => a.linea - b.linea || a.desde.getTime() - b.desde.getTime())
    .map((c) => ({ ...c, desde: c.desde.toISOString(), hasta: c.hasta.toISOString() }));
}

/** Un CERO cuenta en el lote solo si marchó (horas > 0): los que solo tienen lectura en 0 h no se listan ni se cuentan. */
const marchó = (c: { horas: number | null }): boolean => c.horas !== null && c.horas > 0;

/** CEROS del lote que marcharon, por kWh descendente (nulos al final); horas = seg_marcha / 3600. */
export function cerosDe(filas: FilaCeroLote[], loteId: number): { cero: string; kwh: number | null; horas: number | null }[] {
  return filas
    .filter((c) => c.lote_id === loteId)
    .map((c) => ({ cero: c.cero, kwh: num(c.kwh), horas: c.seg_marcha === null ? null : Number(c.seg_marcha) / 3600 }))
    .filter(marchó)
    .sort((a, b) => (b.kwh ?? -Infinity) - (a.kwh ?? -Infinity) || a.cero.localeCompare(b.cero));
}

const digitado = (c: FilaCierre): M2Calidades => [num(c.m2_digitado_primera), num(c.m2_digitado_segunda), num(c.m2_digitado_rotura)];

/** m² por calidad: cierre (digitados; el sensor no conoce la calidad); si no, tramos; si no, [m2 de LoteMes, null, null]. */
export function m2DelLote(cierre: FilaCierre | undefined, tramos: FilaTramoM2 | undefined, meses: FilaLoteMes[], enCurso: number | null = null): M2Calidades {
  if (cierre) return digitado(cierre);
  if (tramos) {
    const q: M2Calidades = [num(tramos.primera), num(tramos.segunda), num(tramos.rotura)];
    if (q.some((x) => x !== null)) return q;
  }
  // Lote en curso: piezas desde su hora de inicio; los meses suman días completos
  return [enCurso ?? suma(meses.map((m) => num(m.m2))), null, null];
}

/** Ventana del lote dentro del período: [max(inicio, desde), min(fin real o programado, hasta)); null si no se cruzan. */
export function ventanaDe(l: VistaFilaLote, desde: Date, hasta: Date): { a: Date; b: Date } | null {
  const i = ini(l);
  if (!i) return null;
  const f = fin(l);
  const a = Math.max(i.getTime(), desde.getTime());
  const b = Math.min(f ? f.getTime() : hasta.getTime(), hasta.getTime());
  return b > a ? { a: new Date(a), b: new Date(b) } : null;
}

/** Reparte los m² del lote entero con el factor del período (null se queda null; factor 1 devuelve los mismos valores). */
export function repartirM2(m2: M2Calidades, factor: number): M2Calidades {
  if (factor === 1) return m2;
  return m2.map((x) => (x === null ? null : x * factor)) as M2Calidades;
}

const sumaCalidades = (xs: M2Calidades[]): M2Calidades =>
  [0, 1, 2].map((k) => suma(xs.map((m) => m[k]))) as M2Calidades;

type CeroSimple = { cero: string; kwh: number | null; horas: number | null };
/** Une CEROS de varios lotes: suma kWh y horas por CERO (null solo si todos son null); por kWh desc. */
export function unirCeros(listas: CeroSimple[][]): CeroSimple[] {
  const m = new Map<string, { kwh: (number | null)[]; horas: (number | null)[] }>();
  for (const c of listas.flat()) {
    const x = m.get(c.cero) ?? { kwh: [], horas: [] };
    x.kwh.push(c.kwh);
    x.horas.push(c.horas);
    m.set(c.cero, x);
  }
  return [...m.entries()]
    .map(([cero, x]) => ({ cero, kwh: suma(x.kwh), horas: suma(x.horas) }))
    .sort((a, b) => (b.kwh ?? -Infinity) - (a.kwh ?? -Infinity) || a.cero.localeCompare(b.cero));
}

/** Trozos del período por mes de Colombia (energía por línea en paralelo). */
function segmentosMes(desde: Date, hasta: Date): { ini: Date; fin: Date }[] {
  const r: { ini: Date; fin: Date }[] = [];
  for (let m = inicioMes(desde); m.getTime() < hasta.getTime(); m = sumarMes(m)) {
    r.push({ ini: new Date(Math.max(m.getTime(), desde.getTime())), fin: new Date(Math.min(sumarMes(m).getTime(), hasta.getTime())) });
  }
  return r;
}

/** CEROS del lote dentro de su ventana exacta (lecturas del período); los que no marcharon ahí (sin lecturas o 0 h) se omiten. */
async function cerosVentana(l: VistaFilaLote, w: { a: Date; b: Date }): Promise<CeroSimple[]> {
  const iniM = inicioMes(w.a);
  const ultimo = inicioMes(new Date(w.b.getTime() - 1));
  const det = await repo.leerDetalleCeros(l.lote_id, fechaMes(iniM), fechaMes(ultimo), iniM, sumarMes(ultimo), { desde: w.a, hasta: w.b });
  return det.ceros
    .map((c) => ({ cero: c.cero, kwh: c.energia_wh === null ? null : Number(c.energia_wh) / 1000, horas: c.seg_marcha === null ? null : Number(c.seg_marcha) / 3600 }))
    .filter(marchó)
    .sort((x, y) => (y.kwh ?? -Infinity) - (x.kwh ?? -Infinity) || x.cero.localeCompare(y.cero));
}

const redondeo3 = (x: number): number => Math.round(x * 1000) / 1000;
const idLote = (v: unknown): number | null => {
  if (v === undefined || v === null || v === '') return null;
  const t = String(v);
  if (!/^\d{1,9}$/.test(t)) throw new ErrorProduccion(400, 'El identificador del lote no es válido.');
  return Number(t);
};

export async function leerProduccion(entrada: { desde?: unknown; hasta?: unknown; lote?: unknown }, ahora: Date = new Date(), renovar = false): Promise<RespuestaProduccion> {
  const sinPeriodo = (entrada.desde === undefined || entrada.desde === '') && (entrada.hasta === undefined || entrada.hasta === '');
  const loteElegidoId = idLote(entrada.lote);
  const { desde, hasta } = resolverPeriodo(entrada, ahora, sinPeriodo ? await repo.leerInicioUltimoLote(ahora) : null);
  // Lote elegido: debe existir (404) y cruzarse con el período (400)
  let elegidoFila: VistaFilaLote | null = null;
  if (loteElegidoId !== null) {
    elegidoFila = await repo.leerLote(loteElegidoId);
    if (!elegidoFila) throw new ErrorProduccion(404, 'El lote no existe.');
    if (!ventanaDe(elegidoFila, desde, hasta)) throw new ErrorProduccion(400, 'El lote no se cruza con el período.');
  }
  // El período es [desde, hasta): el último mes es el de `hasta` menos 1 ms
  const iniPrimero = inicioMes(desde);
  const iniUltimo = inicioMes(new Date(hasta.getTime() - 1));
  const finUltimo = sumarMes(iniUltimo);
  const inicios: Date[] = [];
  for (let m = iniPrimero; m.getTime() <= iniUltimo.getTime(); m = sumarMes(m)) inicios.push(m);
  const meses = inicios.map(claveMes);
  const mesDesde = fechaMes(iniPrimero);
  const mesHasta = fechaMes(iniUltimo);
  const alineado = desde.getTime() === iniPrimero.getTime() && hasta.getTime() === finUltimo.getTime();

  // Lotes de la planta que se cruzan con el período, por línea y por inicio
  const activosDe = (ls: VistaFilaLote[]) => ls
    .filter((l) => l.linea >= 1 && l.linea <= 6)
    .map((l) => ({ l, w: ventanaDe(l, desde, hasta) }))
    .filter((x): x is { l: VistaFilaLote; w: { a: Date; b: Date } } => x.w !== null)
    .sort((x, y) => (ini(x.l)!.getTime() - ini(y.l)!.getTime()) || x.l.lote_id - y.l.lote_id);
  // ¿El lote cabe entero en el período? (abierto: todo lo que lleva hecho está antes de `hasta` si `ahora` ≤ hasta)
  const esEntero = (l: VistaFilaLote): boolean => {
    const i = ini(l)!;
    return i.getTime() >= desde.getTime() && (l.fin_real ? l.fin_real.getTime() <= hasta.getTime() : ahora.getTime() <= hasta.getTime());
  };

  const pLotes = repo.leerLotes(iniPrimero, finUltimo);
  // Lo que depende de los lotes: m² del lote entero (meses y tramos sin recortar), piezas para repartir y CEROS
  const pDeLotes = pLotes.then(async (ls) => {
    const activos = activosDe(ls);
    // CEROS: solo del lote que nombra cada fila (los de todos alargaban la respuesta ~0,5 s)
    const paraCeros = [1, 2, 3, 4, 5, 6].map((n) => activos.find((x) => x.l.linea === n && (x.l.lote_id === loteElegidoId || !activos.some((y) => y.l.linea === n && y.l.lote_id === loteElegidoId)))).filter((x) => x !== undefined);
    const iniMin = new Date(Math.min(iniPrimero.getTime(), ...ls.map((l) => (ini(l) ?? iniPrimero).getTime())));
    const finMax = new Date(Math.max(finUltimo.getTime(), ...ls.map((l) => (fin(l) ?? ahora).getTime())));
    const mesIniAncho = fechaMes(inicioMes(iniMin));
    const mesFinAncho = fechaMes(inicioMes(new Date(finMax.getTime() - 1)));
    const piezasLote = new Map<number, Awaited<ReturnType<typeof repo.leerPiezasLote>>>();
    const cerosLote = new Map<number, CeroSimple[]>();
    // kWh de CEROS de cada lote dentro de los meses del período (misma fuente que los CEROS del Flujo: lecturas recortadas a las corridas)
    const idsMes = ls.filter((l) => l.linea >= 1 && l.linea <= 6 && ventanaDe(l, iniPrimero, finUltimo) !== null).map((l) => l.lote_id);
    const kwhCerosMes = new Map<number, number | null>();
    const llenarKwhMes = (filas: FilaCeroLote[]) => {
      for (const id of idsMes) {
        const propias = filas.filter((c) => c.lote_id === id && c.kwh !== null);
        kwhCerosMes.set(id, propias.length ? redondeo3(propias.reduce((a, c) => a + Number(c.kwh), 0)) : null);
      }
    };
    const [loteMesAncho, tramosAncho, m2Abiertos, , lecturas] = await Promise.all([
      repo.leerLoteMes(mesIniAncho, mesFinAncho),
      repo.leerTramosM2(iniMin, finMax),
      repo.leerM2Abiertos(),
      // Piezas: solo de los lotes que no caben enteros (y del elegido, para su ppm)
      Promise.all(activos.filter((x) => !esEntero(x.l) || x.l.lote_id === loteElegidoId).map(async ({ l, w }) => {
        const i = ini(l)!;
        const f = fin(l) ?? finMax;
        piezasLote.set(l.lote_id, await repo.leerPiezasLote(l.lote_id, l.linea, i, new Date(Math.max(f.getTime(), w.b.getTime())), w.a, w.b));
      })),
      // Período alineado a meses: CEROS y energía salen juntos de una sola pasada por las lecturas; si no, ventana exacta (la energía se pide aparte).
      alineado
        ? lecturasPeriodo(desde, hasta, ahora, [...new Set([...paraCeros.map((x) => x.l.lote_id), ...idsMes])], renovar).then((r) => {
          for (const x of paraCeros) cerosLote.set(x.l.lote_id, cerosDe(r.ceros, x.l.lote_id));
          llenarKwhMes(r.ceros);
          return r;
        })
        // Período no alineado: una pasada más, por los meses completos, solo para el kWh de CEROS del mes de cada lote
        : Promise.all([
          Promise.all(paraCeros.map(async ({ l, w }) => cerosLote.set(l.lote_id, await cerosVentana(l, w)))),
          lecturasPeriodo(iniPrimero, finUltimo, ahora, idsMes).then((r) => llenarKwhMes(r.ceros)),
        ]).then(() => null),
    ]);
    return { loteMesAncho, tramosAncho, m2Abiertos, piezasLote, cerosLote, lecturas, kwhCerosMes };
  });
  const [lotes, deLotes, cierres, calendario, piezas, programaFila, cerrados, energiaSegs, kwhLotesRaw] = await Promise.all([
    pLotes,
    pDeLotes,
    repo.leerCierres(),
    repo.leerCalendario(iniUltimo, finUltimo),
    repo.leerPiezas(desde, hasta),
    repo.leerPrograma(mesHasta),
    Promise.all(inicios.map((m) => repo.mesCerrado(fechaMes(m)))),
    alineado ? Promise.resolve([]) : Promise.all(segmentosMes(desde, hasta).map((s) => energia.leerEnergia(s.ini, s.fin, null))),
    alineado ? Promise.resolve([]) : energia.leerEnergiaLotes(desde, hasta, ahora),
  ]);
  const { loteMesAncho, tramosAncho, m2Abiertos, piezasLote, cerosLote, lecturas, kwhCerosMes } = deLotes;
  // Traslado entre meses: kWh de CEROS del lote fuera de los meses del período. Con cierre = kwh_ceros − kwhMes; sin cierre, el total del lote
  // (lote_equipo_mes, una consulta solo por cada lote abierto que cruza de mes) − kwhMes.
  const cierreTmp = new Map(cierres.map((c) => [c.lote_id, c]));
  const trasladoMeses = (l: VistaFilaLote): string[] => {
    if (!l.inicio_real) return [];
    const ultimoMs = (l.fin_real ?? ahora).getTime() - 1;
    if (ultimoMs < l.inicio_real.getTime()) return [];
    const r: string[] = [];
    for (let m = inicioMes(l.inicio_real); m.getTime() <= ultimoMs; m = sumarMes(m)) if (m.getTime() < iniPrimero.getTime() || m.getTime() >= finUltimo.getTime()) r.push(claveMes(m));
    return r;
  };
  const trasladoKwh = new Map<number, number | null>();
  await Promise.all(lotes.filter((l) => l.linea >= 1 && l.linea <= 6 && trasladoMeses(l).length > 0 && (kwhCerosMes.get(l.lote_id) ?? null) !== null).map(async (l) => {
    const mes = kwhCerosMes.get(l.lote_id)!;
    const c = cierreTmp.get(l.lote_id);
    if (c && c.kwh_ceros !== null) { trasladoKwh.set(l.lote_id, Math.max(0, redondeo3(Number(c.kwh_ceros) - mes))); return; }
    const det = await repo.leerDetalleCeros(l.lote_id, fechaMes(inicioMes(l.inicio_real!)), fechaMes(inicioMes(new Date((l.fin_real ?? ahora).getTime() - 1))), inicioMes(l.inicio_real!), sumarMes(inicioMes(new Date((l.fin_real ?? ahora).getTime() - 1))), null);
    const total = det.cerosLote.reduce((a, x) => a + Number(x.kwh ?? 0), 0);
    trasladoKwh.set(l.lote_id, Math.max(0, redondeo3(total - mes)));
  }));
  const m2EnCurso = new Map(m2Abiertos.map((x) => [x.lote_id, num(x.m2)]));

  const cierreDe = new Map(cierres.map((c) => [c.lote_id, c]));
  // m² reales de la fila: corrección del administrador (CierresLote) si la hay; si no, lo digitado al cerrar (corridas)
  const m2Cor = new Map(((await repo.leerM2Corridas?.()) ?? []).map((t) => [t.lote_id, t]));
  const m2Real = (id: number) => {
    const c = cierreDe.get(id);
    if (c) return { m2Primera: num(c.m2_digitado_primera), m2Segunda: num(c.m2_digitado_segunda), m2Rotura: num(c.m2_digitado_rotura) };
    const t = m2Cor.get(id);
    return t ? { m2Primera: num(t.primera), m2Segunda: num(t.segunda), m2Rotura: num(t.rotura) } : { m2Primera: null, m2Segunda: null, m2Rotura: null };
  };
  const tramoDe = new Map(tramosAncho.map((t) => [t.lote_id, t]));
  const mesesAnchoDe = (id: number) => loteMesAncho.filter((m) => m.lote_id === id);
  // Meses del período (para «Lotes y cierre», que sigue mostrando los meses del período)
  const enPeriodo = (m: FilaLoteMes) => m.mes.getTime() >= mesDesde.getTime() && m.mes.getTime() <= mesHasta.getTime();
  const mesesDe = (id: number) => mesesAnchoDe(id).filter(enPeriodo);
  const m2Entero = (l: VistaFilaLote): M2Calidades => m2DelLote(cierreDe.get(l.lote_id), tramoDe.get(l.lote_id), mesesAnchoDe(l.lote_id), m2EnCurso.get(l.lote_id) ?? null);

  // kWh: línea (CEROS + tramos + otros, igual que la pestaña Energía) y por lote en su ventana exacta
  const kwhLinea = new Map<number, number>();
  for (const f of energiaSegs.flatMap((s) => [...s.ceros, ...s.otros])) {
    const n = f.linea ?? 0;
    if (n > 0) kwhLinea.set(n, (kwhLinea.get(n) ?? 0) + Number(f.kwh ?? 0));
  }
  for (const f of lecturas?.lineas ?? []) if (f.linea > 0) kwhLinea.set(f.linea, Number(f.kwh ?? 0));
  const kwhLote = new Map((lecturas?.lotes ?? kwhLotesRaw ?? []).map((x) => [Number(x.lote_id), x.kwh === null || x.kwh === undefined ? null : redondeo3(Number(x.kwh))]));

  /** Factor del período: piezas dentro ÷ piezas del lote (1 exacto si cabe entero; sin piezas, por tiempo). */
  const factorDe = (l: VistaFilaLote, w: { a: Date; b: Date }): number => {
    if (esEntero(l)) return 1;
    const p = piezasLote.get(l.lote_id);
    const tot = p?.piezas_lote === null || p?.piezas_lote === undefined ? 0 : Number(p.piezas_lote);
    if (p && tot > 0) return Math.min(1, Number(p.piezas_ventana ?? 0) / tot);
    const i = ini(l)!.getTime();
    const f = (fin(l) ?? w.b).getTime();
    return f > i ? Math.min(1, (w.b.getTime() - w.a.getTime()) / (f - i)) : 1;
  };
  const avanceDe = (m2Total: number | null, prog: number | null): number | null =>
    m2Total !== null && prog ? Math.max(0, Math.min(100, Math.round((m2Total / prog) * 100))) : null;

  /** Dona: avance del lote al terminar el período. Terminado = 100; si sigue, lo hecho desde su inicio hasta ahí ÷ lo programado. */
  const avanceAlCierre = (l: VistaFilaLote, w: { a: Date; b: Date }): number | null => {
    if (l.fin_real && l.fin_real.getTime() <= hasta.getTime()) return 100;
    const entero = suma(m2Entero(l));
    if (entero === null || esEntero(l)) return avanceDe(entero, num(l.m2_programados));
    const p = piezasLote.get(l.lote_id);
    const tot = Number(p?.piezas_lote ?? 0);
    const i = ini(l)!.getTime();
    const f = (fin(l) ?? w.b).getTime();
    const hecho = tot > 0 ? Number(p?.piezas_hasta ?? 0) / tot : f > i ? (w.b.getTime() - i) / (f - i) : 1;
    return avanceDe(entero * Math.min(1, hecho), num(l.m2_programados));
  };

  /** Parte del avance hecha antes de que empiece el período (lotes que vienen de meses anteriores), en los mismos puntos que el avance. */
  const avancePrevioDe = (l: VistaFilaLote, w: { a: Date; b: Date }, avance: number | null): number | null => {
    if (avance === null) return null;
    const i = ini(l)!.getTime();
    if (i >= desde.getTime()) return 0;
    const p = piezasLote.get(l.lote_id);
    const hasta_ = Number(p?.piezas_hasta ?? 0);
    const frac = hasta_ > 0 ? (hasta_ - Number(p?.piezas_ventana ?? 0)) / hasta_ : (w.a.getTime() - i) / (w.b.getTime() - i);
    return Math.round(avance * Math.max(0, Math.min(1, frac)));
  };

  const activos = activosDe(lotes);
  const filas: FilaFlujo[] = [];
  const m2Lineas: (number | null)[] = [];
  for (let linea = 1; linea <= 6; linea++) {
    const estadoCalendario = estadoDominante(calendario, linea, desde, hasta);
    const delaLinea = activos.filter((x) => x.l.linea === linea);
    const p: FilaPiezas | undefined = piezas.find((x) => x.linea === linea);
    const ppmLinea = p && p.lecturas_con_piezas > 0 && p.piezas !== null ? Number(p.piezas) / (p.lecturas_con_piezas * 5) : null;
    const lotesMes: LoteMes[] = delaLinea.map(({ l, w }) => {
      const m2 = repartirM2(m2Entero(l), factorDe(l, w));
      const m2Total = suma(m2);
      const kwh = kwhLote.get(l.lote_id) ?? null;
      const avance = avanceAlCierre(l, w);
      return {
        loteId: l.lote_id, codigo: l.codigo, producto: l.producto ?? '', formato: l.formato ?? '', desde: w.a.toISOString(), hasta: w.b.toISOString(),
        m2, m2Total, kwh, kwhPorM2: razon(kwh, m2Total), avance, avancePrevio: avancePrevioDe(l, w, avance),
      };
    });
    const m2Mes = lotesMes.length ? sumaCalidades(lotesMes.map((x) => x.m2)) : null;
    const m2TotalMes = m2Mes ? suma(m2Mes) : null;
    const kwhTotalLinea = kwhLinea.has(linea) ? redondeo3(kwhLinea.get(linea)!) : null;
    m2Lineas.push(estadoCalendario === 'ACTIVA' ? m2TotalMes : null);
    const enLotes = lotesMes.reduce((a, x) => a + (x.kwh ?? 0), 0);
    const sinLote = kwhTotalLinea === null ? null : (Math.abs(redondeo3(kwhTotalLinea - enLotes)) < 0.05 ? 0 : redondeo3(kwhTotalLinea - enLotes));
    const elegidoAqui = loteElegidoId !== null && delaLinea.some((x) => x.l.lote_id === loteElegidoId);
    const nombrado = elegidoAqui ? delaLinea.find((x) => x.l.lote_id === loteElegidoId)! : delaLinea[0];
    const nombradoMes = nombrado ? lotesMes[delaLinea.indexOf(nombrado)] : undefined;

    let lote: LoteFlujo | null = null;
    let m2: M2Calidades | null = m2Mes;
    let m2Total: number | null = m2TotalMes;
    let kwh: number | null = kwhTotalLinea;
    let ppm = ppmLinea;
    let formato: string | null = nombrado?.l.formato ?? null;
    if (nombrado && nombradoMes) {
      const ceros = elegidoAqui ? cerosLote.get(nombrado.l.lote_id) ?? [] : unirCeros(delaLinea.map((x) => cerosLote.get(x.l.lote_id) ?? []));
      lote = {
        loteId: nombrado.l.lote_id, codigo: nombrado.l.codigo, producto: nombrado.l.producto ?? '', formato: nombrado.l.formato ?? '',
        estado: nombrado.l.estado, avancePct: nombradoMes.avance, avancePrevioPct: nombradoMes.avancePrevio, ceros,
      };
      if (elegidoAqui) {
        m2 = nombradoMes.m2;
        m2Total = nombradoMes.m2Total;
        kwh = nombradoMes.kwh;
        const pz = piezasLote.get(nombrado.l.lote_id);
        ppm = pz && Number(pz.lecturas_ventana) > 0 && pz.piezas_ventana !== null ? Number(pz.piezas_ventana) / (Number(pz.lecturas_ventana) * 5) : null;
        formato = nombrado.l.formato ?? null;
      }
    }
    filas.push({
      linea, estadoCalendario, activa: estadoCalendario === 'ACTIVA', ppm, formato, lote, m2, m2Total, kwh, kwhPorM2: razon(kwh, m2Total),
      lotesMes, sinLoteKwh: sinLote, loteElegidoId: elegidoAqui ? loteElegidoId : null,
    });
  }
  // Totales de planta: siempre en mes completo (todos los lotes), no cambian al elegir un lote
  const m2Tot = suma(m2Lineas);
  const kwhTot = suma(filas.filter((f) => f.activa).map((f) => (kwhLinea.has(f.linea) ? redondeo3(kwhLinea.get(f.linea)!) : null)));
  const flujo: Flujo = { filas, m2Total: m2Tot, kwhTotal: kwhTot, kwhPorM2Prom: razon(kwhTot, m2Tot), mesCerrado: cerrados.every(Boolean) };

  const diasMes = Math.round((finUltimo.getTime() - iniUltimo.getTime()) / DIA_MS);
  const cal: Calendario = { mes: claveMes(iniUltimo), diasMes, tramos: recortarCalendario(calendario, iniUltimo, finUltimo) };

  const filasLote: FilaLote[] = lotes.map((l) => {
    const c = cierreDe.get(l.lote_id);
    return {
      loteId: l.lote_id, codigo: l.codigo, linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '', estado: l.estado,
      m2Censados: c ? num(c.m2_censado) : (ini(l)! >= mesDesde ? m2EnCurso.get(l.lote_id) : null) ?? suma(mesesDe(l.lote_id).map((m) => num(m.m2))),
      m2Digitados: c ? suma(digitado(c)) : null,
      censado: c ? num(c.m2_censado) : null,
      digitado: c ? digitado(c) : null,
      kwhCeros: c ? num(c.kwh_ceros) : null,
      kwhMes: kwhCerosMes.get(l.lote_id) ?? null,
      kwhTraslado: trasladoKwh.get(l.lote_id) ?? null,
      trasladoMeses: trasladoKwh.has(l.lote_id) ? trasladoMeses(l) : [],
      version: c ? c.version : null,
      corrigeMotivo: c?.corrige_motivo ?? null,
      cerradoEn: iso(c?.cerrado_en),
      finTentativo: iso(l.fin_tentativo),
      finReal: iso(l.fin_real),
      ...m2Real(l.lote_id),
      inicioReal: iso(l.inicio_real), inicioVigente: iso(l.inicio_vigente), finVigente: iso(l.fin_vigente), produciendo: l.produciendo == null ? null : Boolean(l.produciendo),
      tramoAbiertoId: l.tramo_abierto_id,
    };
  });

  let programa: Programa | null = null;
  if (programaFila) {
    const [delPrograma, anteriores] = await Promise.all([repo.leerLotesPrograma(programaFila.programa_id, mesHasta), repo.leerLotesHeredados(mesHasta)]);
    const propios = new Set(delPrograma.map((l) => l.lote_id));
    const heredados = anteriores.filter((l) => !propios.has(l.lote_id));
    const filaDe = (l: VistaFilaLote): FilaPrograma => ({
      ...m2Real(l.lote_id),
      loteId: l.lote_id, codigo: l.codigo, estado: l.estado, m2Necesidad: num(l.m2_necesidad), productoId: l.producto_id, formatoId: l.formato_id,
      linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '',
      desde: iso(l.inicio_prog) ?? '', hasta: iso(l.fin_prog) ?? '',
      m2Meta: num(l.m2_programados), ppm: null, m2Stock: num(l.m2_stock), umbralPct: num(l.umbral_pct),
      m2Esperados: num(l.m2_esperados), duracionEstimadaH: num(l.duracion_estimada_h), finTentativo: iso(l.fin_tentativo),
      finReal: iso(l.fin_real), inicioReal: iso(l.inicio_real), inicioVigente: iso(l.inicio_vigente), finVigente: iso(l.fin_vigente), produciendo: l.produciendo == null ? null : Boolean(l.produciendo),
      mesOrigen: null,
    });
    programa = {
      programaId: programaFila.programa_id,
      mes: claveMes(iniUltimo),
      estado: programaFila.estado,
      confirmadoEn: iso(programaFila.confirmado_en),
      fechaLanzamiento: programaFila.fecha_lanzamiento ? programaFila.fecha_lanzamiento.toISOString().slice(0, 10) : null,
      turnosDia: num(programaFila.turnos_dia),
      horasTurno: num(programaFila.horas_turno),
      rendimientoPct: num(programaFila.rendimiento_pct),
      m2Total: num(programaFila.m2_total),
      // Heredados primero dentro de cada línea (el orden es estable)
      filas: [
        ...heredados.map((l): FilaPrograma => ({ ...filaDe(l), mesOrigen: claveMes(l.mes_origen), ...(l.programa_id === null ? {} : { programaId: l.programa_id }) })),
        ...delPrograma.map(filaDe),
      ].sort((a, b) => a.linea - b.linea),
    };
  }

  const [cat, sigMes] = await Promise.all([repo.leerCatalogo(), repo.leerSiguientesMes(finUltimo, sumarMes(finUltimo))]);
  const siguientesMes = sigMes.filter((l) => l.linea >= 1 && l.linea <= 6).map((l) => ({
    loteId: l.lote_id, codigo: l.codigo, linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '', desde: iso(l.inicio_vigente ?? l.inicio_prog) ?? '',
  }));
  const catalogo = { productos: cat.productos, formatos: cat.formatos.map((f) => ({ id: f.id, nombre: f.nombre, areaM2: num(f.area) })) };

  return { desde: desde.toISOString(), hasta: hasta.toISOString(), meses, flujo, calendario: cal, lotes: filasLote, programa, catalogo, siguientesMes, modificaciones: [] };
}

/** Detalle del lote para la interactividad de la vista (clic en la fila del Flujo). */
export async function leerDetalleLote(loteIdEntrada: unknown, entrada: { desde?: unknown; hasta?: unknown }, ahora: Date = new Date()): Promise<DetalleLote> {
  const texto = String(loteIdEntrada ?? '');
  if (!/^\d{1,9}$/.test(texto)) throw new ErrorProduccion(400, 'El identificador del lote no es válido.');
  const loteId = Number(texto);
  const sinPeriodo = (entrada.desde === undefined || entrada.desde === '') && (entrada.hasta === undefined || entrada.hasta === '');
  const { desde, hasta } = resolverPeriodo(entrada, ahora, sinPeriodo ? await repo.leerInicioUltimoLote(ahora) : null);
  const l = await repo.leerLote(loteId);
  if (!l) throw new ErrorProduccion(404, 'El lote no existe.');

  const iniPrimero = inicioMes(desde);
  const iniUltimo = inicioMes(new Date(hasta.getTime() - 1));
  const mesDesde = fechaMes(iniPrimero);
  const mesHasta = fechaMes(iniUltimo);
  // Ventana efectiva = período ∩ lote
  const li = ini(l);
  const lf = fin(l);
  const a = li ? Math.max(li.getTime(), desde.getTime()) : Infinity;
  const b = Math.min(lf ? lf.getTime() : hasta.getTime(), hasta.getTime());
  const hayVentana = b > a;

  const [cierres, loteMes, tramosM2, tramos, diasP, det, m2Abiertos] = await Promise.all([
    repo.leerCierres(), repo.leerLoteMes(mesDesde, mesHasta), repo.leerTramosM2(iniPrimero, sumarMes(iniUltimo)), repo.leerTramosLote(loteId),
    hayVentana ? repo.leerDiasPiezas(loteId, l.linea, new Date(a), new Date(b)) : Promise.resolve([]),
    // CEROS del lote, lecturas del periodo y kWh por día: una sola evaluación de las funciones de SQL
    repo.leerDetalleCeros(loteId, mesDesde, mesHasta, iniPrimero, sumarMes(iniUltimo), hayVentana ? { desde: new Date(a), hasta: new Date(b) } : null),
    repo.leerM2Abiertos(),
  ]);
  const { ceros, diasKwh: diasK, cerosLote } = det;

  const m2 = m2DelLote(cierres.find((c) => c.lote_id === loteId), tramosM2.find((t) => t.lote_id === loteId), loteMes.filter((m) => m.lote_id === loteId),
    num(m2Abiertos.find((x) => x.lote_id === loteId)?.m2));
  const m2Total = suma(m2);
  const prog = num(l.m2_programados);
  const avancePct = m2Total !== null && prog ? Math.max(0, Math.min(100, Math.round((m2Total / prog) * 100))) : null;

  const kwhDia = new Map(diasK.map((d) => [d.dia, d.energia_wh === null ? null : Number(d.energia_wh) / 1000]));
  const piezasDia = new Map(diasP.map((d) => [d.dia, d]));
  const claves = [...new Set([...kwhDia.keys(), ...piezasDia.keys()])].sort();

  return {
    lote: {
      loteId: l.lote_id, codigo: l.codigo, producto: l.producto ?? '', formato: l.formato ?? '', estado: l.estado, avancePct,
      ceros: cerosDe(cerosLote, loteId), linea: l.linea, inicio: iso(li), fin: iso(lf), m2Programados: prog,
    },
    tramos: tramos.map((t) => ({ numero: t.numero, formato: t.formato ?? '', inicio: iso(t.inicio_real), fin: iso(t.fin_real) })),
    ceros: ceros
      .map((c) => ({
        cero: c.cero, caja: c.caja, kwh: c.energia_wh === null ? null : Number(c.energia_wh) / 1000,
        horas: c.seg_marcha === null ? null : Number(c.seg_marcha) / 3600, arranques: num(c.arranques),
      }))
      .filter(marchó)
      .sort((x, y) => (y.kwh ?? -Infinity) - (x.kwh ?? -Infinity) || x.cero.localeCompare(y.cero)),
    dias: claves.map((dia) => {
      const p = piezasDia.get(dia);
      const piezas = p ? num(p.piezas) : null;
      return {
        dia, piezas, m2: p ? num(p.m2) : null, kwh: kwhDia.get(dia) ?? null,
        ppm: p && p.lecturas_con_piezas > 0 && piezas !== null ? piezas / (p.lecturas_con_piezas * 5) : null,
      };
    }),
  };
}

const MESES_PREPARADOS = 6;
const CADA_MS = 9 * 60_000; // antes de que venza lo guardado (10 min)
/** Deja listos en memoria los últimos meses terminados, uno por uno (el más reciente primero) */
export async function prepararMeses(ahora: Date = new Date()): Promise<void> {
  let hasta = inicioMes(ahora);
  for (let i = 0; i < MESES_PREPARADOS; i++) {
    const desde = inicioMes(new Date(hasta.getTime() - 1));
    await leerProduccion({ desde: desde.toISOString(), hasta: hasta.toISOString() }, ahora, true);
    hasta = desde;
  }
}
/** Solo con VX_PREPARAR_PRODUCCION=1 (servidor): en el PC de desarrollo no gasta CPU ni memoria de fondo */
export function iniciarPreparacionMeses(): NodeJS.Timeout | null {
  if (process.env.VX_PREPARAR_PRODUCCION !== '1') return null;
  let enMarcha = false;
  const vuelta = async () => {
    if (enMarcha) return;
    enMarcha = true;
    try {
      await prepararMeses();
    } catch (err) {
      console.warn(`Producción: no se prepararon los meses terminados (${err instanceof Error ? err.message : String(err)})`);
    } finally {
      enMarcha = false;
    }
  };
  void vuelta();
  const t = setInterval(() => void vuelta(), CADA_MS);
  t.unref();
  return t;
}
