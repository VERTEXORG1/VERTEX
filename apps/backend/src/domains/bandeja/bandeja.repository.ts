import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';
import type { OrigenCaso } from './bandeja.types';

/*
 * Bandeja de casos: solo SELECT, todo parametrizado.
 * Cuatro fuentes (CambiosEstado, EventosInversor, AvisosLecturasSinIdentificar, Paros) con la misma forma de fila.
 * CERO / caja / linea / toma: dbo.fn_vx_conexion_en(<instante del caso>) (historial vigente en ese instante).
 * Lote: ProduccionLotes con inicio_real <= instante y fin_real NULL o >= instante (el mas reciente).
 * Costo: piezas_prom y area_m2 del tramo del lote; precio de PreciosProducto vigente ese dia.
 */

export interface FilaCaso {
  origen: OrigenCaso;
  clave: string;
  instante: Date;
  fin: Date | null;
  tipo_raw: string | null;
  estado_raw: string | null;
  resuelto: boolean | number;
  prioridad: string | null;
  detalle: string | null;
  causa_id: number | null;
  causa_sugerida_id: number | null;
  causa_codigo: string | null;
  refuerzos: number | null;
  valor_antes: number | null;
  valor_despues: number | null;
  origen_frecuencia: string | null;
  motivo: string | null;
  caudal_lh: number | null;
  falla_sigla: string | null;
  falla_descripcion: string | null;
  equipo_num: number | null;
  toma_num: number | null;
  inversor_num: number | null;
  cero: string | null;
  caja_id: string | null;
  caja: string | null;
  linea: number | null;
  toma: number | null;
  rol: string | null;
  lote_codigo: string | null;
  producto: string | null;
  formato: string | null;
  precio_m2: number | null;
  piezas_min: number | null;
  area_m2: number | null;
}

export interface FilaCausa {
  causa_id: number;
  codigo: string;
  nombre: string;
}

export type MetricaSerie = 'frec' | 'corriente' | 'temp' | 'nodo';
export interface ConsultaSerie {
  metrica: MetricaSerie;
  desde: Date;
  hasta: Date;
  equipoNum: number | null;
  cajaId: string | null;
  /** Solo sesiones huerfanas: se filtra por toma + inversor en vez de por equipo */
  tomaNum?: number | null;
  inversorNum?: number | null;
}

// Expresiones fijas (sin datos del usuario) segun el esquema V020: frec cHz, corriente cA, temp dC.
const EXPR_METRICA: Record<Exclude<MetricaSerie, 'nodo'>, string> = {
  frec: 'CAST(l.frec_prom_chz AS FLOAT) / 100.0',
  corriente: 'CAST(l.corr_prom_ca AS FLOAT) / 100.0',
  temp: 'CAST(l.temp_motor_prom_dc AS FLOAT) / 10.0',
};

/** Rol, lote, precio y datos de costo del instante X (alias de la fila base: eq, f, ln). */
const apply = (x: string) => `
OUTER APPLY (SELECT TOP 1 r.rol FROM dbo.EquipoRolHistorial r
             WHERE r.equipo_id = eq.equipo_id AND r.desde <= ${x} AND (r.hasta IS NULL OR r.hasta > ${x})
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM dbo.ProduccionLotes pl
             LEFT JOIN dbo.ProduccionProductos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN dbo.ProduccionFormatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.linea_id = ln.linea_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= ${x} AND (pl.fin_real IS NULL OR pl.fin_real >= ${x})
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM dbo.ProduccionTramos tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= ${x}
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM dbo.PreciosProducto pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(${x} AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(${x} AS DATE))
             ORDER BY pr.desde DESC) pc`;

/**
 * Conexion vigente en el instante X para el alias `f`. Con equipo (eq.equipo_id no nulo) usa fn_vx_conexion_en_equipo
 * (una sola fila, ~1 ms); solo sin equipo, o si esa no devuelve fila con la condicion, cae a fn_vx_conexion_en (foto de todos los equipos, ~1,6 s).
 * `cond` = filtro propio de cada fuente sobre c; `orden` = ORDER BY opcional del TOP 1; `soloSinEquipo` = condicion extra
 * para que la ruta del equipo solo aplique cuando devuelve lo mismo que la original (se evalua sobre la fila base).
 */
