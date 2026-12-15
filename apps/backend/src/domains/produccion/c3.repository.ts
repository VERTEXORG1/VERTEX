import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/* Pestaña Producción del C3: solo SELECT, todo parametrizado. Fechas como DateTime2 (UTC); meses como Date. */

export interface FilaLoteC3 {
  lote_id: number;
  codigo: string;
  linea: number;
  producto: string | null;
  formato: string | null;
  estado: string;
  inicio_prog: Date | null;
  fin_prog: Date | null;
  inicio_real: Date | null;
  fin_real: Date | null;
  m2_programados: number | null;
  fin_tentativo: Date | null;
  m2_stock: number | null;
  umbral_pct: number | null;
  m2_esperados: number | null;
  duracion_estimada_h: number | null;
  tramo_abierto_id: number | null;
}
export interface FilaLoteMes { lote_id: number; mes: Date; m2: number | null; kwh: number | null }
export interface FilaCierre {
  lote_id: number;
  version: number;
  corrige_motivo: string | null;
  m2_censado_primera: number | null; m2_censado_segunda: number | null; m2_censado_rotura: number | null;
  m2_digitado_primera: number | null; m2_digitado_segunda: number | null; m2_digitado_rotura: number | null;
  kwh_ceros: number | null;
  cerrado_en: Date | null;
}
export interface FilaTramoM2 { lote_id: number; primera: number | null; segunda: number | null; rotura: number | null }
export interface FilaCalendario { linea: number; desde: Date; hasta: Date | null; estado: string; motivo: string | null }
export interface FilaPiezas { linea: number; piezas: number | null; lecturas_con_piezas: number }
export interface FilaCeroLote { lote_id: number; cero: string; kwh: number | null; seg_marcha: number | null }
export interface FilaTramoLote { numero: number; formato: string | null; inicio_real: Date | null; fin_real: Date | null }
export interface FilaCeroPeriodo { cero: string; caja: string | null; energia_wh: number | null; seg_marcha: number | null; arranques: number | null }
export interface FilaDiaPiezas { dia: string; piezas: number | null; lecturas_con_piezas: number; m2: number | null }
export interface FilaPiezasLote { piezas_lote: number | null; piezas_ventana: number | null; piezas_hasta?: number | null; lecturas_ventana: number | null }
export interface FilaDiaKwh { dia: string; energia_wh: number | null }
export interface FilaPrograma {
  programa_id: number; mes: Date; estado: string; confirmado_en: Date | null; fecha_lanzamiento: Date | null;
  turnos_dia: number | null; horas_turno: number | null; rendimiento_pct: number | null; m2_total: number | null;
}

const COLUMNAS_LOTE = `
SELECT l.lote_id, l.codigo, s.numero AS linea, p.nombre AS producto, f.codigo AS formato, l.estado,
       l.inicio_prog, l.fin_prog, l.inicio_real, l.fin_real, l.m2_programados, l.fin_tentativo,
       l.m2_stock, l.umbral_pct, l.m2_esperados, l.duracion_estimada_h,
       (SELECT TOP 1 t.tramo_id FROM v2.CorridasLote t WHERE t.lote_id = l.lote_id AND t.fin_real IS NULL ORDER BY t.numero DESC) AS tramo_abierto_id
FROM v2.ProduccionLotes l
JOIN v2.Sistemas s ON s.sistema_id = l.sistema_id
LEFT JOIN v2.ProduccionProductos p ON p.producto_id = l.producto_id
LEFT JOIN v2.ProduccionFormatos f ON f.formato_id = l.formato_id`;

const SQL_LOTES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini)
ORDER BY s.numero, COALESCE(l.inicio_real, l.inicio_prog)`;

const SQL_LOTES_PROGRAMA = `${COLUMNAS_LOTE}
WHERE l.programa_id = @programa_id AND l.cancelado_en IS NULL
ORDER BY s.numero, l.inicio_prog`;

const SQL_LOTE_MES = `
SELECT lote_id, mes, m2, kwh FROM v2.vw_ProduccionLoteMes WHERE mes >= @mes_desde AND mes <= @mes_hasta`;

const SQL_CIERRES = `
SELECT lote_id, version, corrige_motivo,
       m2_censado_primera, m2_censado_segunda, m2_censado_rotura,
       m2_digitado_primera, m2_digitado_segunda, m2_digitado_rotura,
       kwh_ceros, cerrado_en
