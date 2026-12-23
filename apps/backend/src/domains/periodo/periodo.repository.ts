import sql from 'mssql';
import { FILA_EXACTA, PLAN_FIJO, SQL_PARTIR_VENTANAS, sqlDiasCalculados } from '../../shared/resumenDiario';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Momento del periodo de una linea: solo SELECT, todo parametrizado.
 * - Lecturas: red.LecturasInversor5Min (PK instante, inversor_num). Se filtra por rango de `instante` (sin funciones sobre la
 *   columna) con un colchon hacia atras (margenAtrasoMin) y luego se afina por llegada = instante + atraso_min.
 * - El equipo de cada lectura es el que la sonda identifico (equipo_num; NULL = huerfana, no cuenta).
 * - Conexion CERO <-> caja <-> sistema (linea): red.conexiones_en_rango(@hasta, @hasta), la vigente al cierre del periodo (decision 122: fuente unica = movimientos).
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
  /** Solo vale compararlo con 0: un día leído del resumen cuenta 1 si hubo marcha */
  ventanas_marcha: number | null;
  seg_marcha: number | null;
  ultima_llegada: Date | null;
  /** En marcha al cierre (misma regla que la ficha); null/ausente = sin lecturas */
  en_marcha_cierre?: boolean | number | null;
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

// Linea = planta.Sistemas de tipo transporte (antes dbo.Lineas); se busca por codigo o por numero (Sistemas.numero).
const SQL_LINEA = `SELECT TOP 1 sistema_id, codigo FROM planta.Sistemas WHERE tipo = 'transporte' AND (codigo = @ref OR numero = @num) ORDER BY codigo`;

const SQL_CALENDARIO = `
SELECT c.desde, c.hasta, c.estado
FROM produccion.CalendarioSistemas c
WHERE c.sistema_id = @sistema_id AND c.desde <= @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY c.desde`;

const SQL_CAJAS = `
SELECT cj.caja_num, cj.codigo, cj.posicion, cj.sensor_piezas AS es_sensor_piezas
FROM red.Cajas cj
WHERE cj.sistema_id = @sistema_id
ORDER BY cj.posicion`;

