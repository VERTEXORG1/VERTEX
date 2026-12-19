import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Pestaña Energía y costos de la vista: solo SELECT, todo parametrizado.
 * - kWh y horas por equipo: misma regla de energia.energia_equipos_sistema (la de ProduccionLoteEquipo): Σ energia_wh/1000 y
 *   seg_marcha de red.LecturasInversor5Min, atribuidas por sonda al sistema (línea). Ventana [desde, hasta).
 * - Caja: misma ruta de la función (lectura -> inversor -> caja), agrupada por caja; manda la que más ventanas tuvo.
 * - «línea» = planta.Sistemas.numero de los sistemas tipo 'transporte'; «tipo» de equipo = planta.TiposEquipo.grupo.
 */

// wh_ventana = Σ(pot_prom_w × seg_marcha)/3600: energía que explican los segundos en marcha (sirve para corregir las horas de tramos que reportan cada 20 min)
export interface FilaEnergiaCero { linea: number; equipo_num: number; codigo: string; kwh: number | null; seg_marcha: number | null; ventanas: number | null; wh_ventana?: number | null }
export interface FilaEnergiaOtro { linea?: number; equipo_num: number; kwh: number | null; seg_marcha?: number | null; wh_ventana?: number | null }
export interface FilaEquipoActivo { equipo_num: number; codigo: string; nombre: string; tipo: string; linea: number | null }
export interface FilaCajaCero { linea: number; caja: string; equipo_num: number; ventanas: number }
export interface FilaUltimaLectura { equipo_num: number; seg_marcha: number | null }
export interface FilaConectado { equipo_num: number; codigo: string; linea: number; caja: string | null }
export interface FilaCalendario { linea: number; desde: Date; hasta: Date | null; estado: string }
export interface FilaLote {
  lote_id: number; codigo: string; linea: number; producto: string | null; formato: string | null;
  inicio_real: Date | null; fin_real: Date | null; inicio_prog: Date | null; fin_prog: Date | null;
}
export interface FilaTarifa { costo_id?: number; franja?: string | null; desde: Date; hasta: Date | null; cop_kwh: number | null; es_estimado: boolean | number; fuente: string | null }
export interface FilaPrecio {
  precio_id?: number; producto_id?: number | null; formato_id?: number | null;
  producto: string | null; formato: string | null; calidad: string | null; desde: Date; hasta: Date | null;
  cop_m2: number | null; es_estimado: boolean | number;
}
export interface FilaMedidor { codigo: string; alcance: string; linea: number | null }
export interface FilaLecturaMedidor { medidor_codigo: string; desde: Date; hasta: Date; kwh: number | null }
export interface FilaOportunidad {
  linea: number; minutos: number | null; piezas_min: number | null; area_m2: number | null; m2_perdidos: number | null;
  cop: number | null; formato: string | null;
}
export interface FilaHorasTecnico { linea: number; horas: number | null }
export interface FilaRepuestos { linea: number; und: number | null; cop: number | null }

// Misma regla de energia.energia_equipos_sistema (Σ energia_wh; seg_marcha una vez por instante aunque el CERO tenga dos motores), pero todas las líneas y
// todos los equipos en UNA pasada por las lecturas. #iv va en tabla temporal: unida directamente, el plan recorre las lecturas una vez por línea.
const SQL_ENERGIA = `
SET NOCOUNT ON;
SELECT iv.inversor_num, ln.numero AS linea INTO #iv
FROM red.Inversores iv
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
JOIN planta.Sistemas ln ON ln.sistema_id = cj.sistema_id AND ln.tipo = 'transporte'
WHERE @linea IS NULL OR ln.numero = @linea;
SELECT x.linea, x.equipo_num, eq.codigo, CAST(CASE WHEN te.grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero, x.kwh, x.seg_marcha, x.ventanas, x.wh_ventana
FROM (SELECT g.linea, g.equipo_num, CAST(SUM(g.wh) / 1000.0 AS DECIMAL(12, 3)) AS kwh, CAST(SUM(g.seg) AS INT) AS seg_marcha, COUNT(*) AS ventanas,
             CAST(SUM(g.ws) / 3600.0 AS FLOAT) AS wh_ventana
      FROM (SELECT i.linea, li.equipo_num, li.instante, SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) AS wh, MAX(CAST(ISNULL(li.seg_marcha, 0) AS BIGINT)) AS seg,
                   SUM(CAST(ISNULL(li.pot_prom_w, 0) AS BIGINT) * ISNULL(li.seg_marcha, 0)) AS ws
            FROM red.LecturasInversor5Min li
            JOIN #iv i ON i.inversor_num = li.inversor_num
            WHERE li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta
            GROUP BY i.linea, li.equipo_num, li.instante) g
      GROUP BY g.linea, g.equipo_num) x
JOIN planta.Equipos eq ON eq.equipo_num = x.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
ORDER BY x.linea, eq.codigo
OPTION (RECOMPILE);`;

