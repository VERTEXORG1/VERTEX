import { createHash } from 'node:crypto';
import * as repo from './mantenimiento.repository';
import type { FilaCiclo, FilaOrden, FilaUbicacion } from './mantenimiento.repository';
import { leerExcelSap, MSG_NO_XLSX as MSG_NO_XLSX_HOJA } from './cargaSap';
import { compararHoja, errorDeFila, leerHojaRepuestos, precioIgual } from './repuestosHoja';
import type { Cambiado, Comparacion, Nuevo, RepuestoBase } from './repuestosHoja';
import type {
  CicloCero, ColumnaOrden, GrupoMapa, KpiFila, OrdenMant, RespuestaCargaSap, RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia,
} from './mantenimiento.types';

/** Tope del periodo pedido (dias), igual que /api/periodo. */
export const MAX_DIAS = 366;
/** Tolerancia de preventivo (dias) si sistema.Parametros no trae PREVENTIVO_TOLERANCIA_DIAS. */
export const TOLERANCIA_DEFECTO_DIAS = 7;
/** Sin periodo («ahora»), las ordenes cerradas se buscan en esta ventana (las abiertas salen siempre). */
export const VENTANA_ORDENES_AHORA_DIAS = 30;
/** Colombia = UTC-5 (sin horario de verano): el mes de la planta empieza a las 05:00 UTC. */
const OFFSET_COLOMBIA_H = 5;
const DIA_MS = 86_400_000;

export class ErrorMantenimiento extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export interface EntradaMantenimiento {
  desde?: unknown;
  hasta?: unknown;
}

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorMantenimiento(400, `«${nombre}» debe ser una fecha ISO.`);
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  if (Number.isNaN(f.getTime())) throw new ErrorMantenimiento(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

/** Corte = `hasta` (exclusivo) o ahora. Devuelve tambien `desde` para filtrar ordenes. */
export function resolverPeriodo(entrada: EntradaMantenimiento, ahora: Date) {
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) return { desde: new Date(ahora.getTime() - VENTANA_ORDENES_AHORA_DIAS * DIA_MS), hasta: ahora, esAhora: true };
  if (!d || !h) throw new ErrorMantenimiento(400, 'Indique «desde» y «hasta» juntos, o ninguno para «ahora».');
  if (d >= h) throw new ErrorMantenimiento(400, '«desde» debe ser anterior a «hasta».');
  if (h.getTime() - d.getTime() > MAX_DIAS * DIA_MS) throw new ErrorMantenimiento(400, `El periodo no puede superar ${MAX_DIAS} días.`);
  return { desde: d, hasta: h, esAhora: false };
}

/** Mes de la planta (hora de Colombia) que contiene el instante inmediatamente anterior al corte. */
export function mesDelCorte(corte: Date): { mes: string; desde: Date; hasta: Date } {
  const local = new Date(corte.getTime() - 1 - OFFSET_COLOMBIA_H * 3_600_000);
  return limitesMes(local.getUTCFullYear(), local.getUTCMonth() + 1);
}

function limitesMes(anio: number, mes1: number) {
  return {
    mes: `${anio}-${String(mes1).padStart(2, '0')}`,
    desde: new Date(Date.UTC(anio, mes1 - 1, 1, OFFSET_COLOMBIA_H)),
    hasta: new Date(Date.UTC(anio, mes1, 1, OFFSET_COLOMBIA_H)),
  };
}

export function romano(n: number): string {
  const t: [number, string][] = [[1000, 'M'], [900, 'CM'], [500, 'D'], [400, 'CD'], [100, 'C'], [90, 'XC'], [50, 'L'], [40, 'XL'], [10, 'X'], [9, 'IX'], [5, 'V'], [4, 'IV'], [1, 'I']];
  let r = '';
  let x = Math.max(1, Math.floor(n));
  for (const [v, s] of t) while (x >= v) { r += s; x -= v; }
  return r;
}

const iso = (d: Date | null | undefined) => (d ? d.toISOString() : null);
const redondear = (n: number, dec: number) => Math.round(n * 10 ** dec) / 10 ** dec;
const num = (v: unknown): number | null => (v === null || v === undefined || Number.isNaN(Number(v)) ? null : Number(v));

