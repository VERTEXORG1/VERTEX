import sql from 'mssql';
import { ejecutarSp, escritura } from '../admin-planta/admin-planta.db';
import * as repo from './energia.repository';
import type { FilaCajaCero, FilaCalendario, FilaLote, FilaTarifa } from './energia.repository';
import type {
  EnergiaCero, EnergiaLinea, EquipoEnergia, FilaInforme, FilaOportunidad, LoteOpcion, Medidor, PrecioProducto, RespuestaEnergiaC3, Tarifa,
} from './energia.types';

export const MAX_DIAS = 62;
/** Colombia = UTC-5 (sin horario de verano): el mes de la planta empieza a las 05:00 UTC. */
const OFFSET_H = 5;
const H = 3_600_000;
const DIA_MS = 86_400_000;
const LINEAS = [1, 2, 3, 4, 5, 6];

export class ErrorEnergia extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export interface EntradaEnergia { desde?: unknown; hasta?: unknown; lote?: unknown }

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorEnergia(400, `«${nombre}» debe ser una fecha ISO.`);
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  const [a, m, d] = valor.slice(0, 10).split('-').map(Number);
  const dia = new Date(Date.UTC(a, m - 1, d));
  if (Number.isNaN(f.getTime()) || dia.getUTCMonth() !== m - 1 || dia.getUTCDate() !== d) throw new ErrorEnergia(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

export function inicioMes(f: Date): Date {
  const c = new Date(f.getTime() - OFFSET_H * H);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth(), 1, OFFSET_H));
}
export function sumarMeses(inicio: Date, n: number): Date {
  const c = new Date(inicio.getTime() - OFFSET_H * H);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth() + n, 1, OFFSET_H));
}
const claveMes = (inicio: Date): string => new Date(inicio.getTime() - OFFSET_H * H).toISOString().slice(0, 7);
/** Fecha calendario de Colombia (medianoche UTC) del instante. */
const diaColombia = (f: Date): Date => {
  const c = new Date(f.getTime() - OFFSET_H * H);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth(), c.getUTCDate()));
};

const iso = (d: Date | null | undefined): string | null => (d ? d.toISOString() : null);
const fecha = (d: Date | null): string | null => (d ? d.toISOString().slice(0, 10) : null);
const num = (v: unknown): number | null => (v === null || v === undefined ? null : Number(v));
const redondeo = (v: number, d = 3): number => Math.round(v * 10 ** d) / 10 ** d;
const suma = (xs: (number | null)[]): number | null => {
  const v = xs.filter((x): x is number => x !== null);
  return v.length ? v.reduce((a, b) => a + b, 0) : null;
};

/** Estado de calendario que más tiempo cubre [desde,hasta); sin filas = ACTIVA (misma regla de Producción). */
export function activaDominante(filas: FilaCalendario[], linea: number, desde: Date, hasta: Date): boolean {
  const t: Record<string, number> = {};
  for (const c of filas.filter((x) => x.linea === linea)) {
    const a = Math.max(c.desde.getTime(), desde.getTime());
    const b = Math.min(c.hasta ? c.hasta.getTime() : hasta.getTime(), hasta.getTime());
    if (b > a) t[c.estado] = (t[c.estado] ?? 0) + (b - a);
  }
  let mejor = 'ACTIVA';
  let max = 0;
  for (const e of ['ACTIVA', 'PARO_PROGRAMADO', 'APAGADA_PROGRAMA']) if ((t[e] ?? 0) > max) { max = t[e]; mejor = e; }
  return mejor === 'ACTIVA';
}

/** Tarifa vigente el día `dia` (la de desde más reciente que cubre el día). */
export function tarifaDelDia(tarifas: FilaTarifa[], dia: Date): FilaTarifa | null {
  const t = dia.getTime();
  const vig = tarifas.filter((x) => x.cop_kwh !== null && x.desde.getTime() <= t && (!x.hasta || x.hasta.getTime() >= t));
  return vig.length ? vig.reduce((a, b) => (b.desde.getTime() >= a.desde.getTime() ? b : a)) : null;
}

/** Corta [desde,hasta) en los límites de mes de Colombia. */
export function segmentosPorMes(desde: Date, hasta: Date): { ini: Date; fin: Date }[] {
  const seg: { ini: Date; fin: Date }[] = [];
  let ini = desde;
  while (ini < hasta) {
    const corte = sumarMeses(inicioMes(ini), 1);
    const fin = corte < hasta ? corte : hasta;
    seg.push({ ini, fin });
    ini = fin;
  }
  return seg;
}

