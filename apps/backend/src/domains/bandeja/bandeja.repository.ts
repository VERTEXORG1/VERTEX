import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';
import type { OrigenCaso } from './bandeja.types';

/*
 * Bandeja de casos: solo SELECT, todo parametrizado.
 * Cuatro fuentes con la misma forma de fila: v2.CambiosEstado (tipo distinto de LECT_SIN_IDENT), v2.Eventos (inversor, sin POSTURA),
 * v2.CambiosEstado tipo LECT_SIN_IDENT (los avisos de lecturas sin identificar, antes AvisosLecturasSinIdentificar) y v2.Paros.
 * CERO / caja / sistema (linea) / inversor: dbo.fn_vx_conexion_en_v2(<instante del caso>) (vigente en ese instante).
 * Lote: v2.ProduccionLotes con inicio_real <= instante y fin_real NULL o >= instante (el mas reciente).
 * Costo: piezas_prom y area_m2 de la corrida (v2.CorridasLote) del lote; precio PRIMERA de v2.PreciosProducto vigente ese dia.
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
  inversor_num: number | null;
  cero: string | null;
  caja_num: number | null;
  caja: string | null;
  /** Sistemas.numero del sistema (linea) */
  linea: number | null;
  /** Inversores.posicion_en_caja (lo que antes era la toma) */
  posicion_en_caja: number | null;
  rol: string | null;
  lote_codigo: string | null;
  producto: string | null;
  formato: string | null;
  precio_m2: number | null;
  piezas_min: number | null;
  area_m2: number | null;
  /** Solo sobrecargas agrupadas: cuantas lecturas altas forman el caso */
  lecturas?: number | null;
  /** Solo sobrecargas agrupadas: ultima lectura del caso (fin puede ser NULL si sigue abierto) */
  ultima_lectura?: Date | null;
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
  cajaNum: number | null;
  /** Solo sesiones huerfanas: se filtra por inversor en vez de por equipo */
  inversorNum?: number | null;
}

// Expresiones fijas (sin datos del usuario) segun el esquema v2 (V052): frec cHz, corriente cA, temp dC.
const EXPR_METRICA: Record<Exclude<MetricaSerie, 'nodo'>, string> = {
  frec: 'CAST(l.frec_prom_chz AS FLOAT) / 100.0',
  corriente: 'CAST(l.corr_prom_ca AS FLOAT) / 100.0',
  temp: 'CAST(l.temp_motor_prom_dc AS FLOAT) / 10.0',
};

/** Rol, lote, precio y datos de costo del instante X (alias de la fila base: eq, f, ln). */
const apply = (x: string) => `
OUTER APPLY (SELECT TOP 1 r.rol FROM v2.AsignacionesEquipo r
             WHERE r.equipo_num = eq.equipo_num AND r.rol IS NOT NULL AND r.desde <= ${x} AND (r.hasta IS NULL OR r.hasta > ${x})
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM v2.ProduccionLotes pl
             LEFT JOIN v2.ProduccionProductos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN v2.ProduccionFormatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= ${x} AND (pl.fin_real IS NULL OR pl.fin_real >= ${x})
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM v2.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= ${x}
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM v2.PreciosProducto pr
             JOIN v2.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = 'CALIDAD_PRODUCTO' AND cq.codigo = 'PRIMERA'
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(${x} AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(${x} AS DATE))
             ORDER BY pr.desde DESC) pc`;

/**
 * Conexion (caja, linea, posicion) de cada fila de una fuente, resuelta ANTES de la consulta principal en #f (una fila por clave `k`).
 * Con equipo se usa fn_vx_conexion_en_equipo_v2 (~1 ms). Si la fila se ubica por inversor, basta saber que habia un equipo conectado a ese
 * inversor (la caja, la linea y la posicion son del inversor): se prueba el ultimo que leyo ahi y, si ya no estaba, los equipos cuya ultima lectura a esa hora era de ese inversor.
 * Antes se armaba la foto de toda la planta (fn_vx_conexion_en_v2) por cada fila: ~40 ms por paro.
 */
