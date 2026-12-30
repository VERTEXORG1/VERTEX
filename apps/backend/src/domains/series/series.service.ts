import { enteroPositivo, MAX_SMALLINT } from '../../shared/ids';
import * as repo from './series.repository';

/** Error de validacion con estado HTTP (lo contesta responderError) */
export class ErrorHttp extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const MIN = 60_000;
const DIA = 86_400_000;
const iso = (d: Date | null) => (d ? d.toISOString() : null);

/* ---------- parametros ---------- */

const RE_FECHA = /^\d{4}-\d{2}-\d{2}$/;
const RE_ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?Z$/;

function leerInstante(valor: unknown, nombre: string, esHasta: boolean): Date {
  const s = typeof valor === 'string' ? valor : '';
  let d: Date;
  if (RE_FECHA.test(s)) {
    d = new Date(`${s}T00:00:00Z`);
    if (!Number.isNaN(d.getTime()) && esHasta) d = new Date(d.getTime() + DIA); // «hasta» como fecha incluye ese dia
  } else if (RE_ISO.test(s)) d = new Date(s);
  else throw new ErrorHttp(400, `«${nombre}» debe ser una fecha AAAA-MM-DD (o instante ISO en UTC terminado en Z).`);
  if (Number.isNaN(d.getTime())) throw new ErrorHttp(400, `«${nombre}» no es una fecha válida.`);
  return d;
}

export function leerRango(q: { desde?: unknown; hasta?: unknown }) {
  const desde = leerInstante(q.desde, 'desde', false);
  const hasta = leerInstante(q.hasta, 'hasta', true);
  if (hasta <= desde) throw new ErrorHttp(400, '«hasta» debe ser igual o posterior a «desde».');
  if (hasta.getTime() - desde.getTime() > 366 * DIA) throw new ErrorHttp(400, 'El rango máximo es de 366 días.');
  return { desde, hasta };
}

export function leerCodigoCero(v: unknown): string {
  const s = typeof v === 'string' ? v.trim().toUpperCase() : '';
  if (!/^CERO-\d{3}$/.test(s)) throw new ErrorHttp(400, 'Indica un CERO válido, por ejemplo CERO-011.');
  return s;
}

/** Paso (min) segun el largo del rango: 5 min hasta 3 dias, 15 min hasta 14, 1 h hasta 60, 4 h despues */
export function pasoParaRango(desde: Date, hasta: Date): number {
  const dias = (hasta.getTime() - desde.getTime()) / DIA;
  return dias <= 3 ? 5 : dias <= 14 ? 15 : dias <= 60 ? 60 : 240;
}

/* ---------- series ---------- */

export const VARIABLES = {
  corr: { nombre: 'Corriente', unidad: 'A', codigo: 'CORRIENTE_MOTOR', escala: 0.01, sentido: 'max', dec: 2 },
  frec: { nombre: 'Frecuencia', unidad: 'Hz', codigo: 'FRECUENCIA_SALIDA', escala: 0.01, sentido: 'max', dec: 2 },
  pot: { nombre: 'Potencia', unidad: 'kW', codigo: 'POTENCIA_MOT', escala: 0.001, sentido: 'max', dec: 3 },
  volt: { nombre: 'Voltaje de salida', unidad: 'V', codigo: 'VOLTAJE_MOTOR', escala: 0.1, sentido: 'max', dec: 1 },
  temp: { nombre: 'Temperatura del motor', unidad: '°C', codigo: 'TEMP_MOTOR', escala: 0.1, sentido: 'max', dec: 1 },
  sobre: { nombre: 'Sobrecarga térmica', unidad: '%', codigo: 'SOBRECARGA_TERMICA', escala: 0.1, sentido: 'max', dec: 1 },
  rssi: { nombre: 'RSSI del nodo', unidad: 'dBm', codigo: 'RSSI', escala: 1, sentido: 'min', dec: 0 },
} as const;
export type IdVariable = keyof typeof VARIABLES;

/** Umbral de temperatura de advertencia del motor (°C): la advertencia «Temperatura del motor» de CambiosEstado lo usa y no vive en una tabla */
const TEMP_UMBRAL_C = 65;

const redondear = (x: number, dec: number) => Math.round(x * 10 ** dec) / 10 ** dec;