function conexion(x: string, cond: string, orden = '', aplicaEquipo = 'eq.equipo_id IS NOT NULL'): string {
  const enEquipo = `dbo.fn_vx_conexion_en_equipo(${x}, eq.equipo_id)`;
  return `OUTER APPLY (SELECT TOP 1 u.* FROM (
               SELECT c.* FROM ${enEquipo} c WHERE (${aplicaEquipo}) AND (${cond})
               UNION ALL
               SELECT c.* FROM dbo.fn_vx_conexion_en(${x}) c
               WHERE (NOT (${aplicaEquipo}) OR NOT EXISTS (SELECT 1 FROM ${enEquipo} c WHERE ${cond})) AND (${cond})
             ) u${orden ? ' ORDER BY ' + orden : ''}) f`;
}

/** Columnas comunes que salen del apply y de eq / f / ln (cada fuente completa las suyas). */
const COMUNES = `
       eq.codigo AS cero, f.caja_id AS caja_id, f.caja_codigo AS caja, ln.numero AS linea, f.toma_numero AS toma,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2`;

/** Texto de cada fuente; `donde` = filtro sobre la tabla base (periodo o clave). Linea se filtra afuera. */
const FUENTES: Record<OrigenCaso, (donde: string) => string> = {
  CAMBIO_ESTADO: (donde) => `
SELECT 'CAMBIO_ESTADO' AS origen, CONVERT(VARCHAR(36), ce.cambio_id) AS clave, ce.detectado_en AS instante, ce.cerrado_en AS fin,
       ce.tipo AS tipo_raw, ce.estado AS estado_raw,
       CAST(CASE WHEN ce.estado <> 'PENDIENTE' OR ce.cerrado_en IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS resuelto,
       ce.prioridad, ce.detalle, ce.causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       ce.refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       eq.equipo_num, CAST(NULL AS SMALLINT) AS toma_num, CAST(NULL AS SMALLINT) AS inversor_num, ${COMUNES}
FROM dbo.CambiosEstado ce
LEFT JOIN dbo.Equipos eq ON eq.equipo_id = ce.equipo_id
${conexion('ce.detectado_en', 'c.toma_id = ce.toma_id')}
LEFT JOIN dbo.Lineas ln ON ln.linea_id = f.linea_id
${apply('ce.detectado_en')}
WHERE ${donde}`,

  EVENTO_INVERSOR: (donde) => `
SELECT 'EVENTO_INVERSOR' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw, CAST(0 AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       CAST(NULL AS SMALLINT) AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.toma_num, e.inversor_num, ${COMUNES}
FROM dbo.EventosInversor e
LEFT JOIN dbo.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN dbo.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN dbo.CatalogosValores mv ON mv.valor_id = e.motivo_valor_id
${conexion('e.instante', 'c.equipo_num = e.equipo_num OR (e.equipo_num IS NULL AND c.inversor_num = e.inversor_num)', 'CASE WHEN u.toma_num = e.toma_num THEN 0 ELSE 1 END')}
LEFT JOIN dbo.Lineas ln ON ln.linea_id = f.linea_id
${apply('e.instante')}
WHERE ${donde}`,

  AVISO_SIN_IDENTIFICAR: (donde) => `
SELECT 'AVISO_SIN_IDENTIFICAR' AS origen, CONVERT(VARCHAR(36), av.aviso_id) AS clave, av.desde AS instante, av.hasta AS fin,
       CAST('HUERFANA' AS VARCHAR(12)) AS tipo_raw, av.estado AS estado_raw,
       CAST(CASE WHEN av.estado = 'RESUELTO' THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       CAST(NULL AS SMALLINT) AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       av.equipo_num, av.toma_num, av.inversor_num,
       eq.codigo AS cero, av.caja_id AS caja_id, cj.codigo AS caja, ln.numero AS linea, tm.numero AS toma,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2
FROM dbo.AvisosLecturasSinIdentificar av
LEFT JOIN dbo.Equipos eq ON eq.equipo_num = av.equipo_num
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = av.caja_id
LEFT JOIN dbo.Tomas tm ON tm.caja_id = av.caja_id AND tm.toma_num = av.toma_num
LEFT JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
${apply('av.desde')}
WHERE ${donde}`,

  PARO: (donde) => `
SELECT 'PARO' AS origen, CONVERT(VARCHAR(36), p.paro_id) AS clave, p.inicio AS instante, p.fin AS fin,
       p.alcance AS tipo_raw, p.estado AS estado_raw,
       CAST(CASE WHEN p.estado <> 'PROPUESTO' THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, p.nota AS detalle,
       p.causa_id, p.causa_sugerida_id, cz.codigo AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       eq.equipo_num, CAST(NULL AS SMALLINT) AS toma_num, CAST(NULL AS SMALLINT) AS inversor_num,
       eq.codigo AS cero, COALESCE(f.caja_id, p.caja_id) AS caja_id, COALESCE(f.caja_codigo, cj.codigo) AS caja, ln.numero AS linea,
       f.toma_numero AS toma, rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2
FROM dbo.Paros p
LEFT JOIN dbo.Equipos eq ON eq.equipo_id = p.equipo_id
LEFT JOIN dbo.CausasParo cz ON cz.causa_id = COALESCE(p.causa_id, p.causa_sugerida_id)
${conexion('p.inicio', 'c.toma_id = p.toma_id OR (p.toma_id IS NULL AND c.equipo_id = p.equipo_id)', '', 'eq.equipo_id IS NOT NULL AND p.toma_id IS NULL')}
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = p.caja_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = COALESCE(f.linea_id, p.linea_id, cj.linea_id)
${apply('p.inicio')}
WHERE ${donde}`,
};

