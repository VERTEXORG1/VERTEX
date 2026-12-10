import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Momento del periodo de una linea: solo SELECT, todo parametrizado.
 * - Lecturas: LecturasInversor5min (PK instante, toma_num). Se filtra por rango de `instante` (sin funciones sobre la
 *   columna) con un colchon hacia atras (margenAtrasoMin) y luego se afina por llegada = instante + atraso_min.
 * - El equipo de cada lectura es el que la sonda identifico (equipo_num; NULL = huerfana, no cuenta).
 * - Conexion CERO <-> caja <-> linea: dbo.fn_vx_conexion_en(@hasta), la vigente al cierre del periodo.
 */

export interface FilaLinea {
  linea_id: string;
  codigo: string;
}
export interface FilaCalendario {
  desde: Date;
  hasta: Date | null;
  estado: string;
}
export interface FilaCaja {
  caja_id: string;
  codigo: string;
  posicion: number;
  es_sensor_piezas: boolean | number;
}
export interface FilaCero {
  equipo_id: string;
  codigo: string;
  caja_id: string | null;
  caja_codigo: string | null;
  ventanas: number | null;
  ventanas_marcha: number | null;
  seg_marcha: number | null;
  ultima_llegada: Date | null;
}
export interface FilaLote {
  codigo: string;
  producto: string | null;
  inicio_real: Date;
  fin_real: Date | null;
}
export interface DatosMomento {
  calendario: FilaCalendario[];
  cajas: FilaCaja[];
  ceros: FilaCero[];
  lotes: FilaLote[];
}

const ES_GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Colchon (min) para el filtro por instante: atraso maximo esperado de una lectura (24 h). */
export const MARGEN_ATRASO_MIN = 1440;

const SQL_LINEA_ID = `SELECT TOP 1 linea_id, codigo FROM dbo.Lineas WHERE linea_id = @ref`;
const SQL_LINEA_COD = `SELECT TOP 1 linea_id, codigo FROM dbo.Lineas WHERE codigo = @ref OR numero = @num ORDER BY codigo`;

const SQL_CALENDARIO = `
SELECT c.desde, c.hasta, c.estado
FROM dbo.CalendarioLineas c
WHERE c.linea_id = @linea_id AND c.desde <= @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY c.desde`;

const SQL_CAJAS = `
SELECT cj.caja_id, cj.codigo, cj.posicion, cj.es_sensor_piezas
FROM dbo.CajasInversores cj
WHERE cj.linea_id = @linea_id
ORDER BY cj.posicion`;

// Activo = hubo ventanas con el inversor en marcha (seg_marcha > 0) atribuidas por sonda al CERO, con llegada en el periodo.
const SQL_CEROS = `
SELECT c.equipo_id, c.equipo_codigo AS codigo, c.caja_id, c.caja_codigo,
       a.ventanas, a.ventanas_marcha, a.seg_marcha, a.ultima_llegada
FROM dbo.fn_vx_conexion_en(@hasta) c
LEFT JOIN (
    SELECT l.equipo_num,
           COUNT(*) AS ventanas,
           SUM(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END) AS ventanas_marcha,
           SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha,
           MAX(DATEADD(MINUTE, l.atraso_min, l.instante)) AS ultima_llegada
    FROM dbo.LecturasInversor5min l
    WHERE l.instante >= @instante_min AND l.instante <= @hasta
      AND l.equipo_num IN (SELECT x.equipo_num FROM dbo.fn_vx_conexion_en(@hasta) x WHERE x.linea_id = @linea_id AND x.es_cero = 1)
      AND DATEADD(MINUTE, l.atraso_min, l.instante) >= @desde
      AND DATEADD(MINUTE, l.atraso_min, l.instante) <= @hasta
    GROUP BY l.equipo_num
) a ON a.equipo_num = c.equipo_num
WHERE c.linea_id = @linea_id AND c.es_cero = 1
ORDER BY c.caja_posicion, c.equipo_codigo`;

// Lotes de la linea cuyo intervalo real [inicio_real, fin_real] se cruza con el periodo (fin_real NULL = abierto).
const SQL_LOTES = `
SELECT pl.codigo, pp.nombre AS producto, pl.inicio_real, pl.fin_real
FROM dbo.ProduccionLotes pl
LEFT JOIN dbo.ProduccionProductos pp ON pp.producto_id = pl.producto_id
WHERE pl.linea_id = @linea_id AND pl.inicio_real IS NOT NULL
  AND pl.inicio_real <= @hasta AND (pl.fin_real IS NULL OR pl.fin_real >= @desde)
ORDER BY pl.inicio_real`;

export async function buscarLinea(ref: string): Promise<FilaLinea | null> {
  try {
    const rq = new sql.Request();
    let texto: string;
    if (ES_GUID.test(ref)) {
      rq.input('ref', sql.UniqueIdentifier, ref);
      texto = SQL_LINEA_ID;
    } else {
      rq.input('ref', sql.VarChar(20), ref);
      rq.input('num', sql.Int, /^\d{1,3}$/.test(ref) ? Number(ref) : -1);
      texto = SQL_LINEA_COD;
    }
    const filas = (await rq.query(texto)).recordset as unknown as FilaLinea[];
    return filas[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerMomento(lineaId: string, desde: Date, hasta: Date): Promise<DatosMomento> {
  try {
    const consulta = async <T>(texto: string, conInstanteMin = false) => {
      const rq = new sql.Request();
      rq.input('linea_id', sql.UniqueIdentifier, lineaId);
      rq.input('desde', sql.DateTime2(3), desde);
      rq.input('hasta', sql.DateTime2(3), hasta);
      if (conInstanteMin) {
        rq.input('instante_min', sql.DateTime2(3), new Date(desde.getTime() - MARGEN_ATRASO_MIN * 60_000));
      }
      return (await rq.query(texto)).recordset as unknown as T[];
    };
    const [calendario, cajas, ceros, lotes] = await Promise.all([
      consulta<FilaCalendario>(SQL_CALENDARIO),
      consulta<FilaCaja>(SQL_CAJAS),
      consulta<FilaCero>(SQL_CEROS, true),
      consulta<FilaLote>(SQL_LOTES),
    ]);
    return { calendario, cajas, ceros, lotes };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