export async function leerSerie(q: Record<string, unknown>) {
  const codigo = leerCodigoCero(q.cero);
  const { desde, hasta } = leerRango(q);
  const id = typeof q.var === 'string' && Object.hasOwn(VARIABLES, q.var) ? (q.var as IdVariable) : null;
  if (!id) throw new ErrorHttp(400, `Variable no válida. Usa una de: ${Object.keys(VARIABLES).join(', ')}.`);
  const def = VARIABLES[id];

  const cero = await repo.buscarCero(codigo);
  if (!cero) throw new ErrorHttp(404, `No existe el CERO ${codigo}.`);
  const tramos = await repo.puntosCajaDelCero(cero.equipo_num, desde, hasta); // conexiones del periodo pedido (decision 122)
  // Un inversor por instante: sin «inversor_num» se toma el primer tramo y los que no se le solapan (un CERO doble no se mezcla)
  const elegidos: repo.FilaPuntoCaja[] = [];
  for (const t of tramos) {
    const a = t.desde_efectivo?.getTime() ?? 0, b = t.hasta_efectivo?.getTime() ?? Infinity;
    if (!elegidos.some((x) => a < (x.hasta_efectivo?.getTime() ?? Infinity) && b > (x.desde_efectivo?.getTime() ?? 0))) elegidos.push(t);
  }
  const puntosCaja = [...new Map(tramos.map((t) => [t.inversor_num, t])).values()];

  let puntoCaja: repo.FilaPuntoCaja | null = elegidos[elegidos.length - 1] ?? null;
  let tramosLeer = elegidos;
  if (q.inversor_num !== undefined && q.inversor_num !== '') {
    const n = enteroPositivo(q.inversor_num, MAX_SMALLINT);
    if (n === null) throw new ErrorHttp(400, '«inversor_num» debe ser un número entero positivo.');
    tramosLeer = tramos.filter((t) => t.inversor_num === n);
    puntoCaja = tramosLeer[tramosLeer.length - 1] ?? null;
    if (!puntoCaja) throw new ErrorHttp(400, `El ${codigo} no tiene el inversor ${String(q.inversor_num)}.`);
  }

  const paso = pasoParaRango(desde, hasta);
  const rssi = id === 'rssi';
  let aviso: string | null = null;
  let filas: repo.FilaPunto[] = [];
  if (!puntoCaja) aviso = `El ${codigo} no está conectado a un inversor.`;
  else {
    // cada tramo se lee solo dentro de su [desde_efectivo, hasta_efectivo); una cubeta en el borde de dos tramos se une (max; RSSI: min)
    const porT = new Map<number, repo.FilaPunto>();
    for (const t of tramosLeer) {
      const d = t.desde_efectivo && t.desde_efectivo > desde ? t.desde_efectivo : desde;
      const h = t.hasta_efectivo && t.hasta_efectivo < hasta ? t.hasta_efectivo : hasta;
      if (h <= d) continue;
      const fs = rssi ? await repo.puntosNodo(t.caja_num, d, h, paso) : await repo.puntosInversor(cero.equipo_num, t.inversor_num, id, d, h, paso); // el nodo ESP32 es la caja
      for (const f of fs) {
        const k = new Date(f.t).getTime(), p = porT.get(k);
        if (!p || p.v == null || (f.v != null && (rssi ? f.v < p.v : f.v > p.v))) porT.set(k, f);
      }
    }
    filas = [...porT.entries()].sort((x, y) => x[0] - y[0]).map(([, f]) => f);
  }

  const [eventos, umb, rssiDeb] = await Promise.all([
    repo.eventosDelCero(cero.equipo_num, desde, hasta),
    rssi ? Promise.resolve(null) : repo.umbralesDe(def.codigo, puntoCaja?.inversor_num ?? null, puntoCaja?.modelo_inversor_id ?? null),
    rssi ? repo.rssiDebil() : Promise.resolve(null),
  ]);

  let nominal: number | null = null;
  let umbralMin: number | null = null;
  let umbralMax: number | null = null;
  if (rssi) umbralMin = rssiDeb;
  else if (umb) {
    umbralMin = umb.umbral?.umbral_min ?? umb.minCfg;
    umbralMax = umb.umbral?.umbral_max ?? umb.maxCfg;
    nominal = umb.nominalCfg;
    if (id === 'corr' && puntoCaja?.corriente_programada_ca != null) nominal = redondear(puntoCaja.corriente_programada_ca * 0.01, 2);
    if (id === 'pot' && puntoCaja?.potencia_kw != null) nominal = Number(puntoCaja.potencia_kw);
    if (id === 'temp') umbralMax = TEMP_UMBRAL_C;
    if (id === 'sobre') nominal = umbralMax; // el 100 % del disparo termico es la referencia
  }

  return {
    cero: codigo,
    variable: id,
    nombre: def.nombre,
    unidad: def.unidad,
    desde: desde.toISOString(),
    hasta: hasta.toISOString(),
    paso_min: paso,
    agregacion: def.sentido, // max: maximo de la cubeta; min: minimo (RSSI: la peor señal)
    fuente: rssi ? 'nodo' : 'inversor',
    inversor_num: puntoCaja?.inversor_num ?? null,
    inversores: puntosCaja.map((t) => ({ inversor_num: t.inversor_num, posicion_en_caja: t.posicion_en_caja, inversor_serie: t.inversor_serie, funcion: t.funcion_codigo, caja_num: t.caja_num })),
    aviso,
    nominal,
    umbral_min: umbralMin,
    umbral_max: umbralMax,
    puntos: filas.map((f) => ({ t: new Date(f.t).toISOString(), v: redondear(Number(f.v) * def.escala, def.dec) })),
    eventos: eventos.map((e) => ({ instante: e.instante.toISOString(), fin: iso(e.fin), tipo: e.tipo, codigo_falla_id: e.codigo_falla_id })),
  };
}

