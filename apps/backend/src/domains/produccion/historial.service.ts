import { leerFuentesHistorial, leerLoteHistorial, type FilaAuditoria, type FilaPlan, type FilaLoteHistorial, type FuentesHistorial } from './historial.repository';

export interface DetalleCambio { campo: string; antes: string | null; despues: string | null }
export interface EventoHistorial { cuando: string; quien: string; cambio: string; detalle: DetalleCambio[]; motivo: string | null }

type Datos = Record<string, unknown>;

const SISTEMA = 'Sistema';
const MAX_EVENTOS = 200;

const CAMBIOS: Record<string, string> = {
  PROD_PROGRAMA_CARGAR: 'Programa cargado', PROD_INICIAR: 'Inicio', PROD_DETENER: 'Lote detenido', PROD_REANUDAR: 'Lote reanudado',
  PROD_FINALIZAR: 'Fin del lote', PROD_CANCELAR: 'Lote cancelado', PROD_CORREGIR_INICIO: 'Inicio real corregido',
  PROD_LOTE_CERRAR: 'Cierre del lote', PROD_LOTE_SIGUIENTE: 'Siguiente lote', PROD_LOTE_VENCER: 'Venció sin cierre',
  PROD_M2_GUARDAR: 'm² registrados',
};

// Solo estos campos salen; cualquier otro se ignora
const CAMPOS: [string, string][] = [
  ['estado', 'Estado'], ['producto', 'Producto'], ['formato', 'Formato'], ['linea', 'Línea'],
  ['inicio_prog', 'Inicio programado'], ['fin_prog', 'Fin programado'], ['inicio_real', 'Inicio real'], ['fin_real', 'Fin real'],
  ['fin_tentativo', 'Fin tentativo'], ['m2_programados', 'm² programados'], ['m2_necesidad', 'm² requeridos'], ['m2_stock', 'm² de stock'],
  ['umbral_pct', 'Umbral'], ['m2_primera', 'm² 1.ª'], ['m2_segunda', 'm² 2.ª'], ['m2_tercera', 'm² 3.ª'], ['m2_rotura', 'm² rotura'],
  ['m2_censado', 'm² censados'], ['siguiente_lote', 'Siguiente lote'], ['reprogramados', 'Lotes reprogramados'],
];

const ESTADOS: Record<string, string> = {
  PROGRAMADO: 'Programado', EN_PROCESO: 'En curso', TERMINADO: 'Finalizado', DETENIDO: 'Detenido', CANCELADO: 'Cancelado',
};

const FECHA_SIN_HUSO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?$/;

/** Valor como texto: fechas (guardadas en UTC sin huso) a ISO con Z, estados en palabras */
function texto(v: unknown, clave = ''): string | null {
  if (v == null || v === '') return null;
  if (v instanceof Date) return v.toISOString();
  if (typeof v === 'number') return String(v);
  if (typeof v !== 'string') return null;
  if (clave === 'estado') return ESTADOS[v] ?? v;
  if (FECHA_SIN_HUSO.test(v)) {
    const d = new Date(`${v}Z`);
    return Number.isNaN(d.getTime()) ? v : d.toISOString();
  }
  return v;
}

function json(s: string | null): Datos | null {
  if (!s) return null;
  try {
    const d: unknown = JSON.parse(s);
    return d && typeof d === 'object' && !Array.isArray(d) ? (d as Datos) : null;
  } catch {
    return null;
  }
}

function diferencias(antes: Datos | null, despues: Datos | null): DetalleCambio[] {
  const r: DetalleCambio[] = [];
  for (const [clave, campo] of CAMPOS) {
    if (!despues || !(clave in despues)) continue;
    const a = texto(antes?.[clave], clave), d = texto(despues[clave], clave);
    // m² 3.ª y censados en cero no son un dato digitado
    if (a === d || (a === null && d === '0' && (clave === 'm2_tercera' || clave === 'm2_censado'))) continue;
    r.push({ campo, antes: a, despues: d });
  }
  return r;
}

/** Quita el código del lote que los procedimientos anteponen a la nota */
const nota = (m: string | null): string | null => m?.replace(/^L\d+-\d{4}-\d+( version \d+)?: /, '').trim() || null;

interface Evento extends EventoHistorial { accion: string; datos: Datos | null; original: string | null }

function deCierre(a: FilaAuditoria, cierres: FuentesHistorial['cierres']): DetalleCambio[] {
  const vn = json(a.valor_nuevo);
  const version = Number(vn?.version);
  const m2 = (v: number): Datos | null => {
    const c = cierres.find((x) => Number(x.version) === v);
    return c ? {
      m2_primera: c.m2_digitado_primera, m2_segunda: c.m2_digitado_segunda, m2_tercera: c.m2_digitado_tercera,
      m2_rotura: c.m2_digitado_rotura, m2_censado: c.m2_censado,
    } : null;
  };
  const actual = m2(version) ?? (vn && {
    m2_primera: vn.censado_primera, m2_segunda: vn.censado_segunda, m2_tercera: vn.censado_tercera, m2_rotura: vn.censado_rotura, m2_censado: vn.m2_censado,
  });
  return diferencias(m2(version - 1), actual && { ...actual, fin_real: vn?.fin_real });
}