interface BaseConexion { tabla: string; alias: string; clave: string; x: string; modo: 'equipo' | 'inversor' }
const COLS_F = 'c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja';
function previaConexion(b: BaseConexion, donde: string): string {
  // Cuando manda el equipo, el inversor solo decide si la fila no trae equipo; cuando manda el inversor, siempre que lo traiga
  const porInversor = b.modo === 'equipo' ? 'k.e IS NULL AND k.i IS NOT NULL' : 'k.i IS NOT NULL';
  const coincide = b.modo === 'equipo' ? '1 = 1' : '(k.i IS NULL OR c.inversor_num = k.i)';
  return `
SET NOCOUNT ON;
SELECT ${b.alias}.${b.clave} AS k, CAST(${b.x} AS DATETIME2(3)) AS t, ${b.alias}.equipo_num AS e, ${b.alias}.inversor_num AS i INTO #k
FROM ${b.tabla} ${b.alias} LEFT JOIN v2.Equipos eq ON eq.equipo_num = ${b.alias}.equipo_num
WHERE ${donde};
SELECT k.k, ${COLS_F} INTO #f
FROM #k k CROSS APPLY dbo.fn_vx_conexion_en_equipo_v2(k.t, k.e) c WHERE k.e IS NOT NULL AND ${coincide};
INSERT #f SELECT k.k, ${COLS_F}
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM v2.LecturasInversor5min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY dbo.fn_vx_conexion_en_equipo_v2(k.t, u.equipo_num) c
WHERE ${porInversor} AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE ${porInversor} AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE ${porInversor} AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN v2.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM v2.LecturasInversor5min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, ${COLS_F}
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY dbo.fn_vx_conexion_en_equipo_v2(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE ${porInversor} AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;
`;
}

/** Columnas comunes que salen del apply y de eq / f / ln (cada fuente completa las suyas). */
const COMUNES = `
       eq.codigo AS cero, f.caja_num AS caja_num, f.caja_codigo AS caja, ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2`;

/** Eventos del inversor; `base` y `extra` permiten usar la misma consulta sobre las sobrecargas ya agrupadas. */
const eventoInversor = (donde: string, base = 'v2.Eventos', extra = ''): string => `
SELECT 'EVENTO_INVERSOR' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw, CAST(0 AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       CAST(NULL AS SMALLINT) AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, ${COMUNES}${extra}
FROM ${base} e
LEFT JOIN v2.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN v2.CodigosFalla cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN v2.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN v2.Sistemas ln ON ln.sistema_id = f.sistema_id
${apply('e.instante')}
WHERE e.tipo <> 'POSTURA' AND ${donde}`;

