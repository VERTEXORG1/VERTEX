import sql from 'mssql';
import { enteroPositivo, esEnteroPositivo, MAX_SMALLINT } from '../../shared/ids';
import * as repo from './bandeja.repository';
import type { FilaCaso } from './bandeja.repository';
import type {
  AccionGestion,
  CasoBandeja,
  CierreCaso,
  EntradaGestion,
  RespuestaGestion,
  CausaParo,
  FilaPareto,
  GraficaCaso,
  GrupoCaso,
  OrigenCaso,
  PuntoSerie,
  RespuestaBandeja,
  SerieCaso,
  TipoCaso,
} from './bandeja.types';

/** Ventana de «ahora» cuando no se pide periodo: ultimos 15 min (igual que /api/periodo/momento). */
export const VENTANA_AHORA_MIN = 15;
/** Tope del periodo pedido (dias): un año, para rangos de varios meses elegidos en el calendario. */
export const MAX_DIAS = 366;
const HORA_MS = 3_600_000;
/** Corte por defecto (minutos) entre lecturas de sobrecarga para separar casos; editable en SOBRECARGA_CORTE_MIN (5 a 1440). */
export const SOBRECARGA_CORTE_DEFECTO_MIN = 60;

export class ErrorBandeja extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export interface EntradaBandeja {
  linea?: unknown;
  cero?: unknown;
  desde?: unknown;
  hasta?: unknown;
}

function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorBandeja(400, `«${nombre}» debe ser una fecha ISO.`);
  // Sin zona explicita se toma como UTC (todo el sistema guarda UTC).
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  if (Number.isNaN(f.getTime())) throw new ErrorBandeja(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

export function resolverPeriodo(entrada: EntradaBandeja, ahora: Date) {
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) return { desde: new Date(ahora.getTime() - VENTANA_AHORA_MIN * 60_000), hasta: ahora };
  if (!d || !h) throw new ErrorBandeja(400, 'Indique «desde» y «hasta» juntos, o ninguno para «ahora».');
  if (d >= h) throw new ErrorBandeja(400, '«desde» debe ser anterior a «hasta».');
  if (h.getTime() - d.getTime() > MAX_DIAS * 86_400_000) throw new ErrorBandeja(400, `El periodo no puede superar ${MAX_DIAS} días.`);
  return { desde: d, hasta: h };
}

function lineaDe(valor: unknown): number | null {
  if (valor === undefined || valor === '') return null;
  const m = typeof valor === 'string' ? /^L?(\d{1,2})$/i.exec(valor.trim()) : null;
  if (!m || Number(m[1]) < 1) throw new ErrorBandeja(400, 'Línea no válida (?linea=<número>).');
  return Number(m[1]);
}

function ceroDe(valor: unknown): string | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^[A-Z0-9-]{1,20}$/i.test(valor.trim())) throw new ErrorBandeja(400, 'CERO no válido (?cero=CERO-013).');
  return valor.trim();
}

const iso = (d: Date | null | undefined) => (d ? d.toISOString() : null);
const nz = <T>(v: T | null | undefined): T | null => (v === undefined ? null : v);
const hz = (cHz: number | null) => (cHz === null ? null : Math.round(cHz) / 100);
const fmtHz = (v: number) => v.toFixed(1).replace('.', ',');
const redondeo = (v: number, d = 2) => Math.round(v * 10 ** d) / 10 ** d;