function deAuditoria(a: FilaAuditoria, cierres: FuentesHistorial['cierres']): Evento {
  const vn = json(a.valor_nuevo), va = json(a.valor_anterior);
  let detalle: DetalleCambio[] = [];
  if (a.accion === 'PROD_LOTE_CERRAR') detalle = deCierre(a, cierres);
  else if (a.accion === 'PROD_LOTE_SIGUIENTE') {
    // En «antes» viene el lote que cerró (otro lote), no el valor anterior de este
    detalle = diferencias(null, vn && { inicio_real: vn.inicio_real, reprogramados: vn.reprogramados });
    const previo = texto(va?.lote_cerrado);
    if (previo) detalle.unshift({ campo: 'Lote anterior', antes: null, despues: previo });
  } else if (a.accion === 'PROD_LOTE_VENCER') {
    const desde = texto(vn?.fin_abierto_en);
    if (desde) detalle = [{ campo: 'Abierto sin cierre desde', antes: null, despues: desde }];
  } else if (a.accion !== 'PROD_PROGRAMA_CARGAR') detalle = diferencias(va, vn);
  return {
    accion: a.accion, datos: vn, original: a.motivo,
    cuando: a.fecha.toISOString(), quien: a.username ?? SISTEMA, cambio: CAMBIOS[a.accion] ?? 'Otro cambio', detalle,
    motivo: a.accion === 'PROD_LOTE_VENCER' ? null : nota(a.motivo),
  };
}

const esCarga = (e: Evento) => e.accion === 'PROD_PROGRAMA_CARGAR' || e.accion === 'AGREGADO';
const DE_CARGA = ['inicio_prog', 'fin_prog', 'm2_necesidad', 'umbral_pct'];

const quienPlan = (h: FilaPlan) => (h.origen === 'SISTEMA' ? SISTEMA : h.quien ?? SISTEMA);

function dePrograma(h: FilaPlan): Evento | null {
  const antes = json(h.antes_json), despues = json(h.despues_json);
  const agregado = !!antes && Object.keys(antes).length === 0;
  // Al agregarlo, los mismos datos que «Programa cargado»: producto, formato y línea ya están en su fila
  const detalle = agregado ? diferencias(null, despues && Object.fromEntries(DE_CARGA.map((k) => [k, despues[k]]))) : diferencias(antes, despues);
  if (antes && despues && !detalle.length) return null;
  const solo = detalle.length === 1 ? detalle[0].campo : null;
  const cambio = agregado ? 'Lote agregado al programa'
    : solo === 'Umbral' ? 'Umbral' : solo === 'm² requeridos' ? 'm² requeridos' : 'Programa modificado';
  return {
    accion: agregado ? 'AGREGADO' : 'MODIFICADO', datos: null, original: h.motivo,
    cuando: h.cambiado_en.toISOString(), quien: quienPlan(h), cambio,
    detalle: antes && despues ? detalle : [], motivo: nota(h.motivo),
  };
}

/** Valores con que se cargó el lote: los de hoy, salvo los que cambió el programa (vale el «antes» del cambio más viejo) */
function iniciales(lote: Partial<FilaLoteHistorial>, planes: FilaPlan[]): DetalleCambio[] {
  const v: Datos = { inicio_prog: lote.inicio_prog, fin_prog: lote.fin_prog, m2_necesidad: lote.m2_necesidad, umbral_pct: lote.umbral_pct };
  const viejos = planes.filter((h) => h.tipo === 'PROGRAMA').sort((a, b) => b.cambiado_en.getTime() - a.cambiado_en.getTime());
  for (const h of viejos) {
    const antes = json(h.antes_json);
    for (const k of Object.keys(v)) if (antes && antes[k] != null) v[k] = antes[k];
  }
  return diferencias(null, v);
}

/**
 * Une HistorialPlanes y Auditoría sin repetir: el mismo cambio se reconoce por su contenido (no por la hora, que en los datos
 * sembrados difiere entre las dos tablas).
 */