// Activo = hubo ventanas con el inversor en marcha (seg_marcha > 0) atribuidas por sonda al CERO, con llegada en el periodo.
// Las conexiones de la línea se leen una sola vez (#cx) y sirven al filtro de lecturas y al resultado.
// Los días UTC completos salen de planta.ResumenDiarioEquipo (V098, V100) si la fila es exacta: sin atrasadas, llegada = instante. Los bordes, los días sin
// calcular, las filas no exactas y el colchón anterior a @desde (solo lecturas atrasadas) salen de las lecturas, afinadas por llegada.
const SQL_CEROS = `
SET NOCOUNT ON;
-- Una fila por CERO (un CERO doble trae una fila por inversor): la del inversor de menor numero, como la conexion de siempre.
SELECT x.equipo_num, x.equipo_codigo, x.caja_num, x.caja_codigo, x.caja_posicion INTO #cx
FROM (SELECT r.equipo_num, r.equipo_codigo, r.caja_num, r.caja_codigo, cj.posicion AS caja_posicion,
             ROW_NUMBER() OVER (PARTITION BY r.equipo_num ORDER BY r.inversor_num) AS orden
      FROM red.conexiones_en_rango(@hasta, @hasta, NULL) r
      JOIN planta.Equipos eq ON eq.equipo_num = r.equipo_num AND eq.activo = 1
      JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
      JOIN red.Cajas cj ON cj.caja_num = r.caja_num
      WHERE r.inversor_num IS NOT NULL AND r.sistema_id = @sistema_id) x
WHERE x.orden = 1;
-- [@desde, @hasta] con los dos bordes incluidos: b es exclusivo, un milisegundo después (DATETIME2(3)).
SELECT 0 AS k, @desde AS a, DATEADD(MILLISECOND, 1, @hasta) AS b INTO #w;
${sqlDiasCalculados('CAST(@desde AS DATE)', 'CAST(@hasta AS DATE)')}
${SQL_PARTIR_VENTANAS}
INSERT INTO #g (k, a, b) VALUES (0, @instante_min, @desde);
SELECT r.equipo_num, r.fecha, CASE WHEN ${FILA_EXACTA} AND r.instantes IS NOT NULL THEN 1 ELSE 0 END AS exacta, r.instantes AS n, r.seg_marcha_unica AS seg INTO #fr
FROM #vd d
JOIN planta.ResumenDiarioEquipo r ON r.fecha = d.fecha
WHERE r.muestras > 0 AND r.equipo_num IN (SELECT x.equipo_num FROM #cx x)
${PLAN_FIJO};
-- Una fila por instante: en un CERO de doble motor la máquina marcha lo que marcha el motor que más marchó (no la suma).
SELECT t.equipo_num, a.instante, MAX(a.seg_marcha) AS seg, MAX(a.llegada) AS llegada INTO #p
FROM (SELECT c.equipo_num, g.a, g.b FROM #cx c CROSS JOIN #g g
      UNION ALL
      SELECT f.equipo_num, CAST(f.fecha AS DATETIME2(3)), DATEADD(DAY, 1, CAST(f.fecha AS DATETIME2(3))) FROM #fr f WHERE f.exacta = 0) t
CROSS APPLY (SELECT li.instante, li.seg_marcha, DATEADD(MINUTE, li.atraso_min, li.instante) AS llegada FROM red.LecturasInversor5Min li WITH (FORCESEEK)
             WHERE li.equipo_num = t.equipo_num AND li.instante >= t.a AND li.instante < t.b) a
WHERE a.llegada >= @desde AND a.llegada <= @hasta
GROUP BY t.equipo_num, a.instante
${PLAN_FIJO};
SELECT c.equipo_num, c.equipo_codigo AS codigo, c.caja_num, c.caja_codigo,
       a.ventanas, a.ventanas_marcha, a.seg_marcha, a.ultima_llegada, mc.en_marcha_cierre
FROM #cx c
-- Estado al cierre (regla de la ficha, SQL_ULTIMAS): ultimo instante del CERO en [desde, hasta]; en marcha si algun inversor que reporto en los 15 min
-- finales tiene seg_marcha > 0 en SU ultima lectura. Primero se busca el ultimo instante (un seek) y solo se leen esos 15 min.
OUTER APPLY (SELECT MAX(li.instante) AS ultimo FROM red.LecturasInversor5Min li
             WHERE li.equipo_num = c.equipo_num AND li.instante >= @desde AND li.instante <= @hasta) u
OUTER APPLY (SELECT MAX(CASE WHEN z.seg_marcha > 0 THEN 1 ELSE 0 END) AS en_marcha_cierre
             FROM (SELECT li.seg_marcha, ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden
                   FROM red.LecturasInversor5Min li
                   WHERE li.equipo_num = c.equipo_num AND li.instante >= DATEADD(MINUTE, -15, u.ultimo) AND li.instante <= u.ultimo) z
             WHERE z.orden = 1) mc
LEFT JOIN (
    SELECT l.equipo_num, SUM(l.n) AS ventanas, SUM(l.marcha) AS ventanas_marcha, SUM(l.seg) AS seg_marcha, MAX(l.llegada) AS ultima_llegada
    FROM (SELECT p.equipo_num, 1 AS n, CASE WHEN p.seg > 0 THEN 1 ELSE 0 END AS marcha, CAST(p.seg AS INT) AS seg, p.llegada FROM #p p
          UNION ALL
          SELECT f.equipo_num, f.n, CASE WHEN f.seg > 0 THEN 1 ELSE 0 END, f.seg, NULL FROM #fr f WHERE f.exacta = 1
          UNION ALL
          -- última llegada de los días del resumen: el último instante de su último día
          SELECT z.equipo_num, 0, 0, 0, m.ultimo
          FROM (SELECT f.equipo_num, MAX(f.fecha) AS fecha FROM #fr f WHERE f.exacta = 1 GROUP BY f.equipo_num) z
          CROSS APPLY (SELECT MAX(li.instante) AS ultimo FROM red.LecturasInversor5Min li
                       WHERE li.equipo_num = z.equipo_num AND li.instante >= CAST(z.fecha AS DATETIME2(3))
                         AND li.instante < DATEADD(DAY, 1, CAST(z.fecha AS DATETIME2(3)))) m) l
    GROUP BY l.equipo_num
) a ON a.equipo_num = c.equipo_num
ORDER BY c.caja_posicion, c.equipo_codigo
${PLAN_FIJO}`;

