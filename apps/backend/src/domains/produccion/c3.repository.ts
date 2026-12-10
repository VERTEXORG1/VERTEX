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
  m2_censado_primera: number | null; m2_censado_segunda: number | null; m2_censado_tercera: number | null; m2_censado_rotura: number | null;
  m2_digitado_primera: number | null; m2_digitado_segunda: number | null; m2_digitado_tercera: number | null; m2_digitado_rotura: number | null;
  kwh_ceros: number | null;
  cerrado_en: Date | null;
}
export interface FilaTramoM2 { lote_id: number; primera: number | null; segunda: number | null; tercera: number | null; rotura: number | null }
export interface FilaCalendario { linea: number; desde: Date; hasta: Date | null; estado: string; motivo: string | null }
export interface FilaPiezas { linea: number; piezas: number | null; lecturas_con_piezas: number }
export interface FilaCeroLote { lote_id: number; cero: string; kwh: number | null; seg_marcha: number | null }
export interface FilaTramoLote { numero: number; formato: string | null; inicio_real: Date | null; fin_real: Date | null }
export interface FilaCeroPeriodo { cero: string; caja: string | null; energia_wh: number | null; seg_marcha: number | null; arranques: number | null }
export interface FilaDiaPiezas { dia: string; piezas: number | null; lecturas_con_piezas: number; m2: number | null }
export interface FilaDiaKwh { dia: string; energia_wh: number | null }
export interface FilaPrograma {
  programa_id: number; mes: Date; estado: string; confirmado_en: Date | null; fecha_lanzamiento: Date | null;
  turnos_dia: number | null; horas_turno: number | null; rendimiento_pct: number | null; m2_total: number | null;
}

const COLUMNAS_LOTE = `
SELECT l.lote_id, l.codigo, l.linea, p.nombre AS producto, f.codigo AS formato, l.estado,
       l.inicio_prog, l.fin_prog, l.inicio_real, l.fin_real, l.m2_programados, l.fin_tentativo,
       l.m2_stock, l.umbral_pct, l.m2_esperados, l.duracion_estimada_h,
       (SELECT TOP 1 t.tramo_id FROM dbo.ProduccionTramos t WHERE t.lote_id = l.lote_id AND t.fin_real IS NULL ORDER BY t.numero DESC) AS tramo_abierto_id
FROM dbo.ProduccionLotes l
LEFT JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id`;

const SQL_LOTES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini)
ORDER BY l.linea, COALESCE(l.inicio_real, l.inicio_prog)`;

const SQL_LOTES_PROGRAMA = `${COLUMNAS_LOTE}
WHERE l.programa_id = @programa_id AND l.cancelado_en IS NULL
ORDER BY l.linea, l.inicio_prog`;

const SQL_LOTE_MES = `
SELECT lote_id, mes, m2, kwh FROM dbo.ProduccionLoteMes WHERE mes >= @mes_desde AND mes <= @mes_hasta`;

const SQL_CIERRES = `
SELECT lote_id, version, corrige_motivo,
       m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
       m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura,
       kwh_ceros, cerrado_en
