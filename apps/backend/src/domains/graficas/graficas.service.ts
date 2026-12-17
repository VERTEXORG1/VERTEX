import { ErrorHttp } from '../series/series.service';
import * as repo from './graficas.repository';
import {
  VARIABLES_AMB, type Agregacion, type Ambito, type Banda, type ObjetosGraficas, type PuntoSerie, type SeriesGraficas,
  type VariableId, type VistaGuardada, type VistaJson,
} from './graficas.types';

const DIA = 86_400_000;
const H = 3_600_000;
const PASO: Record<Agregacion, number> = { '5': 300_000, h: H, d: DIA };
const AMBITOS_OK = ['C', 'K', 'L', 'P', 'T'];
const AGR_OK = ['5', 'h', 'd'];
const NOTA_5MIN = 'Con 5 min se muestran las últimas 48 h del rango (576 puntos por variable).';

type Fila = Record<string, unknown>;
const iso = (v: unknown): string => (v instanceof Date ? v : new Date(String(v))).toISOString();
const isoNull = (v: unknown): string | null => (v === null || v === undefined ? null : iso(v));
const esVariable = (v: unknown): v is VariableId => typeof v === 'string' && Object.prototype.hasOwnProperty.call(VARIABLES_AMB, v);

/** AAAA-MM-DD estricto y real */
function fechaDia(valor: unknown, nombre: string): string {
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(valor)) throw new ErrorHttp(400, `«${nombre}» debe ser una fecha AAAA-MM-DD.`);
  const f = new Date(`${valor}T00:00:00Z`);
  if (Number.isNaN(f.getTime()) || f.toISOString().slice(0, 10) !== valor) throw new ErrorHttp(400, `«${nombre}» no es una fecha válida.`);
  return valor;
}

/** Día de Colombia → 00:00 hora de Colombia en UTC */
const inicioDiaUtc = (dia: string): Date => new Date(`${dia}T05:00:00Z`);

export async function leerObjetos(): Promise<ObjetosGraficas> {
  const { mes, objetos } = await repo.leerObjetos();
  const objs: ObjetosGraficas['objetos'] = { C: [], K: [], L: [], P: [], T: [] };
  for (const o of objetos) {
    const amb = String(o.ambito) as Ambito;
    if (!objs[amb]) continue;
    objs[amb].push({ codigo: String(o.codigo), linea: o.linea === null || o.linea === undefined ? null : Number(o.linea) });
  }
  return { mes: { desde: String(mes[0]?.desde ?? ''), hasta: String(mes[0]?.hasta ?? '') }, objetos: objs };
}

/** Variables que son pesos (COP): sin VER_COSTOS salen en null */
export const VARIABLES_COP: readonly VariableId[] = ['cop', 'copop', 'precio'];

export async function leerSeries(q: Record<string, unknown>, verCostos = false): Promise<SeriesGraficas> {
  const amb = q.amb;
  if (typeof amb !== 'string' || !AMBITOS_OK.includes(amb)) throw new ErrorHttp(400, '«amb» debe ser C, K, L, P o T.');
  const obj = q.obj;
  if (typeof obj !== 'string' || obj.trim() === '' || obj.length > 60) throw new ErrorHttp(400, '«obj» es obligatorio (máximo 60 caracteres).');
  const agr = q.agr;
  if (typeof agr !== 'string' || !AGR_OK.includes(agr)) throw new ErrorHttp(400, '«agr» debe ser 5, h o d.');
  if (typeof q.vars !== 'string' || q.vars.trim() === '') throw new ErrorHttp(400, '«vars» es obligatorio (1 a 4 variables separadas por coma).');
  const pedidas = [...new Set(q.vars.split(',').map((s) => s.trim()).filter(Boolean))];
  if (pedidas.length < 1 || pedidas.length > 4) throw new ErrorHttp(400, 'Pida de 1 a 4 variables.');
  const malas = pedidas.filter((v) => !esVariable(v));
  if (malas.length) throw new ErrorHttp(400, `Variable desconocida: ${malas.join(', ')}.`);
  const vars = pedidas as VariableId[];
  const d = fechaDia(q.desde, 'desde');
  const h = fechaDia(q.hasta, 'hasta');
  if (h < d) throw new ErrorHttp(400, '«hasta» no puede ser anterior a «desde».');

  const { mes } = await repo.leerObjetos();
  const mDesde = mes[0]?.desde ? String(mes[0].desde) : null;
  const mHasta = mes[0]?.hasta ? String(mes[0].hasta) : null;
  if (!mDesde || !mHasta) throw new ErrorHttp(400, 'No hay lecturas para graficar.');
  if (d < mDesde || h > mHasta) throw new ErrorHttp(400, `El rango debe estar dentro del mes con datos (${mDesde} a ${mHasta}).`);

  let desdeUtc = inicioDiaUtc(d);
  const hastaUtc = new Date(inicioDiaUtc(h).getTime() + DIA); // hasta exclusivo
  let nota: string | null = null;
  if (agr === '5' && hastaUtc.getTime() - desdeUtc.getTime() > 48 * H) {
    desdeUtc = new Date(hastaUtc.getTime() - 48 * H);
    nota = NOTA_5MIN;
  }

  const aplican = vars.filter((v) => VARIABLES_AMB[v].includes(amb));
  const noAplican = vars.filter((v) => !VARIABLES_AMB[v].includes(amb));

  // Todos los intervalos del rango, también los vacíos
  const paso = PASO[agr as Agregacion];
  const mapa = new Map<number, PuntoSerie>();
  const vacio = (): PuntoSerie['v'] => Object.fromEntries(aplican.map((v) => [v, null]));
  for (let t = desdeUtc.getTime(); t < hastaUtc.getTime(); t += paso) mapa.set(t, { t: new Date(t).toISOString(), v: vacio() });

  if (aplican.length) {
    const filas = await repo.leerSeries(amb, obj, aplican.join(','), desdeUtc, hastaUtc, agr);
    for (const f of filas) {
      const ms = (f.t instanceof Date ? f.t : new Date(String(f.t))).getTime();
      let p = mapa.get(ms);
      if (!p) mapa.set(ms, (p = { t: new Date(ms).toISOString(), v: vacio() }));
      const id = String(f.var_id) as VariableId;
      p.v[id] = f.valor === null || f.valor === undefined || (!verCostos && VARIABLES_COP.includes(id)) ? null : Number(f.valor);
    }
  }
  const puntos = [...mapa.entries()].sort((a, b) => a[0] - b[0]).map(([, p]) => p);

  const bandas = { lotes: [] as Banda[], paros: [] as Banda[], cortes: [] as Banda[] };
  for (const b of await repo.leerBandas(amb, obj, desdeUtc, hastaUtc)) {
    const banda: Banda = { inicio: iso(b.inicio), fin: isoNull(b.fin), texto: String(b.texto ?? '') };
    if (b.tipo === 'lote') bandas.lotes.push(banda);
    else if (b.tipo === 'paro') bandas.paros.push(banda);
    else if (b.tipo === 'corte') bandas.cortes.push(banda);
  }

  return {
    amb: amb as Ambito, obj, agr: agr as Agregacion, desde: desdeUtc.toISOString(), hasta: hastaUtc.toISOString(),
    nota, noAplican, puntos, bandas,
  };
}

