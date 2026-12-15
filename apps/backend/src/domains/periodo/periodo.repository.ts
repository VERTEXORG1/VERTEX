import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Momento del periodo de una linea: solo SELECT, todo parametrizado.
 * - Lecturas: v2.LecturasInversor5min (PK instante, inversor_num). Se filtra por rango de `instante` (sin funciones sobre la
 *   columna) con un colchon hacia atras (margenAtrasoMin) y luego se afina por llegada = instante + atraso_min.
 * - El equipo de cada lectura es el que la sonda identifico (equipo_num; NULL = huerfana, no cuenta).
 * - Conexion CERO <-> caja <-> sistema (linea): dbo.fn_vx_conexion_en_v2(@hasta), la vigente al cierre del periodo.
 */

export interface FilaLinea {
  sistema_id: number;
  codigo: string;
}
export interface FilaCalendario {
  desde: Date;
  hasta: Date | null;
  estado: string;
}
export interface FilaCaja {
  caja_num: number;
  codigo: string;
  posicion: number;
  es_sensor_piezas: boolean | number;
}
export interface FilaCero {
  equipo_num: number;
  codigo: string;
  caja_num: number | null;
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

/** Colchon (min) para el filtro por instante: atraso maximo esperado de una lectura (24 h). */
export const MARGEN_ATRASO_MIN = 1440;

// Linea = v2.Sistemas de tipo transporte (antes dbo.Lineas); se busca por codigo o por numero (Sistemas.numero).
const SQL_LINEA = `SELECT TOP 1 sistema_id, codigo FROM v2.Sistemas WHERE tipo = 'transporte' AND (codigo = @ref OR numero = @num) ORDER BY codigo`;

const SQL_CALENDARIO = `
SELECT c.desde, c.hasta, c.estado
FROM v2.CalendarioSistemas c
WHERE c.sistema_id = @sistema_id AND c.desde <= @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY c.desde`;

const SQL_CAJAS = `
SELECT cj.caja_num, cj.codigo, cj.posicion, cj.sensor_piezas AS es_sensor_piezas
FROM v2.Cajas cj
WHERE cj.sistema_id = @sistema_id
ORDER BY cj.posicion`;

// Activo = hubo ventanas con el inversor en marcha (seg_marcha > 0) atribuidas por sonda al CERO, con llegada en el periodo.
// Las conexiones de la línea se leen una sola vez (#cx) y sirven al filtro de lecturas y al resultado.
const SQL_CEROS = `
SET NOCOUNT ON;
SELECT x.equipo_num, x.equipo_codigo, x.caja_num, x.caja_codigo, x.caja_posicion INTO #cx
FROM dbo.fn_vx_conexion_en_v2(@hasta) x WHERE x.sistema_id = @sistema_id AND x.es_cero = 1;
SELECT c.equipo_num, c.equipo_codigo AS codigo, c.caja_num, c.caja_codigo,
       a.ventanas, a.ventanas_marcha, a.seg_marcha, a.ultima_llegada
FROM #cx c
LEFT JOIN (
    SELECT l.equipo_num,
           COUNT(*) AS ventanas,
           SUM(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END) AS ventanas_marcha,
           SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha,
           MAX(l.llegada) AS ultima_llegada
    -- Una fila por instante: en un CERO de doble motor la máquina marcha lo que marcha el motor que más marchó (no la suma).
    FROM (SELECT li.equipo_num, li.instante, MAX(li.seg_marcha) AS seg_marcha, MAX(DATEADD(MINUTE, li.atraso_min, li.instante)) AS llegada
    FROM v2.LecturasInversor5min li
    WHERE li.instante >= @instante_min AND li.instante <= @hasta
      AND li.equipo_num IN (SELECT x.equipo_num FROM #cx x)
      AND DATEADD(MINUTE, li.atraso_min, li.instante) >= @desde
      AND DATEADD(MINUTE, li.atraso_min, li.instante) <= @hasta
    GROUP BY li.equipo_num, li.instante) l
    GROUP BY l.equipo_num
) a ON a.equipo_num = c.equipo_num
ORDER BY c.caja_posicion, c.equipo_codigo`;

// Lotes de la linea cuyo intervalo real [inicio_real, fin_real] se cruza con el periodo (fin_real NULL = abierto).
const SQL_LOTES = `
SELECT pl.codigo, pp.nombre AS producto, pl.inicio_real, pl.fin_real
FROM v2.ProduccionLotes pl
LEFT JOIN v2.ProduccionProductos pp ON pp.producto_id = pl.producto_id
WHERE pl.sistema_id = @sistema_id AND pl.inicio_real IS NOT NULL
  AND pl.inicio_real <= @hasta AND (pl.fin_real IS NULL OR pl.fin_real >= @desde)
ORDER BY pl.inicio_real`;

export async function buscarLinea(ref: string): Promise<FilaLinea | null> {
  try {
    const rq = new sql.Request();
    rq.input('ref', sql.VarChar(30), ref);
    rq.input('num', sql.Int, /^\d{1,3}$/.test(ref) ? Number(ref) : -1);
    const filas = (await rq.query(SQL_LINEA)).recordset as unknown as FilaLinea[];
    return filas[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerMomento(sistemaId: number, desde: Date, hasta: Date): Promise<DatosMomento> {
  try {
    const consulta = async <T>(texto: string, conInstanteMin = false) => {
      const rq = new sql.Request();
      rq.input('sistema_id', sql.SmallInt, sistemaId);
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
