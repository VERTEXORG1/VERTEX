import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';

/* Pestaña Gráficas de la vista: solo procedimientos graficas.guardar_vista_grafica / graficas.borrar_vista_grafica. */

type Fila = Record<string, unknown>;

/** recordsets[0] = mes (desde, hasta); recordsets[1] = ambito, codigo, linea */
export async function leerObjetos(): Promise<{ mes: Fila[]; objetos: Fila[] }> {
  const r = await ejecutarSp('graficas.listar_objetos_grafica', []);
  return { mes: r.recordsets[0] ?? [], objetos: r.recordsets[1] ?? [] };
}

/** Formato largo: t, var_id, valor */
export async function leerSeries(ambito: string, objeto: string, variables: string, desde: Date, hasta: Date, agr: string): Promise<Fila[]> {
  return (await ejecutarSp('graficas.obtener_series_grafica', [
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
  return (await ejecutarSp('graficas.obtener_bandas_grafica', [
    ['ambito', sql.Char(1), ambito],
    ['objeto', sql.NVarChar(60), objeto],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
  ])).recordset;
}

export async function listarVistas(usuarioId: string): Promise<Fila[]> {
  return (await ejecutarSp('graficas.listar_vistas_grafica', [['usuario_id', sql.UniqueIdentifier, usuarioId]])).recordset;
}

export async function guardarVista(usuarioId: string, nombre: string, variablesJson: string, desde: Date, hasta: Date): Promise<Fila | undefined> {
  return (await ejecutarSp('graficas.guardar_vista_grafica', [
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['nombre', sql.NVarChar(100), nombre],
    ['variables_json', sql.NVarChar(400), variablesJson],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
  ])).recordset[0];
}

export async function borrarVista(usuarioId: string, graficaId: number): Promise<void> {
  await ejecutarSp('graficas.borrar_vista_grafica', [
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['grafica_id', sql.Int, graficaId],
  ]);
}
