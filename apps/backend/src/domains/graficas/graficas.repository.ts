import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';

/* Pestaña Gráficas del C3: solo procedimientos sp_vx_graficas_*_v2 / sp_vx_grafica_vista_guardar_v2 / sp_vx_grafica_borrar_v2. */

type Fila = Record<string, unknown>;

/** recordsets[0] = mes (desde, hasta); recordsets[1] = ambito, codigo, linea */
export async function leerObjetos(): Promise<{ mes: Fila[]; objetos: Fila[] }> {
  const r = await ejecutarSp('dbo.sp_vx_graficas_objetos_v2', []);
  return { mes: r.recordsets[0] ?? [], objetos: r.recordsets[1] ?? [] };
}

/** Formato largo: t, var_id, valor */
export async function leerSeries(ambito: string, objeto: string, variables: string, desde: Date, hasta: Date, agr: string): Promise<Fila[]> {
  return (await ejecutarSp('dbo.sp_vx_graficas_series_v2', [
    ['ambito', sql.Char(1), ambito],
    ['objeto', sql.NVarChar(60), objeto],
    ['variables', sql.NVarChar(200), variables],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
    ['agr', sql.Char(1), agr],
  ])).recordset;
}

/** tipo ('lote','paro','corte'), inicio, fin, texto */
export async function leerBandas(ambito: string, objeto: string, desde: Date, hasta: Date): Promise<Fila[]> {
  return (await ejecutarSp('dbo.sp_vx_graficas_bandas_v2', [
    ['ambito', sql.Char(1), ambito],
    ['objeto', sql.NVarChar(60), objeto],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
  ])).recordset;
}

export async function listarVistas(usuarioId: string): Promise<Fila[]> {
  return (await ejecutarSp('dbo.sp_vx_graficas_listar_v2', [['usuario_id', sql.UniqueIdentifier, usuarioId]])).recordset;
}

export async function guardarVista(usuarioId: string, nombre: string, variablesJson: string, desde: Date, hasta: Date): Promise<Fila | undefined> {
  return (await ejecutarSp('dbo.sp_vx_grafica_vista_guardar_v2', [
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['nombre', sql.NVarChar(100), nombre],
    ['variables_json', sql.NVarChar(400), variablesJson],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
  ])).recordset[0];
}

export async function borrarVista(usuarioId: string, graficaId: number): Promise<void> {
  await ejecutarSp('dbo.sp_vx_grafica_borrar_v2', [
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['grafica_id', sql.Int, graficaId],
  ]);
}
