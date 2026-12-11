import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Pestaña Energía y costos del C3: solo SELECT, todo parametrizado.
 * - kWh y horas por CERO: dbo.fn_vx_energia_linea (la misma de ProduccionLoteMes y de la pantalla): Σ energia_wh/1000 y
 *   seg_marcha de LecturasInversor5min, atribuidas por sonda a la línea. Ventana [desde, hasta).
 * - Caja: misma ruta de la función (lectura -> toma -> caja), agrupada por caja; manda la que más ventanas tuvo.
 */

export interface FilaEnergiaCero { linea: number; equipo_num: number; codigo: string; kwh: number | null; seg_marcha: number | null; ventanas: number | null }
export interface FilaEnergiaOtro { equipo_num: number; kwh: number | null }
export interface FilaEquipoActivo { equipo_num: number; codigo: string; nombre: string; tipo: string; linea: number | null }
export interface FilaCajaCero { linea: number; caja: string; equipo_num: number; ventanas: number }
export interface FilaUltimaLectura { equipo_num: number; seg_marcha: number | null }
export interface FilaConectado { equipo_num: number; codigo: string; linea: number; caja: string | null }
export interface FilaCalendario { linea: number; desde: Date; hasta: Date | null; estado: string }
export interface FilaLote {
  lote_id: number; codigo: string; linea: number; producto: string | null; formato: string | null;
  inicio_real: Date | null; fin_real: Date | null; inicio_prog: Date | null; fin_prog: Date | null;
}
export interface FilaTarifa { desde: Date; hasta: Date | null; cop_kwh: number | null; es_estimado: boolean | number; fuente: string | null }
export interface FilaPrecio {
  producto: string | null; formato: string | null; calidad: string | null; desde: Date; hasta: Date | null;
  cop_m2: number | null; es_estimado: boolean | number;
}
export interface FilaMedidor { medidor_id: number; codigo: string; alcance: string; linea: number | null }
export interface FilaLecturaMedidor { medidor_id: number; periodo_desde: Date; kwh: number | null }
export interface FilaOportunidad {
  linea: number; minutos: number | null; piezas_min: number | null; area_m2: number | null; m2_perdidos: number | null;
  cop: number | null; formato: string | null;
}
export interface FilaHorasTecnico { linea: number; horas: number | null }
export interface FilaRepuestos { linea: number; und: number | null; cop: number | null }

const SQL_ENERGIA = `
SELECT ln.numero AS linea, e.equipo_num, e.equipo_codigo AS codigo, e.kwh, e.seg_marcha, e.ventanas
FROM dbo.Lineas ln
CROSS APPLY dbo.fn_vx_energia_linea(ln.linea_id, @desde, @hasta) e
WHERE e.es_cero = 1 AND (@linea IS NULL OR ln.numero = @linea)
ORDER BY ln.numero, e.equipo_codigo`;

const SQL_ENERGIA_OTROS = `
SELECT e.equipo_num, e.kwh
FROM dbo.Lineas ln
CROSS APPLY dbo.fn_vx_energia_linea(ln.linea_id, @desde, @hasta) e
WHERE e.es_cero = 0 AND (@linea IS NULL OR ln.numero = @linea)`;

const SQL_EQUIPOS = `
SELECT eq.equipo_num, eq.codigo, eq.nombre, te.codigo AS tipo, ln.numero AS linea
FROM dbo.Equipos eq
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
LEFT JOIN dbo.Lineas ln ON ln.linea_id = eq.linea_id
WHERE eq.activo = 1
ORDER BY eq.codigo`;

const SQL_CAJAS = `
SELECT ln.numero AS linea, cj.codigo AS caja, li.equipo_num, COUNT(*) AS ventanas
FROM dbo.LecturasInversor5min li
JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
WHERE li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero, cj.codigo, li.equipo_num`;

const SQL_ULTIMA = `
SELECT x.equipo_num, x.seg_marcha
FROM (SELECT li.equipo_num, li.seg_marcha, ROW_NUMBER() OVER (PARTITION BY li.equipo_num ORDER BY li.instante DESC) AS rn
      FROM dbo.LecturasInversor5min li
      JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num
      JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
      WHERE li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta) x
WHERE x.rn = 1`;