/** Tipo, grupo y grafica segun la fuente y su tipo en la base. */
function clasificar(f: FilaCaso): { tipo: TipoCaso; grupo: GrupoCaso; grafica: GraficaCaso } {
  const t = (f.tipo_raw ?? '').toUpperCase();
  switch (f.origen) {
    case 'CAMBIO_ESTADO':
      if (t === 'FALLA') return { tipo: 'paro', grupo: 'paro', grafica: 'corriente' };
      if (t.startsWith('TEMP')) return { tipo: 'adv', grupo: 'adv', grafica: 'temp' };
      if (t.startsWith('CORRIENTE')) return { tipo: 'adv', grupo: 'adv', grafica: 'corriente' };
      if (t === 'REVISAR') return { tipo: 'rev', grupo: 'adv', grafica: 'componente' };
      return { tipo: 'red', grupo: 'adv', grafica: 'nodo' }; // SIN_DATOS y los demas de red
    case 'EVENTO_INVERSOR':
      if (t === 'CAMBIO_FRECUENCIA') return { tipo: 'frec', grupo: 'adv', grafica: 'frec' };
      if (t === 'ALARMA') return { tipo: 'paro', grupo: 'paro', grafica: 'corriente' };
      if (t === 'SOBRECARGA') return { tipo: 'adv', grupo: 'adv', grafica: 'corriente' };
      return { tipo: 'adv', grupo: 'adv', grafica: 'arranque' }; // ARRANQUE y otros
    case 'AVISO_SIN_IDENTIFICAR':
      return { tipo: 'huerf', grupo: 'adv', grafica: 'huerf' };
    case 'PARO':
      if (f.causa_codigo === 'CORTE_ENERGIA') return { tipo: 'corte', grupo: 'paro', grafica: 'corte' };
      if (f.causa_codigo === 'BAJON_TENSION') return { tipo: 'tension', grupo: 'paro', grafica: 'tension' };
      return { tipo: 'paro', grupo: 'paro', grafica: 'corriente' };
  }
}

function textos(f: FilaCaso): { titulo: string; detalle: string } {
  const t = (f.tipo_raw ?? '').toUpperCase();
  const quien = f.cero ?? f.caja ?? 'equipo sin identificar';
  const lugar = [f.caja, f.posicion_en_caja != null ? `punto ${f.posicion_en_caja}` : null].filter(Boolean).join(' · ');
  switch (f.origen) {
    case 'CAMBIO_ESTADO': {
      const base: Record<string, string> = {
        SIN_DATOS: 'Sin datos',
        FALLA: 'Falla',
        REVISAR: 'Revisar',
        REEMPLAZADO: 'CERO reemplazado',
      };
      // Advertencia: la variable que la causó (p. ej. «Temperatura del motor: 67.50 °C supera…» → «Temperatura del motor sobre el umbral»)
      if (t === 'ADVERTENCIA' && f.detalle && f.detalle.includes(':')) return { titulo: `${f.detalle.split(':')[0].trim()} sobre el umbral: ${quien}`, detalle: f.detalle };
      const nombre = base[t] ?? (t.startsWith('TEMP') ? 'Temperatura alta' : t.startsWith('CORRIENTE') ? 'Corriente alta' : t || 'Cambio de estado');
      return { titulo: `${nombre}: ${quien}`, detalle: f.detalle ?? lugar };
    }
    case 'EVENTO_INVERSOR': {
      if (t === 'CAMBIO_FRECUENCIA') {
        const a = hz(f.valor_antes);
        const d = hz(f.valor_despues);
        const rango = a !== null && d !== null ? `${fmtHz(a)} → ${fmtHz(d)} Hz` : 'Cambio de frecuencia';
        return {
          titulo: `Cambio de frecuencia: ${quien}`,
          detalle: [rango, f.caja, f.origen_frecuencia ? `origen ${f.origen_frecuencia}` : null].filter(Boolean).join(' · '),
        };
      }
      if (t === 'ALARMA') {
        // La alarma concreta (p. ej. «Sobretemperatura externa (oH2)»), no el genérico «Alarma del inversor»
        const desc = (f.falla_descripcion ?? '').trim().replace(/^(alarma|falla)\s+(de|del|por)\s+/i, '');
        const nombre = desc ? desc.charAt(0).toUpperCase() + desc.slice(1) + (f.falla_sigla ? ` (${f.falla_sigla})` : '') : f.falla_sigla ? `Alarma ${f.falla_sigla}` : 'Alarma del inversor';
        return { titulo: `${nombre}: ${quien}`, detalle: lugar };
      }
      if (t === 'SOBRECARGA') {
        const n = f.lecturas ?? null;
        let resumen: string | null = null;
        if (n !== null) {
          const ult = f.ultima_lectura ?? f.fin;
          const min = ult ? Math.max(0, Math.round((ult.getTime() - f.instante.getTime()) / 60_000)) : 0;
          resumen = n <= 1 ? '1 lectura' : `${n} lecturas en ${min} min`;
        }
        return { titulo: `Corriente alta en ${quien}`, detalle: [lugar, resumen].filter(Boolean).join(' · ') };
      }
      return { titulo: `Arranque: ${quien}`, detalle: lugar };
    }
    case 'AVISO_SIN_IDENTIFICAR':
      return {
        titulo: `Sesión huérfana en ${f.caja ?? 'caja sin identificar'}${f.posicion_en_caja != null ? ` · punto ${f.posicion_en_caja}` : ''}`,
        detalle: f.cero ? `Atribuida a ${f.cero}` : 'Lecturas sin sonda que identifique el equipo',
      };
    case 'PARO': {
      const nombre = f.causa_codigo === 'CORTE_ENERGIA' ? 'Corte de energía' : f.causa_codigo === 'BAJON_TENSION' ? 'Bajón de tensión' : 'Paro';
      return { titulo: `${nombre}: ${quien}`, detalle: f.detalle ?? lugar };
    }
  }
}