/** Texto de cada fuente; `donde` = filtro sobre la tabla base (periodo o clave). Linea se filtra afuera. */
const FUENTES: Record<OrigenCaso, (donde: string) => string> = {
  CAMBIO_ESTADO: (donde) => `
SELECT 'CAMBIO_ESTADO' AS origen, CONVERT(VARCHAR(36), ce.cambio_num) AS clave, ce.detectado_en AS instante, ce.cerrado_en AS fin,
       ce.tipo AS tipo_raw, ce.estado AS estado_raw,
       CAST(CASE WHEN ce.estado <> 'PENDIENTE' OR ce.cerrado_en IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS resuelto,
       ce.prioridad, ce.detalle, ce.causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       ce.refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       eq.equipo_num, CAST(NULL AS SMALLINT) AS inversor_num, ${COMUNES}
FROM v2.CambiosEstado ce
LEFT JOIN v2.Equipos eq ON eq.equipo_num = ce.equipo_num
LEFT JOIN #f f ON f.k = ce.cambio_num
LEFT JOIN v2.Sistemas ln ON ln.sistema_id = f.sistema_id
${apply('ce.detectado_en')}
WHERE ce.tipo NOT IN ('LECT_SIN_IDENT', 'CONTROL_RESUMEN') AND ${donde}`,

  EVENTO_INVERSOR: (donde) => eventoInversor(donde),

  AVISO_SIN_IDENTIFICAR: (donde) => `
SELECT 'AVISO_SIN_IDENTIFICAR' AS origen, CONVERT(VARCHAR(36), av.cambio_num) AS clave, av.desde AS instante, av.hasta AS fin,
       CAST('HUERFANA' AS VARCHAR(12)) AS tipo_raw,
       CAST(CASE WHEN av.estado = 'CERRADO' THEN 'RESUELTO' ELSE av.estado END AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN av.estado = 'CERRADO' THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       CAST(NULL AS SMALLINT) AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       av.equipo_num, av.inversor_num,
       eq.codigo AS cero, av.caja_num AS caja_num, cj.codigo AS caja, ln.numero AS linea, iv.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2
FROM v2.CambiosEstado av
LEFT JOIN v2.Equipos eq ON eq.equipo_num = av.equipo_num
LEFT JOIN v2.Cajas cj ON cj.caja_num = av.caja_num
LEFT JOIN v2.Inversores iv ON iv.inversor_num = av.inversor_num
LEFT JOIN v2.Sistemas ln ON ln.sistema_id = cj.sistema_id
${apply('av.desde')}
WHERE av.tipo = 'LECT_SIN_IDENT' AND ${donde}`,

  PARO: (donde) => `
SELECT 'PARO' AS origen, CONVERT(VARCHAR(36), p.paro_id) AS clave, p.inicio AS instante, p.fin AS fin,
       p.alcance AS tipo_raw, p.estado AS estado_raw,
       CAST(CASE WHEN p.estado <> 'PROPUESTO' THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, p.nota AS detalle,
       p.causa_id, p.causa_sugerida_id, cz.codigo AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, CAST(NULL AS INT) AS valor_antes, CAST(NULL AS INT) AS valor_despues,
       CAST(NULL AS VARCHAR(16)) AS origen_frecuencia, CAST(NULL AS NVARCHAR(200)) AS motivo, CAST(NULL AS DECIMAL(9,2)) AS caudal_lh,
       CAST(NULL AS NVARCHAR(30)) AS falla_sigla, CAST(NULL AS NVARCHAR(200)) AS falla_descripcion,
       eq.equipo_num, CAST(NULL AS SMALLINT) AS inversor_num,
       eq.codigo AS cero, COALESCE(f.caja_num, p.caja_num) AS caja_num, COALESCE(f.caja_codigo, cj.codigo) AS caja, ln.numero AS linea,
       f.posicion_en_caja AS posicion_en_caja, rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2
FROM v2.Paros p
LEFT JOIN v2.Equipos eq ON eq.equipo_num = p.equipo_num
LEFT JOIN v2.CausasParo cz ON cz.causa_id = COALESCE(p.causa_id, p.causa_sugerida_id)
LEFT JOIN #f f ON f.k = p.paro_id
LEFT JOIN v2.Cajas cj ON cj.caja_num = p.caja_num
LEFT JOIN v2.Sistemas ln ON ln.sistema_id = COALESCE(f.sistema_id, p.sistema_id, cj.sistema_id)
${apply('p.inicio')}
WHERE ${donde}`,
};

/** Tabla y reglas de conexion de cada fuente; AVISO_SIN_IDENTIFICAR trae su propia caja y no la necesita. */
const BASES: Record<OrigenCaso, BaseConexion | null> = {
  CAMBIO_ESTADO: { tabla: 'v2.CambiosEstado', alias: 'ce', clave: 'cambio_num', x: 'ce.detectado_en', modo: 'inversor' },
  EVENTO_INVERSOR: { tabla: 'v2.Eventos', alias: 'e', clave: 'evento_id', x: 'e.instante', modo: 'equipo' },
  AVISO_SIN_IDENTIFICAR: null,
  PARO: { tabla: 'v2.Paros', alias: 'p', clave: 'paro_id', x: 'p.inicio', modo: 'inversor' },
};
const previa = (o: OrigenCaso, donde: string): string => (BASES[o] ? previaConexion(BASES[o]!, donde) : '');

