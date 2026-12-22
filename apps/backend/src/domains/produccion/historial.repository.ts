import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/** Historial de cambios de un lote (solo lectura). Las horas de la base son UTC. */
export interface FilaLoteHistorial {
  lote_id: number; codigo: string; programa_id: number | null; creado_en: Date | null; creado_por: string | null;
  inicio_prog: Date | null; fin_prog: Date | null; m2_necesidad: number | null; umbral_pct: number | null;
}
export interface FilaPlan {
  campo: string | null; antes: Date | null; despues: Date | null; origen: string | null; quien: string | null;
  motivo: string | null; cambiado_en: Date; antes_json: string | null; despues_json: string | null; tipo: string;
}
export interface FilaAuditoria { fecha: Date; username: string | null; accion: string; valor_anterior: string | null; valor_nuevo: string | null; motivo: string | null }
export interface FilaCierreHistorial {
  version: number; m2_censado: number | null; m2_digitado_primera: number | null; m2_digitado_segunda: number | null;
  m2_digitado_tercera: number | null; m2_digitado_rotura: number | null;
}
export interface FuentesHistorial { planes: FilaPlan[]; auditoria: FilaAuditoria[]; cierres: FilaCierreHistorial[] }

// Auditoría siempre por entidad + entidad_id (índice IX_v2_Auditoria_entidad)
const COLUMNAS = 'a.fecha, a.username, a.accion, a.valor_anterior, a.valor_nuevo, a.motivo';

const SQL_LOTE = `SELECT l.lote_id, l.codigo, l.programa_id, l.creado_en, u.username AS creado_por, l.inicio_prog, l.fin_prog, ISNULL(l.m2_necesidad, l.m2_programados) AS m2_necesidad, l.umbral_pct
FROM produccion.Lotes l LEFT JOIN seguridad.Usuarios u ON u.usuario_id = l.creado_por WHERE l.lote_id = @lote_id`;

const SQL_PLANES = `SELECT TOP (200) h.tipo, h.campo, h.antes, h.despues, h.origen, u.username AS quien, h.motivo, h.cambiado_en, h.antes_json, h.despues_json
FROM produccion.HistorialPlanes h LEFT JOIN seguridad.Usuarios u ON u.usuario_id = h.cambiado_por
WHERE h.lote_id = @lote_id ORDER BY h.cambiado_en DESC, h.hist_id DESC`;

// El código de un lote borrado se puede volver a usar: solo cuenta lo auditado desde que este lote existe (1 minuto de holgura)
const SQL_AUDITORIA = `SELECT TOP (200) ${COLUMNAS} FROM seguridad.Auditoria a
WHERE a.entidad = 'ProduccionLotes' AND a.entidad_id = @codigo AND a.resultado = 'EXITO' AND (@creado IS NULL OR a.fecha >= DATEADD(MINUTE, -1, @creado))
ORDER BY a.fecha DESC`;

const SQL_M2 = `SELECT TOP (200) ${COLUMNAS} FROM seguridad.Auditoria a
WHERE a.entidad = 'CorridasLote' AND a.entidad_id IN (SELECT CAST(c.tramo_id AS NVARCHAR(100)) FROM produccion.CorridasLote c WHERE c.lote_id = @lote_id)
  AND a.accion = 'PROD_M2_GUARDAR' AND a.resultado = 'EXITO' AND (@creado IS NULL OR a.fecha >= DATEADD(MINUTE, -1, @creado))
ORDER BY a.fecha DESC`;

const SQL_CARGA = `SELECT TOP (1) ${COLUMNAS} FROM seguridad.Auditoria a
WHERE a.entidad = 'ProgramasMensuales' AND a.entidad_id = @programa AND a.accion = 'PROD_PROGRAMA_CARGAR' AND a.resultado = 'EXITO'
ORDER BY ABS(DATEDIFF_BIG(SECOND, a.fecha, ISNULL(@creado, a.fecha))), a.fecha DESC`;

const SQL_CIERRES = `SELECT TOP (200) version, m2_censado, m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura
FROM produccion.CierresLote WHERE lote_id = @lote_id ORDER BY version DESC`;

async function consulta<T>(texto: string, entradas: (rq: sql.Request) => void): Promise<T[]> {
  try {
    const rq = new sql.Request();
    entradas(rq);
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerLoteHistorial(lote_id: number): Promise<FilaLoteHistorial | null> {
  return (await consulta<FilaLoteHistorial>(SQL_LOTE, (rq) => rq.input('lote_id', sql.Int, lote_id)))[0] ?? null;
}

export async function leerFuentesHistorial(lote: FilaLoteHistorial): Promise<FuentesHistorial> {
  const porLote = (rq: sql.Request) => rq.input('lote_id', sql.Int, lote.lote_id);
  const creado = (rq: sql.Request) => rq.input('creado', sql.DateTime2(3), lote.creado_en);
  const [planes, delLote, m2, carga, cierres] = await Promise.all([
    consulta<FilaPlan>(SQL_PLANES, porLote),
    consulta<FilaAuditoria>(SQL_AUDITORIA, (rq) => { creado(rq); rq.input('codigo', sql.NVarChar(100), lote.codigo); }),
    consulta<FilaAuditoria>(SQL_M2, (rq) => { porLote(rq); creado(rq); }),
    lote.programa_id == null ? Promise.resolve([])
      : consulta<FilaAuditoria>(SQL_CARGA, (rq) => { creado(rq); rq.input('programa', sql.NVarChar(100), String(lote.programa_id)); }),
    consulta<FilaCierreHistorial>(SQL_CIERRES, porLote),
  ]);
  return { planes, auditoria: [...delLote, ...m2, ...carga], cierres };
}