const esResuelto = (v: boolean | number) => v === true || v === 1;

function minutosDe(f: FilaCaso): number | null {
  if (f.origen !== 'PARO' || !f.fin) return null;
  return Math.max(0, Math.round((f.fin.getTime() - f.instante.getTime()) / 60_000));
}

/** Usuario de la carga/minado: id A3B10000-...-0001 (guiones motivos.sql). Es tambien la cuenta `admin`:
 * solo cuenta como automatico si el cierre NO se hizo desde la Bandeja (sin fila en CasosGestion). */
const esUsuarioCarga = (id: string | null | undefined) => !!id && /^A3B10000-.*0001$/i.test(id);

/** Quien cerro y cuando: de CasosGestion o, sin fila, de la clasificacion vieja (Paros / CambiosEstado). null si nadie lo toco. */
function cierreDe(f: FilaCaso): CierreCaso | null {
  const conFila = f.g_estado != null;
  if (!conFila && f.cierre_en == null && f.cierre_usuario_id == null) return null;
  const usuario = f.cierre_usuario_nombre || f.cierre_username || null;
  return {
    usuario,
    en: iso(f.cierre_en),
    nota: conFila ? nz(f.g_nota) : null,
    descartado: conFila ? f.g_estado === 'DESCARTADO' : f.estado_raw === 'DESCARTADO',
    automatico: !conFila && (!f.cierre_usuario_id || esUsuarioCarga(f.cierre_usuario_id)),
  };
}

export function armarCaso(f: FilaCaso): CasoBandeja {
  const { tipo, grupo, grafica } = clasificar(f);
  const { titulo, detalle } = textos(f);
  const minutos = minutosDe(f);
  const prefijo: Record<OrigenCaso, string> = { CAMBIO_ESTADO: 'CE', EVENTO_INVERSOR: 'EV', AVISO_SIN_IDENTIFICAR: 'AV', PARO: 'PA' };
  const antes = hz(f.valor_antes);
  const despues = hz(f.valor_despues);
  const m2 = minutos !== null && f.piezas_min != null && f.area_m2 != null ? redondeo(minutos * f.piezas_min * f.area_m2) : null;
  const precio = f.precio_m2 != null ? Number(f.precio_m2) : null;
  return {
    id: `${prefijo[f.origen]}:${f.clave}`,
    origen: f.origen,
    tipo,
    grupo,
    grafica,
    instante: f.instante.toISOString(),
    fin: iso(f.fin),
    titulo,
    detalle,
    cabecera: titulo,
    linea: nz(f.linea),
    caja: nz(f.caja),
    cero: nz(f.cero),
    inversor_num: nz(f.inversor_num),
    posicion_en_caja: nz(f.posicion_en_caja),
    punto: nz(f.posicion_en_caja),
    rol: nz(f.rol),
    resuelto: esResuelto(f.resuelto),
    prioridad: nz(f.prioridad),
    minutosParo: minutos,
    causaSugeridaId: nz(f.causa_sugerida_id),
    causaId: nz(f.causa_id),
    refuerzos: nz(f.refuerzos),
    frecuencia:
      tipo === 'frec' && antes !== null && despues !== null
        ? { antesHz: antes, despuesHz: despues, origen: nz(f.origen_frecuencia), motivo: nz(f.motivo), caudalLh: f.caudal_lh != null ? Number(f.caudal_lh) : null }
        : null,
    lote: f.lote_codigo ? { codigo: f.lote_codigo, producto: nz(f.producto), formato: nz(f.formato) } : null,
    costo: { m2Perdidos: m2, precioM2: precio, total: m2 !== null && precio !== null ? redondeo(m2 * precio) : null },
    enRevision: f.g_estado === 'REVISION' && !esResuelto(f.resuelto),
    cierre: cierreDe(f),
    ceroAsignado: f.cero_asignado === true || f.cero_asignado === 1,
    ultimaLectura: f.lecturas !== undefined && f.lecturas !== null ? iso(f.ultima_lectura ?? f.fin) : null,
  };
}