// Lotes de la linea cuyo intervalo real [inicio_real, fin_real] se cruza con el periodo (fin_real NULL = abierto).
const SQL_LOTES = `
SELECT pl.codigo, pp.nombre AS producto, pl.inicio_real, pl.fin_real
FROM produccion.Lotes pl
LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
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

/* ---- Ficha del CERO: ultimo trabajo y lugar al cierre del periodo (solo SELECT, parametrizado) ---- */

export interface FilaCeroBase {
  equipo_num: number;
  codigo: string;
}
export interface FilaTrabajo {
  linea: number;
  instante: Date;
}

const SQL_CERO = `
SELECT e.equipo_num, e.codigo
FROM planta.Equipos e
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
WHERE e.codigo = @codigo`;

// Ultima ventana en marcha de toda la historia (indice IX_LectInv5_equipo: equipo_num, instante). Linea = la del inversor de esa lectura.
const SQL_ULTIMO = `
SELECT TOP 1 s.numero AS linea, li.instante
FROM red.LecturasInversor5Min li
JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
JOIN planta.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
WHERE li.equipo_num = @equipo_num AND li.seg_marcha > 0
ORDER BY li.instante DESC, li.inversor_num`;

// Por linea, la ultima ventana en marcha dentro de (desde, hasta] (instante = fin de la ventana).
const SQL_EN_PERIODO = `
SELECT s.numero AS linea, MAX(li.instante) AS instante
FROM red.LecturasInversor5Min li
JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
JOIN planta.Sistemas s ON s.sistema_id = cj.sistema_id AND s.tipo = 'transporte'
WHERE li.equipo_num = @equipo_num AND li.seg_marcha > 0 AND li.instante > @desde AND li.instante <= @hasta
GROUP BY s.numero`;

// Lugar del CERO en un instante (el cierre del periodo, o ahora): red.conexiones_en_rango(@en, @en) = movimientos vigentes (decision 122).
// Si estuvo conectado en una linea, su ubicacion LINEA; si no, la ubicacion manual/baliza vigente; si no, DISPONIBLES.
const SQL_LUGAR_EN = `
SELECT COALESCE(
  (SELECT TOP 1 u.codigo FROM (SELECT TOP 1 r.sistema_id FROM red.conexiones_en_rango(@en, @en, @equipo_num) r
                               WHERE r.inversor_num IS NOT NULL AND r.sistema_id IS NOT NULL
                               ORDER BY r.movimiento_num DESC, r.inversor_num) tm
   JOIN planta.Ubicaciones u ON u.sistema_id = tm.sistema_id AND u.activa = 1
   ORDER BY CASE WHEN u.tipo = 'LINEA' THEN 0 ELSE 1 END, u.ubicacion_id),
  (SELECT TOP 1 r.ubicacion_codigo FROM red.conexiones_en_rango(@en, @en, @equipo_num) r
   WHERE r.ubicacion_id IS NOT NULL AND r.fuente IN ('MANUAL', 'BALIZA') ORDER BY r.movimiento_num DESC),
  (SELECT TOP 1 d.codigo FROM planta.Ubicaciones d WHERE d.tipo = 'DISPONIBLES' AND d.activa = 1 ORDER BY d.ubicacion_id)) AS lugar`;

export async function buscarCero(codigo: string): Promise<FilaCeroBase | null> {
  try {
    const rq = new sql.Request();
    rq.input('codigo', sql.VarChar(30), codigo);
    return ((await rq.query(SQL_CERO)).recordset as unknown as FilaCeroBase[])[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function ultimoTrabajo(equipoNum: number): Promise<FilaTrabajo | null> {
  try {
    const rq = new sql.Request();
    rq.input('equipo_num', sql.Int, equipoNum);
    return ((await rq.query(SQL_ULTIMO)).recordset as unknown as FilaTrabajo[])[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function trabajoEnPeriodo(equipoNum: number, desde: Date, hasta: Date): Promise<FilaTrabajo[]> {
  try {
    const rq = new sql.Request();
    rq.input('equipo_num', sql.Int, equipoNum);
    rq.input('desde', sql.DateTime2(3), desde);
    rq.input('hasta', sql.DateTime2(3), hasta);
    return (await rq.query(SQL_EN_PERIODO)).recordset as unknown as FilaTrabajo[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

/** Codigo de ubicacion (LINEA_n, BANCO_1, BANCO_2, DISPONIBLES...) al cierre; `pasado` = hasta < ahora, si no se toma el instante actual. */
export async function lugarAlCierre(equipoNum: number, hasta: Date, pasado: boolean): Promise<string | null> {
  try {
    const rq = new sql.Request();
    rq.input('equipo_num', sql.SmallInt, equipoNum);
    rq.input('en', sql.DateTime2(3), pasado ? hasta : new Date());
    const f = (await rq.query(SQL_LUGAR_EN)).recordset as unknown as { lugar: string | null }[];
    return f[0]?.lugar ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