FROM (SELECT c.*, ROW_NUMBER() OVER (PARTITION BY c.lote_id ORDER BY c.version DESC) AS rn FROM dbo.ProduccionLoteCierre c) x
WHERE rn = 1`;

// Tramos del lote que tocan la ventana de meses (SUM de NULL = NULL: no se inventa el dato)
const SQL_TRAMOS_M2 = `
SELECT t.lote_id, SUM(m.m2_primera) AS primera, SUM(m.m2_segunda) AS segunda, SUM(m.m2_tercera) AS tercera, SUM(m.m2_rotura) AS rotura
FROM dbo.ProduccionTramos t
JOIN dbo.ProduccionTramoM2 m ON m.tramo_id = t.tramo_id
WHERE t.inicio_real < @fin AND (t.fin_real IS NULL OR t.fin_real > @ini)
GROUP BY t.lote_id`;

const SQL_CALENDARIO = `
SELECT l.numero AS linea, c.desde, c.hasta, c.estado, c.motivo
FROM dbo.CalendarioLineas c
JOIN dbo.Lineas l ON l.linea_id = c.linea_id
WHERE c.desde < @fin AND (c.hasta IS NULL OR c.hasta > @ini)
ORDER BY l.numero, c.desde`;

const SQL_PIEZAS = `
SELECT ci.linea, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas
FROM dbo.LecturasPiezasNodo lp
JOIN dbo.CajasInversores ci ON ci.caja_id = lp.caja_id
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY ci.linea`;

const SQL_PROGRAMA = `
SELECT TOP (1) programa_id, mes, estado, confirmado_en, fecha_lanzamiento, turnos_dia, horas_turno, rendimiento_pct, m2_total
FROM dbo.ProgramasMensuales WHERE mes = @mes ORDER BY programa_id DESC`;

// Misma definición de «mes cerrado» que mantenimiento
const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales c WHERE c.mes = @mes AND c.archivado_en IS NOT NULL)
              OR EXISTS (SELECT 1 FROM dbo.ResumenMensualEquipo r WHERE r.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

const SQL_ULTIMO_LOTE = `
SELECT TOP (1) COALESCE(inicio_real, inicio_prog) AS inicio FROM dbo.ProduccionLotes
WHERE cancelado_en IS NULL AND COALESCE(inicio_real, inicio_prog) <= @ahora
ORDER BY COALESCE(inicio_real, inicio_prog) DESC`;

const SQL_LOTE = `${COLUMNAS_LOTE}
WHERE l.lote_id = @lote_id`;

// CEROS por lote en los meses del período (solo es_cero = 1), sumando los meses
const SQL_CEROS_LOTES = `
SELECT l.lote_id, f.equipo_codigo AS cero, SUM(f.kwh) AS kwh, SUM(CAST(f.seg_marcha AS BIGINT)) AS seg_marcha
FROM dbo.ProduccionLotes l
CROSS APPLY dbo.fn_vx_lote_equipo_mes(l.lote_id, @mes_desde, @mes_hasta, SYSUTCDATETIME()) f
WHERE f.es_cero = 1 AND l.cancelado_en IS NULL
  AND COALESCE(l.inicio_real, l.inicio_prog) < @fin
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @ini)
GROUP BY l.lote_id, f.equipo_codigo`;

const SQL_TRAMOS_LOTE = `
SELECT t.numero, f.codigo AS formato, t.inicio_real, t.fin_real
FROM dbo.ProduccionTramos t LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = t.formato_id
WHERE t.lote_id = @lote_id ORDER BY t.numero`;

// Lecturas de los CEROS del lote dentro de la ventana; caja = conexión vigente al fin de la ventana
const SQL_CEROS_PERIODO = `
SELECT c.equipo_codigo AS cero, cx.caja_codigo AS caja,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh, SUM(CAST(l.seg_marcha AS BIGINT)) AS seg_marcha, SUM(CAST(l.arranques AS INT)) AS arranques
FROM (SELECT DISTINCT equipo_num, equipo_codigo FROM dbo.fn_vx_lote_equipo_mes(@lote_id, @mes_desde, @mes_hasta, SYSUTCDATETIME()) WHERE es_cero = 1) c
LEFT JOIN dbo.LecturasInversor5min l ON l.equipo_num = c.equipo_num AND l.instante >= @desde AND l.instante < @hasta
OUTER APPLY (SELECT TOP 1 x.caja_codigo FROM dbo.fn_vx_conexion_en(@hasta) x WHERE x.equipo_num = c.equipo_num) cx
GROUP BY c.equipo_codigo, cx.caja_codigo`;

// Día Colombia (UTC-5). m² = piezas × área del tramo vigente en la lectura (si no hay tramo, área del formato del lote)
const SQL_DIAS_PIEZAS = `
SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23) AS dia, SUM(CAST(lp.piezas AS FLOAT)) AS piezas,
       SUM(CASE WHEN lp.piezas > 0 THEN 1 ELSE 0 END) AS lecturas_con_piezas,
       SUM(CAST(lp.piezas AS FLOAT) * COALESCE(t.area_m2, fl.area_m2)) AS m2
FROM dbo.LecturasPiezasNodo lp
JOIN dbo.CajasInversores ci ON ci.caja_id = lp.caja_id AND ci.linea = @linea
OUTER APPLY (SELECT TOP 1 tr.area_m2 FROM dbo.ProduccionTramos tr
             WHERE tr.lote_id = @lote_id AND tr.inicio_real <= lp.instante AND (tr.fin_real IS NULL OR tr.fin_real > lp.instante)
             ORDER BY tr.numero DESC) t
OUTER APPLY (SELECT f.area_m2 FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @lote_id) fl
WHERE lp.instante >= @desde AND lp.instante < @hasta
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, lp.instante), 23)`;

const SQL_DIAS_KWH = `
SELECT CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23) AS dia, SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh
FROM (SELECT DISTINCT equipo_num FROM dbo.fn_vx_lote_equipo_mes(@lote_id, @mes_desde, @mes_hasta, SYSUTCDATETIME()) WHERE es_cero = 1) c
JOIN dbo.LecturasInversor5min l ON l.equipo_num = c.equipo_num AND l.instante >= @desde AND l.instante < @hasta
GROUP BY CONVERT(CHAR(10), DATEADD(HOUR, -5, l.instante), 23)`;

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
export const leerCerosLotes = (mes_desde: Date, mes_hasta: Date, ini: Date, fin: Date) =>
  consulta<FilaCeroLote>(SQL_CEROS_LOTES, { mes_desde, mes_hasta, ini, fin });
export const leerTramosLote = (lote_id: number) => consulta<FilaTramoLote>(SQL_TRAMOS_LOTE, { lote_id });
export const leerCerosPeriodo = (lote_id: number, mes_desde: Date, mes_hasta: Date, desde: Date, hasta: Date) =>
  consulta<FilaCeroPeriodo>(SQL_CEROS_PERIODO, { lote_id, mes_desde, mes_hasta, desde, hasta });
export const leerDiasPiezas = (lote_id: number, linea: number, desde: Date, hasta: Date) =>
  consulta<FilaDiaPiezas>(SQL_DIAS_PIEZAS, { lote_id, linea, desde, hasta });
export const leerDiasKwh = (lote_id: number, mes_desde: Date, mes_hasta: Date, desde: Date, hasta: Date) =>
  consulta<FilaDiaKwh>(SQL_DIAS_KWH, { lote_id, mes_desde, mes_hasta, desde, hasta });
export const leerLotes = (ini: Date, fin: Date) => consulta<FilaLoteC3>(SQL_LOTES, { ini, fin });
export const leerLotesPrograma = (programa_id: number) => consulta<FilaLoteC3>(SQL_LOTES_PROGRAMA, { programa_id });
export const leerLoteMes = (mes_desde: Date, mes_hasta: Date) => consulta<FilaLoteMes>(SQL_LOTE_MES, { mes_desde, mes_hasta });
export const leerCierres = () => consulta<FilaCierre>(SQL_CIERRES, {});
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