const COMPARAR_CLAVE = (a: FilaCaso, b: FilaCaso) => {
  const x = Number(a.clave);
  const y = Number(b.clave);
  return Number.isNaN(x) || Number.isNaN(y) ? a.clave.localeCompare(b.clave) : x - y;
};

/**
 * Minutos de paro por causa dentro del periodo (tope: el menor entre `hasta` y `ahora`), de mayor a menor.
 * Entran los paros que vienen de antes o siguen abiertos; no los DESCARTADO. Cada minuto de un CERO cuenta una sola vez
 * (doble motor = un paro por motor): se unen los intervalos, primero los con causa (por inicio y clave) y despues los sin causa.
 * Las filas sin equipo (alcance SISTEMA) cuentan cada una por separado.
 */
export function calcularPareto(filas: FilaCaso[], causas: CausaParo[], desde: Date, hasta: Date, ahora: Date = hasta): FilaPareto[] {
  const nombre = new Map(causas.map((c) => [c.id, c.nombre]));
  const tope = Math.min(hasta.getTime(), ahora.getTime());
  const suma = new Map<string, number>(); // ms por causa
  const sumar = (causa: string, ms: number) => {
    if (ms > 0) suma.set(causa, (suma.get(causa) ?? 0) + ms);
  };
  const intervalo = (f: FilaCaso): [number, number] | null => {
    const ini = Math.max(f.instante.getTime(), desde.getTime());
    const fin = Math.min(f.fin ? f.fin.getTime() : tope, tope);
    return fin > ini ? [ini, fin] : null;
  };
  const causaDe = (f: FilaCaso) => (f.causa_id != null ? (nombre.get(f.causa_id) ?? 'Sin clasificar') : 'Sin clasificar');

  const porEquipo = new Map<number, FilaCaso[]>();
  for (const f of filas) {
    if (f.origen !== 'PARO' || f.estado_raw === 'DESCARTADO') continue;
    if (f.equipo_num == null) {
      const iv = intervalo(f);
      if (iv) sumar(causaDe(f), iv[1] - iv[0]);
      continue;
    }
    (porEquipo.get(f.equipo_num) ?? porEquipo.set(f.equipo_num, []).get(f.equipo_num)!).push(f);
  }
  for (const lista of porEquipo.values()) {
    const cubierto: [number, number][] = []; // intervalos ya contados (disjuntos)
    const porInicio = (a: FilaCaso, b: FilaCaso) => a.instante.getTime() - b.instante.getTime() || COMPARAR_CLAVE(a, b);
    const conCausa = lista.filter((f) => f.causa_id != null).sort(porInicio);
    const sinCausa = lista.filter((f) => f.causa_id == null).sort(porInicio);
    for (const f of [...conCausa, ...sinCausa]) {
      const iv = intervalo(f);
      if (!iv) continue;
      // Parte del intervalo que aun no esta cubierta
      let libres: [number, number][] = [iv];
      for (const [a, b] of cubierto) {
        libres = libres.flatMap(([x, y]): [number, number][] => {
          if (b <= x || a >= y) return [[x, y]];
          const partes: [number, number][] = [[x, Math.min(y, a)], [Math.max(x, b), y]];
          return partes.filter(([p, q]) => q > p);
        });
      }
      sumar(causaDe(f), libres.reduce((t, [x, y]) => t + (y - x), 0));
      cubierto.push(iv);
    }
  }
  return [...suma.entries()]
    .map(([causa, ms]) => ({ causa, minutos: Math.round(ms / 60_000) }))
    .filter((r) => r.minutos > 0)
    .sort((a, b) => b.minutos - a.minutos);
}