// kWh por lote (CEROS + tramos + otros de su línea) dentro de [max(inicio lote, @desde), min(fin_real ?? @ahora, @hasta)): una sola pasada por las lecturas.
const SQL_ENERGIA_LOTES = `
SET NOCOUNT ON;
SELECT iv.inversor_num, ln.numero AS linea INTO #iv
FROM red.Inversores iv
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
JOIN planta.Sistemas ln ON ln.sistema_id = cj.sistema_id AND ln.tipo = 'transporte';
SELECT w.lote_id, CAST(SUM(CAST(ISNULL(li.energia_wh, 0) AS BIGINT)) / 1000.0 AS DECIMAL(14, 3)) AS kwh
FROM (SELECT l.lote_id, ln.numero AS linea,
             CASE WHEN COALESCE(l.inicio_real, l.inicio_prog) > @desde THEN COALESCE(l.inicio_real, l.inicio_prog) ELSE @desde END AS ini,
             CASE WHEN COALESCE(l.fin_real, @ahora) < @hasta THEN COALESCE(l.fin_real, @ahora) ELSE @hasta END AS fin
      FROM produccion.Lotes l JOIN planta.Sistemas ln ON ln.sistema_id = l.sistema_id
      WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) IS NOT NULL) w
JOIN #iv i ON i.linea = w.linea
JOIN red.LecturasInversor5Min li ON li.inversor_num = i.inversor_num AND li.equipo_num IS NOT NULL AND li.instante >= w.ini AND li.instante < w.fin
WHERE w.ini < w.fin
GROUP BY w.lote_id
OPTION (RECOMPILE);`;

// Último instante con lectura (va por la PK: inmediata)
const SQL_ULTIMO_INSTANTE = `SELECT MAX(instante) AS instante FROM red.LecturasInversor5Min`;

const SQL_EQUIPOS = `
SELECT eq.equipo_num, eq.codigo, eq.nombre, te.grupo AS tipo, ln.numero AS linea
FROM planta.Equipos eq
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = eq.sistema_id
WHERE eq.activo = 1
ORDER BY eq.codigo`;

// Se cuenta por inversor y equipo antes de unir los nombres: una sola pasada por las lecturas
const SQL_CAJAS = `
SELECT ln.numero AS linea, cj.codigo AS caja, g.equipo_num, SUM(g.n) AS ventanas
FROM (SELECT li.inversor_num, li.equipo_num, COUNT(*) AS n
      FROM red.LecturasInversor5Min li
      WHERE li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta
      GROUP BY li.inversor_num, li.equipo_num) g
JOIN red.Inversores iv ON iv.inversor_num = g.inversor_num
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
JOIN planta.Sistemas ln ON ln.sistema_id = cj.sistema_id
JOIN planta.Equipos eq ON eq.equipo_num = g.equipo_num
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
WHERE @linea IS NULL OR ln.numero = @linea
GROUP BY ln.numero, cj.codigo, g.equipo_num`;

// Ultima lectura del periodo por CERO: una busqueda por indice por equipo (IX_LectInv5_equipo). Empate de instante (CEROS de dos motores): inversor_num mayor.
const SQL_ULTIMA = `
SELECT eq.equipo_num, u.seg_marcha
FROM planta.Equipos eq
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
CROSS APPLY (SELECT TOP 1 li.seg_marcha FROM red.LecturasInversor5Min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante >= @desde AND li.instante < @hasta
             ORDER BY li.instante DESC, li.inversor_num DESC) u`;