FROM (SELECT c.*, ROW_NUMBER() OVER (PARTITION BY c.lote_id ORDER BY c.version DESC) AS rn FROM v2.ProduccionLoteCierre c) x
WHERE rn = 1`;

// Tramos del lote que tocan la ventana de meses (SUM de NULL = NULL: no se inventa el dato)
const SQL_TRAMOS_M2 = `
SELECT t.lote_id, SUM(t.m2_primera) AS primera, SUM(t.m2_segunda) AS segunda, SUM(t.m2_rotura) AS rotura
FROM v2.CorridasLote t
WHERE t.m2_guardado_en IS NOT NULL AND t.inicio_real < @fin AND (t.fin_real IS NULL OR t.fin_real > @ini)
GROUP BY t.lote_id`;

// Lote en curso: m² exactos desde la hora de inicio de cada corrida (la vista por mes suma días completos e incluye el producto anterior)
const SQL_M2_ABIERTOS = `
SELECT t.lote_id, SUM(CAST(lp.piezas AS FLOAT) * t.area_m2) AS m2
FROM v2.CorridasLote t
JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id AND l.inicio_real IS NOT NULL AND l.fin_real IS NULL AND l.cancelado_en IS NULL
JOIN v2.Cajas c ON c.sistema_id = t.sistema_id AND c.sensor_piezas = 1
JOIN v2.LecturasNodo5min lp ON lp.caja_num = c.caja_num AND lp.instante >= t.inicio_real AND lp.instante < ISNULL(t.fin_real, SYSUTCDATETIME())
GROUP BY t.lote_id`;

const SQL_CALENDARIO = `
SELECT l.numero AS linea, c.desde, c.hasta, c.estado, c.motivo
FROM v2.CalendarioSistemas c
JOIN v2.Sistemas l ON l.sistema_id = c.sistema_id
WHERE c.desde < @fin AND (c.hasta IS NULL OR c.hasta > @ini)
ORDER BY l.numero, c.desde`;

const SQL_PIEZAS = `
SELECT s.numero AS linea, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas
FROM v2.LecturasNodo5min lp
JOIN v2.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sensor_piezas = 1
JOIN v2.Sistemas s ON s.sistema_id = ci.sistema_id
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY s.numero`;

const SQL_PROGRAMA = `
SELECT TOP (1) programa_id, mes, estado, confirmado_en, fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct, m2_total
FROM v2.ProgramasMensuales WHERE mes = @mes ORDER BY programa_id DESC`;

// Misma definición de «mes cerrado» que mantenimiento
const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM v2.ArchivosDetalle a WHERE a.tipo = 'COMPILACION' AND a.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

const SQL_ULTIMO_LOTE = `
SELECT TOP (1) COALESCE(inicio_real, inicio_prog) AS inicio FROM v2.ProduccionLotes
WHERE cancelado_en IS NULL AND COALESCE(inicio_real, inicio_prog) <= @ahora
ORDER BY COALESCE(inicio_real, inicio_prog) DESC`;

const SQL_LOTE = `${COLUMNAS_LOTE}
WHERE l.lote_id = @lote_id`;

// CEROS de UN lote en UN mes (es_cero = 1): la funcion es lo caro (~0,3 s por lote-mes, un hilo), asi que se llama por lote y mes en
// paralelo desde Node y se suma alli. Mismos filtros de lote que antes (no cancelado y que toque la ventana [ini, fin)).
const SQL_CEROS_LOTE_MES = `
SELECT l.lote_id, f.equipo_codigo AS cero, f.kwh, CAST(f.seg_marcha AS BIGINT) AS seg_marcha
FROM v2.ProduccionLotes l
CROSS APPLY dbo.fn_vx_lote_equipo_mes_v2(l.lote_id, @mes_desde, @mes_hasta, SYSUTCDATETIME()) f
WHERE l.lote_id = @lote_id AND f.es_cero = 1 AND l.cancelado_en IS NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini)`;

const SQL_TRAMOS_LOTE = `
SELECT t.numero, f.codigo AS formato, t.inicio_real, t.fin_real
FROM v2.CorridasLote t LEFT JOIN v2.ProduccionFormatos f ON f.formato_id = t.formato_id
WHERE t.lote_id = @lote_id ORDER BY t.numero`;

// Detalle de CEROS del lote en UN lote de SQL: fn_vx_lote_equipo_mes_v2 y fn_vx_conexion_en_v2(@hasta) se evaluan una sola vez (#f, #cx) y de ahi salen
// los tres resultados: [0] CEROS del lote por mes sumados (con los filtros de la lista), [1] lecturas por CERO en la ventana con su caja, [2] kWh por dia.
// @hay = 0: sin ventana efectiva, [1] y [2] salen vacios.
const SQL_DETALLE_CEROS = `
SET NOCOUNT ON;
SELECT f.equipo_num, f.equipo_codigo, f.kwh, f.seg_marcha INTO #f
FROM dbo.fn_vx_lote_equipo_mes_v2(@lote_id, @mes_desde, @mes_hasta, SYSUTCDATETIME()) f WHERE f.es_cero = 1;
SELECT x.equipo_num, x.caja_codigo INTO #cx FROM dbo.fn_vx_conexion_en_v2(@hasta) x WHERE @hay = 1;