const RANGO_ESTADO: Record<string, number> = { CONFIRMADO: 0, PROPUESTO: 1, DESCARTADO: 2 };

/** Une los paros del mismo CERO con igual inicio y fin (doble motor): gana CONFIRMADO, PROPUESTO, DESCARTADO; luego con causa y clave menor. */
function unirParosDobles(filas: FilaCaso[]): { fila: FilaCaso; unidas: number }[] {
  const grupos = new Map<string, FilaCaso[]>();
  const salida: { fila: FilaCaso; unidas: number }[] = [];
  for (const f of filas) {
    if (f.origen !== 'PARO' || f.equipo_num == null) {
      salida.push({ fila: f, unidas: 1 });
      continue;
    }
    const k = `${f.equipo_num}|${f.instante.getTime()}|${f.fin ? f.fin.getTime() : 'x'}`;
    (grupos.get(k) ?? grupos.set(k, []).get(k)!).push(f);
  }
  for (const g of grupos.values()) {
    const gana = [...g].sort(
      (a, b) =>
        (RANGO_ESTADO[a.estado_raw ?? ''] ?? 3) - (RANGO_ESTADO[b.estado_raw ?? ''] ?? 3) ||
        Number(b.causa_id != null) - Number(a.causa_id != null) ||
        COMPARAR_CLAVE(a, b),
    )[0]!;
    salida.push({ fila: gana, unidas: g.length });
  }
  return salida;
}

/** Corte en minutos: solo enteros de 5 a 1440; si falta o no sirve, el de por defecto. */
function corteValido(crudo: string | null | undefined): number {
  const t = (crudo ?? '').trim();
  if (!/^\d{1,4}$/.test(t)) return SOBRECARGA_CORTE_DEFECTO_MIN;
  const n = Number(t);
  return n >= 5 && n <= 1440 ? n : SOBRECARGA_CORTE_DEFECTO_MIN;
}

/** Sin VER_COSTOS: todo campo en COP (precio por m² y total de cada caso) va en null; los m² y minutos no son pesos */
export function sinPesos(c: CasoBandeja): CasoBandeja {
  return { ...c, costo: { ...c.costo, precioM2: null, total: null } };
}

/** `verCostos` false (por defecto) recorta los pesos en el servidor */
export async function leerBandeja(entrada: EntradaBandeja, ahora: Date = new Date(), verCostos = false): Promise<RespuestaBandeja> {
  const linea = lineaDe(entrada.linea);
  const cero = ceroDe(entrada.cero);
  const { desde, hasta } = resolverPeriodo(entrada, ahora);
  const [corteCrudo, causasDb] = await Promise.all([repo.leerCorteSobrecarga(), repo.listarCausas()]);
  const corte = corteValido(corteCrudo);
  const filas = await repo.listarCasos(desde, hasta, linea, cero, corte);
  const causas: CausaParo[] = causasDb.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre, ambito: c.ambito ?? null }));
  const casos = unirParosDobles(filas)
    .map(({ fila, unidas }) => {
      const c = armarCaso(fila);
      return unidas > 1 ? { ...c, detalle: [c.detalle, `${unidas} motores`].filter(Boolean).join(' · ') } : c;
    })
    .sort((a, b) => (a.instante < b.instante ? 1 : a.instante > b.instante ? -1 : a.id.localeCompare(b.id)));
  return {
    periodo: { desde: desde.toISOString(), hasta: hasta.toISOString() },
    causas,
    casos: verCostos ? casos : casos.map(sinPesos),
    pareto: calcularPareto(filas, causas, desde, hasta, ahora),
    verCostos,
  };
}

