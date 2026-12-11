import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Mantenimiento: solo SELECT, todo parametrizado.
 * - CEROS = Equipos con codigo 'CERO-%'. Ciclo calculado al corte (no usa vw_CicloEquipo, que fija el inicio en «ahora»).
 * - Horas: LecturasInversor5min.seg_marcha atribuidas por sonda (equipo_num); llegada = instante + atraso_min.
 *   Se filtra por `instante` con un colchon hacia atras (MARGEN_ATRASO_MIN) y luego se afina por llegada.
 * - Ubicacion al corte: UbicacionesActivo (lugar) y dbo.fn_vx_conexion_en(@corte) (linea/caja).
 */

export const MARGEN_ATRASO_MIN = 1440;

export interface FilaCiclo {
  equipo_num: number;
  codigo: string;
  prev_ultimo: Date | null;
  n_reinicios: number;
  primera: Date | null;
  /** Ultima llegada antes del corte: los «ultimos 7 dias con datos» terminan ahi. */
  ultima: Date | null;
  plan_cada_dias: number | null;
  plan_cada_horas: number | null;
  plan_desde: Date | null;
  seg_ciclo: number | null;
  seg_7d: number | null;
  n_7d: number | null;
}
export interface FilaUbicacion {
  equipo_num: number;
  codigo: string;
  lugar_nombre: string | null;
  lugar_linea: number | null;
  conn_linea_codigo: string | null;
  caja_codigo: string | null;
  rol: string | null;
}
export interface FilaOrden {
  intervencion_id: string;
  numero_sap: string | null;
  cero: string | null;
  tipo: string | null;
  estado: string | null;
  lugar: string | null;
  trabajo_min: number | null;
  fecha_inicio: Date | null;
  fecha_fin: Date | null;
  retirado_en: Date | null;
  llegada_lugar_en: Date | null;
  regreso_en: Date | null;
  espera_repuesto_min: number | null;
  prioridad: string | null;
}
export interface FilaRepuestoBd {
  codigo: string;
  nombre: string;
  tipo_componente: string | null;
  usados: number | null;
  sin_existencia: number | null;
  intervenciones_mes: number;
}
export interface FilaPersonalBd {
  codigo: string;
  rol: string | null;
  especialidad: string | null;
}
export interface FilaHorasMes {
  equipo_num: number;
  codigo: string;
  seg: number;
}
export interface FilaFallaMes {
  equipo_num: number | null;
  fallas: number;
}
export interface FilaMttr {
  equipo_num: number | null;
  horas: number;
}
export interface FilaPreventivo {
  equipo_num: number | null;
  fecha_fin: Date;
  fecha_programada: Date | null;
  fecha_ultima_sap: Date | null;
  prev_fin: Date | null;
  cada_dias: number | null;
  plan_desde: Date | null;
}