const SQL_CONECTADOS = `
SELECT c.equipo_num, c.equipo_codigo AS codigo, ln.numero AS linea, c.caja_codigo AS caja
FROM dbo.fn_vx_conexion_en(@hasta) c
JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id
WHERE c.es_cero = 1 AND (@linea IS NULL OR ln.numero = @linea)`;

const SQL_CALENDARIO = `
SELECT l.numero AS linea, c.desde, c.hasta, c.estado
FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
WHERE c.desde < @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY l.numero, c.desde`;

const COLUMNAS_LOTE = `
SELECT l.lote_id, l.codigo, ln.numero AS linea, p.nombre AS producto, f.codigo AS formato,
       l.inicio_real, l.fin_real, l.inicio_prog, l.fin_prog
FROM dbo.ProduccionLotes l
JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
LEFT JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id`;

const SQL_LOTES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) < @hasta
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @desde)
ORDER BY ln.numero, COALESCE(l.inicio_real, l.inicio_prog)`;
const SQL_LOTE = `${COLUMNAS_LOTE} WHERE l.lote_id = @lote_id AND l.cancelado_en IS NULL`;
const SQL_ULTIMO_LOTE = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) <= @hasta
ORDER BY COALESCE(l.inicio_real, l.inicio_prog) DESC`;

const SQL_TARIFAS = `SELECT desde, hasta, cop_kwh, es_estimado, fuente FROM dbo.TarifasEnergia ORDER BY desde, tarifa_id`;

const SQL_PRECIOS = `
SELECT p.nombre AS producto, f.codigo AS formato, cv.codigo AS calidad, pr.desde, pr.hasta, pr.cop_m2, pr.es_estimado
FROM dbo.PreciosProducto pr
LEFT JOIN dbo.ProduccionProductos p ON p.producto_id = pr.producto_id
LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = pr.formato_id
LEFT JOIN dbo.CatalogosValores cv ON cv.valor_id = pr.calidad_valor_id
ORDER BY p.nombre, f.codigo, pr.desde`;

const SQL_MEDIDORES = `
SELECT m.medidor_id, m.codigo, m.alcance, ln.numero AS linea
FROM dbo.MedidoresEnergia m LEFT JOIN dbo.Lineas ln ON ln.linea_id = m.linea_id
WHERE m.activo = 1 ORDER BY m.medidor_id`;
const SQL_LECTURAS_MEDIDOR = `
SELECT medidor_id, periodo_desde, kwh FROM dbo.LecturasMedidorEnergia
WHERE periodo_desde >= @mes_desde AND periodo_desde <= @mes_hasta ORDER BY medidor_id, periodo_desde`;

// vw_CostoOportunidad: paros con costo. Ponderado por minutos; el formato es el del paro más largo.
const SQL_OPORTUNIDAD = `
SELECT ln.numero AS linea, SUM(v.minutos) AS minutos,
       SUM(v.piezas_min * v.minutos) / NULLIF(SUM(CASE WHEN v.piezas_min IS NOT NULL THEN v.minutos END), 0) AS piezas_min,
       MAX(v.area_m2) AS area_m2, SUM(v.m2_perdidos) AS m2_perdidos, SUM(v.cop) AS cop,
       (SELECT TOP 1 f.codigo FROM dbo.vw_CostoOportunidad v2 JOIN dbo.ProduccionFormatos f ON f.formato_id = v2.formato_id
        WHERE v2.linea_id = v.linea_id AND v2.inicio >= @desde AND v2.inicio < @hasta ORDER BY v2.minutos DESC) AS formato
FROM dbo.vw_CostoOportunidad v JOIN dbo.Lineas ln ON ln.linea_id = v.linea_id
WHERE v.inicio >= @desde AND v.inicio < @hasta AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero, v.linea_id`;

const SQL_HORAS_TECNICO = `
SELECT ln.numero AS linea, SUM(CAST(im.trabajo_min AS FLOAT)) / 60.0 AS horas
FROM dbo.IntervencionesMantenimiento im
JOIN dbo.fn_vx_conexion_en(@hasta) c ON c.equipo_id = im.equipo_id AND c.linea_id IS NOT NULL
JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id
WHERE im.fecha_inicio >= @desde AND im.fecha_inicio < @hasta AND im.trabajo_min IS NOT NULL AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero`;