const PREFIJO_ORIGEN: Record<string, OrigenCaso> = {
  CE: 'CAMBIO_ESTADO',
  EV: 'EVENTO_INVERSOR',
  AV: 'AVISO_SIN_IDENTIFICAR',
  PA: 'PARO',
};
export function parsearId(id: string): { origen: OrigenCaso; clave: string } {
  const m = /^([A-Z]{2}):(.{1,40})$/.exec(id);
  const origen = m ? PREFIJO_ORIGEN[m[1]] : undefined;
  if (!m || !origen) throw new ErrorBandeja(400, 'Identificador de caso no válido.');
  const clave = m[2];
  if (!esEnteroPositivo(clave, 9_223_372_036_854_775_000)) throw new ErrorBandeja(400, 'Identificador de caso no válido.');
  return { origen, clave };
}

export async function leerSerie(id: string): Promise<SerieCaso> {
  const { origen, clave } = parsearId(id);
  const f = await repo.buscarCaso(origen, clave);
  if (!f) throw new ErrorBandeja(404, 'Caso no encontrado.');
  const caso = armarCaso(f);
  const t0 = f.instante.getTime();
  const quien = f.cero ?? f.caja ?? 'sin identificar';
  const sufijo = [quien, f.caja && f.caja !== quien ? f.caja : null].filter(Boolean).join(' · ');
  let metrica: repo.MetricaSerie = 'corriente';
  let desde = new Date(t0 - 2 * HORA_MS);
  let hasta = new Date(t0 + 2 * HORA_MS);
  let titulo = `CORRIENTE · ${sufijo}`;
  let unidad = 'A';
  switch (caso.grafica) {
    case 'frec':
      metrica = 'frec';
      titulo = `FRECUENCIA DE SALIDA · ${sufijo}`;
      unidad = 'Hz';
      break;
    case 'arranque':
      titulo = `ARRANQUE · corriente · ${sufijo}`;
      break;
    case 'temp':
      metrica = 'temp';
      desde = new Date(t0 - 24 * HORA_MS);
      hasta = f.instante;
      titulo = `TEMPERATURA DEL MOTOR · ${sufijo}`;
      unidad = '°C';
      break;
    case 'nodo':
      metrica = 'nodo';
      desde = new Date(t0 - 2 * HORA_MS);
      hasta = f.instante;
      titulo = `PAQUETES DEL NODO · ${f.caja ?? 'caja sin identificar'}`;
      unidad = 'paquetes por ventana de 5 min';
      break;
    case 'huerf':
      metrica = 'frec';
      hasta = f.fin ?? f.instante;
      desde = f.instante;
      titulo = `FRECUENCIA DEL INVERSOR · ${f.caja ?? 'caja sin identificar'}${f.posicion_en_caja != null ? ` · punto ${f.posicion_en_caja}` : ''}`;
      unidad = 'Hz';
      break;
    default: // corriente, corte, tension, componente: corriente del equipo +-2 h
      break;
  }

  const huerf = caso.grafica === 'huerf';
  const crudos = await repo.leerSerie({
    metrica,
    desde,
    hasta,
    equipoNum: huerf ? null : f.equipo_num,
    cajaNum: f.caja_num,
    inversorNum: huerf ? f.inversor_num : null,
  });
  const puntos: PuntoSerie[] = crudos.map((p) => ({ t: p.t.toISOString(), v: p.v === null || p.v === undefined ? null : redondeo(Number(p.v), 3) }));

  let umbral: SerieCaso['umbral'] = null;
  if (metrica === 'corriente' && f.equipo_num != null) {
    const nominal = await repo.corrienteNominal(f.equipo_num, f.instante);
    if (nominal !== null) umbral = { valor: Number(nominal), texto: `Nominal ${String(Number(nominal)).replace('.', ',')} A` };
  }
  return {
    casoId: caso.id,
    grafica: caso.grafica,
    titulo,
    unidad,
    umbral,
    puntos,
    marca: { t: caso.instante, texto: huerf ? 'Inicio del aviso' : 'Instante del caso' },
  };
}

