import * as repo from './mantenimiento.repository';
import type { FilaCiclo, FilaOrden, FilaUbicacion } from './mantenimiento.repository';
import type {
  CicloCero, ColumnaOrden, GrupoMapa, KpiFila, OrdenMant, RespuestaKpi, RespuestaMantenimiento,
} from './mantenimiento.types';

/** Tope del periodo pedido (dias), igual que /api/periodo. */
export const MAX_DIAS = 32;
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

/** Un CERO al corte. cicloInicio: ultimo preventivo que reinicia; si no, max(inicio del plan, primera lectura). */
export function calcularCero(f: FilaCiclo, u: FilaUbicacion | undefined, corte: Date): CicloCero {
  const cicloInicio = f.prev_ultimo ?? (f.primera && f.plan_desde ? (f.primera > f.plan_desde ? f.primera : f.plan_desde) : f.primera ?? f.plan_desde);
  const cadaDias = num(f.plan_cada_dias);
  const cadaHoras = num(f.plan_cada_horas) ?? (cadaDias !== null ? cadaDias * 24 : null);
  const horasCiclo = cicloInicio ? redondear((num(f.seg_ciclo) ?? 0) / 3600, 1) : null;
  const ritmoHorasDia = (num(f.n_7d) ?? 0) > 0 ? redondear((num(f.seg_7d) ?? 0) / 3600 / 7, 2) : null;
  const horasCalendario = cicloInicio ? redondear(Math.max(0, corte.getTime() - cicloInicio.getTime()) / 3_600_000, 1) : null;
  const diasCiclo = cicloInicio ? Math.max(0, Math.floor((corte.getTime() - cicloInicio.getTime()) / DIA_MS)) : null;
  const sap = cicloInicio && cadaDias !== null ? new Date(cicloInicio.getTime() + cadaDias * DIA_MS) : null;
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
    cicloInicio: iso(cicloInicio),
    diasCiclo,
    horasCalendario,
    cadaDias,
    horasCiclo,
    cadaHoras,
    ritmoHorasDia,
    fechaSap: iso(sap),
    fechaHoras: iso(fechaHoras),
    horasAlSap,
  };
}

export function columnaOrden(o: Pick<FilaOrden, 'estado' | 'espera_repuesto_min' | 'llegada_lugar_en' | 'regreso_en'>): ColumnaOrden {
  if (o.estado === 'CERRADA') return 'CERRADA';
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
  return {
    corte: corte.toISOString(),
    mesCerrado: cerrado,
    ceros: ciclos.map((f) => calcularCero(f, porNum.get(Number(f.equipo_num)), corte)),
    ordenes: ordenes.map(armarOrden),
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

export function resolverMes(mes: unknown) {
  if (typeof mes !== 'string' || !/^\d{4}-(0[1-9]|1[0-2])$/.test(mes)) throw new ErrorMantenimiento(400, '«mes» debe tener la forma AAAA-MM.');
  return limitesMes(Number(mes.slice(0, 4)), Number(mes.slice(5, 7)));
}

export async function leerKpi(entrada: { mes?: unknown }): Promise<RespuestaKpi> {
  const m = resolverMes(entrada.mes);
  const [horas, fallas, mttr, preventivos, tol, ubic] = await Promise.all([
    repo.leerHorasMes(m.desde, m.hasta, `${m.mes}-01`),
    repo.leerFallasMes(m.desde, m.hasta),
    repo.leerMttrMes(m.desde, m.hasta),
    repo.leerPreventivosMes(m.desde, m.hasta),
    repo.leerToleranciaDias(m.hasta),
    repo.leerUbicaciones(new Date(m.hasta.getTime() - 1)),
  ]);
  const tolerancia = tol ?? 0;
  const lineaDe = (n: number | null) => (n === null ? null : grupoDe(ubic.find((u) => Number(u.equipo_num) === Number(n))).linea);
  // D-07: horas y fallas van a la linea donde estaba el CERO en ese momento; sin ese dato, la del cierre del mes.
  const lineaFila = (f: { equipo_num: number | null; linea?: number | null }) => (f.linea == null ? lineaDe(f.equipo_num) : Number(f.linea));
  const aTiempo = (p: (typeof preventivos)[number]): boolean => {
    const limite = p.fecha_programada
      ? p.fecha_programada.getTime()
      : p.fecha_ultima_sap && p.cada_dias !== null
        ? p.fecha_ultima_sap.getTime() + Number(p.cada_dias) * DIA_MS
        : (p.prev_fin ?? p.plan_desde) && p.cada_dias !== null
          ? ((p.prev_fin ?? p.plan_desde) as Date).getTime() + Number(p.cada_dias) * DIA_MS
          : NaN;
    return p.fecha_fin.getTime() <= limite + tolerancia * DIA_MS;
  };
  const prevValidos = preventivos.filter((p) => p.fecha_programada || (p.fecha_ultima_sap && p.cada_dias !== null) || ((p.prev_fin ?? p.plan_desde) && p.cada_dias !== null));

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

  // Todos los CEROS (ubicaciones) mas los que solo aparezcan en las horas; sin horas en el mes = 0 h (con datos del mes) o null (mes sin datos).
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
  return { mes: m.mes, planta, porLinea, porCero };
}