/** Grupo del mapa: lugar con linea -> L#; Banco 1/2 -> B1/B2; si no, la linea de la conexion; si no, Disponibles. */
export function grupoDe(u: FilaUbicacion | undefined): { grupo: GrupoMapa; linea: number | null } {
  if (!u) return { grupo: 'DISP', linea: null };
  const nombre = (u.lugar_nombre ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const linea = num(u.lugar_linea);
  if (linea !== null && linea >= 1 && linea <= 6) return { grupo: `L${linea}` as GrupoMapa, linea };
  if (/banco\s*1/.test(nombre)) return { grupo: 'B1', linea: null };
  if (/banco\s*2/.test(nombre)) return { grupo: 'B2', linea: null };
  const m = /(\d+)/.exec(u.conn_linea_codigo ?? '');
  const l = m ? Number(m[1]) : null;
  if (l !== null && l >= 1 && l <= 6) return { grupo: `L${l}` as GrupoMapa, linea: l };
  return { grupo: 'DISP', linea: null };
}

/** Corte efectivo = min(hasta, ultima llegada de la planta en el mes + 1 ms, porque el SQL usa «< corte»). Sin lecturas: hasta. */
export function corteEfectivo(hasta: Date, ultima: Date | null): Date {
  if (!ultima) return hasta;
  const t = ultima.getTime() + 1;
  return t < hasta.getTime() ? new Date(t) : hasta;
}

/** Dia de calendario de Colombia (UTC-5) de un instante, como numero de dia. */
const diaColombia = (d: Date) => Math.floor((d.getTime() - OFFSET_COLOMBIA_H * 3_600_000) / DIA_MS);

/**
 * Un CERO al corte. P = ultimo preventivo que reinicia; S = fecha_ultima_sap de la orden SAP mas reciente confirmada (solo si S < corte).
 * - P y (sin S o S <= P + tolerancia): SAP y VERTEX arrancan en P, sin dias sin medir.
 * - Si no, con S: sapInicio = S; vertexInicio = max(S, primera medicion); diasSinMedir = dias de Colombia entre ambos.
 * - Sin P ni S: sapInicio null y el inicio del plan / primera lectura como siempre.
 * Las horas reales se suman desde vertexInicio; el calendario cuenta desde sapInicio (sin el, desde vertexInicio).
 */
export function calcularCero(f: FilaCiclo, u: FilaUbicacion | undefined, corte: Date): CicloCero {
  const P = f.prev_ultimo ?? null;
  const S = f.sap_ultima && f.sap_ultima.getTime() < corte.getTime() ? f.sap_ultima : null;
  const tolDias = num(f.tolerancia_dias) ?? TOLERANCIA_DEFECTO_DIAS;
  const primera = f.primera ?? null;
  let sapInicio: Date | null;
  let vertexInicio: Date | null;
  let diasSinMedir = 0;
  if (P && (!S || S.getTime() <= P.getTime() + tolDias * DIA_MS)) {
    sapInicio = P;
    vertexInicio = P;
  } else if (S) {
    sapInicio = S;
    vertexInicio = primera && primera.getTime() > S.getTime() ? primera : S;
    diasSinMedir = Math.max(0, diaColombia(vertexInicio) - diaColombia(S));
  } else {
    sapInicio = null;
    vertexInicio = primera && f.plan_desde ? (primera > f.plan_desde ? primera : f.plan_desde) : primera ?? f.plan_desde;
  }
  const calInicio = sapInicio ?? vertexInicio;
  const planDias = num(f.plan_cada_dias);
  const cadaHoras = num(f.plan_cada_horas) ?? (planDias !== null ? planDias * 24 : null);
  const horasCiclo = vertexInicio ? redondear((num(f.seg_ciclo) ?? 0) / 3600, 1) : null;
  // Ritmo = promedio de horas de marcha por dia de TODO el ciclo (horas sin redondear / dias desde vertexInicio hasta el corte).
  const diasTranscurridos = vertexInicio ? (corte.getTime() - vertexInicio.getTime()) / DIA_MS : 0;
  const ritmoHorasDia = vertexInicio && horasCiclo !== null && diasTranscurridos > 0
    ? redondear((num(f.seg_ciclo) ?? 0) / 3600 / diasTranscurridos, 2)
    : null;
  const horasCalendario = calInicio ? redondear(Math.max(0, corte.getTime() - calInicio.getTime()) / 3_600_000, 1) : null;
  const diasCiclo = calInicio ? Math.max(0, Math.floor((corte.getTime() - calInicio.getTime()) / DIA_MS)) : null;
  // Orden SAP confirmada y abierta: manda su fecha programada y el intervalo S -> programada; si no, inicio + dias del plan.
  const progAbierta = S && f.sap_abierta_prog ? f.sap_abierta_prog : null;
  const cadaDias = progAbierta && S ? Math.round((progAbierta.getTime() - S.getTime()) / DIA_MS) : planDias;
  const sap = progAbierta ?? (calInicio && planDias !== null ? new Date(calInicio.getTime() + planDias * DIA_MS) : null);
  let fechaHoras: Date | null = null;
  if (ritmoHorasDia && ritmoHorasDia > 0 && cadaHoras !== null && horasCiclo !== null) {
    const faltan = Math.max(0, cadaHoras - horasCiclo);
    fechaHoras = new Date(corte.getTime() + (faltan / ritmoHorasDia) * DIA_MS);
  }
  // Proyeccion hacia adelante; si SAP ya paso no se conocen las horas de ese dia -> null.
  const horasAlSap = sap && sap.getTime() > corte.getTime() && ritmoHorasDia !== null && horasCiclo !== null
    ? redondear(horasCiclo + ritmoHorasDia * ((sap.getTime() - corte.getTime()) / DIA_MS), 1)
    : null;
  const { grupo, linea } = grupoDe(u);
  return {
    cero: f.codigo,
    pendientes: num(f.pendientes) ?? 0,
    equipoNum: Number(f.equipo_num),
    grupo,
    linea,
    caja: u?.caja_codigo ?? null,
    rol: u?.rol ?? null,
    cicloNumero: 1 + (num(f.n_reinicios) ?? 0),
    cicloRomano: romano(1 + (num(f.n_reinicios) ?? 0)),
    cicloInicio: iso(vertexInicio),
    diasCiclo,
    horasCalendario,
    cadaDias,
    horasCiclo,
    cadaHoras,
    ritmoHorasDia,
    sapInicio: iso(sapInicio),
    vertexInicio: iso(vertexInicio),
    diasSinMedir,
    fechaSap: iso(sap),
    fechaHoras: iso(fechaHoras),
    horasAlSap,
  };
}

export function columnaOrden(o: Pick<FilaOrden, 'estado' | 'espera_repuesto_min' | 'llegada_lugar_en' | 'regreso_en'>): ColumnaOrden {
  if (o.estado === 'CERRADA' || o.estado === 'ANULADA') return 'CERRADA';
  if ((num(o.espera_repuesto_min) ?? 0) > 0 && !o.regreso_en) return 'ESPERANDO REPUESTO';
  if (o.llegada_lugar_en && !o.regreso_en) return 'EN BANCO';
  return 'ABIERTA';
}

export function armarOrden(o: FilaOrden): OrdenMant {
  const trabajo = num(o.trabajo_min);
  return {
    intervencion_num: o.intervencion_num,
    numeroSap: o.numero_sap ?? null,
    cero: o.cero ?? '',
    tipo: o.tipo ?? '',
    columna: columnaOrden(o),
    lugar: o.lugar ?? null,
    horas: trabajo === null ? null : redondear(trabajo / 60, 2),
    inicio: iso(o.fecha_inicio ?? o.retirado_en),
    fin: iso(o.fecha_fin ?? o.regreso_en),
    enPeriodo: o.en_periodo === undefined || o.en_periodo === null ? true : Boolean(o.en_periodo),
    especialidad: o.especialidad === 'ELECTRICA' || o.especialidad === 'MECANICA' ? o.especialidad : null,
    sap: null,
    hitos: {
      retiradoEn: iso(o.retirado_en),
      llegadaLugarEn: iso(o.llegada_lugar_en),
      lugar: o.lugar ?? null,
      esperaRepuestoMin: num(o.espera_repuesto_min),
      trabajoMin: trabajo,
      regresoEn: iso(o.regreso_en),
      prioridad: o.prioridad ?? null,
    },
  };
}

/**
 * Ordenes con su comparacion SAP/VERTEX. Vencida y abierta: horas reales de marcha del CERO desde vertexInicio hasta el fin del dia SAP (una sola consulta para todas);
 * futura: proyeccion al ritmo actual; cerrada: las horas que quedaron guardadas al ejecutarla.
 */
async function armarOrdenes(filas: FilaOrden[], ceros: CicloCero[], corte: Date): Promise<OrdenMant[]> {
  const porCodigo = new Map(ceros.map((c) => [c.cero, c]));
  const out = filas.map(armarOrden);
  const pasadas: { idx: number; equipo_num: number; desde: Date; hasta: Date }[] = [];
  filas.forEach((f, i) => {
    const c = f.cero ? porCodigo.get(f.cero) : undefined;
    if (!f.fecha_programada_sap || !c || f.estado === 'ANULADA') return;
    const fechaSap = new Date(f.fecha_programada_sap.getTime() + OFFSET_COLOMBIA_H * 3_600_000);
    const cerrada = f.estado === 'CERRADA';
    const fechaHoras = cerrada ? null : c.fechaHoras;
    let horasEseDia: number | null = null;
    let proyectada = false;
    if (cerrada) {
      const h = num(f.horas_reales_al_ejecutar);
      horasEseDia = h === null ? null : redondear(h, 1);
    } else if (fechaSap.getTime() > corte.getTime()) {
      proyectada = true;
      if (c.horasCiclo !== null && c.ritmoHorasDia !== null) horasEseDia = redondear(c.horasCiclo + c.ritmoHorasDia * ((fechaSap.getTime() - corte.getTime()) / DIA_MS), 1);
    } else if (c.vertexInicio && f.equipo_num !== null && f.equipo_num !== undefined) {
      const desde = new Date(c.vertexInicio);
      const hasta = new Date(Math.min(fechaSap.getTime() + DIA_MS, corte.getTime()));
      if (hasta.getTime() > desde.getTime()) pasadas.push({ idx: i, equipo_num: Number(f.equipo_num), desde, hasta });
    }
    out[i].sap = {
      fechaSap: fechaSap.toISOString(),
      fechaUltima: f.fecha_ultima_sap ? new Date(f.fecha_ultima_sap.getTime() + OFFSET_COLOMBIA_H * 3_600_000).toISOString() : null,
      horasEseDia,
      proyectada,
      fechaHoras,
      diferenciaDias: fechaHoras ? Math.round((new Date(fechaHoras).getTime() - fechaSap.getTime()) / DIA_MS) : null,
    };
  });
  const seg = await repo.leerHorasHasta(pasadas);
  for (const p of pasadas) {
    const sap = out[p.idx].sap;
    if (sap) sap.horasEseDia = redondear((seg.get(p.idx) ?? 0) / 3600, 1);
  }
  return out;
}

/** Horas y dias del ciclo de UN CERO al corte `hasta` (sin pasar de ahora): mismo corte y calcularCero que leerMantenimiento. */
export async function cicloDeCero(equipoNum: number, hasta: Date, ahora: Date = new Date()): Promise<{ horasCiclo: number | null; diasCiclo: number | null }> {
  const tope = hasta.getTime() > ahora.getTime() ? ahora : hasta;
  const m = mesDelCorte(tope);
  const ultima = await repo.leerUltimaLlegada(m.desde, tope < m.hasta ? tope : m.hasta);
  const corte = corteEfectivo(tope, ultima);
  const filas = await repo.leerCicloDe(corte, equipoNum);
  if (!filas[0]) return { horasCiclo: null, diasCiclo: null };
  const c = calcularCero(filas[0], undefined, corte);
  return { horasCiclo: c.horasCiclo, diasCiclo: c.diasCiclo };
}

export async function leerMantenimiento(entrada: EntradaMantenimiento, ahora: Date = new Date()): Promise<RespuestaMantenimiento> {
  const { desde, hasta } = resolverPeriodo(entrada, ahora);
  const m = mesDelCorte(hasta);
  const finMes = hasta < m.hasta ? hasta : m.hasta;
  // Los ciclos arrancan con el ultimo instante sin atraso (inmediato) mientras se revisa si una lectura atrasada llego despues; si llego, se repiten
  const tentativo = corteEfectivo(hasta, await repo.leerUltimaSinAtraso(m.desde, finMes));
  const [ultima, ciclosTent, ubicTent, cerrado, ordenes, repuestos, personal] = await Promise.all([
    repo.leerUltimaLlegada(m.desde, finMes),
    repo.leerCiclos(tentativo),
    repo.leerUbicaciones(tentativo),
    repo.mesCerrado(`${m.mes}-01`),
    repo.leerOrdenes(desde, hasta),
    repo.leerRepuestos(m.desde, m.hasta),
    repo.leerPersonal(),
  ]);
  const corte = corteEfectivo(hasta, ultima);
  const [ciclos, ubic] = corte.getTime() === tentativo.getTime() ? [ciclosTent, ubicTent] : await Promise.all([repo.leerCiclos(corte), repo.leerUbicaciones(corte)]);
  const porNum = new Map(ubic.map((u) => [Number(u.equipo_num), u]));
  const cerosOut = ciclos.map((f) => calcularCero(f, porNum.get(Number(f.equipo_num)), corte));
  return {
    corte: corte.toISOString(),
    mesCerrado: cerrado,
    ceros: cerosOut,
    ordenes: await armarOrdenes(ordenes, cerosOut, corte),
    repuestos: repuestos.map((r) => {
      const hayInterv = (num(r.intervenciones_mes) ?? 0) > 0;
      return {
        codigo: r.codigo,
        nombre: r.nombre,
        tipoComponente: r.tipo_componente ?? null,
        usadosMes: hayInterv ? num(r.usados) ?? 0 : null,
        vecesSinExistencia: hayInterv ? num(r.sin_existencia) ?? 0 : null,
      };
    }),
    personal: personal.map((p) => ({ codigo: p.codigo, rol: p.rol ?? null, especialidad: p.especialidad ?? null })),
  };
}

// ---------------------------------------------------------------- KPI

function filaKpi(etiqueta: string, horas: number | null, fallas: number, mttrH: number[], prev: boolean[] | null): KpiFila {
  return {
    etiqueta,
    horasMarcha: horas === null ? null : redondear(horas, 1),
    fallas,
    mtbf: horas !== null && fallas > 0 ? redondear(horas / fallas, 1) : null,
    mttr: mttrH.length ? redondear(mttrH.reduce((a, b) => a + b, 0) / mttrH.length, 1) : null,
    preventivoATiempo: prev && prev.length ? redondear((prev.filter(Boolean).length / prev.length) * 100, 1) : null,
  };
}

export function resolverMes(mes: unknown, nombre = 'mes') {
  if (typeof mes !== 'string' || !/^\d{4}-(0[1-9]|1[0-2])$/.test(mes)) throw new ErrorMantenimiento(400, `«${nombre}» debe tener la forma AAAA-MM.`);
  return limitesMes(Number(mes.slice(0, 4)), Number(mes.slice(5, 7)));
}

/** Rango del KPI: desde/hasta (hasta exclusivo, maximo MAX_DIAS) o, si no vienen, el mes AAAA-MM. */
export function resolverRangoKpi(e: { mes?: unknown; desde?: unknown; hasta?: unknown }): { desde: Date; hasta: Date } {
  const hayRango = (e.desde !== undefined && e.desde !== '') || (e.hasta !== undefined && e.hasta !== '');
  if (!hayRango) {
    if (e.mes === undefined || e.mes === '') throw new ErrorMantenimiento(400, 'Indique «desde» y «hasta», o «mes» (AAAA-MM).');
    const m = resolverMes(e.mes);
    return { desde: m.desde, hasta: m.hasta };
  }
  const d = fechaIso(e.desde, 'desde');
  const h = fechaIso(e.hasta, 'hasta');
  if (!d || !h) throw new ErrorMantenimiento(400, 'Indique «desde» y «hasta» juntos.');
  if (d >= h) throw new ErrorMantenimiento(400, '«desde» debe ser anterior a «hasta».');
  if (h.getTime() - d.getTime() > MAX_DIAS * DIA_MS) throw new ErrorMantenimiento(400, `El periodo no puede superar ${MAX_DIAS} días.`);
  return { desde: d, hasta: h };
}

/** Codigo de causa de falla (CausasParo.es_falla = 1) o null; 400 si no existe. */
async function validarCausa(causa: unknown): Promise<string | null> {
  if (causa === undefined || causa === null || causa === '') return null;
  if (typeof causa !== 'string' || !(await repo.existeCausaFalla(causa.trim()))) throw new ErrorMantenimiento(400, 'La causa indicada no es un tipo de falla.');
  return causa.trim();
}

type FilaPrev = Awaited<ReturnType<typeof repo.leerPreventivosMes>>[number];
const validoPrev = (p: FilaPrev) => Boolean(p.fecha_programada || (p.fecha_ultima_sap && p.cada_dias !== null) || ((p.prev_fin ?? p.plan_desde) && p.cada_dias !== null));
/** ¿El preventivo se hizo a tiempo? (limite = fecha programada de SAP, o ultima SAP / cierre previo / plan + dias del plan, mas la tolerancia). */
function aTiempoCon(tolerancia: number) {
  return (p: FilaPrev): boolean => {
    const limite = p.fecha_programada
      ? p.fecha_programada.getTime()
      : p.fecha_ultima_sap && p.cada_dias !== null
        ? p.fecha_ultima_sap.getTime() + Number(p.cada_dias) * DIA_MS
        : (p.prev_fin ?? p.plan_desde) && p.cada_dias !== null
          ? ((p.prev_fin ?? p.plan_desde) as Date).getTime() + Number(p.cada_dias) * DIA_MS
          : NaN;
    return p.fecha_fin.getTime() <= limite + tolerancia * DIA_MS;
  };
}

export async function leerKpi(entrada: { mes?: unknown; desde?: unknown; hasta?: unknown; causa?: unknown }): Promise<RespuestaKpi> {
  const m = resolverRangoKpi(entrada);
  const causa = await validarCausa(entrada.causa);
  const [horas, fallas, mttr, preventivos, tol, ubic, causas] = await Promise.all([
    repo.leerHorasMes(m.desde, m.hasta),
    repo.leerFallasMes(m.desde, m.hasta, causa),
    repo.leerMttrMes(m.desde, m.hasta),
    repo.leerPreventivosMes(m.desde, m.hasta),
    repo.leerToleranciaDias(m.hasta),
    repo.leerUbicaciones(new Date(m.hasta.getTime() - 1)),
    repo.leerCausasFalla(m.desde, m.hasta),
  ]);
  const lineaDe = (n: number | null) => (n === null ? null : grupoDe(ubic.find((u) => Number(u.equipo_num) === Number(n))).linea);
  // D-07: horas y fallas van a la linea donde estaba el CERO en ese momento; sin ese dato, la del cierre del rango.
  const lineaFila = (f: { equipo_num: number | null; linea?: number | null }) => (f.linea == null ? lineaDe(f.equipo_num) : Number(f.linea));
  const aTiempo = aTiempoCon(tol ?? 0);
  const prevValidos = preventivos.filter(validoPrev);

  const totalH = horas.length ? horas.reduce((a, h) => a + Number(h.seg), 0) / 3600 : null;
  const planta = filaKpi('Planta', totalH, fallas.reduce((a, f) => a + Number(f.fallas), 0), mttr.map((x) => Number(x.horas)),
    prevValidos.length ? prevValidos.map(aTiempo) : null);

  const porLinea: KpiFila[] = [];
  for (let l = 1; l <= 6; l++) {
    const hs = horas.filter((h) => lineaFila(h) === l);
    const pv = prevValidos.filter((p) => lineaDe(p.equipo_num) === l);
    porLinea.push(filaKpi(`L${l}`, horas.length ? hs.reduce((a, h) => a + Number(h.seg), 0) / 3600 : null,
      fallas.filter((f) => lineaFila(f) === l).reduce((a, f) => a + Number(f.fallas), 0),
      mttr.filter((x) => lineaDe(x.equipo_num) === l).map((x) => Number(x.horas)), pv.length ? pv.map(aTiempo) : null));
  }

  // Todos los CEROS (ubicaciones) mas los que solo aparezcan en las horas; sin horas en el rango = 0 h (con datos) o null (sin datos).
  const segPorNum = new Map<number, number>();
  for (const h of horas) segPorNum.set(Number(h.equipo_num), (segPorNum.get(Number(h.equipo_num)) ?? 0) + Number(h.seg));
  const ceros = new Map<number, string>(ubic.map((u) => [Number(u.equipo_num), u.codigo]));
  for (const h of horas) if (!ceros.has(Number(h.equipo_num))) ceros.set(Number(h.equipo_num), h.codigo);
  const porCero = [...ceros]
    .map(([n, codigo]) => ({ n, codigo, seg: segPorNum.get(n) ?? 0 }))
    .sort((a, b) => b.seg - a.seg || a.codigo.localeCompare(b.codigo))
    .map(({ n, codigo, seg }) => {
      const pv = prevValidos.filter((p) => p.equipo_num !== null && Number(p.equipo_num) === n);
      return filaKpi(codigo, horas.length ? seg / 3600 : null,
        fallas.filter((f) => f.equipo_num !== null && Number(f.equipo_num) === n).reduce((a, f) => a + Number(f.fallas), 0),
        mttr.filter((x) => x.equipo_num !== null && Number(x.equipo_num) === n).map((x) => Number(x.horas)), pv.length ? pv.map(aTiempo) : null);
    });
  return {
    desde: m.desde.toISOString(),
    hasta: m.hasta.toISOString(),
    causa,
    planta,
    porLinea,
    porCero,
    causas: causas.map((c) => ({ codigo: c.codigo, nombre: c.nombre, fallas: Number(c.fallas) })),
  };
}

const mesColombia = (d: Date) => new Date(d.getTime() - OFFSET_COLOMBIA_H * 3_600_000).toISOString().slice(0, 7);

/** Planta, los 6 meses hasta `hasta` (AAAA-MM), del mas antiguo al mas reciente: horas en una sola consulta (mes de Colombia). Mes sin lecturas: horas null. */
export async function leerTendencia(entrada: { hasta?: unknown; causa?: unknown }): Promise<RespuestaTendencia> {
  const fin = resolverMes(entrada.hasta, 'hasta');
  const causa = await validarCausa(entrada.causa);
  const anio = Number(fin.mes.slice(0, 4));
  const mes0 = Number(fin.mes.slice(5, 7)) - 1;
  const meses = [5, 4, 3, 2, 1, 0].map((k) => new Date(Date.UTC(anio, mes0 - k, 1)).toISOString().slice(0, 7));
  const desde = new Date(Date.UTC(anio, mes0 - 5, 1, OFFSET_COLOMBIA_H));
  const [horas, fallas, mttr, preventivos, tol] = await Promise.all([
    repo.leerHorasTendencia(desde, fin.hasta),
    repo.leerFallasTendencia(desde, fin.hasta, causa),
    repo.leerMttrMes(desde, fin.hasta),
    repo.leerPreventivosMes(desde, fin.hasta),
    repo.leerToleranciaDias(fin.hasta),
  ]);
  const aTiempo = aTiempoCon(tol ?? 0);
  return {
    meses: meses.map((mes) => {
      const h = horas.find((x) => x.mes === mes);
      const pv = preventivos.filter((p) => validoPrev(p) && mesColombia(p.fecha_fin) === mes);
      const { etiqueta: _e, ...fila } = filaKpi(mes, h ? Number(h.seg) / 3600 : null,
        fallas.filter((x) => x.mes === mes).reduce((a, x) => a + Number(x.fallas), 0),
        mttr.filter((x) => x.fin && mesColombia(x.fin) === mes).map((x) => Number(x.horas)), pv.length ? pv.map(aTiempo) : null);
      return { mes, ...fila };
    }),
  };
}

// ---------------------------------------------------------------- Carga del Excel de SAP

const MSG_NO_XLSX = 'El archivo no es un Excel .xlsx. Ábralo en Excel y guárdelo como .xlsx.';

/**
 * Lee el .xlsx, reune TODOS los errores (archivo y base) y, si no hay ninguno, ejecuta los procedimientos en una transaccion:
 * confirmar=1 guarda y confirma; confirmar=0 deshace siempre (vista previa).
 */
export async function cargarSap(archivo: unknown, confirmar: boolean, actorId: string, ip: string | null): Promise<RespuestaCargaSap> {
  if (!Buffer.isBuffer(archivo) || archivo.length === 0) throw new ErrorMantenimiento(400, MSG_NO_XLSX);
  const lect = await leerExcelSap(archivo);
  const base: RespuestaCargaSap = {
    guardado: false, encontradas: lect.encontradas, reconocidas: lect.reconocidas, faltan: lect.faltan, errores: [...lect.errores], filas: lect.filas, avisos: [],
  };
  if (lect.faltan.length) return { ...base, filas: [], errores: [] };
  if (!lect.filas.length && !lect.errores.length) base.errores.push({ fila: null, motivo: 'El archivo no tiene filas con datos.' });
  if (lect.filas.length) {
    const [ceros, existentes] = await Promise.all([repo.leerCodigosCero(), repo.leerNumerosSapExistentes(lect.filas.map((x) => x.numeroSap))]);
    for (const x of lect.filas) {
      if (!ceros.has(x.cero)) base.errores.push({ fila: x.fila, motivo: `El equipo ${x.cero} no existe como CERO.` });
      if (existentes.has(x.numeroSap)) base.errores.push({ fila: x.fila, motivo: `El número SAP ${x.numeroSap} ya existe en VERTEX.` });
    }
  }
  base.errores.sort((a, b) => (a.fila ?? 0) - (b.fila ?? 0));
  if (base.errores.length) return base;
  const filasJson = JSON.stringify(lect.filas.map((x) => ({
    fila: x.fila, numero_sap: x.numeroSap, equipo: x.cero, fecha_programada: x.fechaProgramada, fecha_ultima_sap: x.fechaUltima, tipo: x.especialidad, descripcion: x.descripcion,
  })));
  try {
    const r = await repo.ejecutarCargaSap({ filasJson, hash: createHash('sha256').update(archivo).digest(), actorId, ip, confirmar });
    return { ...base, guardado: confirmar, avisos: r.avisos };
  } catch (err) {
    const status = (err as { status?: unknown } | null)?.status;
    if (err instanceof Error && (status === 400 || status === 409)) {
      const m = /Fila (\d+)/.exec(err.message) ?? /filas (\d+)/.exec(err.message);
      return { ...base, errores: [{ fila: m ? Number(m[1]) : null, motivo: err.message }] };
    }
    throw err;
  }
}

// ---------------------------------------------------------------- hoja de repuestos

const hoyColombia = () => new Date(Date.now() - OFFSET_COLOMBIA_H * 3_600_000).toISOString().slice(0, 10);
async function baseRepuestos(): Promise<Map<string, RepuestoBase>> {
  return new Map((await repo.leerRepuestosConPrecio()).map((r) => [r.codigo, r]));
}

/** No guarda nada: lee la hoja y la compara por codigo con los repuestos y precios vigentes. */
export async function validarHojaRepuestos(archivo: unknown): Promise<Comparacion> {
  if (!Buffer.isBuffer(archivo) || archivo.length === 0) throw new ErrorMantenimiento(400, MSG_NO_XLSX_HOJA);
  const lect = await leerHojaRepuestos(archivo);
  if (lect.faltan.length) throw new ErrorMantenimiento(400, `A la hoja le faltan columnas: ${lect.faltan.join(', ')}. Se necesitan codigo, nombre y precio.`);
  if (!lect.filas.length && !lect.errores.length) throw new ErrorMantenimiento(400, 'La hoja no tiene filas con datos.');
  return compararHoja(lect, await baseRepuestos(), hoyColombia());
}

/** Revalida en el servidor lo que mando el cliente y lo guarda todo en una transaccion. Actor = quien confirmo con su clave. */
export async function guardarHojaRepuestos(body: unknown, actorId: string, ip: string | null): Promise<{ creados: number; actualizados: number }> {
  const b = (body ?? {}) as { nuevos?: unknown; cambiados?: unknown };
  if (!Array.isArray(b.nuevos) || !Array.isArray(b.cambiados)) throw new ErrorMantenimiento(400, 'Faltan las listas «nuevos» y «cambiados».');
  if (!b.nuevos.length && !b.cambiados.length) throw new ErrorMantenimiento(400, 'No hay nada que guardar.');
  if (b.nuevos.length + b.cambiados.length > 5000) throw new ErrorMantenimiento(400, 'Son demasiadas filas.');
  const base = await baseRepuestos();
  const hoy = hoyColombia();
  const vistos = new Set<string>();
  const nuevos: Nuevo[] = [];
  const cambiados: { codigo: string; precio: number }[] = [];
  const fallo = (fila: unknown, m: string) => new ErrorMantenimiento(400, `Fila ${typeof fila === 'number' ? fila : '?'}: ${m}`);
  for (const raw of b.nuevos as Record<string, unknown>[]) {
    const x = { codigo: raw?.codigo, nombre: typeof raw?.nombre === 'string' ? raw.nombre.trim() : raw?.nombre, precio: raw?.precio, unidad: raw?.unidad ?? undefined, generico: raw?.generico ?? undefined };
    const msg = errorDeFila(x);
    if (msg) throw fallo(raw?.fila, msg);
    const codigo = x.codigo as string;
    if (vistos.has(codigo)) throw fallo(raw?.fila, `El código ${codigo} se repite.`);
    vistos.add(codigo);
    if (base.has(codigo)) throw fallo(raw?.fila, `El repuesto ${codigo} ya existe; valide la hoja otra vez.`);
    const gen = x.generico as string | undefined;
    if (gen && !base.has(gen)) throw fallo(raw?.fila, `El genérico ${gen} no existe.`);
    nuevos.push({ fila: 0, codigo, nombre: x.nombre as string, precio: x.precio as number, ...(x.unidad ? { unidad: x.unidad as string } : {}), ...(gen ? { generico: gen } : {}) });
  }
  for (const raw of b.cambiados as Record<string, unknown>[]) {
    const codigo = raw?.codigo;
    const msg = errorDeFila({ codigo, nombre: 'x', precio: raw?.precioNuevo });
    if (msg) throw fallo(raw?.fila, msg);
    const c = codigo as string;
    if (vistos.has(c)) throw fallo(raw?.fila, `El código ${c} se repite.`);
    vistos.add(c);
    const e = base.get(c);
    if (!e) throw fallo(raw?.fila, `El repuesto ${c} no existe.`);
    if (precioIgual(e.precio, raw?.precioNuevo as number)) throw fallo(raw?.fila, `${c} ya tiene ese precio; valide la hoja otra vez.`);
    if (e.desde !== null && e.desde >= hoy) throw fallo(raw?.fila, `${c} ya tiene un precio con vigencia desde hoy.`);
    cambiados.push({ codigo: c, precio: raw.precioNuevo as number });
  }
  return repo.guardarHojaRepuestos({
    actorId, ip, desde: hoy, nuevos, cambiados,
    fuente: 'Hoja Excel de repuestos', motivo: 'Carga de hoja Excel de repuestos',
  });
}
export type { Cambiado };