/* ---------- linea de tiempo de estados ---------- */

export type EstadoCero = 'ENCENDIDO' | 'APAGADO' | 'EVENTO' | 'MANTENIMIENTO';
export const ORDEN_ESTADOS: EstadoCero[] = ['ENCENDIDO', 'APAGADO', 'EVENTO', 'MANTENIMIENTO'];
/** `variables`: solo en EVENTO, las que lo causaron */
export interface Bloque { estado: EstadoCero; inicio: Date; fin: Date; variables?: string[] }

/** Variable que causó el evento, según el grupo de su código (red.CodigosFallaInversor) */
const VARIABLE_GRUPO: Record<string, string> = {
  TERMICA: 'Temperatura', SOBRECORRIENTE: 'Corriente', SOBRECARGA: 'Sobrecarga', TENSION: 'Voltaje', COMUNICACION: 'Comunicación',
};
const variableDe = (e: repo.FilaEvento): string => (e.tipo === 'SOBRECARGA' ? 'Sobrecarga' : VARIABLE_GRUPO[e.grupo ?? ''] ?? 'Sin variable registrada');
type Iv = { a: number; b: number };

const recorta = (xs: { inicio: Date; fin: Date | null }[], a: number, b: number, finDefecto: number): Iv[] =>
  xs
    .map((x) => ({ a: Math.max(x.inicio.getTime(), a), b: Math.min(x.fin ? x.fin.getTime() : finDefecto, b) }))
    .filter((x) => x.b > x.a);

/**
 * Estado de cada instante de [desde, hasta): MANTENIMIENTO (retiro→regreso) pesa mas que EVENTO
 * (falla/sobrecarga con su fin, o 5 min), este mas que ENCENDIDO (sesion de marcha) y el resto es APAGADO.
 * Bloques contiguos del mismo estado se funden.
 */
export function construirBloques(desde: Date, hasta: Date, sesiones: repo.FilaIntervalo[], mtto: repo.FilaIntervalo[], eventos: repo.FilaEvento[]): Bloque[] {
  const a = desde.getTime(), b = hasta.getTime();
  const sesIv = recorta(sesiones, a, b, b);
  const mtIv = recorta(mtto, a, b, b);
  const marcas = eventos.filter((e) => e.tipo === 'FALLA' || e.tipo === 'SOBRECARGA' || e.tipo === 'ALARMA');
  const finDe = (e: repo.FilaEvento) => e.fin ?? new Date(e.instante.getTime() + 5 * MIN);
  const evIv = recorta(
    marcas.map((e) => ({ inicio: e.instante, fin: finDe(e) })),
    a, b, b,
  );
  const cortes = new Set<number>([a, b]);
  for (const x of [...sesIv, ...mtIv, ...evIv]) { cortes.add(x.a); cortes.add(x.b); }
  const puntos = [...cortes].sort((x, y) => x - y);
  const dentro = (xs: Iv[], t: number) => xs.some((x) => x.a <= t && t < x.b);
  const out: Bloque[] = [];
  for (let i = 0; i < puntos.length - 1; i++) {
    const t = puntos[i];
    const estado: EstadoCero = dentro(mtIv, t) ? 'MANTENIMIENTO' : dentro(evIv, t) ? 'EVENTO' : dentro(sesIv, t) ? 'ENCENDIDO' : 'APAGADO';
    const ult = out[out.length - 1];
    if (ult && ult.estado === estado) ult.fin = new Date(puntos[i + 1]);
    else out.push({ estado, inicio: new Date(t), fin: new Date(puntos[i + 1]) });
  }
  for (const x of out) {
    if (x.estado === 'EVENTO') x.variables = [...new Set(marcas.filter((e) => e.instante < x.fin && finDe(e) > x.inicio).map(variableDe))];
  }
  return out;
}