const SQL_CICLOS = `
WITH eq AS (
  SELECT e.equipo_id, e.equipo_num, e.codigo, e.perfil_id
  FROM dbo.Equipos e
  WHERE e.codigo LIKE 'CERO-%' AND e.equipo_num IS NOT NULL
), base AS (
  SELECT eq.equipo_num, eq.codigo,
         pv.ultimo AS prev_ultimo, ISNULL(pv.n, 0) AS n_reinicios,
         pr.primera, pr.ultima,
         pl.cada_dias AS plan_cada_dias, pl.cada_horas AS plan_cada_horas,
         CAST(pl.vigente_desde AS DATETIME2(3)) AS plan_desde
  FROM eq
  OUTER APPLY (SELECT MAX(COALESCE(i.fecha_corte_ciclo, i.fecha_fin)) AS ultimo, COUNT(*) AS n
               FROM dbo.IntervencionesMantenimiento i
               WHERE i.equipo_id = eq.equipo_id AND i.tipo_mantenimiento = 'PREVENTIVO' AND i.reinicia_ciclo = 1
                 AND COALESCE(i.fecha_corte_ciclo, i.fecha_fin) < @corte) pv
  OUTER APPLY (SELECT MIN(l.instante) AS primera,
                      MAX(CASE WHEN DATEADD(MINUTE, l.atraso_min, l.instante) < @corte THEN DATEADD(MINUTE, l.atraso_min, l.instante) END) AS ultima
               FROM dbo.LecturasInversor5min l
               WHERE l.equipo_num = eq.equipo_num AND l.instante < @corte) pr
  OUTER APPLY (SELECT TOP 1 p.cada_dias, p.cada_horas, p.vigente_desde FROM dbo.PlanesMantenimiento p
               WHERE (p.equipo_id = eq.equipo_id OR (p.equipo_id IS NULL AND p.perfil_id = eq.perfil_id))
                 AND p.vigente_desde <= CAST(@corte AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(@corte AS DATE))
               ORDER BY CASE WHEN p.equipo_id IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pl
), ini AS (
  SELECT b.*, COALESCE(b.prev_ultimo,
                       CASE WHEN b.primera IS NOT NULL AND b.plan_desde IS NOT NULL THEN CASE WHEN b.primera > b.plan_desde THEN b.primera ELSE b.plan_desde END
                            WHEN b.primera IS NOT NULL THEN b.primera
                            ELSE b.plan_desde END) AS ciclo_inicio
  FROM base b
)
SELECT i.equipo_num, i.codigo, i.prev_ultimo, i.n_reinicios, i.primera, i.ultima, i.plan_cada_dias, i.plan_cada_horas, i.plan_desde,
       h.seg_ciclo, h.seg_7d, h.n_7d
FROM ini i
OUTER APPLY (
  SELECT SUM(CASE WHEN q.ci IS NOT NULL AND q.llegada >= q.ci AND q.llegada < @corte THEN q.seg END) AS seg_ciclo,
         SUM(CASE WHEN q.llegada > DATEADD(DAY, -7, q.ult) AND q.llegada <= q.ult THEN q.seg END) AS seg_7d,
         SUM(CASE WHEN q.llegada > DATEADD(DAY, -7, q.ult) AND q.llegada <= q.ult THEN 1 ELSE 0 END) AS n_7d
  FROM (
    -- Un CERO cuenta una vez por instante: si dos inversores lo reportan a la vez, se toma el MAX de seg_marcha.
    SELECT MAX(CAST(l.seg_marcha AS BIGINT)) AS seg, DATEADD(MINUTE, MIN(l.atraso_min), l.instante) AS llegada, i.ciclo_inicio AS ci, i.ultima AS ult
    FROM dbo.LecturasInversor5min l
    WHERE l.equipo_num = i.equipo_num AND l.instante <= @corte
      AND l.instante >= DATEADD(MINUTE, -${MARGEN_ATRASO_MIN},
          CASE WHEN i.ciclo_inicio IS NOT NULL AND i.ciclo_inicio < DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) THEN i.ciclo_inicio ELSE DATEADD(DAY, -7, ISNULL(i.ultima, @corte)) END)
    GROUP BY l.instante
  ) q
) h
ORDER BY i.codigo`;

const SQL_UBICACIONES = `
SELECT e.equipo_num, e.codigo, lg.nombre AS lugar_nombre, ln.numero AS lugar_linea, c.linea_codigo AS conn_linea_codigo,
       c.caja_codigo, rl.rol
FROM dbo.Equipos e
OUTER APPLY (SELECT TOP 1 u.lugar_id FROM dbo.UbicacionesActivo u
             WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CAST(e.equipo_id AS VARCHAR(36))
               AND u.desde <= @corte AND (u.hasta IS NULL OR u.hasta > @corte)
             ORDER BY u.desde DESC) u
LEFT JOIN dbo.Lugares lg ON lg.lugar_id = u.lugar_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = lg.linea_id
LEFT JOIN dbo.fn_vx_conexion_en(@corte) c ON c.equipo_num = e.equipo_num AND c.es_cero = 1
OUTER APPLY (SELECT TOP 1 r.rol FROM dbo.EquipoRolHistorial r
             WHERE r.equipo_id = e.equipo_id AND r.desde <= @corte AND (r.hasta IS NULL OR r.hasta > @corte)
             ORDER BY r.desde DESC) rl
WHERE e.codigo LIKE 'CERO-%' AND e.equipo_num IS NOT NULL`;

const SQL_MES_CERRADO = `
SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales c WHERE c.mes = @mes AND c.archivado_en IS NOT NULL)
              OR EXISTS (SELECT 1 FROM dbo.ResumenMensualEquipo r WHERE r.mes = @mes)
            THEN 1 ELSE 0 END AS cerrado`;

const SQL_ORDENES = `
SELECT TOP (500) CAST(i.intervencion_id AS VARCHAR(36)) AS intervencion_id, i.numero_sap, e.codigo AS cero,
       i.tipo_mantenimiento AS tipo, i.estado, lg.nombre AS lugar, i.trabajo_min,
       i.fecha_inicio, i.fecha_fin, i.retirado_en, i.llegada_lugar_en, i.regreso_en, i.espera_repuesto_min, i.prioridad
FROM dbo.IntervencionesMantenimiento i
LEFT JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
LEFT JOIN dbo.Lugares lg ON lg.lugar_id = i.lugar_zona_id
WHERE ISNULL(i.estado, '') <> 'CERRADA'
   OR (COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @hasta
       AND (COALESCE(i.fecha_fin, i.regreso_en) IS NULL OR COALESCE(i.fecha_fin, i.regreso_en) >= @desde))
ORDER BY COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) DESC`;