const SQL_CONECTADOS = `
SELECT c.equipo_num, c.equipo_codigo AS codigo, ln.numero AS linea, c.caja_codigo AS caja
FROM red.conexion_en_instante(@hasta) c
JOIN planta.Sistemas ln ON ln.sistema_id = c.sistema_id
WHERE c.es_cero = 1 AND (@linea IS NULL OR ln.numero = @linea)`;

const SQL_CALENDARIO = `
SELECT l.numero AS linea, c.desde, c.hasta, c.estado
FROM produccion.CalendarioSistemas c JOIN planta.Sistemas l ON l.sistema_id = c.sistema_id
WHERE c.desde < @hasta AND (c.hasta IS NULL OR c.hasta > @desde)
ORDER BY l.numero, c.desde`;

const COLUMNAS_LOTE = `
SELECT l.lote_id, l.codigo, ln.numero AS linea, p.nombre AS producto, f.codigo AS formato,
       l.inicio_real, l.fin_real, l.inicio_prog, l.fin_prog
FROM produccion.Lotes l
JOIN planta.Sistemas ln ON ln.sistema_id = l.sistema_id
LEFT JOIN produccion.Productos p ON p.producto_id = l.producto_id
LEFT JOIN produccion.Formatos f ON f.formato_id = l.formato_id`;

const SQL_LOTES = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) < @hasta
  AND (COALESCE(l.fin_real, l.fin_prog) IS NULL OR COALESCE(l.fin_real, l.fin_prog) > @desde)
ORDER BY ln.numero, COALESCE(l.inicio_real, l.inicio_prog)`;
const SQL_LOTE = `${COLUMNAS_LOTE} WHERE l.lote_id = @lote_id AND l.cancelado_en IS NULL`;
const SQL_ULTIMO_LOTE = `${COLUMNAS_LOTE}
WHERE l.cancelado_en IS NULL AND COALESCE(l.inicio_real, l.inicio_prog) <= @hasta
ORDER BY COALESCE(l.inicio_real, l.inicio_prog) DESC`;

// Tarifas = filas de CostosUnitarios con franja (las de concepto son costos: mano de obra, etc.)
const SQL_TARIFAS = `SELECT c.costo_id, fr.codigo AS franja, c.desde, c.hasta, c.cop_kwh, c.es_estimado, c.fuente FROM energia.CostosUnitarios c LEFT JOIN sistema.Catalogos fr ON fr.catalogo_id = c.franja_catalogo_id WHERE c.franja_catalogo_id IS NOT NULL ORDER BY c.desde, c.costo_id`;

const SQL_PRECIOS = `
SELECT pr.precio_id, pr.producto_id, pr.formato_id, p.nombre AS producto, f.codigo AS formato, cv.codigo AS calidad, pr.desde, pr.hasta, pr.cop_m2, pr.es_estimado
FROM produccion.PreciosProducto pr
LEFT JOIN produccion.Productos p ON p.producto_id = pr.producto_id
LEFT JOIN produccion.Formatos f ON f.formato_id = pr.formato_id
LEFT JOIN sistema.Catalogos cv ON cv.catalogo_id = pr.calidad_catalogo_id
ORDER BY p.nombre, f.codigo, pr.desde`;

// energia.LecturasMedidorEnergia absorbe MedidoresEnergia: un medidor = su medidor_codigo
const SQL_MEDIDORES = `
SELECT m.medidor_codigo AS codigo, m.alcance, ln.numero AS linea
FROM energia.LecturasMedidorEnergia m LEFT JOIN planta.Sistemas ln ON ln.sistema_id = m.sistema_id
GROUP BY m.medidor_codigo, m.alcance, ln.numero ORDER BY m.medidor_codigo`;
const SQL_LECTURAS_MEDIDOR = `
SELECT medidor_codigo, desde, hasta, kwh FROM energia.LecturasMedidorEnergia
WHERE hasta > @mes_desde AND desde < @mes_hasta ORDER BY medidor_codigo, desde`;

// energia.CostoOportunidad: paros con costo. Ponderado por minutos; el formato es el del paro más largo.
const SQL_OPORTUNIDAD = `
SELECT ln.numero AS linea, SUM(v.minutos) AS minutos,
       SUM(v.piezas_min * v.minutos) / NULLIF(SUM(CASE WHEN v.piezas_min IS NOT NULL THEN v.minutos END), 0) AS piezas_min,
       MAX(v.area_m2) AS area_m2, SUM(v.m2_perdidos) AS m2_perdidos, SUM(v.cop) AS cop,
       (SELECT TOP 1 f.codigo FROM energia.CostoOportunidad w JOIN produccion.Formatos f ON f.formato_id = w.formato_id
        WHERE w.sistema_id = v.sistema_id AND w.inicio >= @desde AND w.inicio < @hasta ORDER BY w.minutos DESC) AS formato
