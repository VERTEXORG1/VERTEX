import * as repo from './c3.repository';
import type { FilaCalendario, FilaCeroLote, FilaCierre, FilaLoteC3, FilaLoteMes, FilaPiezas, FilaTramoM2 } from './c3.repository';
import type {
  Calendario, DetalleLoteC3, EstadoCalendario, FilaFlujo, FilaLote, FilaPrograma, Flujo, LoteFlujo, M2Calidades, Programa,
  RespuestaProduccionC3, TramoCalendario,
} from './c3.types';

/** Tope del período pedido (días). */
export const MAX_DIAS_C3 = 62;
/** Colombia = UTC-5 (sin horario de verano): el mes de la planta empieza a las 05:00 UTC. */
const OFFSET_H = 5;
const H = 3_600_000;
const DIA_MS = 86_400_000;
const ESTADOS: EstadoCalendario[] = ['ACTIVA', 'PARO_PROGRAMADO', 'APAGADA_PROGRAMA'];

export class ErrorProduccionC3 extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorProduccionC3(400, `«${nombre}» debe ser una fecha ISO.`);
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  const [a, m, d] = valor.slice(0, 10).split('-').map(Number);
  const dia = new Date(Date.UTC(a, m - 1, d));
  // Rechaza días inexistentes (31 de febrero), que Date acepta desplazándolos
  if (Number.isNaN(f.getTime()) || dia.getUTCMonth() !== m - 1 || dia.getUTCDate() !== d) throw new ErrorProduccionC3(400, `«${nombre}» no es una fecha válida.`);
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
  if (!d || !h) throw new ErrorProduccionC3(400, 'Indique «desde» y «hasta» juntos, o ninguno para el mes en curso.');
  if (h.getTime() <= d.getTime()) throw new ErrorProduccionC3(400, '«hasta» debe ser posterior a «desde».');
  if ((h.getTime() - d.getTime()) / DIA_MS > MAX_DIAS_C3) throw new ErrorProduccionC3(400, `El período no puede pasar de ${MAX_DIAS_C3} días.`);
  return { desde: d, hasta: h };
}

const iso = (d: Date | null | undefined): string | null => (d ? d.toISOString() : null);
const num = (v: unknown): number | null => (v === null || v === undefined ? null : Number(v));
const suma = (xs: (number | null)[]): number | null => {
  const v = xs.filter((x): x is number => x !== null);
  return v.length ? v.reduce((a, b) => a + b, 0) : null;
};
const razon = (a: number | null, b: number | null): number | null => (a === null || b === null || b === 0 ? null : a / b);
const ini = (l: FilaLoteC3): Date | null => l.inicio_real ?? l.inicio_prog;
const fin = (l: FilaLoteC3): Date | null => l.fin_real ?? l.fin_prog;