// Casos del periodo: instante en [desde, hasta) o que siguen abiertos (sin cerrar) y empezaron antes del fin del periodo.
const PERIODO: Record<OrigenCaso, string> = {
  CAMBIO_ESTADO: `ce.detectado_en < @hasta AND (ce.detectado_en >= @desde OR (ce.estado = 'PENDIENTE' AND ce.cerrado_en IS NULL))`,
  EVENTO_INVERSOR: `e.instante >= @desde AND e.instante < @hasta`,
  AVISO_SIN_IDENTIFICAR: `av.desde < @hasta AND (av.desde >= @desde OR av.estado <> 'RESUELTO' OR ISNULL(av.hasta, @hasta) >= @desde)`,
  PARO: `p.inicio < @hasta AND (p.inicio >= @desde OR p.fin IS NULL OR p.fin >= @desde)`,
};
const POR_CLAVE: Record<OrigenCaso, string> = {
  CAMBIO_ESTADO: `ce.cambio_id = TRY_CAST(@clave AS UNIQUEIDENTIFIER)`,
  EVENTO_INVERSOR: `e.evento_id = TRY_CAST(@clave AS BIGINT)`,
  AVISO_SIN_IDENTIFICAR: `av.aviso_id = TRY_CAST(@clave AS BIGINT)`,
  PARO: `p.paro_id = TRY_CAST(@clave AS BIGINT)`,
};
const ORIGENES = Object.keys(FUENTES) as OrigenCaso[];

const SQL_CAUSAS = `SELECT causa_id, codigo, nombre FROM dbo.CausasParo WHERE activo = 1 ORDER BY causa_id`;
const SQL_NOMINAL = `
SELECT TOP 1 m.corriente_nominal_a AS nominal
FROM dbo.Equipos q
JOIN dbo.EquipoMotorHistorial h ON h.equipo_id = q.equipo_id
JOIN dbo.Motores m ON m.motor_id = h.motor_id
WHERE q.equipo_num = @equipo_num AND h.fecha_inicio <= @instante AND (h.fecha_fin IS NULL OR h.fecha_fin > @instante)
ORDER BY h.fecha_inicio DESC`;

