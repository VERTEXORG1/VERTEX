import sql from 'mssql';
import { ejecutarSp, traducir } from '../admin-planta/admin-planta.db';
import type { Punto } from './calculo.motor';
import type { Filas, Fila } from './calculo.traductor';

/* Lo que lee y guarda el cálculo. Las consultas son de solo lectura; las escrituras van por los procedimientos. */

const TODO = new Date('2000-01-01T00:00:00Z');
const HORAS_CLIMA = 96;
const fecha = (v: unknown) => (v instanceof Date ? v : null);

async function consultar(texto: string, parametros: [string, Date][] = []): Promise<Fila[]> {
  try {
    const req = new sql.Request();
    for (const [n, v] of parametros) req.input(n, sql.DateTime2(3), v);
    return ((await req.query(texto)).recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

export interface Marcas {
  /** reloj de la base, para marcar este cálculo */
  ahora: Date;
  ultimoCalculo: Date | null;
  /** instante de lo último guardado */
  guardadoHasta: Date | null;
}

export async function leerMarcas(): Promise<Marcas> {
  const [f] = await consultar(`
    SELECT SYSUTCDATETIME() AS ahora, (SELECT MAX(calculado_en) FROM gas.AjustesCalculo) AS ultimo_calculo,
           (SELECT MAX(x) FROM (SELECT MAX(instante) AS x FROM gas.CalculosTanque UNION ALL SELECT MAX(instante) FROM gas.AjustesCalculo) q) AS hasta`);
  return { ahora: f.ahora as Date, ultimoCalculo: fecha(f.ultimo_calculo), guardadoHasta: fecha(f.hasta) };
}

/** Menor instante que toca algo anotado o anulado desde `marca` (inclusive); null si no hay nada */
export async function primerCambio(marca: Date): Promise<Date | null> {
  const [f] = await consultar(
    `SELECT MIN(x.instante) AS instante FROM (
       SELECT instante FROM gas.LecturasTanque WHERE registrado_en >= @marca OR anulada_en >= @marca
       UNION ALL
       SELECT s.inicio FROM planta.EstadosEquipo s
       JOIN planta.Equipos e ON e.equipo_num = s.equipo_num
       JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
       WHERE t.codigo IN ('TANQUE_GLP', 'BOMBA_GLP', 'CISTERNA_GLP', 'ATOMIZADOR', 'HORNO', 'SECADERO')
         AND (s.registrado_en >= @marca OR s.anulada_en >= @marca)
       UNION ALL
       SELECT s.inicio FROM gas.Descargues d JOIN planta.EstadosEquipo s ON s.descargue_id = d.descargue_id
       WHERE d.registrado_en >= @marca OR d.anulada_en >= @marca) x`,
    [['marca', marca]],
  );
  return fecha(f?.instante);
}

/** Puntos de partida de los ajustes anteriores a `desde`, en orden */
export async function leerPartida(desde: Date): Promise<{ puntos: Punto[]; ajusteId: number | null }> {
  const filas = await consultar('SELECT ajuste_id, punto_partida FROM gas.AjustesCalculo WHERE instante < @desde ORDER BY instante', [['desde', desde]]);
  return {
    puntos: filas.map((f) => JSON.parse(String(f.punto_partida)) as Punto),
    ajusteId: filas.length ? Number(filas[filas.length - 1].ajuste_id) : null,
  };
}

/** `completo`: sin punto de partida hay que leer todo */
export async function leerDatos(desde: Date, completo: boolean): Promise<{ filas: Filas; clima: Fila[] }> {
  const r = await ejecutarSp('gas.leer_datos_calculo', [
    ['desde', sql.DateTime2(0), completo ? TODO : desde],
    ['horas_clima_previas', sql.Int, HORAS_CLIMA],
  ]);
  const [, lecturas, estados, descargues, clima] = r.recordsets;
  return { filas: { lecturas: lecturas ?? [], estados: estados ?? [], descargues: descargues ?? [] }, clima: clima ?? [] };
}

export async function guardarCalculo(desde: Date, ajustes: unknown[], calculos: unknown[]): Promise<void> {
  await ejecutarSp('gas.guardar_calculo', [
    ['desde', sql.DateTime2(0), desde],
    ['ajustes', sql.NVarChar(sql.MAX), JSON.stringify(ajustes)],
    ['calculos', sql.NVarChar(sql.MAX), JSON.stringify(calculos)],
  ]);
}

export async function guardarClima(horas: unknown[]): Promise<void> {
  await ejecutarSp('gas.guardar_clima_horas', [['horas', sql.NVarChar(sql.MAX), JSON.stringify(horas)]]);
}

export async function listarCalculos(actorId: string, desde: Date, hasta: Date) {
  const r = await ejecutarSp('gas.listar_calculos', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['desde', sql.DateTime2(0), desde],
    ['hasta', sql.DateTime2(0), hasta],
  ]);
  return { calculos: r.recordsets[0] ?? [], ajustes: r.recordsets[1] ?? [] };
}