async function resolverPeriodo(entrada: EntradaEnergia, ahora: Date) {
  const conLote = entrada.lote !== undefined && entrada.lote !== '';
  if (conLote) {
    const s = String(entrada.lote);
    if (!/^\d{1,9}$/.test(s) || Number(s) < 1) throw new ErrorEnergia(400, '«lote» debe ser un número de lote.');
    const l = await repo.leerLote(Number(s));
    if (!l) throw new ErrorEnergia(404, 'El lote no existe.');
    const d = l.inicio_real ?? l.inicio_prog;
    if (!d) throw new ErrorEnergia(400, 'El lote aún no tiene fecha de inicio.');
    let h = l.fin_real ?? ahora;
    if (h.getTime() <= d.getTime()) h = new Date(d.getTime() + 60_000);
    // Con «desde»+«hasta» el lote cuenta solo lo que cae dentro de ese período (p. ej. un mes)
    const pd = fechaIso(entrada.desde, 'desde');
    const ph = fechaIso(entrada.hasta, 'hasta');
    if (pd || ph) {
      if (!pd || !ph) throw new ErrorEnergia(400, 'Indique «desde» y «hasta» juntos.');
      const ini = new Date(Math.max(d.getTime(), pd.getTime()));
      const fin = new Date(Math.min(h.getTime(), ph.getTime()));
      if (fin.getTime() <= ini.getTime()) throw new ErrorEnergia(400, 'El lote no tiene consumo dentro del período pedido.');
      return { desde: ini, hasta: fin, modo: 'lote' as const, loteId: l.lote_id, soloLinea: l.linea };
    }
    return { desde: d, hasta: h, modo: 'lote' as const, loteId: l.lote_id, soloLinea: l.linea };
  }
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) {
    const ult = await repo.leerUltimoLote(ahora);
    const ini = inicioMes(ult ? (ult.inicio_real ?? ult.inicio_prog ?? ahora) : ahora);
    return { desde: ini, hasta: sumarMeses(ini, 1), modo: 'mes' as const, loteId: null, soloLinea: null };
  }
  if (!d || !h) throw new ErrorEnergia(400, 'Indique «desde» y «hasta» juntos, o ninguno para el mes del último lote.');
  if (h.getTime() <= d.getTime()) throw new ErrorEnergia(400, '«hasta» debe ser posterior a «desde».');
  if ((h.getTime() - d.getTime()) / DIA_MS > MAX_DIAS) throw new ErrorEnergia(400, `El período no puede pasar de ${MAX_DIAS} días.`);
  return { desde: d, hasta: h, modo: 'mes' as const, loteId: null, soloLinea: null };
}

/** kWh del contador por mes (AAAA-MM): suma las lecturas [desde, hasta) del mes; la que cruza de mes se reparte por días. */
export function medidorPorMes(lecturas: { desde: Date; hasta: Date; kwh: number | null }[], mesIni: string, mesFin: string): { mes: string; kwh: number | null }[] {
  const DIA = 86_400_000;
  const m = new Map<string, number>();
  for (const x of lecturas) {
    const kwh = num(x.kwh);
    const dias = Math.round((x.hasta.getTime() - x.desde.getTime()) / DIA);
    if (kwh === null || dias <= 0) continue;
    for (let d = 0; d < dias; d++) {
      const mes = new Date(x.desde.getTime() + d * DIA).toISOString().slice(0, 7);
      if (mes >= mesIni && mes <= mesFin) m.set(mes, (m.get(mes) ?? 0) + kwh / dias);
    }
  }
  return [...m.entries()].sort((a, b) => a[0].localeCompare(b[0])).map(([mes, kwh]) => ({ mes, kwh: redondeo(kwh) }));
}

/** Suma las ventanas de la misma (línea, caja, equipo) entre segmentos. */
function unirCajas(filas: FilaCajaCero[]): FilaCajaCero[] {
  const m = new Map<string, FilaCajaCero>();
  for (const f of filas) {
    const k = `${f.linea}|${f.caja}|${f.equipo_num}`;
    const x = m.get(k);
    if (x) x.ventanas = Number(x.ventanas) + Number(f.ventanas);
    else m.set(k, { ...f, ventanas: Number(f.ventanas) });
  }
  return [...m.values()];
}