export function armarHistorial(f: FuentesHistorial, lote: Partial<FilaLoteHistorial> = {}): EventoHistorial[] {
  const eventos: Evento[] = f.auditoria.map((a) => deAuditoria(a, f.cierres));
  const programa = f.planes.filter((h) => h.tipo === 'PROGRAMA').map((h) => ({ h, e: dePrograma(h) }));
  // Si el lote se agregó al programa después, la carga original del programa no lo incluía
  const agregado = programa.some((p) => p.e?.accion === 'AGREGADO');
  const base = agregado ? eventos.filter((e) => e.accion !== 'PROD_PROGRAMA_CARGAR') : eventos;
  // Lotes sin auditoría de carga: la creación queda en el propio lote (quién y cuándo)
  if (lote.creado_en && !agregado && !base.some((e) => e.accion === 'PROD_PROGRAMA_CARGAR')) {
    base.push({
      accion: 'PROD_PROGRAMA_CARGAR', datos: null, original: null, cuando: lote.creado_en.toISOString(), quien: lote.creado_por ?? SISTEMA,
      cambio: CAMBIOS.PROD_PROGRAMA_CARGAR, detalle: [], motivo: null,
    });
  }
  for (const e of base) if (e.accion === 'PROD_PROGRAMA_CARGAR') e.detalle = iniciales(lote, f.planes);
  for (const p of programa) if (p.e) base.push(p.e);

  const con = (...acciones: string[]) => base.filter((e) => acciones.includes(e.accion));
  const tiene = (clave: string, valor: string | null, ...acciones: string[]) => con(...acciones).some((e) => texto(e.datos?.[clave]) === valor);
  const propio = (h: FilaPlan, cambio: string, detalle: DetalleCambio[]): Evento => {
    const e: Evento = {
      accion: 'PLAN', datos: null, original: h.motivo, cuando: h.cambiado_en.toISOString(), quien: quienPlan(h), cambio, detalle,
      motivo: h.origen === 'SISTEMA' ? null : nota(h.motivo),
    };
    base.push(e);
    return e;
  };
  const reprogramados = new Map<string, Evento>();

  for (const h of f.planes) {
    if (h.tipo !== 'LOTE') continue;
    const antes = texto(h.antes), despues = texto(h.despues);
    if (h.campo === 'INICIO_REAL') {
      if (tiene('inicio_real', despues, 'PROD_INICIAR', 'PROD_LOTE_SIGUIENTE', 'PROD_CORREGIR_INICIO', 'PROD_FINALIZAR')) continue;
      const inicios = con('PROD_INICIAR', 'PROD_LOTE_SIGUIENTE');
      if (!inicios.length) propio(h, 'Inicio', [{ campo: 'Inicio real', antes, despues }]);
      // Auditorías viejas del inicio sin la hora: se completa (si hubo corrección, el valor ya es el corregido)
      else if (!con('PROD_CORREGIR_INICIO').length) {
        const primero = inicios.reduce((x, y) => (y.cuando < x.cuando ? y : x));
        if (!primero.detalle.some((d) => d.campo === 'Inicio real')) primero.detalle.push({ campo: 'Inicio real', antes, despues });
      }
    } else if (h.campo === 'FIN_REAL') {
      if (tiene('fin_real', despues, 'PROD_LOTE_CERRAR', 'PROD_FINALIZAR')) continue;
      propio(h, 'Fin real', [{ campo: 'Fin real', antes, despues }]);
    } else if (h.campo === 'FIN_ABIERTO') {
      if (!con('PROD_LOTE_VENCER').length) propio(h, 'Venció sin cierre', [{ campo: 'Abierto sin cierre desde', antes, despues }]);
    } else if (h.campo === 'INICIO_VIGENTE' || h.campo === 'FIN_VIGENTE') {
      if (antes === despues) continue;
      const d = { campo: h.campo === 'INICIO_VIGENTE' ? 'Inicio vigente' : 'Fin tentativo', antes, despues };
      const clave = `${h.cambiado_en.toISOString()}|${quienPlan(h)}`;
      const destino = con('PROD_LOTE_SIGUIENTE').find((e) => e.original === h.motivo)
        ?? programa.find((p) => p.e && p.h.cambiado_en.getTime() === h.cambiado_en.getTime())?.e
        ?? reprogramados.get(clave);
      if (!destino) reprogramados.set(clave, propio(h, 'Reprogramación', [d]));
      else if (!destino.detalle.some((x) => x.campo === d.campo)) destino.detalle.push(d);
    }
  }

  return base
    // La carga es siempre lo primero que le pasó al lote, aunque en datos sembrados su hora sea posterior
    .sort((a, b) => Number(esCarga(a)) - Number(esCarga(b)) || b.cuando.localeCompare(a.cuando))
    .slice(0, MAX_EVENTOS)
    .map(({ cuando, quien, cambio, detalle, motivo }) => ({ cuando, quien, cambio, detalle, motivo }));
}

/** null si el lote no existe */
export async function leerHistorialLote(lote_id: number): Promise<{ eventos: EventoHistorial[] } | null> {
  const lote = await leerLoteHistorial(lote_id);
  return lote ? { eventos: armarHistorial(await leerFuentesHistorial(lote), lote) } : null;
}