// ---------- Vistas guardadas ----------

function aVista(f: Fila): VistaGuardada {
  let j: VistaJson;
  try {
    j = JSON.parse(String(f.variables_json)) as VistaJson;
  } catch {
    j = { v: [], amb: 'C', obj: '', agr: 'h', doble: false, eje: {} };
  }
  return {
    id: Number(f.grafica_id),
    nombre: String(f.nombre),
    j,
    desde: f.rango_desde ? iso(f.rango_desde).slice(0, 10) : null,
    hasta: f.rango_hasta ? iso(f.rango_hasta).slice(0, 10) : null,
    creada: iso(f.creada_en),
  };
}

export async function listarVistas(usuarioId: string): Promise<VistaGuardada[]> {
  return (await repo.listarVistas(usuarioId)).map(aVista);
}

function validarJson(j: unknown): VistaJson {
  if (typeof j !== 'object' || j === null || Array.isArray(j)) throw new ErrorHttp(400, '«j» debe ser un objeto.');
  const o = j as Record<string, unknown>;
  if (!Array.isArray(o.v) || o.v.length < 2 || o.v.length > 4 || !o.v.every(esVariable) || new Set(o.v).size !== o.v.length)
    throw new ErrorHttp(400, 'Una vista lleva de 2 a 4 variables válidas distintas.');
  if (typeof o.amb !== 'string' || !AMBITOS_OK.includes(o.amb)) throw new ErrorHttp(400, '«j.amb» debe ser C, K, L, P o T.');
  if (typeof o.obj !== 'string' || o.obj.trim() === '' || o.obj.length > 60) throw new ErrorHttp(400, '«j.obj» es obligatorio (máximo 60 caracteres).');
  if (typeof o.agr !== 'string' || !AGR_OK.includes(o.agr)) throw new ErrorHttp(400, '«j.agr» debe ser 5, h o d.');
  if (typeof o.doble !== 'boolean') throw new ErrorHttp(400, '«j.doble» debe ser verdadero o falso.');
  const eje: VistaJson['eje'] = {};
  if (o.eje !== undefined) {
    if (typeof o.eje !== 'object' || o.eje === null || Array.isArray(o.eje)) throw new ErrorHttp(400, '«j.eje» debe ser un objeto.');
    for (const [k, val] of Object.entries(o.eje)) {
      if (!esVariable(k) || (val !== 'I' && val !== 'D')) throw new ErrorHttp(400, '«j.eje» solo admite variables válidas con I o D.');
      eje[k] = val;
    }
  }
  return { v: o.v as VariableId[], amb: o.amb as Ambito, obj: o.obj, agr: o.agr as Agregacion, doble: o.doble, eje };
}

export async function guardarVista(usuarioId: string, cuerpo: unknown): Promise<VistaGuardada> {
  const b = (typeof cuerpo === 'object' && cuerpo !== null ? cuerpo : {}) as Record<string, unknown>;
  const nombre = typeof b.nombre === 'string' ? b.nombre.trim() : '';
  if (nombre.length < 1 || nombre.length > 100) throw new ErrorHttp(400, 'El nombre debe tener entre 1 y 100 caracteres.');
  const j = validarJson(b.j);
  const d = fechaDia(b.desde, 'desde');
  const h = fechaDia(b.hasta, 'hasta');
  if (h < d) throw new ErrorHttp(400, '«hasta» no puede ser anterior a «desde».');
  const json = JSON.stringify(j);
  if (json.length > 400) throw new ErrorHttp(400, 'La vista es demasiado grande para guardarla.');
  const fila = await repo.guardarVista(usuarioId, nombre, json, new Date(`${d}T00:00:00Z`), new Date(`${h}T00:00:00Z`));
  if (!fila) throw new Error('El procedimiento no devolvió la vista guardada.');
  return aVista(fila);
}

export async function borrarVista(usuarioId: string, idTexto: string): Promise<void> {
  if (!/^\d{1,9}$/.test(idTexto) || Number(idTexto) < 1) throw new ErrorHttp(400, 'El id de la vista no es válido.');
  await repo.borrarVista(usuarioId, Number(idTexto));
}
