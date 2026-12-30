import sql from 'mssql';
import { ejecutarSp, escritura, type Parametro } from '../admin-planta/admin-planta.db';

/*
 * Lecturas de los tanques de GLP: llamadas a los procedimientos gas.*_lectura_tanque. ejecutarSp traduce sus
 * THROW 50400/50403/50404/50409 a errores HTTP con el mismo mensaje. Las horas viajan en UTC (useUTC, por defecto).
 */

export interface Medidas {
  instante: Date;
  origen: string;
  clave: string;
  nivelIzq: number | null;
  nivelDer: number | null;
  magnatel: number | null;
  presionPsi: number | null;
  temperaturaC: number | null;
  estimado: boolean;
  soloCompara: boolean | null;
  delOperario: boolean | null;
}

type Fila = Record<string, unknown>;

const iso = (v: unknown) => (v instanceof Date ? v.toISOString() : null);
const numero = (v: unknown) => (v == null ? null : Number(v));

/** Fila de cualquiera de los cuatro procedimientos, sin los identificadores de usuario */
function lecturaDeFila(f: Fila) {
  return {
    lecturaId: Number(f.lectura_id), // BIGINT llega como texto
    equipo: String(f.equipo_codigo),
    instante: iso(f.instante),
    nivelIzq: numero(f.nivel_izq),
    nivelDer: numero(f.nivel_der),
    magnatel: numero(f.magnatel),
    presionPsi: numero(f.presion_psi),
    temperaturaC: numero(f.temperatura_c),
    estimado: Boolean(f.estimado),
    soloCompara: Boolean(f.solo_compara),
    delOperario: Boolean(f.del_operario),
    origen: String(f.origen),
    registradoEn: iso(f.registrado_en),
    reemplazaA: numero(f.reemplaza_a),
    anuladaEn: iso(f.anulada_en),
  };
}

const medicion = sql.Decimal(9, 3);

const parametrosDeMedidas = (m: Medidas): Parametro[] => [
  ['instante', sql.DateTime2(0), m.instante],
  ['origen', sql.VarChar(20), m.origen],
  ['clave', sql.UniqueIdentifier, m.clave],
  ['nivel_izq', medicion, m.nivelIzq],
  ['nivel_der', medicion, m.nivelDer],
  ['magnatel', medicion, m.magnatel],
  ['presion_psi', medicion, m.presionPsi],
  ['temperatura_c', medicion, m.temperaturaC],
  ['estimado', sql.Bit, m.estimado],
  ['solo_compara', sql.Bit, m.soloCompara],
  ['del_operario', sql.Bit, m.delOperario],
];

/** Escritura que devuelve la fila guardada y si era un reintento */
async function guardar(procedimiento: string, parametros: Parametro[]) {
  const f = (await ejecutarSp(procedimiento, parametros)).recordset[0];
  return { lectura: lecturaDeFila(f), repetida: Boolean(f.repetida) };
}

export const registrarLectura = (actorId: string, ip: string | null, equipo: string, m: Medidas) =>
  guardar('gas.registrar_lectura_tanque', [...escritura(actorId, ip), ['equipo_codigo', sql.VarChar(30), equipo], ...parametrosDeMedidas(m)]);

export const corregirLectura = (actorId: string, ip: string | null, lecturaId: number, m: Medidas) =>
  guardar('gas.corregir_lectura_tanque', [...escritura(actorId, ip), ['lectura_id', sql.BigInt, lecturaId], ...parametrosDeMedidas(m)]);

export const anularLectura = async (actorId: string, ip: string | null, lecturaId: number) =>
  (await guardar('gas.anular_lectura_tanque', [...escritura(actorId, ip), ['lectura_id', sql.BigInt, lecturaId]])).lectura;

export async function listarLecturas(actorId: string, desde: Date, hasta: Date, equipo: string | null, incluirAnuladas: boolean) {
  const r = await ejecutarSp('gas.listar_lecturas_tanque', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
    ['equipo_codigo', sql.VarChar(30), equipo],
    ['incluir_anuladas', sql.Bit, incluirAnuladas],
  ]);
  return r.recordset.map((f) => ({
    ...lecturaDeFila(f),
    registradoPor: (f.registrado_por_nombre as string | null) ?? null,
    anuladaPor: (f.anulada_por_nombre as string | null) ?? null,
  }));
}
