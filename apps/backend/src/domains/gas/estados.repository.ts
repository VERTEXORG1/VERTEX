import sql from 'mssql';
import { ejecutarSp, escritura, type Parametro } from '../admin-planta/admin-planta.db';

/*
 * Estados y eventos de los equipos de GLP: llamadas a los procedimientos gas.*_estado_equipo. Horas en UTC.
 */

export interface Estado {
  estado: number;
  inicio: Date;
  fin: Date | null;
  clave: string;
  tipoEvento: string | null;
  contraparte: string | null;
  consumoM3h: number | null;
  porcentaje: number | null;
  caudalGalH: number | null;
}

type Fila = Record<string, unknown>;

const iso = (v: unknown) => (v instanceof Date ? v.toISOString() : null);
const numero = (v: unknown) => (v == null ? null : Number(v));
const texto = (v: unknown) => (v == null ? null : String(v));

/** Fila de gas.EstadosDetalle, sin los identificadores de usuario */
export function estadoDeFila(f: Fila) {
  return {
    estadoId: Number(f.estado_id),
    equipo: String(f.equipo_codigo),
    estado: Number(f.estado),
    tipoEvento: texto(f.tipo_evento),
    contraparte: texto(f.contraparte_codigo),
    inicio: iso(f.inicio),
    fin: iso(f.fin),
    consumoM3h: numero(f.consumo_m3h),
    porcentaje: numero(f.porcentaje),
    caudalGalH: numero(f.caudal_gal_h),
    descargueId: numero(f.descargue_id),
    registradoEn: iso(f.registrado_en),
    reemplazaA: numero(f.reemplaza_a),
    anuladaEn: iso(f.anulada_en),
  };
}

const hora = sql.DateTime2(3);

const parametrosDeEstado = (e: Estado): Parametro[] => [
  ['estado', sql.TinyInt, e.estado],
  ['inicio', hora, e.inicio],
  ['clave', sql.UniqueIdentifier, e.clave],
  ['fin', hora, e.fin],
  ['tipo_evento', sql.VarChar(80), e.tipoEvento],
  ['contraparte_codigo', sql.VarChar(30), e.contraparte],
  ['consumo_m3h', sql.Decimal(9, 3), e.consumoM3h],
  ['porcentaje', sql.Decimal(9, 3), e.porcentaje],
  ['caudal_gal_h', sql.Decimal(12, 3), e.caudalGalH],
];

async function guardar(procedimiento: string, parametros: Parametro[]) {
  const f = (await ejecutarSp(procedimiento, parametros)).recordset[0];
  return { registro: estadoDeFila(f), repetida: Boolean(f.repetida) };
}

export const registrarEstado = (actorId: string, ip: string | null, equipo: string, e: Estado) =>
  guardar('gas.registrar_estado_equipo', [...escritura(actorId, ip), ['equipo_codigo', sql.VarChar(30), equipo], ...parametrosDeEstado(e)]);

export const corregirEstado = (actorId: string, ip: string | null, estadoId: number, e: Estado) =>
  guardar('gas.corregir_estado_equipo', [...escritura(actorId, ip), ['estado_id', sql.Int, estadoId], ...parametrosDeEstado(e)]);

export const anularEstado = async (actorId: string, ip: string | null, estadoId: number) =>
  (await guardar('gas.anular_estado_equipo', [...escritura(actorId, ip), ['estado_id', sql.Int, estadoId]])).registro;

export async function listarEstados(actorId: string, desde: Date, hasta: Date, equipo: string | null, incluirAnuladas: boolean) {
  const r = await ejecutarSp('gas.listar_estados_equipo', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['desde', hora, desde],
    ['hasta', hora, hasta],
    ['equipo_codigo', sql.VarChar(30), equipo],
    ['incluir_anuladas', sql.Bit, incluirAnuladas],
  ]);
  return r.recordset.map((f) => ({
    ...estadoDeFila(f),
    registradoPor: (f.registrado_por_nombre as string | null) ?? null,
    anuladaPor: (f.anulada_por_nombre as string | null) ?? null,
  }));
}