FROM energia.CostoOportunidad v JOIN planta.Sistemas ln ON ln.sistema_id = v.sistema_id
WHERE v.inicio >= @desde AND v.inicio < @hasta AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero, v.sistema_id`;

const SQL_HORAS_TECNICO = `
SELECT ln.numero AS linea, SUM(CAST(im.trabajo_min AS FLOAT)) / 60.0 AS horas
FROM mantenimiento.Intervenciones im
JOIN red.conexion_en_instante(@hasta) c ON c.equipo_num = im.equipo_num AND c.sistema_id IS NOT NULL
JOIN planta.Sistemas ln ON ln.sistema_id = c.sistema_id
WHERE im.fecha_inicio >= @desde AND im.fecha_inicio < @hasta AND im.trabajo_min IS NOT NULL AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero`;

const SQL_REPUESTOS = `
SELECT ln.numero AS linea, SUM(ir.cantidad_usada) AS und, SUM(ir.cantidad_usada * pr.cop_unidad) AS cop
FROM mantenimiento.Intervenciones im
JOIN mantenimiento.RepuestosIntervencion ir ON ir.intervencion_num = im.intervencion_num
JOIN red.conexion_en_instante(@hasta) c ON c.equipo_num = im.equipo_num AND c.sistema_id IS NOT NULL
JOIN planta.Sistemas ln ON ln.sistema_id = c.sistema_id
OUTER APPLY (SELECT TOP 1 p.cop_unidad FROM mantenimiento.PreciosRepuesto p
             WHERE p.repuesto_id = ir.repuesto_id AND p.desde <= CAST(im.fecha_inicio AS DATE) AND (p.hasta IS NULL OR p.hasta >= CAST(im.fecha_inicio AS DATE))
             ORDER BY p.desde DESC) pr
WHERE im.fecha_inicio >= @desde AND im.fecha_inicio < @hasta AND (@linea IS NULL OR ln.numero = @linea)
GROUP BY ln.numero`;

const SQL_PRECIO_HORA = `
SELECT TOP 1 cu.valor_cop FROM energia.CostosUnitarios cu JOIN sistema.Catalogos v ON v.catalogo_id = cu.concepto_catalogo_id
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

/** kWh y horas de cada equipo del período, separados en CEROS y otros (tramos) */
export async function leerEnergia(desde: Date, hasta: Date, linea: number | null): Promise<{ ceros: FilaEnergiaCero[]; otros: FilaEnergiaOtro[] }> {
  const filas = await consulta<FilaEnergiaCero & { es_cero: boolean }>(SQL_ENERGIA, { desde, hasta, linea });
  return { ceros: filas.filter((f) => f.es_cero), otros: filas.filter((f) => !f.es_cero) };
}
export interface FilaEnergiaLote { lote_id: number; kwh: number | null }
export const leerEnergiaLotes = (desde: Date, hasta: Date, ahora: Date) => consulta<FilaEnergiaLote>(SQL_ENERGIA_LOTES, { desde, hasta, ahora });
export async function leerUltimoInstante(): Promise<Date | null> {
  return (await consulta<{ instante: Date | null }>(SQL_ULTIMO_INSTANTE))[0]?.instante ?? null;
}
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