function filtroLinea(texto: string, conLinea: boolean) {
  return conLinea ? `SELECT * FROM (${texto}) q WHERE q.linea = @linea` : texto;
}

export async function listarCasos(desde: Date, hasta: Date, linea: number | null, cero: string | null = null): Promise<FilaCaso[]> {
  try {
    const resultados = await Promise.all(
      ORIGENES.map(async (o) => {
        const rq = new sql.Request();
        rq.input('desde', sql.DateTime2(3), desde);
        rq.input('hasta', sql.DateTime2(3), hasta);
        if (linea !== null) rq.input('linea', sql.Int, linea);
        if (cero !== null) rq.input('cero', sql.VarChar(20), cero);
        const donde = cero !== null ? `(${PERIODO[o]}) AND eq.codigo = @cero` : PERIODO[o];
        return (await rq.query(filtroLinea(FUENTES[o](donde), linea !== null))).recordset as unknown as FilaCaso[];
      }),
    );
    return resultados.flat();
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function buscarCaso(origen: OrigenCaso, clave: string): Promise<FilaCaso | null> {
  try {
    const rq = new sql.Request();
    rq.input('clave', sql.VarChar(40), clave);
    const filas = (await rq.query(FUENTES[origen](POR_CLAVE[origen]))).recordset as unknown as FilaCaso[];
    return filas[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function listarCausas(): Promise<FilaCausa[]> {
  try {
    return (await new sql.Request().query(SQL_CAUSAS)).recordset as unknown as FilaCausa[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function corrienteNominal(equipoNum: number, instante: Date): Promise<number | null> {
  try {
    const rq = new sql.Request();
    rq.input('equipo_num', sql.SmallInt, equipoNum);
    rq.input('instante', sql.DateTime2(3), instante);
    const f = (await rq.query(SQL_NOMINAL)).recordset as unknown as { nominal: number | null }[];
    return f[0]?.nominal ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

/** Puntos de LecturasInversor5min (PK instante, toma_num) en [desde, hasta]; 'nodo' = lecturas por ventana de la caja. */
export async function leerSerie(c: ConsultaSerie): Promise<{ t: Date; v: number | null }[]> {
  try {
    const rq = new sql.Request();
    rq.input('desde', sql.DateTime2(3), c.desde);
    rq.input('hasta', sql.DateTime2(3), c.hasta);
    let texto: string;
    if (c.metrica === 'nodo') {
      if (!c.cajaId) return [];
      rq.input('caja_id', sql.UniqueIdentifier, c.cajaId);
      texto = `SELECT l.instante AS t, CAST(COUNT(*) AS FLOAT) AS v FROM dbo.LecturasInversor5min l
               WHERE l.toma_num IN (SELECT tm.toma_num FROM dbo.Tomas tm WHERE tm.caja_id = @caja_id)
                 AND l.instante >= @desde AND l.instante <= @hasta
               GROUP BY l.instante ORDER BY l.instante`;
    } else {
      let filtro: string;
      if (c.inversorNum != null && c.tomaNum != null) {
        rq.input('inversor_num', sql.SmallInt, c.inversorNum);
        rq.input('toma_num', sql.SmallInt, c.tomaNum);
        filtro = 'l.inversor_num = @inversor_num AND l.toma_num = @toma_num';
      } else if (c.equipoNum != null) {
        rq.input('equipo_num', sql.SmallInt, c.equipoNum);
        filtro = 'l.equipo_num = @equipo_num';
      } else {
        return [];
      }
      texto = `SELECT l.instante AS t, ${EXPR_METRICA[c.metrica]} AS v FROM dbo.LecturasInversor5min l
               WHERE ${filtro} AND l.instante >= @desde AND l.instante <= @hasta ORDER BY l.instante`;
    }
    return (await rq.query(texto)).recordset as unknown as { t: Date; v: number | null }[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