export async function leerEnergiaC3(entrada: EntradaEnergia, verCostos: boolean, ahora: Date = new Date()): Promise<RespuestaEnergiaC3> {
  const { desde, hasta, modo, loteId, soloLinea } = await resolverPeriodo(entrada, ahora);
  const segs = segmentosPorMes(desde, hasta);
  const ventanaMeses = { ini: inicioMes(desde), fin: sumarMeses(inicioMes(new Date(hasta.getTime() - 1)), 1) };
  const mesHasta = inicioMes(new Date(hasta.getTime() - 1));
  const fechaMes = (i: Date) => new Date(`${claveMes(i)}-01T00:00:00Z`);

  const [segmentos, equiposRaw, cajasSegs, ultimas, conectados, calendario, lotesRaw, tarifas, productos, medidoresRaw, lecturasMed, oport, horas, repuestos, precioHora, ultimoInstante, kwhLotesRaw] =
    await Promise.all([
      Promise.all(segs.map((s) => repo.leerEnergia(s.ini, s.fin, soloLinea))),
      repo.leerEquipos(),
      // Cajas por segmento de mes (en paralelo); Σ ventanas de los segmentos = ventanas del periodo
      Promise.all(segs.map((s) => repo.leerCajas(s.ini, s.fin, soloLinea))),
      repo.leerUltimasLecturas(desde, hasta),
      repo.leerConectados(hasta, soloLinea),
      repo.leerCalendario(desde, hasta),
      repo.leerLotes(ventanaMeses.ini, ventanaMeses.fin),
      repo.leerTarifas(),
      repo.leerPrecios(),
      repo.leerMedidores(),
      repo.leerLecturasMedidor(fechaMes(sumarMeses(mesHasta, -4)), fechaMes(sumarMeses(mesHasta, 1))),
      repo.leerOportunidad(desde, hasta, soloLinea),
      repo.leerHorasTecnico(desde, hasta, soloLinea),
      repo.leerRepuestos(desde, hasta, soloLinea),
      verCostos ? repo.leerPrecioHora(diaColombia(new Date(hasta.getTime() - 1))) : Promise.resolve(null),
      repo.leerUltimoInstante(),
      modo === 'mes' ? repo.leerEnergiaLotes(desde, hasta, ahora) : Promise.resolve([]),
    ]);

  const cajas = unirCajas(cajasSegs.flat());
  const energiaSegs = segmentos.map((s) => s.ceros);
  const otrosSegs = segmentos.map((s) => s.otros);
  // --- CEROS: kWh y horas por equipo (todas las líneas/segmentos), línea y caja de la mayor parte del período
  const energiaPlana = energiaSegs.flat();
  const porCero = new Map<number, { codigo: string; kwh: number; seg: number; conDato: boolean; ventLinea: Map<number, number> }>();
  for (const f of energiaPlana) {
    const c = porCero.get(f.equipo_num) ?? { codigo: f.codigo, kwh: 0, seg: 0, conDato: false, ventLinea: new Map() };
    c.kwh += Number(f.kwh ?? 0);
    c.seg += Number(f.seg_marcha ?? 0);
    c.conDato = true;
    c.ventLinea.set(f.linea, (c.ventLinea.get(f.linea) ?? 0) + Number(f.ventanas ?? 0));
    porCero.set(f.equipo_num, c);
  }
  const marcha = new Map(ultimas.map((u) => [u.equipo_num, Number(u.seg_marcha ?? 0) > 0]));
  const ceros: EnergiaCero[] = [];
  const equipos = new Set<number>([...porCero.keys(), ...conectados.map((c) => c.equipo_num)]);
  for (const num_ of equipos) {
    const e = porCero.get(num_);
    const con = conectados.find((c) => c.equipo_num === num_);
    let linea = con?.linea ?? 0;
    if (e) linea = [...e.ventLinea.entries()].sort((a, b) => b[1] - a[1])[0][0];
    const cajasCero = cajas.filter((c) => c.equipo_num === num_ && c.linea === linea).sort((a, b) => Number(b.ventanas) - Number(a.ventanas));
    ceros.push({
      cero: e?.codigo ?? con!.codigo,
      linea,
      caja: cajasCero[0]?.caja ?? (con && con.linea === linea ? con.caja : null),
      kwh: e?.conDato ? redondeo(e.kwh) : null,
      horas: e?.conDato ? redondeo(e.seg / 3600) : null,
      enMarcha: marcha.get(num_) ?? false,
    });
  }
  ceros.sort((a, b) => a.linea - b.linea || (a.caja ?? '').localeCompare(b.caja ?? '') || a.cero.localeCompare(b.cero));

  // --- Selector de equipos: todos los activos; kWh de CEROS (porCero) y de los demás (energia.energia_equipos_sistema es_cero = 0)
  const kwhOtros = new Map<number, number>();
  for (const f of otrosSegs.flat()) kwhOtros.set(f.equipo_num, (kwhOtros.get(f.equipo_num) ?? 0) + Number(f.kwh ?? 0));
  // Horas por equipo y línea (por fila: línea × segmento de mes). TRAMO/OTRO reportan cada 20 min con energía de 20 min aunque seg_marcha diga 300:
  // factor = kWh / (wh_ventana/1000), nunca menor a 1 (1 si no hay wh_ventana). CERO: sin factor.
  const detalle = new Map<number, Map<number, { kwh: number; horas: number }>>();
  const acumular = (f: { linea?: number; equipo_num: number; kwh: number | null; seg_marcha?: number | null; wh_ventana?: number | null }, cero: boolean) => {
    const kwh = Number(f.kwh ?? 0);
    const wh = Number(f.wh_ventana ?? 0);
    const factor = cero || !(wh > 0) ? 1 : Math.max(1, (kwh * 1000) / wh);
    const m = detalle.get(f.equipo_num) ?? new Map<number, { kwh: number; horas: number }>();
    const x = m.get(f.linea ?? 0) ?? { kwh: 0, horas: 0 };
    x.kwh += kwh;
    x.horas += (Number(f.seg_marcha ?? 0) / 3600) * factor;
    m.set(f.linea ?? 0, x);
    detalle.set(f.equipo_num, m);
  };
  for (const f of energiaPlana) acumular(f, true);
  for (const f of otrosSegs.flat()) acumular(f, false);
  const lineaCero = new Map(ceros.map((c) => [c.cero, c.linea || null]));
  const equiposOut: EquipoEnergia[] = [];
  for (const q of equiposRaw) {
    const tipo = q.tipo === 'CERO' ? 'CERO' : q.tipo === 'MOTOR_TRAMO_CORREA' ? 'TRAMO' : 'OTRO';
    const linea = tipo === 'CERO' ? (lineaCero.get(q.codigo) ?? null) : q.linea;
    if (soloLinea !== null && linea !== soloLinea) continue;
    const k = tipo === 'CERO' ? porCero.get(q.equipo_num)?.kwh : kwhOtros.get(q.equipo_num);
    const d = detalle.get(q.equipo_num);
    const porLinea = d ? [...d.entries()].sort((a, b) => a[0] - b[0]).map(([l, v]) => ({ linea: l, kwh: redondeo(v.kwh), horas: redondeo(v.horas, 2) })) : [];
    const horasEq = d ? redondeo([...d.values()].reduce((a, v) => a + v.horas, 0), 2) : null;
    equiposOut.push({ tipo, codigo: q.codigo, nombre: q.nombre ?? q.codigo, linea, kwh: k === undefined ? null : redondeo(k), horas: horasEq, porLinea });
  }
  const ordenTipo = { CERO: 0, TRAMO: 1, OTRO: 2 };
  equiposOut.sort((a, b) => ordenTipo[a.tipo] - ordenTipo[b.tipo] || a.codigo.localeCompare(b.codigo));

  // --- Líneas: Σ kWh de sus CEROS (por segmento de mes, para tarifar mes a mes)
  const kwhLineaSeg = (linea: number) => energiaSegs.map((filas) => {
    const f = filas.filter((x) => x.linea === linea);
    return f.length ? f.reduce((a, x) => a + Number(x.kwh ?? 0), 0) : null;
  });
  const kwhLinea = new Map(LINEAS.map((l) => [l, suma(kwhLineaSeg(l))]));
  const totalKwh = suma([...kwhLinea.values()]);
  const activaDe = new Map(LINEAS.map((l) => [l, activaDominante(calendario, l, desde, hasta)]));
  const lineas: EnergiaLinea[] = LINEAS.map((l) => {
    const k = kwhLinea.get(l) ?? null;
    return {
      linea: l,
      kwh: k === null ? null : redondeo(k),
      pct: k !== null && totalKwh ? redondeo((k / totalKwh) * 100, 1) : null,
      activa: activaDe.get(l) ?? true,
    };
  });

  // --- Tarifas
  const tarifaFin = tarifaDelDia(tarifas, diaColombia(new Date(hasta.getTime() - 1)));
  const tarifasOut: Tarifa[] = tarifas.map((t) => ({
    costoId: t.costo_id ?? null, franja: t.franja ?? null,
    desde: fecha(t.desde) as string, hasta: fecha(t.hasta), copKwh: verCostos ? num(t.cop_kwh) : null,
    esEstimado: Boolean(t.es_estimado), fuente: t.fuente,
  }));
  const productosOut: PrecioProducto[] = productos.map((p) => ({
    precioId: p.precio_id ?? null, productoId: p.producto_id ?? null, formatoId: p.formato_id ?? null,
    producto: p.producto ?? '', formato: p.formato ?? '', calidad: p.calidad ?? '', desde: fecha(p.desde) as string, hasta: fecha(p.hasta),
    copM2: verCostos ? num(p.cop_m2) : null, esEstimado: Boolean(p.es_estimado),
  }));

  // --- Lotes y selector
  // kWh por línea (CEROS + tramos + otros: mismo criterio que equipos[].porLinea) y por lote recortado al período
  const kwhLineaTotal = new Map<number, number>();
  for (const f of [...energiaPlana, ...otrosSegs.flat()]) {
    const l = f.linea ?? 0;
    if (l > 0) kwhLineaTotal.set(l, (kwhLineaTotal.get(l) ?? 0) + Number(f.kwh ?? 0));
  }
  const kwhLote = new Map((kwhLotesRaw ?? []).map((x) => [Number(x.lote_id), redondeo(Number(x.kwh ?? 0))]));
  const lotes: LoteOpcion[] = lotesRaw.map((l: FilaLote) => ({
    loteId: l.lote_id, codigo: l.codigo, linea: l.linea, producto: l.producto ?? '', formato: l.formato ?? '',
    desde: iso(l.inicio_real ?? l.inicio_prog), hasta: iso(l.fin_real),
    ...(modo === 'mes' ? { kwhPeriodo: kwhLote.get(l.lote_id) ?? null } : {}),
  }));
  const sinLote = modo === 'mes'
    ? [...kwhLineaTotal.entries()].sort((a, b) => a[0] - b[0]).map(([linea, total]) => {
        const enLotes = lotes.filter((l) => l.linea === linea).reduce((a, l) => a + (l.kwhPeriodo ?? 0), 0);
        const x = redondeo(total - enLotes);
        return { linea, kwh: Math.abs(x) < 0.05 ? 0 : x };
      })
    : undefined;
  const loteDeLinea = (linea: number): string | null => {
    let mejor: FilaLote | null = null;
    let max = 0;
    for (const l of lotesRaw.filter((x) => x.linea === linea)) {
      const i = l.inicio_real ?? l.inicio_prog;
      if (!i) continue;
      const f = l.fin_real ?? l.fin_prog ?? hasta;
      const sol = Math.min(f.getTime(), hasta.getTime()) - Math.max(i.getTime(), desde.getTime());
      if (sol > max) { max = sol; mejor = l; }
    }
    return mejor ? `${(mejor as FilaLote).codigo} · ${(mejor as FilaLote).producto ?? ''}` : null;
  };

  // --- Medidores (lecturas mensuales de los últimos 5 meses hasta el mes de `hasta`)
  const medidores: Medidor[] = medidoresRaw.map((m) => ({
    codigo: m.codigo, nombre: m.codigo, ambito: m.alcance, linea: m.linea,
    lecturas: medidorPorMes(lecturasMed.filter((x) => x.medidor_codigo === m.codigo), claveMes(sumarMeses(mesHasta, -4)), claveMes(mesHasta)),
  }));

  // --- Oportunidad
  const oportunidad: FilaOportunidad[] = LINEAS.map((l) => {
    const o = oport.find((x) => x.linea === l);
    const cop = verCostos ? num(o?.cop) : null;
    const m2 = num(o?.m2_perdidos);
    return {
      linea: l, activa: activaDe.get(l) ?? true, lote: loteDeLinea(l),
      minParados: num(o?.minutos), piezasMin: o?.piezas_min == null ? null : redondeo(Number(o.piezas_min), 2), areaM2: num(o?.area_m2),
      formato: o?.formato ?? null, m2Perdidos: m2 === null ? null : redondeo(m2, 2),
      copM2: cop !== null && m2 ? redondeo(cop / m2, 0) : null, cop: cop === null ? null : redondeo(cop, 0),
    };
  });

  // --- Informe por línea
  const informe: FilaInforme[] = LINEAS.map((l) => {
    const segKwh = kwhLineaSeg(l);
    let energiaCop: number | null = null;
    if (verCostos && segKwh.some((k) => k !== null)) {
      let total = 0;
      let completo = true;
      segs.forEach((s, i) => {
        const k = segKwh[i];
        if (k === null) return;
        const t = tarifaDelDia(tarifas, diaColombia(s.ini));
        if (!t) completo = false; else total += k * Number(t.cop_kwh);
      });
      energiaCop = completo ? redondeo(total, 0) : null;
    }
    const h = num(horas.find((x) => x.linea === l)?.horas);
    const r = repuestos.find((x) => x.linea === l);
    const oc = oportunidad.find((x) => x.linea === l)?.cop ?? null;
    return {
      linea: l, activa: activaDe.get(l) ?? true,
      kwh: kwhLinea.get(l) === null ? null : redondeo(kwhLinea.get(l) as number),
      energiaCop,
      horasTecnico: h === null ? null : redondeo(h, 2),
      manoObraCop: verCostos && h !== null && precioHora !== null ? redondeo(h * precioHora, 0) : null,
      repuestosUnd: num(r?.und),
      repuestosCop: verCostos ? (r?.cop == null ? null : redondeo(Number(r.cop), 0)) : null,
      oportunidadCop: oc,
    };
  });

  // --- Horas del período con datos: hasta la última lectura + 5 min (los tramos envían cada 20 min: si queda a < 30 min de `hasta`, se usa `hasta`)
  let fin = Math.min(hasta.getTime(), ahora.getTime());
  if (ultimoInstante) {
    let corte = ultimoInstante.getTime() + 5 * 60_000;
    if (hasta.getTime() - corte < 30 * 60_000) corte = hasta.getTime();
    fin = Math.min(fin, corte);
  }
  const horasPeriodo = ultimoInstante && fin > desde.getTime() ? redondeo((fin - desde.getTime()) / H, 2) : null;

  return {
    desde: desde.toISOString(), hasta: hasta.toISOString(), modo, loteId, soloLinea, verCostos,
    tarifaVigente: verCostos && tarifaFin ? num(tarifaFin.cop_kwh) : null,
    flujo: { totalKwh: totalKwh === null ? null : redondeo(totalKwh), lineas, ceros, horasPeriodo },
    ...(sinLote ? { sinLote } : {}),
    lotes, medidores, precios: { tarifas: tarifasOut, productos: productosOut }, oportunidad, informe, equipos: equiposOut,
  };
}