// Casos del periodo: instante en [desde, hasta) o que siguen abiertos (sin cerrar) y empezaron antes del fin del periodo.
const PERIODO: Record<OrigenCaso, string> = {
  CAMBIO_ESTADO: `ce.detectado_en < @hasta AND (ce.detectado_en >= @desde OR (ce.estado = 'PENDIENTE' AND ce.cerrado_en IS NULL))`,
  EVENTO_INVERSOR: `e.instante >= @desde AND e.instante < @hasta AND e.tipo <> 'SOBRECARGA'`, // las sobrecargas van agrupadas aparte
  AVISO_SIN_IDENTIFICAR: `av.desde < @hasta AND (av.desde >= @desde OR av.estado <> 'CERRADO' OR ISNULL(av.hasta, @hasta) >= @desde)`,
  PARO: `p.inicio < @hasta AND (p.inicio >= @desde OR p.fin IS NULL OR p.fin >= @desde)`,
};
const POR_CLAVE: Record<OrigenCaso, string> = {
  CAMBIO_ESTADO: `ce.cambio_num = TRY_CAST(@clave AS INT)`,
  EVENTO_INVERSOR: `e.evento_id = TRY_CAST(@clave AS BIGINT)`,
  AVISO_SIN_IDENTIFICAR: `av.cambio_num = TRY_CAST(@clave AS INT)`,
  PARO: `p.paro_id = TRY_CAST(@clave AS BIGINT)`,
};
const ORIGENES = Object.keys(FUENTES) as OrigenCaso[];

const SQL_CAUSAS = `SELECT causa_id, codigo, nombre FROM v2.CausasParo WHERE activo = 1 ORDER BY causa_id`;
// Motor montado en el equipo al instante (AsignacionesEquipo con motor_id, antes EquipoMotorHistorial).
const SQL_NOMINAL = `
SELECT TOP 1 m.corriente_nominal_a AS nominal
FROM v2.AsignacionesEquipo h
JOIN v2.Motores m ON m.motor_id = h.motor_id
WHERE h.equipo_num = @equipo_num AND h.motor_id IS NOT NULL AND h.desde <= @instante AND (h.hasta IS NULL OR h.hasta > @instante)
ORDER BY h.desde DESC`;

function filtroLinea(texto: string, conLinea: boolean) {
  return conLinea ? `SELECT * FROM (${texto}) q WHERE q.linea = @linea` : texto;
}

/**
 * Sobrecargas agrupadas: cada lectura alta es una fila SOBRECARGA sin fin; un caso nuevo empieza cuando pasan MAS de @corte minutos
 * desde la lectura anterior del mismo inversor y equipo. Se lee un dia antes de @desde para hallar el inicio real y se devuelven
 * los casos cuya ultima lectura es >= @desde. Tablas derivadas (no WITH): filtroLinea envuelve el texto en un subquery.
 */
const SOBRECARGAS_AGRUPADAS = `(
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM v2.Eventos v
        WHERE v.tipo = 'SOBRECARGA' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
)`;
const EXTRA_SOBRECARGA = ', e.lecturas, e.ultima_lectura';

/** Corte por defecto (minutos) si el parametro no esta; el servicio lo valida, aqui solo se usa de valor inicial. */
const CORTE_INICIAL_MIN = 60;

