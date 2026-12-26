import sql from 'mssql';

/*
 * Llena planta.BloquesEstado (tramos de estado por equipo), que lee el resumen diario: pide los equipos atrasados y los
 * calcula uno por uno (el servidor tiene 2 núcleos y SQL Server Express). Cada equipo va en su propia transacción y los
 * meses cerrados no se tocan.
 */
const PRESUPUESTO_MS = 60_000; // al agotarse no empieza más equipos: siguen en la vuelta siguiente
const SIN_PROCEDIMIENTO = 2812; // error de SQL Server: el procedimiento almacenado no existe

let avisadoSinProcedimiento = false;

export interface ResultadoTramos {
  calculados: number;
  pendientes: number;
  fallos: string[];
}

const mensaje = (err: unknown): string => (err instanceof Error ? err.message : String(err));

async function listarPendientes(): Promise<{ equipo_num: number; pendiente_desde: Date | null }[]> {
  try {
    const r = await new sql.Request().execute<{ equipo_num: number; pendiente_desde: Date | null }>('planta.listar_estados_pendientes');
    return r.recordset ?? [];
  } catch (err) {
    if ((err as { number?: number }).number !== SIN_PROCEDIMIENTO) throw err;
    if (!avisadoSinProcedimiento) console.warn(`Tramos de estado: sin calcular, falta el procedimiento en la base (${mensaje(err)})`);
    avisadoSinProcedimiento = true;
    return [];
  }
}

export async function actualizarTramos(): Promise<ResultadoTramos> {
  const lista = await listarPendientes();
  const inicio = Date.now();
  const fallos: string[] = [];
  let calculados = 0;
  for (const { equipo_num } of lista) {
    if (Date.now() - inicio >= PRESUPUESTO_MS) break;
    try {
      const rq = new sql.Request();
      rq.input('equipo_num', sql.SmallInt, equipo_num);
      await rq.execute('planta.recalcular_estados_equipo');
      calculados++;
    } catch (err) {
      fallos.push(`equipo ${equipo_num}: ${mensaje(err)}`);
    }
  }
  return { calculados, pendientes: lista.length - calculados - fallos.length, fallos };
}