export function horasPorEstado(bloques: Bloque[]) {
  const h: Record<EstadoCero, number> = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };
  for (const x of bloques) h[x.estado] += (x.fin.getTime() - x.inicio.getTime()) / 3_600_000;
  for (const k of ORDEN_ESTADOS) h[k] = Math.round(h[k] * 100) / 100;
  return h;
}

const MAX_BLOQUES = 500;

/** Linea de tiempo compacta: [estado, a, b] con minutos enteros desde `desde`; los EVENTO llevan ademas sus variables. */
export function construirLineaTiempo(desde: Date, bloques: Bloque[]): [EstadoCero, number, number, string[]?][] {
  const d0 = desde.getTime();
  const out: [EstadoCero, number, number, string[]?][] = [];
  for (const x of bloques) {
    const a = Math.round((x.inicio.getTime() - d0) / MIN);
    let b = Math.round((x.fin.getTime() - d0) / MIN);
    if (a === b) {
      if (x.estado === 'ENCENDIDO' || x.estado === 'APAGADO') continue;
      b = a + 1;
    }
    out.push(x.variables ? [x.estado, a, b, x.variables] : [x.estado, a, b]);
  }
  return out;
}
const romano = (n: number) => {
  const t: [number, string][] = [[1000, 'M'], [900, 'CM'], [500, 'D'], [400, 'CD'], [100, 'C'], [90, 'XC'], [50, 'L'], [40, 'XL'], [10, 'X'], [9, 'IX'], [5, 'V'], [4, 'IV'], [1, 'I']];
  let r = '';
  for (const [v, s] of t) while (n >= v) { r += s; n -= v; }
  return r;
};

/**
 * Ciclos que marcan los mantenimientos: solo lleva número el ciclo que abre un corte (fin de mantenimiento) dentro del rango
 * (>= desde y < hasta), I, II… desde el primero del rango. El tramo anterior al primer corte (o todo el rango si no hay cortes) es `previo`:
 * arranca siempre en `desde`, aunque el CERO aún no tuviera datos (ese tiempo cuenta como APAGADO).
 */
export function construirCiclos(desde: Date, hasta: Date, cortes: Date[]) {
  const marcas = [...new Set(cortes.map((c) => c.getTime()))].sort((x, y) => x - y);
  const dentro = marcas.filter((m) => m >= desde.getTime() && m < hasta.getTime());
  const ciclos = dentro.map((ini, i) => {
    const sig = marcas[marcas.indexOf(ini) + 1];
    const fin = i + 1 < dentro.length ? dentro[i + 1] : Math.min(sig ?? Infinity, hasta.getTime());
    return { numero: i + 1, romano: romano(i + 1), inicio: new Date(ini), fin: new Date(fin), completo: sig !== undefined };
  });
  const a = desde.getTime(), b = dentro.length ? dentro[0] : hasta.getTime();
  const previo = b > a ? { inicio: new Date(a), fin: new Date(b) } : null;
  return { ciclos, previo };
}

