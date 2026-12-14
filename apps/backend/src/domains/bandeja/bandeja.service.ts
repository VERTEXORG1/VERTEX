import { esEnteroPositivo } from '../../shared/ids';
import * as repo from './bandeja.repository';
import type { FilaCaso } from './bandeja.repository';
import type {
  CasoBandeja,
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
/** Tope del periodo pedido (dias), igual que /api/periodo/momento. */
export const MAX_DIAS = 32;
const HORA_MS = 3_600_000;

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
  const lugar = [f.caja, f.posicion_en_caja != null ? `toma ${f.posicion_en_caja}` : null].filter(Boolean).join(' · ');
  switch (f.origen) {
    case 'CAMBIO_ESTADO': {
      const base: Record<string, string> = {
        SIN_DATOS: 'Sin datos',
        FALLA: 'Falla',
        REVISAR: 'Revisar',
      };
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
        const falla = [f.falla_sigla, f.falla_descripcion].filter(Boolean).join(' · ');
        return { titulo: `Alarma del inversor: ${quien}`, detalle: [falla || null, lugar || null].filter(Boolean).join(' · ') };
      }
      if (t === 'SOBRECARGA') return { titulo: `Corriente alta en ${quien}`, detalle: lugar };
      return { titulo: `Arranque: ${quien}`, detalle: lugar };
    }
    case 'AVISO_SIN_IDENTIFICAR':
      return {
        titulo: `Sesión huérfana en ${f.caja ?? 'caja sin identificar'}${f.posicion_en_caja != null ? ` · toma ${f.posicion_en_caja}` : ''}`,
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
  };
}

/** Minutos de paro por causa (solo paros con fin, no descartados, que empiezan dentro del periodo), de mayor a menor. */
export function calcularPareto(filas: FilaCaso[], causas: CausaParo[], desde: Date, hasta: Date): FilaPareto[] {
  const nombre = new Map(causas.map((c) => [c.id, c.nombre]));
  const suma = new Map<string, number>();
  for (const f of filas) {
    if (f.origen !== 'PARO' || f.estado_raw === 'DESCARTADO') continue;
    if (f.instante < desde || f.instante >= hasta) continue;
    const min = minutosDe(f);
    if (min === null) continue;
    const causa = f.causa_id != null ? (nombre.get(f.causa_id) ?? 'Sin clasificar') : 'Sin clasificar';
    suma.set(causa, (suma.get(causa) ?? 0) + min);
  }
  return [...suma.entries()].map(([causa, minutos]) => ({ causa, minutos })).sort((a, b) => b.minutos - a.minutos);
}

export async function leerBandeja(entrada: EntradaBandeja, ahora: Date = new Date()): Promise<RespuestaBandeja> {
  const linea = lineaDe(entrada.linea);
  const cero = ceroDe(entrada.cero);
  const { desde, hasta } = resolverPeriodo(entrada, ahora);
  const [filas, causasDb] = await Promise.all([repo.listarCasos(desde, hasta, linea, cero), repo.listarCausas()]);
  const causas: CausaParo[] = causasDb.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre }));
  const casos = filas.map(armarCaso).sort((a, b) => (a.instante < b.instante ? 1 : a.instante > b.instante ? -1 : a.id.localeCompare(b.id)));
  return {
    periodo: { desde: desde.toISOString(), hasta: hasta.toISOString() },
    causas,
    casos,
    pareto: calcularPareto(filas, causas, desde, hasta),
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
      titulo = `FRECUENCIA DEL INVERSOR · ${f.caja ?? 'caja sin identificar'}${f.posicion_en_caja != null ? ` · toma ${f.posicion_en_caja}` : ''}`;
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