function solape(l: FilaLoteC3, desde: Date, hasta: Date): number {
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

/** CEROS del lote por kWh descendente (nulos al final); horas = seg_marcha / 3600. */
export function cerosDe(filas: FilaCeroLote[], loteId: number): { cero: string; kwh: number | null; horas: number | null }[] {
  return filas
    .filter((c) => c.lote_id === loteId)
    .map((c) => ({ cero: c.cero, kwh: num(c.kwh), horas: c.seg_marcha === null ? null : Number(c.seg_marcha) / 3600 }))
    .sort((a, b) => (b.kwh ?? -Infinity) - (a.kwh ?? -Infinity) || a.cero.localeCompare(b.cero));
}

const censado = (c: FilaCierre): M2Calidades => [num(c.m2_censado_primera), num(c.m2_censado_segunda), num(c.m2_censado_rotura)];
const digitado = (c: FilaCierre): M2Calidades => [num(c.m2_digitado_primera), num(c.m2_digitado_segunda), num(c.m2_digitado_rotura)];

/** m² por calidad: cierre censado; si no, tramos; si no, [m2 de LoteMes, null, null]. */
export function m2DelLote(cierre: FilaCierre | undefined, tramos: FilaTramoM2 | undefined, meses: FilaLoteMes[]): M2Calidades {
  if (cierre) return censado(cierre);
  if (tramos) {
    const q: M2Calidades = [num(tramos.primera), num(tramos.segunda), num(tramos.rotura)];
    if (q.some((x) => x !== null)) return q;
  }
  return [suma(meses.map((m) => num(m.m2))), null, null];
}

export async function leerProduccionC3(entrada: { desde?: unknown; hasta?: unknown }, ahora: Date = new Date()): Promise<RespuestaProduccionC3> {
  const sinPeriodo = (entrada.desde === undefined || entrada.desde === '') && (entrada.hasta === undefined || entrada.hasta === '');
  const { desde, hasta } = resolverPeriodo(entrada, ahora, sinPeriodo ? await repo.leerInicioUltimoLote(ahora) : null);
  // El período es [desde, hasta): el último mes es el de `hasta` menos 1 ms
  const iniPrimero = inicioMes(desde);
  const iniUltimo = inicioMes(new Date(hasta.getTime() - 1));
  const finUltimo = sumarMes(iniUltimo);
  const inicios: Date[] = [];
  for (let m = iniPrimero; m.getTime() <= iniUltimo.getTime(); m = sumarMes(m)) inicios.push(m);
  const meses = inicios.map(claveMes);
  const mesDesde = fechaMes(iniPrimero);
  const mesHasta = fechaMes(iniUltimo);

  // Lote elegido por línea (mayor solape). Solo esos lotes necesitan sus CEROS: la consulta pesada va después de leer los lotes, en paralelo con el resto.
  const elegidoDeLinea = (lotes: FilaLoteC3[], linea: number) => lotes
    .filter((l) => l.linea === linea)
    .map((l) => ({ l, s: solape(l, desde, hasta) }))
    .filter((x) => x.s > 0)
    .sort((a, b) => b.s - a.s)[0]?.l;
  const pLotes = repo.leerLotes(iniPrimero, finUltimo);
  const pCeros = pLotes.then((ls) => {
    const ids = [1, 2, 3, 4, 5, 6].map((n) => elegidoDeLinea(ls, n)?.lote_id).filter((x): x is number => x !== undefined);
    return repo.leerCerosLotes(mesDesde, mesHasta, iniPrimero, finUltimo, ids);
  });
  const [lotes, loteMes, cierres, tramos, calendario, piezas, programaFila, cerrados, cerosLotes] = await Promise.all([
    pLotes,
    repo.leerLoteMes(mesDesde, mesHasta),
    repo.leerCierres(),
    repo.leerTramosM2(iniPrimero, finUltimo),
    repo.leerCalendario(iniUltimo, finUltimo),
    repo.leerPiezas(desde, hasta),
    repo.leerPrograma(mesHasta),
    Promise.all(inicios.map((m) => repo.mesCerrado(fechaMes(m)))),
    pCeros,
  ]);

  const cierreDe = new Map(cierres.map((c) => [c.lote_id, c]));
  const tramoDe = new Map(tramos.map((t) => [t.lote_id, t]));
  const mesesDe = (id: number) => loteMes.filter((m) => m.lote_id === id);
  const kwhDe = (id: number): number | null => suma(mesesDe(id).map((m) => num(m.kwh)));
  const m2Lote = (l: FilaLoteC3) => m2DelLote(cierreDe.get(l.lote_id), tramoDe.get(l.lote_id), mesesDe(l.lote_id));

  // Flujo: las 6 líneas
  const filas: FilaFlujo[] = [];
  for (let linea = 1; linea <= 6; linea++) {
    const estadoCalendario = estadoDominante(calendario, linea, desde, hasta);
    const elegido = elegidoDeLinea(lotes, linea);
    const p: FilaPiezas | undefined = piezas.find((x) => x.linea === linea);
    const ppm = p && p.lecturas_con_piezas > 0 && p.piezas !== null ? Number(p.piezas) / (p.lecturas_con_piezas * 5) : null;
    let lote: LoteFlujo | null = null;
    let m2: M2Calidades | null = null;
    let m2Total: number | null = null;
    let kwh: number | null = null;
    if (elegido) {
      m2 = m2Lote(elegido);
      m2Total = suma(m2);
      kwh = kwhDe(elegido.lote_id);
      const prog = num(elegido.m2_programados);
      const avance = m2Total !== null && prog ? Math.max(0, Math.min(100, Math.round((m2Total / prog) * 100))) : null;
      lote = {
        loteId: elegido.lote_id, codigo: elegido.codigo, producto: elegido.producto ?? '', formato: elegido.formato ?? '',
        estado: elegido.estado, avancePct: avance, ceros: cerosDe(cerosLotes, elegido.lote_id),
      };
    }
    filas.push({
      linea, estadoCalendario, activa: estadoCalendario === 'ACTIVA', ppm, formato: elegido?.formato ?? null, lote, m2, m2Total, kwh,
      kwhPorM2: razon(kwh, m2Total),
    });
  }
  const activas = filas.filter((f) => f.activa);
  const m2Tot = suma(activas.map((f) => f.m2Total));
  const kwhTot = suma(activas.map((f) => f.kwh));
  const flujo: Flujo = { filas, m2Total: m2Tot, kwhTotal: kwhTot, kwhPorM2Prom: razon(kwhTot, m2Tot), mesCerrado: cerrados.every(Boolean) };

  const diasMes = Math.round((finUltimo.getTime() - iniUltimo.getTime()) / DIA_MS);
  const cal: Calendario = { mes: claveMes(iniUltimo), diasMes, tramos: recortarCalendario(calendario, iniUltimo, finUltimo) };

  const filasLote: FilaLote[] = lotes.map((l) => {
    const c = cierreDe.get(l.lote_id);
    return {
      loteId: l.lote_id, codigo: l.codigo, linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '', estado: l.estado,
      m2Censados: c ? suma(censado(c)) : suma(mesesDe(l.lote_id).map((m) => num(m.m2))),
      m2Digitados: c ? suma(digitado(c)) : null,
      censado: c ? censado(c) : null,
      digitado: c ? digitado(c) : null,
      kwhCeros: c ? num(c.kwh_ceros) : null,
      version: c ? c.version : null,
      corrigeMotivo: c?.corrige_motivo ?? null,
      cerradoEn: iso(c?.cerrado_en),
      finTentativo: iso(l.fin_tentativo),
      tramoAbiertoId: l.tramo_abierto_id,
    };
  });

  let programa: Programa | null = null;
  if (programaFila) {
    const delPrograma = await repo.leerLotesPrograma(programaFila.programa_id);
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
      filas: delPrograma.map((l): FilaPrograma => ({
        loteId: l.lote_id, linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '',
        desde: iso(l.inicio_prog) ?? '', hasta: iso(l.fin_prog) ?? '',
        m2Meta: num(l.m2_programados), ppm: null, m2Stock: num(l.m2_stock), umbralPct: num(l.umbral_pct),
        m2Esperados: num(l.m2_esperados), duracionEstimadaH: num(l.duracion_estimada_h), finTentativo: iso(l.fin_tentativo),
      })),
    };
  }

  return { desde: desde.toISOString(), hasta: hasta.toISOString(), meses, flujo, calendario: cal, lotes: filasLote, programa, modificaciones: [] };
}

