import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Registro del minado (F07, V033): lectura de errores y acciones del
 * administrador. Las reglas viven en dbo.sp_vx_minado_accion_v2 y
 * dbo.sp_vx_minado_revisar_v2; aquí solo se ejecutan con parámetros.
 */

export const ACCIONES = ['CAMBIAR_FECHA', 'CORRER', 'CANCELAR', 'ELIMINAR'] as const;
export type Accion = (typeof ACCIONES)[number];

/** Revisar un mes puede tardar ~1 min: la petición espera hasta 5 min */
const ESPERA_REVISAR_MS = 300_000;

/**
 * Columnas de fecha que admite CAMBIAR_FECHA por tabla. Debe coincidir con la
 * lista blanca de dbo.sp_vx_minado_accion_v2 (database/procedures/R__sp_vx_minado_accion_v2.sql).
 */
export const COLUMNAS_FECHA: Readonly<Record<string, readonly string[]>> = {
  Paros: ['inicio', 'fin', 'clasificado_en'],
  SesionesMarcha: ['inicio', 'fin', 'ultima_lectura', 'resuelto_en'],
  EventosRed: ['inicio', 'fin', 'resuelto_en', 'clasificado_en'],
  CambiosEstado: ['detectado_en', 'ultima_lectura', 'clasificado_en', 'cerrado_en', 'desde', 'hasta', 'resuelto_en'],
  Eventos: ['instante', 'fin'],
  Paquetes: ['recibido_en'],
  ProduccionLotes: ['inicio_prog', 'fin_prog', 'inicio_vigente', 'fin_vigente', 'inicio_real', 'fin_real'],
  CorridasLote: ['inicio_clic', 'inicio_real', 'cierre_clic', 'fin_real'],
  CalendarioSistemas: ['desde', 'hasta'],
  Intervenciones: ['fecha_inicio', 'fecha_fin', 'retirado_en', 'regreso_en'],
  HistorialPlanes: ['cambiado_en', 'antes', 'despues'],
  ProduccionLoteCierre: ['cerrado_en'],
  ProduccionLoteEquipo: ['sellado_en'],
  ProgramasMensuales: ['cargado_en', 'confirmado_en'],
  CargasOrdenesMant: ['cargado_en', 'confirmado_en'],
};

export interface ResumenCodigo {
  codigo: string;
  descripcion: string;
  tabla: string;
  accionSugerida: string;
  abiertos: number;
}

export interface ErrorMinado {
  errorId: number;
  filaId: number;
  codigo: string;
  tabla: string;
  clave: string;
  fechaDato: string | null;
  detalle: string;
  descripcion: string;
  explicacion: string;
  accionSugerida: string;
  estado: string;
  creado: string;
  usuario: string | null;
  accion: string | null;
  valorAnterior: string | null;
  valorNuevo: string | null;
}

export interface ResultadoAccion {
  ok: boolean;
  mensaje: string;
}

const iso = (v: unknown): string | null => (v instanceof Date ? v.toISOString() : v == null ? null : String(v));

async function ejecutar<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export function resumenAbiertos(mes: string): Promise<ResumenCodigo[]> {
  return ejecutar(async () => {
    const r = await new sql.Request().input('mes', sql.Char(7), mes).query(`
      SELECT k.Codigo AS codigo, k.Descripcion AS descripcion, k.Tabla AS tabla, k.AccionSugerida AS accionSugerida, COUNT(*) AS abiertos
      FROM v2.MinadoError e
      JOIN v2.MinadoChequeo k ON k.Codigo = e.Codigo
      JOIN v2.MinadoFila f ON f.FilaId = e.FilaId
      JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
      WHERE e.Estado = 'ABIERTO' AND c.Mes = @mes
      GROUP BY k.Codigo, k.Descripcion, k.Tabla, k.AccionSugerida
      HAVING COUNT(*) > 0
      ORDER BY k.Codigo`);
    return r.recordset.map((x) => ({ ...x, abiertos: Number(x.abiertos) }));
  });
}