SELECT @lote_id AS lote_id, f.equipo_codigo AS cero, SUM(f.kwh) AS kwh, SUM(CAST(f.seg_marcha AS BIGINT)) AS seg_marcha
FROM #f f
WHERE EXISTS (SELECT 1 FROM v2.ProduccionLotes l WHERE l.lote_id = @lote_id AND l.cancelado_en IS NULL
              AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
              AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini))
GROUP BY f.equipo_codigo;

-- Doble motor: la energía y los arranques se suman; las horas son de la máquina (una vez por instante: el motor que más marchó).
SELECT c.equipo_codigo AS cero, cx.caja_codigo AS caja, SUM(l.wh) AS energia_wh, SUM(l.seg) AS seg_marcha, SUM(l.arr) AS arranques
FROM (SELECT DISTINCT equipo_num, equipo_codigo FROM #f) c
LEFT JOIN (SELECT li.equipo_num, li.instante, SUM(CAST(li.energia_wh AS BIGINT)) AS wh, MAX(CAST(li.seg_marcha AS BIGINT)) AS seg, SUM(CAST(li.arranques AS INT)) AS arr
           FROM v2.LecturasInversor5min li
           WHERE li.equipo_num IN (SELECT equipo_num FROM #f) AND li.instante >= @desde AND li.instante < @hasta
           GROUP BY li.equipo_num, li.instante) l ON l.equipo_num = c.equipo_num
OUTER APPLY (SELECT TOP 1 x.caja_codigo FROM #cx x WHERE x.equipo_num = c.equipo_num) cx
WHERE @hay = 1
GROUP BY c.equipo_codigo, cx.caja_codigo;

SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23) AS dia, SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh
FROM (SELECT DISTINCT equipo_num FROM #f) c
JOIN v2.LecturasInversor5min l ON l.equipo_num = c.equipo_num AND l.instante >= @desde AND l.instante < @hasta
WHERE @hay = 1
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23)`;

// Día Colombia (UTC-5). m² = piezas × área del tramo vigente en la lectura (si no hay tramo, área del formato del lote)
const SQL_DIAS_PIEZAS = `
SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23) AS dia, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas,
       SUM(CAST(lp.piezas AS FLOAT) * COALESCE(t.area_m2, fl.area_m2)) AS m2
FROM v2.LecturasNodo5min lp
JOIN v2.ProduccionLotes lo ON lo.lote_id = @lote_id
JOIN v2.Sistemas s ON s.sistema_id = lo.sistema_id AND s.numero = @linea
JOIN v2.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sistema_id = s.sistema_id AND ci.sensor_piezas = 1
OUTER APPLY (SELECT TOP 1 tr.area_m2 FROM v2.CorridasLote tr
             WHERE tr.lote_id = @lote_id AND tr.inicio_real <= lp.instante AND (tr.fin_real IS NULL OR tr.fin_real > lp.instante)
             ORDER BY tr.numero DESC) t
OUTER APPLY (SELECT f.area_m2 FROM v2.ProduccionLotes l JOIN v2.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @lote_id) fl
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23)`;

// Piezas del lote entero ([@ini, @fin)) y las de la ventana [@desde, @hasta): misma fuente (LecturasNodo5min de las cajas con sensor de la línea del lote)
// que SQL_DIAS_PIEZAS. Sirve para repartir los m² del cierre entre períodos.
const SQL_PIEZAS_LOTE = `
SELECT SUM(CAST(lp.piezas AS FLOAT)) AS piezas_lote,
       SUM(CASE WHEN lp.instante >= @desde AND lp.instante < @hasta THEN CAST(lp.piezas AS FLOAT) END) AS piezas_ventana,
       SUM(CASE WHEN lp.instante < @hasta THEN CAST(lp.piezas AS FLOAT) END) AS piezas_hasta,
       SUM(CASE WHEN lp.instante >= @desde AND lp.instante < @hasta AND lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_ventana
FROM v2.LecturasNodo5min lp
JOIN v2.ProduccionLotes lo ON lo.lote_id = @lote_id
JOIN v2.Sistemas s ON s.sistema_id = lo.sistema_id AND s.numero = @linea
JOIN v2.Cajas ci ON ci.caja_num = lp.caja_num AND ci.sistema_id = s.sistema_id AND ci.sensor_piezas = 1
WHERE lp.instante >= @ini AND lp.instante < @fin`;

type Entradas = Record<string, Date | number>;
const TIPO_MES = new Set(['mes', 'mes_desde', 'mes_hasta']);

async function consulta<T>(texto: string, entradas: Entradas): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (v instanceof Date) rq.input(k, TIPO_MES.has(k) ? sql.Date : sql.DateTime2(3), v);
      else rq.input(k, sql.Int, v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerInicioUltimoLote(ahora: Date): Promise<Date | null> {
  return (await consulta<{ inicio: Date }>(SQL_ULTIMO_LOTE, { ahora }))[0]?.inicio ?? null;
}
export async function leerLote(lote_id: number): Promise<FilaLoteC3 | null> {
  return (await consulta<FilaLoteC3>(SQL_LOTE, { lote_id }))[0] ?? null;
}
const mesesEntre = (desde: Date, hasta: Date): Date[] => {
  const r: Date[] = [];
  for (let m = new Date(Date.UTC(desde.getUTCFullYear(), desde.getUTCMonth(), 1)); m.getTime() <= hasta.getTime(); m = new Date(Date.UTC(m.getUTCFullYear(), m.getUTCMonth() + 1, 1))) r.push(m);
  return r;
};

/**
 * CEROS por lote (solo los de `loteIds`) sumando los meses [mes_desde, mes_hasta]. Una consulta por lote y mes en paralelo; la suma se hace en
 * milesimas enteras (kwh es DECIMAL(12,3)) para dar exactamente el valor que daba SUM en SQL.
 */
export async function leerCerosLotes(mes_desde: Date, mes_hasta: Date, ini: Date, fin: Date, loteIds: number[]): Promise<FilaCeroLote[]> {
  const meses = mesesEntre(mes_desde, mes_hasta);
  const partes = await Promise.all(
    [...new Set(loteIds)].flatMap((lote_id) => meses.map((m) => consulta<FilaCeroLote>(SQL_CEROS_LOTE_MES, { lote_id, mes_desde: m, mes_hasta: m, ini, fin }))),
  );
  const acc = new Map<string, { lote_id: number; cero: string; milesimas: number | null; seg: number | null }>();
  for (const f of partes.flat()) {
    const k = `${f.lote_id}|${f.cero}`;
    const x = acc.get(k) ?? { lote_id: f.lote_id, cero: f.cero, milesimas: null, seg: null };
    if (f.kwh !== null && f.kwh !== undefined) x.milesimas = (x.milesimas ?? 0) + Math.round(Number(f.kwh) * 1000);
    if (f.seg_marcha !== null && f.seg_marcha !== undefined) x.seg = (x.seg ?? 0) + Number(f.seg_marcha);
    acc.set(k, x);
  }
  return [...acc.values()].map((x) => ({ lote_id: x.lote_id, cero: x.cero, kwh: x.milesimas === null ? null : x.milesimas / 1000, seg_marcha: x.seg }));
}
export interface DetalleCeros { cerosLote: FilaCeroLote[]; ceros: FilaCeroPeriodo[]; diasKwh: FilaDiaKwh[] }
export async function leerDetalleCeros(
  lote_id: number, mes_desde: Date, mes_hasta: Date, ini: Date, fin: Date, ventana: { desde: Date; hasta: Date } | null,
): Promise<DetalleCeros> {
  try {
    const rq = new sql.Request();
    rq.input('lote_id', sql.Int, lote_id);
    rq.input('mes_desde', sql.Date, mes_desde);
    rq.input('mes_hasta', sql.Date, mes_hasta);
    rq.input('ini', sql.DateTime2(3), ini);
    rq.input('fin', sql.DateTime2(3), fin);
    rq.input('desde', sql.DateTime2(3), ventana?.desde ?? new Date(0));
    rq.input('hasta', sql.DateTime2(3), ventana?.hasta ?? new Date(0));
    rq.input('hay', sql.Int, ventana ? 1 : 0);
    const r = await rq.query(SQL_DETALLE_CEROS);
    const rs = r.recordsets as unknown as unknown[][];
    return { cerosLote: rs[0] as FilaCeroLote[], ceros: rs[1] as FilaCeroPeriodo[], diasKwh: rs[2] as FilaDiaKwh[] };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
export const leerTramosLote = (lote_id: number) => consulta<FilaTramoLote>(SQL_TRAMOS_LOTE, { lote_id });
export const leerDiasPiezas = (lote_id: number, linea: number, desde: Date, hasta: Date) =>
  consulta<FilaDiaPiezas>(SQL_DIAS_PIEZAS, { lote_id, linea, desde, hasta });
export async function leerPiezasLote(lote_id: number, linea: number, ini: Date, fin: Date, desde: Date, hasta: Date): Promise<FilaPiezasLote> {
  return (await consulta<FilaPiezasLote>(SQL_PIEZAS_LOTE, { lote_id, linea, ini, fin, desde, hasta }))[0] ?? { piezas_lote: null, piezas_ventana: null, piezas_hasta: null, lecturas_ventana: null };
}
export const leerLotes = (ini: Date, fin: Date) => consulta<FilaLoteC3>(SQL_LOTES, { ini, fin });
export const leerLotesPrograma = (programa_id: number) => consulta<FilaLoteC3>(SQL_LOTES_PROGRAMA, { programa_id });
export const leerLoteMes = (mes_desde: Date, mes_hasta: Date) => consulta<FilaLoteMes>(SQL_LOTE_MES, { mes_desde, mes_hasta });
export const leerCierres = () => consulta<FilaCierre>(SQL_CIERRES, {});
export const leerM2Abiertos = () => consulta<{ lote_id: number; m2: number | null }>(SQL_M2_ABIERTOS, {});
export const leerTramosM2 = (ini: Date, fin: Date) => consulta<FilaTramoM2>(SQL_TRAMOS_M2, { ini, fin });
export const leerCalendario = (ini: Date, fin: Date) => consulta<FilaCalendario>(SQL_CALENDARIO, { ini, fin });
export const leerPiezas = (desde: Date, hasta: Date) => consulta<FilaPiezas>(SQL_PIEZAS, { desde, hasta });
export async function leerPrograma(mes: Date): Promise<FilaPrograma | null> {
  return (await consulta<FilaPrograma>(SQL_PROGRAMA, { mes }))[0] ?? null;
}
/** mes = primer día del mes (Date a medianoche UTC) */
export async function mesCerrado(mes: Date): Promise<boolean> {
  const f = await consulta<{ cerrado: number }>(SQL_MES_CERRADO, { mes });
  return Boolean(f[0]?.cerrado);
}