// ---------- Escritura de precios (solo ADMINISTRADOR; los procedimientos vuelven a verificar el rol) ----------
const FUENTE = 'Energía › Precios';

export interface GuardarPrecioProducto { productoId: number | null; formatoId: number | null; calidad: string; copM2: number; desde: string; hasta: string | null; motivo: string }
export interface GuardarTarifa { copKwh: number; desde: string; hasta: string | null; franja: string; motivo: string }

export async function guardarPrecioProducto(actorId: string, ip: string | null, b: GuardarPrecioProducto) {
  const r = await ejecutarSp('produccion.guardar_precio_producto', [
    ...escritura(actorId, ip),
    ['calidad', sql.VarChar(30), b.calidad],
    ['desde', sql.Date, b.desde],
    ['cop_m2', sql.Decimal(12, 2), b.copM2],
    ['fuente', sql.NVarChar(300), FUENTE],
    ['planta_num', sql.TinyInt, null],
    ['producto_id', sql.Int, b.productoId],
    ['formato_id', sql.Int, b.formatoId],
    ['hasta', sql.Date, b.hasta],
    ['es_estimado', sql.Bit, 0],
    ['motivo', sql.NVarChar(300), b.motivo],
  ]);
  return r.recordset[0] ?? null;
}

export async function guardarTarifa(actorId: string, ip: string | null, b: GuardarTarifa) {
  const r = await ejecutarSp('energia.guardar_tarifa_energia', [
    ...escritura(actorId, ip),
    ['desde', sql.Date, b.desde],
    ['cop_kwh', sql.Decimal(10, 2), b.copKwh],
    ['fuente', sql.NVarChar(300), FUENTE],
    ['planta_num', sql.TinyInt, null],
    ['franja', sql.VarChar(30), b.franja],
    ['hasta', sql.Date, b.hasta],
    ['es_estimado', sql.Bit, 0],
    ['motivo', sql.NVarChar(300), b.motivo],
  ]);
  return r.recordset[0] ?? null;
}