/** Detalle del lote para la interactividad del C3 (clic en la fila del Flujo). */
export async function leerDetalleLoteC3(loteIdEntrada: unknown, entrada: { desde?: unknown; hasta?: unknown }, ahora: Date = new Date()): Promise<DetalleLoteC3> {
  const texto = String(loteIdEntrada ?? '');
  if (!/^\d{1,9}$/.test(texto)) throw new ErrorProduccionC3(400, 'El identificador del lote no es válido.');
  const loteId = Number(texto);
  const sinPeriodo = (entrada.desde === undefined || entrada.desde === '') && (entrada.hasta === undefined || entrada.hasta === '');
  const { desde, hasta } = resolverPeriodo(entrada, ahora, sinPeriodo ? await repo.leerInicioUltimoLote(ahora) : null);
  const l = await repo.leerLote(loteId);
  if (!l) throw new ErrorProduccionC3(404, 'El lote no existe.');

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

  const [cierres, loteMes, tramosM2, tramos, diasP, det] = await Promise.all([
    repo.leerCierres(), repo.leerLoteMes(mesDesde, mesHasta), repo.leerTramosM2(iniPrimero, sumarMes(iniUltimo)), repo.leerTramosLote(loteId),
    hayVentana ? repo.leerDiasPiezas(loteId, l.linea, new Date(a), new Date(b)) : Promise.resolve([]),
    // CEROS del lote, lecturas del periodo y kWh por día: una sola evaluación de las funciones de SQL
    repo.leerDetalleCeros(loteId, mesDesde, mesHasta, iniPrimero, sumarMes(iniUltimo), hayVentana ? { desde: new Date(a), hasta: new Date(b) } : null),
  ]);
  const { ceros, diasKwh: diasK, cerosLote } = det;

  const m2 = m2DelLote(cierres.find((c) => c.lote_id === loteId), tramosM2.find((t) => t.lote_id === loteId), loteMes.filter((m) => m.lote_id === loteId));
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