export async function leerResumen(q: Record<string, unknown>, esAdmin = false) {
  const codigo = leerCodigoCero(q.cero);
  const { desde, hasta } = leerRango(q);
  const cero = await repo.buscarCero(codigo);
  if (!cero) throw new ErrorHttp(404, `No existe el CERO ${codigo}.`);

  const [puntosCaja, sesiones, mtto, eventos, primer, sondas] = await Promise.all([
    repo.puntosCajaDelCero(cero.equipo_num, hasta < new Date() ? hasta : undefined, hasta < new Date() ? hasta : undefined), // lo conectado al cierre del periodo (o ahora)
    repo.sesionesDelCero(cero.equipo_num, desde, hasta),
    repo.mantenimientosDelCero(cero.equipo_num, hasta),
    repo.eventosDelCero(cero.equipo_num, desde, hasta),
    repo.primerDato(cero.equipo_num),
    repo.sondasDelCero(cero.equipo_num, hasta),
  ]);

  const mttoIv = mtto.filter((m) => m.fin && m.fin > desde);
  const bloques = construirBloques(desde, hasta, sesiones, mttoIv, eventos);
  // El mantenimiento cierra su ciclo: el corte va en su fin (regreso) y el ciclo siguiente arranca ahi
  const { ciclos: cic, previo: prev } = construirCiclos(desde, hasta, mtto.filter((m) => m.reinicia_ciclo && m.corte).map((m) => m.fin ?? (m.corte as Date)));
  const ciclos = cic.map((c) => {
    const bl = construirBloques(c.inicio, c.fin, sesiones, mttoIv, eventos);
    return { numero: c.numero, romano: c.romano, inicio: c.inicio.toISOString(), fin: c.fin.toISOString(), completo: c.completo, horas: horasPorEstado(bl) };
  });
  const previo = prev ? { inicio: prev.inicio.toISOString(), fin: prev.fin.toISOString(), horas: horasPorEstado(construirBloques(prev.inicio, prev.fin, sesiones, mttoIv, eventos)) } : null;

  const linea = puntosCaja[0]?.sistema_numero ?? (cero.ubicacion_codigo?.startsWith('LINEA_') ? Number(cero.ubicacion_codigo.slice(6)) : null);
  const lote = linea ? await repo.loteDe(linea, hasta) : null;
  const cajaBat = puntosCaja[0]?.caja_num ?? null; // el nodo ESP32 es la caja
  const lecBat = esAdmin && cajaBat != null ? await repo.bateriaNodo(cajaBat, hasta) : null;
  const bateria = lecBat ? { pct: lecBat.pct, instante: lecBat.instante.toISOString() } : null; // solo ADMINISTRADOR y solo si el nodo la envia
  const ultimo = bloques[bloques.length - 1];
  const recientes = bloques.slice(-MAX_BLOQUES).reverse(); // el boceto lista el mas reciente primero

  return {
    cero: codigo,
    desde: desde.toISOString(),
    hasta: hasta.toISOString(),
    primer_dato: iso(primer),
    horas: horasPorEstado(bloques),
    ciclos,
    previo,
    // Fechas completas (sin recortar) de los mantenimientos que tocan el rango
    mantenimientos: mttoIv.map((m) => ({ inicio: m.inicio.toISOString(), fin: (m.fin as Date).toISOString() })),
    info: {
      estado: ultimo?.estado ?? null,
      producto: lote?.producto ?? null,
      lote: lote?.codigo ?? null,
      linea,
      caja_num: puntosCaja[0]?.caja_num ?? null,
      caja_codigo: puntosCaja[0]?.caja_codigo ?? null,
      doble: puntosCaja.length > 1,
      inversores: puntosCaja.map((t) => ({ inversor_num: t.inversor_num, posicion_en_caja: t.posicion_en_caja, inversor_serie: t.inversor_serie, funcion: t.funcion_codigo, caja_num: t.caja_num })),
      bateria,
      sondas: sondas.map((s) => ({ alias: s.alias, estado: s.estado, funcion: s.funcion_codigo, desde: s.desde.toISOString() })),
    },
    bloques: recientes.map((x, i) => ({
      n: recientes.length - i,
      estado: x.estado,
      inicio: x.inicio.toISOString(),
      fin: x.fin.toISOString(),
      minutos: Math.round((x.fin.getTime() - x.inicio.getTime()) / MIN),
      ...(x.variables && { variables: x.variables }),
    })),
    bloques_total: bloques.length,
    linea_tiempo: construirLineaTiempo(desde, bloques),
    ubicacion: {
      ubicacion_codigo: cero.ubicacion_codigo,
      ubicacion_nombre: cero.ubicacion_nombre,
      linea,
      caja_codigo: puntosCaja[0]?.caja_codigo ?? null,
      caja_posicion: puntosCaja[0]?.caja_posicion ?? null,
    },
  };
}