const SQL_REPUESTOS = `
SELECT r.codigo, r.nombre, tc.nombre AS tipo_componente, u.usados, u.sin_existencia, m.n AS intervenciones_mes
FROM dbo.Repuestos r
LEFT JOIN dbo.TiposComponente tc ON tc.tipo_componente_id = r.tipo_componente_id
LEFT JOIN (SELECT ir.repuesto_id, SUM(ir.cantidad) AS usados, SUM(CASE WHEN ir.sin_existencia = 1 THEN 1 ELSE 0 END) AS sin_existencia
           FROM dbo.IntervencionRepuestos ir
           JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = ir.intervencion_id
           WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta
           GROUP BY ir.repuesto_id) u ON u.repuesto_id = r.repuesto_id
CROSS JOIN (SELECT COUNT(*) AS n FROM dbo.IntervencionesMantenimiento i
            WHERE COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) >= @mes_desde AND COALESCE(i.fecha_inicio, i.retirado_en, i.creado_en) < @mes_hasta) m
WHERE r.activo = 1
ORDER BY r.codigo`;

const SQL_PERSONAL = `
SELECT p.codigo, rv.nombre AS rol, ev.nombre AS especialidad
FROM dbo.Personal p
LEFT JOIN dbo.CatalogosValores rv ON rv.valor_id = p.rol_valor_id AND rv.catalogo = 'ROL_PERSONAL'
LEFT JOIN dbo.CatalogosValores ev ON ev.valor_id = p.especialidad_valor_id AND ev.catalogo = 'ESPECIALIDAD'
WHERE p.activo = 1
ORDER BY p.codigo`;

const SQL_HORAS_MES = `
SELECT t.equipo_num, t.codigo, SUM(t.seg) AS seg
FROM (
  -- Una vez por instante: si dos inversores reportan el mismo CERO a la vez, MAX(seg_marcha).
  SELECT e.equipo_num, e.codigo, l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg
  FROM dbo.LecturasInversor5min l
  JOIN dbo.Equipos e ON e.equipo_num = l.equipo_num AND e.codigo LIKE 'CERO-%'
  CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
  WHERE l.instante >= DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde) AND l.instante < @mes_hasta
    AND x.llegada >= @mes_desde AND x.llegada < @mes_hasta
  GROUP BY e.equipo_num, e.codigo, l.instante
) t
GROUP BY t.equipo_num, t.codigo`;

/** Ultima llegada de la PLANTA (todos los equipos) dentro del mes [mes_desde, mes_hasta). */
const SQL_ULTIMA_LLEGADA = `
SELECT MAX(x.llegada) AS ultima
FROM dbo.LecturasInversor5min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.instante >= DATEADD(MINUTE, -${MARGEN_ATRASO_MIN}, @mes_desde) AND l.instante < @mes_hasta
  AND x.llegada >= @mes_desde AND x.llegada < @mes_hasta`;

const SQL_HORAS_RESUMEN = `
SELECT e.equipo_num, e.codigo, SUM(CAST(r.seg_marcha AS BIGINT)) AS seg
FROM dbo.ResumenMensualEquipo r
JOIN dbo.Equipos e ON e.equipo_num = r.equipo_num AND e.codigo LIKE 'CERO-%'
WHERE r.mes = @mes
GROUP BY e.equipo_num, e.codigo`;

const SQL_FALLAS = `
SELECT e.equipo_num, COUNT(*) AS fallas
FROM dbo.Paros p
JOIN dbo.CausasParo c ON c.causa_id = p.causa_id AND c.es_falla = 1
LEFT JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
WHERE p.estado = 'CONFIRMADO' AND p.inicio >= @mes_desde AND p.inicio < @mes_hasta
GROUP BY e.equipo_num`;

const SQL_MTTR = `
SELECT e.equipo_num, DATEDIFF(MINUTE, i.retirado_en, i.regreso_en) / 60.0 AS horas
FROM dbo.IntervencionesMantenimiento i
LEFT JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
WHERE i.tipo_mantenimiento = 'CORRECTIVO' AND i.estado = 'CERRADA' AND i.retirado_en IS NOT NULL AND i.regreso_en IS NOT NULL
  AND i.regreso_en >= @mes_desde AND i.regreso_en < @mes_hasta`;

