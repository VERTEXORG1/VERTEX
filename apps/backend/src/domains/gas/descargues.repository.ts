import sql from 'mssql';
import { ejecutarSp, escritura, type Parametro } from '../admin-planta/admin-planta.db';
import { estadoDeFila } from './estados.repository';

/*
 * Descargues de cisterna: llamadas a los procedimientos gas.*_descargue. Registrar y corregir devuelven el descargue y
 * sus filas vigentes de estados. Horas en UTC.
 */

export interface Descargue {
  inicio: Date;
  fin: Date | null;
  clave: string;
  galones: number | null;
  propanoPct: number | null;
  /** JSON para el procedimiento; null = sin lista (al corregir conserva los tanques), '[]' = sin tanques */
  destinos: string | null;
}

type Fila = Record<string, unknown>;

const iso = (v: unknown) => (v instanceof Date ? v.toISOString() : null);
const numero = (v: unknown) => (v == null ? null : Number(v));

/** Fila de gas.Descargues, sin los identificadores de usuario ni la clave */
function descargueDeFila(f: Fila) {
  return {
    descargueId: Number(f.descargue_id),
    galones: numero(f.galones),
    propanoPct: numero(f.propano_pct),
    registradoEn: iso(f.registrado_en),
    reemplazaA: numero(f.reemplaza_a),
    anuladaEn: iso(f.anulada_en),
  };
}

const hora = sql.DateTime2(3);

const parametrosDeDescargue = (d: Descargue): Parametro[] => [
  ['inicio', hora, d.inicio],
  ['clave', sql.UniqueIdentifier, d.clave],
  ['fin', hora, d.fin],
  ['galones', sql.Decimal(9, 3), d.galones],
  ['propano_pct', sql.Decimal(9, 3), d.propanoPct],
  ['destinos', sql.NVarChar(sql.MAX), d.destinos],
];

async function guardar(procedimiento: string, parametros: Parametro[]) {
  const [[f], filas] = (await ejecutarSp(procedimiento, parametros)).recordsets;
  return {
    descargue: { ...descargueDeFila(f), inicio: iso(f.inicio), fin: iso(f.fin) },
    filas: filas.map(estadoDeFila),
    repetida: Boolean(f.repetida),
  };
}

export const registrarDescargue = (actorId: string, ip: string | null, d: Descargue) =>
  guardar('gas.registrar_descargue', [...escritura(actorId, ip), ...parametrosDeDescargue(d)]);

export const corregirDescargue = (actorId: string, ip: string | null, descargueId: number, d: Descargue) =>
  guardar('gas.corregir_descargue', [...escritura(actorId, ip), ['descargue_id', sql.Int, descargueId], ...parametrosDeDescargue(d)]);

/** El procedimiento devuelve solo la fila anulada (sin horas ni filas) */
export const anularDescargue = async (actorId: string, ip: string | null, descargueId: number) =>
  descargueDeFila((await ejecutarSp('gas.anular_descargue', [...escritura(actorId, ip), ['descargue_id', sql.Int, descargueId]])).recordset[0]);