const SQL_REPUESTOS = `
SELECT ln.numero AS linea, SUM(ir.cantidad) AS und, SUM(ir.cantidad * pr.cop_unidad) AS cop
FROM dbo.IntervencionesMantenimiento im
JOIN dbo.IntervencionRepuestos ir ON ir.intervencion_id = im.intervencion_id
JOIN dbo.fn_vx_conexion_en(@hasta) c ON c.equipo_id = im.equipo_id AND c.linea_id IS NOT NULL
JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id
OUTER APPLY (SELECT TOP 1 p.cop_unidad FROM dbo.PreciosRepuesto p
             WHERE p.repuesto_id = ir.repuesto_id AND p.desde <= CAST(im.fecha_inicio AS DATE) AND (p.hasta IS NULL OR p.hasta >= CAST(im.fecha_inicio AS DATE))
             ORDER BY p.desde DESC) pr
WHERE im.fecha_inicio >= @desde AND im.fecha_inicio < @hasta AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero`;

const SQL_PRECIO_HORA = `
SELECT TOP 1 cu.valor_cop FROM dbo.CostosUnitarios cu JOIN dbo.CatalogosValores v ON v.valor_id = cu.concepto_valor_id
WHERE v.codigo = 'HORA_TECNICO' AND cu.desde <= @fecha AND (cu.hasta IS NULL OR cu.hasta >= @fecha) ORDER BY cu.desde DESC`;

type Entradas = Record<string, Date | number | null>;
const FECHAS_DATE = new Set(['fecha', 'mes_desde', 'mes_hasta']);

async function consulta<T>(texto: string, entradas: Entradas = {}): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (v instanceof Date) rq.input(k, FECHAS_DATE.has(k) ? sql.Date : sql.DateTime2(3), v);
      else rq.input(k, sql.Int, v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export const leerEnergia = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaEnergiaCero>(SQL_ENERGIA, { desde, hasta, linea });
export const leerEnergiaOtros = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaEnergiaOtro>(SQL_ENERGIA_OTROS, { desde, hasta, linea });
export const leerEquipos = () => consulta<FilaEquipoActivo>(SQL_EQUIPOS);
export const leerCajas = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaCajaCero>(SQL_CAJAS, { desde, hasta, linea });
export const leerUltimasLecturas = (desde: Date, hasta: Date) => consulta<FilaUltimaLectura>(SQL_ULTIMA, { desde, hasta });
export const leerConectados = (hasta: Date, linea: number | null) => consulta<FilaConectado>(SQL_CONECTADOS, { hasta, linea });
export const leerCalendario = (desde: Date, hasta: Date) => consulta<FilaCalendario>(SQL_CALENDARIO, { desde, hasta });
export const leerLotes = (desde: Date, hasta: Date) => consulta<FilaLote>(SQL_LOTES, { desde, hasta });
export async function leerLote(loteId: number): Promise<FilaLote | null> {
  return (await consulta<FilaLote>(SQL_LOTE, { lote_id: loteId }))[0] ?? null;
}
export async function leerUltimoLote(ahora: Date): Promise<FilaLote | null> {
  return (await consulta<FilaLote>(SQL_ULTIMO_LOTE, { hasta: ahora }))[0] ?? null;
}
export const leerTarifas = () => consulta<FilaTarifa>(SQL_TARIFAS);
export const leerPrecios = () => consulta<FilaPrecio>(SQL_PRECIOS);
export const leerMedidores = () => consulta<FilaMedidor>(SQL_MEDIDORES);
export const leerLecturasMedidor = (mes_desde: Date, mes_hasta: Date) => consulta<FilaLecturaMedidor>(SQL_LECTURAS_MEDIDOR, { mes_desde, mes_hasta });
export const leerOportunidad = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaOportunidad>(SQL_OPORTUNIDAD, { desde, hasta, linea });
export const leerHorasTecnico = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaHorasTecnico>(SQL_HORAS_TECNICO, { desde, hasta, linea });
export const leerRepuestos = (desde: Date, hasta: Date, linea: number | null) => consulta<FilaRepuestos>(SQL_REPUESTOS, { desde, hasta, linea });
export async function leerPrecioHora(fecha: Date): Promise<number | null> {
  const f = (await consulta<{ valor_cop: number }>(SQL_PRECIO_HORA, { fecha }))[0];
  return f ? Number(f.valor_cop) : null;
}