const SQL_PREVENTIVOS = `
SELECT e.equipo_num, i.fecha_fin, i.fecha_programada, i.fecha_ultima_sap, pv.prev_fin, pl.cada_dias,
       CAST(pl.vigente_desde AS DATETIME2(3)) AS plan_desde
FROM dbo.IntervencionesMantenimiento i
LEFT JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id
OUTER APPLY (SELECT MAX(COALESCE(j.fecha_corte_ciclo, j.fecha_fin)) AS prev_fin FROM dbo.IntervencionesMantenimiento j
             WHERE j.equipo_id = i.equipo_id AND j.tipo_mantenimiento = 'PREVENTIVO' AND j.reinicia_ciclo = 1
               AND j.intervencion_id <> i.intervencion_id AND COALESCE(j.fecha_corte_ciclo, j.fecha_fin) < i.fecha_fin) pv
OUTER APPLY (SELECT TOP 1 p.cada_dias, p.vigente_desde FROM dbo.PlanesMantenimiento p
             WHERE (p.equipo_id = i.equipo_id OR (p.equipo_id IS NULL AND p.perfil_id = e.perfil_id))
               AND p.vigente_desde <= CAST(i.fecha_fin AS DATE) AND (p.vigente_hasta IS NULL OR p.vigente_hasta >= CAST(i.fecha_fin AS DATE))
             ORDER BY CASE WHEN p.equipo_id IS NOT NULL THEN 0 ELSE 1 END, p.vigente_desde DESC) pl
WHERE i.tipo_mantenimiento = 'PREVENTIVO' AND i.reinicia_ciclo = 1 AND i.estado = 'CERRADA' AND i.fecha_fin IS NOT NULL
  AND i.fecha_fin >= @mes_desde AND i.fecha_fin < @mes_hasta`;

const SQL_TOLERANCIA = `
SELECT TOP 1 valor FROM dbo.ParametrosHistorial
WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS' AND vigente_desde <= @hasta AND (vigente_hasta IS NULL OR vigente_hasta > @hasta)
ORDER BY vigente_desde DESC`;

async function consulta<T>(texto: string, entradas: Record<string, Date | string>): Promise<T[]> {
  try {
    const rq = new sql.Request();
    for (const [k, v] of Object.entries(entradas)) {
      if (k === 'mes') rq.input(k, sql.Date, new Date(`${v}T00:00:00Z`));
      else if (v instanceof Date) rq.input(k, sql.DateTime2(3), v);
      else rq.input(k, sql.NVarChar(50), v);
    }
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function leerUltimaLlegada(mesDesde: Date, mesHasta: Date): Promise<Date | null> {
  const f = await consulta<{ ultima: Date | null }>(SQL_ULTIMA_LLEGADA, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f[0]?.ultima ?? null;
}
export const leerCiclos = (corte: Date) => consulta<FilaCiclo>(SQL_CICLOS, { corte });
export const leerUbicaciones = (corte: Date) => consulta<FilaUbicacion>(SQL_UBICACIONES, { corte });
/** mes = 'AAAA-MM-01' */
export async function mesCerrado(mes: string): Promise<boolean> {
  const f = await consulta<{ cerrado: number }>(SQL_MES_CERRADO, { mes });
  return Boolean(f[0]?.cerrado);
}
export const leerOrdenes = (desde: Date, hasta: Date) => consulta<FilaOrden>(SQL_ORDENES, { desde, hasta });
export const leerRepuestos = (mesDesde: Date, mesHasta: Date) => consulta<FilaRepuestoBd>(SQL_REPUESTOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPersonal = () => consulta<FilaPersonalBd>(SQL_PERSONAL, {});
/** Horas de marcha del mes por CERO: de las lecturas; si ya no estan (mes archivado), del resumen mensual. */
export async function leerHorasMes(mesDesde: Date, mesHasta: Date, mes: string): Promise<FilaHorasMes[]> {
  const f = await consulta<FilaHorasMes>(SQL_HORAS_MES, { mes_desde: mesDesde, mes_hasta: mesHasta });
  return f.length ? f : consulta<FilaHorasMes>(SQL_HORAS_RESUMEN, { mes });
}
export const leerFallasMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaFallaMes>(SQL_FALLAS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerMttrMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaMttr>(SQL_MTTR, { mes_desde: mesDesde, mes_hasta: mesHasta });
export const leerPreventivosMes = (mesDesde: Date, mesHasta: Date) => consulta<FilaPreventivo>(SQL_PREVENTIVOS, { mes_desde: mesDesde, mes_hasta: mesHasta });
export async function leerToleranciaDias(hasta: Date): Promise<number | null> {
  const f = await consulta<{ valor: string }>(SQL_TOLERANCIA, { hasta });
  const n = Number(f[0]?.valor);
  return f.length && Number.isFinite(n) ? n : null;
}