export async function listarCasos(
  desde: Date,
  hasta: Date,
  linea: number | null,
  cero: string | null = null,
  corteMin: number = CORTE_INICIAL_MIN,
): Promise<FilaCaso[]> {
  try {
    const consultas = [
      ...ORIGENES.map((o) => ({ donde: PERIODO[o], texto: FUENTES[o], antes: (d: string) => previa(o, d) })),
      { donde: 'e.evento_id IS NOT NULL', texto: (d: string) => eventoInversor(d, '#s', EXTRA_SOBRECARGA), agrupada: true,
        antes: (d: string) => `SET NOCOUNT ON;\nSELECT q.* INTO #s FROM ${SOBRECARGAS_AGRUPADAS} q;${previaConexion({ ...BASES.EVENTO_INVERSOR!, tabla: '#s' }, d)}` },
    ];
    const resultados = await Promise.all(
      consultas.map(async (c) => {
        const rq = new sql.Request();
        rq.input('desde', sql.DateTime2(3), desde);
        rq.input('hasta', sql.DateTime2(3), hasta);
        if ('agrupada' in c) rq.input('corte', sql.Int, corteMin);
        if (linea !== null) rq.input('linea', sql.Int, linea);
        if (cero !== null) rq.input('cero', sql.VarChar(20), cero);
        const donde = cero !== null ? `(${c.donde}) AND eq.codigo = @cero` : c.donde;
        return (await rq.query(c.antes(donde) + filtroLinea(c.texto(donde), linea !== null))).recordset as unknown as FilaCaso[];
      }),
    );
    return resultados.flat();
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

/** Valor crudo de SOBRECARGA_CORTE_MIN (GLOBAL, vigente ahora, la mas reciente); null si no existe. El servicio lo valida. */
export async function leerCorteSobrecarga(): Promise<string | null> {
  try {
    const f = (
      await new sql.Request().query(`
SELECT TOP 1 valor FROM v2.Parametros
WHERE clave = 'SOBRECARGA_CORTE_MIN' AND ambito = 'GLOBAL'
  AND vigente_desde <= SYSUTCDATETIME() AND (vigente_hasta IS NULL OR vigente_hasta > SYSUTCDATETIME())
ORDER BY vigente_desde DESC, parametro_num DESC`)
    ).recordset as unknown as { valor: string | null }[];
    return f[0]?.valor ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function buscarCaso(origen: OrigenCaso, clave: string): Promise<FilaCaso | null> {
  try {
    const rq = new sql.Request();
    rq.input('clave', sql.VarChar(40), clave);
    const filas = (await rq.query(previa(origen, POR_CLAVE[origen]) + FUENTES[origen](POR_CLAVE[origen]))).recordset as unknown as FilaCaso[];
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

/** Puntos de v2.LecturasInversor5min (PK instante, inversor_num) en [desde, hasta]; 'nodo' = lecturas por ventana de la caja. */
export async function leerSerie(c: ConsultaSerie): Promise<{ t: Date; v: number | null }[]> {
  try {
    const rq = new sql.Request();
    rq.input('desde', sql.DateTime2(3), c.desde);
    rq.input('hasta', sql.DateTime2(3), c.hasta);
    let texto: string;
    if (c.metrica === 'nodo') {
      if (c.cajaNum == null) return [];
      rq.input('caja_num', sql.SmallInt, c.cajaNum);
      texto = `SELECT l.instante AS t, CAST(COUNT(*) AS FLOAT) AS v FROM v2.LecturasInversor5min l
               WHERE l.inversor_num IN (SELECT iv.inversor_num FROM v2.Inversores iv WHERE iv.caja_num = @caja_num)
                 AND l.instante >= @desde AND l.instante <= @hasta
               GROUP BY l.instante ORDER BY l.instante`;
    } else {
      let filtro: string;
      if (c.inversorNum != null) {
        rq.input('inversor_num', sql.SmallInt, c.inversorNum);
        filtro = 'l.inversor_num = @inversor_num';
      } else if (c.equipoNum != null) {
        rq.input('equipo_num', sql.SmallInt, c.equipoNum);
        filtro = 'l.equipo_num = @equipo_num';
      } else {
        return [];
      }
      texto = `SELECT l.instante AS t, ${EXPR_METRICA[c.metrica]} AS v FROM v2.LecturasInversor5min l
               WHERE ${filtro} AND l.instante >= @desde AND l.instante <= @hasta ORDER BY l.instante`;
    }
    return (await rq.query(texto)).recordset as unknown as { t: Date; v: number | null }[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