const ACCIONES: readonly AccionGestion[] = ['ANOTAR', 'DESCARTAR', 'REVISION', 'ASIGNAR'];
const MAX_NOTA = 500;
const MIN_NOTA_DESCARTE = 10;
const ESTADO_DE_THROW: Record<number, number> = { 50400: 400, 50403: 403, 50404: 404, 50409: 409 };

/** THROW 50400/50403/50404/50409 del procedimiento -> ErrorBandeja (400/403/404/409); lo demas pasa igual. */
function traducirErrorSp(err: unknown): unknown {
  if (err instanceof sql.RequestError) {
    const estado = ESTADO_DE_THROW[err.number ?? 0];
    if (estado) return new ErrorBandeja(estado, err.message.replace(/^[A-Z][A-Z_]{3,}:\s*/, ''));
  }
  return err;
}

function textoNota(v: unknown): string | null {
  if (v === undefined || v === null) return null;
  if (typeof v !== 'string') throw new ErrorBandeja(400, '«nota» debe ser texto.');
  const t = v.trim();
  if (t.length > MAX_NOTA) throw new ErrorBandeja(400, `«nota» no puede superar ${MAX_NOTA} caracteres.`);
  return t || null;
}

/** Valida la entrada de gestion (sin tocar la base). */
export function validarGestion(e: EntradaGestion) {
  const accion = e.accion as AccionGestion;
  if (typeof e.accion !== 'string' || !ACCIONES.includes(accion)) throw new ErrorBandeja(400, '«accion» debe ser ANOTAR, DESCARTAR, REVISION o ASIGNAR.');
  let causaId: number | null = null;
  if (e.causaId !== undefined && e.causaId !== null) {
    causaId = enteroPositivo(e.causaId, MAX_SMALLINT);
    if (causaId === null) throw new ErrorBandeja(400, '«causaId» no es válido.');
  }
  if (accion === 'ANOTAR' && causaId === null) throw new ErrorBandeja(400, 'Anotar exige «causaId».');
  const nota = textoNota(e.nota);
  if (accion === 'DESCARTAR' && (nota?.length ?? 0) < MIN_NOTA_DESCARTE) {
    throw new ErrorBandeja(400, `Descartar exige una nota de al menos ${MIN_NOTA_DESCARTE} caracteres.`);
  }
  let equipoDestino: string | null = null;
  // Sobrecarga agrupada: la ultima lectura va en TODAS las acciones; sin ella solo se gestionaria el primer evento del grupo
  const hasta = fechaIso(e.hasta ?? undefined, 'hasta');
  if (accion === 'ASIGNAR') {
    equipoDestino = ceroDe(e.ceroDestino);
    if (!equipoDestino) throw new ErrorBandeja(400, 'Asignar exige «ceroDestino».');
  }
  return { accion, causaId, nota, equipoDestino, hasta };
}

/** Anota causa, descarta, pide revision, mueve de CERO o corrige un caso. Devuelve la ultima fila del ultimo resultado del procedimiento. */
export async function gestionarCaso(id: string, actorId: string, ip: string | null, entrada: EntradaGestion): Promise<RespuestaGestion> {
  const { clave } = parsearId(id);
  const v = validarGestion(entrada);
  let fila: Record<string, unknown> | null;
  try {
    fila = await repo.gestionarCaso({ actorId, origen: id.slice(0, 2), clave, ...v, ip });
  } catch (err) {
    throw traducirErrorSp(err);
  }
  const causa = fila?.causa_id ?? fila?.causaId;
  return {
    id,
    estado: typeof fila?.estado === 'string' ? fila.estado : '',
    causaId: causa == null ? null : Number(causa),
    nota: typeof fila?.nota === 'string' ? fila.nota : null,
  };
}