export function listarErrores(mes: string, codigo: string | null, estado: string): Promise<ErrorMinado[]> {
  return ejecutar(async () => {
    const r = await new sql.Request()
      .input('mes', sql.Char(7), mes)
      .input('codigo', sql.VarChar(40), codigo)
      .input('estado', sql.VarChar(10), estado).query(`
      SELECT e.ErrorId, e.FilaId, e.Codigo, f.Tabla, f.Clave, f.FechaDato, e.Detalle, k.Descripcion, k.Explicacion,
             k.AccionSugerida, e.Estado, e.Creado, e.Usuario, e.Accion, e.ValorAnterior, e.ValorNuevo,
             CASE f.Tabla WHEN N'ProduccionLotes' THEN TRY_CONVERT(INT, f.Clave)
                          WHEN N'CorridasLote' THEN (SELECT t.lote_id FROM v2.CorridasLote t WHERE t.tramo_id = TRY_CONVERT(INT, f.Clave)) END AS LoteId
      FROM v2.MinadoError e
      JOIN v2.MinadoChequeo k ON k.Codigo = e.Codigo
      JOIN v2.MinadoFila f ON f.FilaId = e.FilaId
      JOIN v2.MinadoCorrida c ON c.CorridaId = f.CorridaId
      WHERE c.Mes = @mes AND e.Estado = @estado AND (@codigo IS NULL OR e.Codigo = @codigo)
      ORDER BY f.FechaDato, e.ErrorId`);
    return r.recordset.map((x) => ({
      errorId: Number(x.ErrorId),
      filaId: Number(x.FilaId),
      codigo: x.Codigo,
      tabla: x.Tabla,
      clave: x.Clave,
      fechaDato: iso(x.FechaDato),
      detalle: x.Detalle,
      descripcion: x.Descripcion,
      explicacion: x.Explicacion,
      accionSugerida: x.AccionSugerida,
      estado: x.Estado,
      creado: iso(x.Creado) as string,
      usuario: x.Usuario ?? null,
      accion: x.Accion ?? null,
      valorAnterior: x.ValorAnterior ?? null,
      valorNuevo: x.ValorNuevo ?? null,
      loteId: x.LoteId == null ? null : Number(x.LoteId),
    }));
  });
}

export function aplicarAccion(
  errorId: number,
  accion: Accion,
  columna: string | null,
  nuevaFecha: Date | null,
  usuario: string,
): Promise<ResultadoAccion> {
  return ejecutar(async () => {
    const r = await new sql.Request()
      .input('ErrorId', sql.Int, errorId)
      .input('Accion', sql.VarChar(20), accion)
      .input('NuevaFecha', sql.DateTime2(3), nuevaFecha)
      .input('Columna', sql.NVarChar(128), columna)
      .input('Usuario', sql.NVarChar(100), usuario)
      .input('Silencioso', sql.Bit, true)
      .output('Ok', sql.Bit)
      .output('Mensaje', sql.NVarChar(400))
      .execute('dbo.sp_vx_minado_accion_v2');
    return { ok: r.output.Ok === true, mensaje: String(r.output.Mensaje ?? '') };
  });
}

export function revisarMes(mes: string): Promise<Record<string, unknown>[]> {
  return ejecutar(async () => {
    const req = new sql.Request().input('Mes', sql.Char(7), mes);
    // mssql admite el tiempo de espera por petición, aunque el tipo no lo declara
    (req as unknown as { overrides: { requestTimeout: number } }).overrides = { requestTimeout: ESPERA_REVISAR_MS };
    const r = await req.execute('dbo.sp_vx_minado_revisar_v2');
    return (r.recordset ?? []).map((x: Record<string, unknown>) => ({
      codigo: x.Codigo,
      tabla: x.Tabla,
      descripcion: x.Descripcion,
      chequeo: x.Chequeo,
      detectadas: Number(x.Detectadas),
      nuevos: Number(x.Nuevos),
      corregidos: Number(x.Corregidos),
      abiertos: Number(x.Abiertos),
      accionSugerida: x.AccionSugerida,
    }));
  });
}
