import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Contrato de series (boceto C3): solo SELECT, parametrizado. Las lecturas de inversor (red.LecturasInversor5Min) ya traen
 * equipo_num (el CERO atribuido por sonda en ese instante), asi que se filtra por (equipo_num, instante).
 * El «punto» (antes «toma») es el inversor v2 (inversor_num). El RSSI es de la caja (su ESP32): red.LecturasNodo5Min por
 * (instante, caja_num) acotado con recibido_en.
 */

export interface FilaCero {
  equipo_num: number;
  codigo: string;
  nombre: string | null;
  ubicacion_codigo: string | null;
  ubicacion_nombre: string | null;
}
/** Un inversor (el «punto» viejo) donde esta montado el CERO */
export interface FilaToma {
  inversor_num: number;
  posicion_en_caja: number;
  caja_num: number;
  caja_codigo: string | null;
  caja_posicion: number | null;
  sistema_codigo: string | null;
  /** Sistemas.numero del sistema de la caja (el numero de linea) */
  sistema_numero: number | null;
  inversor_serie: string;
  funcion_motor_id: number | null;
  funcion_codigo: string | null;
  corriente_programada_ca: number | null;
  potencia_kw: number | null;
  modelo_inversor_id: number | null;
  /** Tramo de la conexion recortado al rango pedido */
  desde_efectivo?: Date;
  hasta_efectivo?: Date;
}
export interface FilaPunto { t: Date; v: number | null }
export interface FilaEvento { instante: Date; fin: Date | null; tipo: string; codigo_falla_id: number | null; grupo?: string | null }
export interface FilaIntervalo { inicio: Date; fin: Date | null }
export interface FilaMtto extends FilaIntervalo { reinicia_ciclo: boolean; corte: Date | null; subtipo: string | null }
export interface FilaSonda { alias: string | null; estado: string | null; funcion_codigo: string | null; desde: Date; hasta: Date | null }
export interface FilaLote { codigo: string; producto: string | null; inicio_real: Date | null; fin_real: Date | null }

/** Columnas permitidas (lista blanca: el nombre de columna se interpola, nunca viene del usuario) */
export const COLUMNAS_INVERSOR: Record<string, string> = {
  corr: 'corr_max_ca',
  frec: 'frec_max_chz',
  pot: 'pot_max_w',
  volt: 'volt_sal_prom_dv',
  temp: 'temp_motor_max_dc',
  sobre: 'sobrecarga_max_dpct',
};

const DT = sql.DateTime2(0);
const DT3 = sql.DateTime2(3);
async function consulta<T>(texto: string, params: Record<string, [sql.ISqlTypeFactoryWithNoParams | sql.ISqlType, unknown]> = {}) {
  try {
    const rq = new sql.Request();
    for (const [k, [tipo, valor]] of Object.entries(params)) rq.input(k, tipo, valor);
    return (await rq.query(texto)).recordset as unknown as T[];
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

export async function buscarCero(codigo: string) {
  const f = await consulta<FilaCero>(
    `SELECT TOP 1 e.equipo_num, e.codigo, e.nombre, lv.ubicacion_codigo, lv.ubicacion_nombre
     FROM planta.Equipos e
     JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
     LEFT JOIN planta.EquipoUbicacionVigente lv ON lv.equipo_num = e.equipo_num
     WHERE e.codigo = @codigo AND e.activo = 1`,
    { codigo: [sql.VarChar(20), codigo] },
  );
  return f[0] ?? null;
}

/**
 * Tramos de conexion del CERO a un inversor dentro de [desde, hasta) (fuente unica: red.conexiones_en_rango, decision 122).
 * Sin rango = lo vigente ahora. Un CERO doble da dos tramos simultaneos; uno que cambio de lugar, tramos sucesivos.
 * desde_efectivo/hasta_efectivo vienen recortados al rango.
 */
export async function tomasDelCero(equipoNum: number, desde?: Date, hasta?: Date) {
  const ahora = new Date();
  const d = desde ?? ahora;
  const h = hasta ?? ahora;
  return consulta<FilaToma>(
    `SELECT i.inversor_num, i.posicion_en_caja, cj.caja_num, cj.codigo AS caja_codigo, cj.posicion AS caja_posicion,
            sx.codigo AS sistema_codigo, sx.numero AS sistema_numero, i.serie AS inversor_serie,
            mo.funcion_motor_id, fm.codigo AS funcion_codigo,
            i.corriente_programada_ca, i.kw AS potencia_kw, i.modelo_inversor_id,
            c.desde_efectivo, c.hasta_efectivo
     FROM red.conexiones_en_rango(@d, @h, @e) c
     JOIN planta.Equipos eq ON eq.equipo_num = c.equipo_num
     JOIN red.Inversores i ON i.inversor_num = c.inversor_num
     JOIN red.Cajas cj ON cj.caja_num = i.caja_num
     LEFT JOIN planta.Sistemas sx ON sx.sistema_id = cj.sistema_id
     LEFT JOIN mantenimiento.Motores mo ON mo.motor_id = c.motor_id
     LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.funcion_motor_id = mo.funcion_motor_id AND fm.tipo_equipo_num = eq.tipo_equipo_num
     WHERE c.inversor_num IS NOT NULL
     ORDER BY c.desde_efectivo, i.posicion_en_caja, i.inversor_num`,
    { e: [sql.SmallInt, equipoNum], d: [DT3, d], h: [DT3, h] },
  );
}

/** Puntos de inversor agregados por cubeta de `pasoMin` minutos (solo con el motor en marcha) */
export async function puntosInversor(equipoNum: number, inversorNum: number, variable: string, desde: Date, hasta: Date, pasoMin: number) {
  const col = COLUMNAS_INVERSOR[variable];
  if (!col) throw new Error('variable no permitida');
  return consulta<FilaPunto>(
    `SELECT DATEADD(MINUTE, (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso) * @paso, '2000-01-01') AS t,
            MAX(${col}) AS v
     FROM red.LecturasInversor5Min
     WHERE equipo_num = @eq AND inversor_num = @inv AND instante >= @d AND instante < @h AND seg_marcha > 0 AND ${col} IS NOT NULL
     GROUP BY (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso)
     ORDER BY t`,
    { eq: [sql.SmallInt, equipoNum], inv: [sql.SmallInt, inversorNum], d: [DT, desde], h: [DT, hasta], paso: [sql.Int, pasoMin] },
  );
}

/** Ultima lectura de bateria de la caja (su ESP32) con instante <= hasta (solo el prototipo ESP32 la envia; sin lectura: null) */
export async function bateriaNodo(cajaNum: number, hasta: Date) {
  const f = await consulta<{ pct: number; instante: Date }>(
    `SELECT TOP 1 bateria_pct AS pct, instante
     FROM red.LecturasNodo5Min
     WHERE caja_num = @caja AND instante <= @h AND instante >= DATEADD(DAY, -35, @h)
       AND recibido_en >= DATEADD(DAY, -36, @h) AND recibido_en <= DATEADD(DAY, 1, @h) AND bateria_pct IS NOT NULL
     ORDER BY instante DESC`,
    { caja: [sql.SmallInt, cajaNum], h: [DT, hasta] },
  );
  return f[0] ?? null;
}

/** RSSI de la caja: minimo por cubeta (la peor señal) */
export async function puntosNodo(cajaNum: number, desde: Date, hasta: Date, pasoMin: number) {
  const holgura = 86_400_000;
  return consulta<FilaPunto>(
    `SELECT DATEADD(MINUTE, (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso) * @paso, '2000-01-01') AS t,
            MIN(rssi_min_dbm) AS v
     FROM red.LecturasNodo5Min
     WHERE caja_num = @caja AND recibido_en >= @rd AND recibido_en < @rh AND instante >= @d AND instante < @h AND rssi_min_dbm IS NOT NULL
     GROUP BY (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso)
     ORDER BY t`,
    {
      caja: [sql.SmallInt, cajaNum], d: [DT, desde], h: [DT, hasta], paso: [sql.Int, pasoMin],
      rd: [DT, new Date(desde.getTime())], rh: [DT, new Date(hasta.getTime() + holgura)],
    },
  );
}

const TIPOS_MARCA = `('FALLA','SOBRECARGA','ALARMA','REARME')`;
export function eventosDelCero(equipoNum: number, desde: Date, hasta: Date) {
  return consulta<FilaEvento>(
    `SELECT e.instante, e.fin, e.tipo, e.codigo_falla_id, f.grupo
     FROM bandeja.EventosInversor e LEFT JOIN red.CodigosFallaInversor f ON f.codigo_falla_id = e.codigo_falla_id
     WHERE e.equipo_num = @eq AND e.instante >= @d AND e.instante < @h AND e.tipo IN ${TIPOS_MARCA} ORDER BY e.instante`,
    { eq: [sql.SmallInt, equipoNum], d: [DT, desde], h: [DT, hasta] },
  );
}

/** Nominal/umbral configurados: red.Umbrales (por inversor, si no por modelo) y los ajustes JSON de red.Variables (antes ConfiguracionVariables) */
export async function umbralesDe(codigoVariable: string, inversorNum: number | null, modeloId: number | null) {
  const u = await consulta<{ umbral_min: number | null; umbral_max: number | null }>(
    `SELECT TOP 1 u.umbral_min, u.umbral_max
     FROM red.Umbrales u JOIN red.Variables v ON v.variable_num = u.variable_num
     WHERE v.codigo = @cod AND u.habilitado = 1 AND u.vigente_hasta IS NULL
       AND ((u.ambito = 'MODELO' AND u.modelo_inversor_id = @mod) OR (u.ambito <> 'MODELO' AND u.inversor_num = @inv))
     ORDER BY CASE WHEN u.ambito = 'MODELO' THEN 1 ELSE 0 END`,
    { cod: [sql.VarChar(50), codigoVariable], mod: [sql.SmallInt, modeloId], inv: [sql.SmallInt, inversorNum] },
  );
  const c = await consulta<{ nominal: string | null; umbral_min: string | null; umbral_max: string | null }>(
    `SELECT CASE WHEN ISJSON(v.ajustes) = 1 THEN JSON_VALUE(v.ajustes, '$.NOMINAL') END AS nominal,
            CASE WHEN ISJSON(v.ajustes) = 1 THEN JSON_VALUE(v.ajustes, '$.UMBRAL_MIN') END AS umbral_min,
            CASE WHEN ISJSON(v.ajustes) = 1 THEN JSON_VALUE(v.ajustes, '$.UMBRAL_MAX') END AS umbral_max
     FROM red.Variables v WHERE v.codigo = @cod`,
    { cod: [sql.VarChar(50), codigoVariable] },
  );
  const num = (x: string | null | undefined) => (x == null || x === '' || !Number.isFinite(Number(x)) ? null : Number(x));
  return { umbral: u[0] ?? null, nominalCfg: num(c[0]?.nominal), minCfg: num(c[0]?.umbral_min), maxCfg: num(c[0]?.umbral_max) };
}

export async function rssiDebil() {
  const f = await consulta<{ valor: string | number }>(
    `SELECT TOP 1 valor FROM sistema.Parametros WHERE clave = 'RSSI_DEBIL_DBM' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL ORDER BY vigente_desde DESC`);
  return f[0] ? Number(f[0].valor) : null;
}

/* ---------- dashboard/resumen ---------- */

export function sesionesDelCero(equipoNum: number, desde: Date, hasta: Date) {
  return consulta<FilaIntervalo>(
    `SELECT inicio, COALESCE(fin, ultima_lectura) AS fin FROM bandeja.SesionesMarcha
     WHERE equipo_num = @eq AND estado <> 'DESCARTADA' AND inicio < @h AND COALESCE(fin, ultima_lectura) > @d ORDER BY inicio`,
    { eq: [sql.SmallInt, equipoNum], d: [DT, desde], h: [DT, hasta] },
  );
}

/** Mantenimientos con el equipo fuera de servicio (retiro → regreso) y todos los cortes de ciclo hasta `hasta` */
export function mantenimientosDelCero(equipoNum: number, hasta: Date) {
  return consulta<FilaMtto>(
    `SELECT COALESCE(retirado_en, fecha_inicio) AS inicio, COALESCE(regreso_en, fecha_fin) AS fin,
            reinicia_ciclo, fecha_corte_ciclo AS corte, subtipo
     FROM mantenimiento.Intervenciones
     WHERE equipo_num = @e AND estado <> 'ANULADA' AND COALESCE(retirado_en, fecha_inicio) < @h ORDER BY 1`,
    { e: [sql.SmallInt, equipoNum], h: [DT, hasta] },
  );
}

export async function primerDato(equipoNum: number) {
  const f = await consulta<{ t: Date | null }>(
    `SELECT MIN(instante) AS t FROM red.LecturasInversor5Min WHERE equipo_num = @eq`, { eq: [sql.SmallInt, equipoNum] });
  return f[0]?.t ?? null;
}

export function sondasDelCero(equipoNum: number, hasta: Date) {
  return consulta<FilaSonda>(
    `SELECT s.alias, s.estado, fm.codigo AS funcion_codigo, a.desde, a.hasta
     FROM planta.AsignacionesEquipo a JOIN red.Sondas s ON s.sonda_id = a.sonda_id
     JOIN planta.Equipos eq ON eq.equipo_num = a.equipo_num
     LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id AND fm.tipo_equipo_num = eq.tipo_equipo_num
     WHERE a.equipo_num = @e AND a.sonda_id IS NOT NULL AND a.desde <= @h AND (a.hasta IS NULL OR a.hasta > @h) ORDER BY a.funcion_motor_id`,
    { e: [sql.SmallInt, equipoNum], h: [DT, hasta] },
  );
}

/** Lote de la linea (Sistemas.numero) del CERO que corria al final del periodo (el ultimo iniciado antes de `hasta`) */
export async function loteDe(linea: number, hasta: Date) {
  const f = await consulta<FilaLote>(
    `SELECT TOP 1 pl.codigo, pp.nombre AS producto, pl.inicio_real, pl.fin_real
     FROM produccion.Lotes pl
     JOIN planta.Sistemas sx ON sx.sistema_id = pl.sistema_id AND sx.tipo = 'transporte'
     LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
     WHERE sx.numero = @l AND pl.estado IN ('EN_PROCESO','TERMINADO') AND pl.inicio_real < @h
       AND (pl.fin_real IS NULL OR pl.fin_real >= @h)
     ORDER BY pl.inicio_real DESC`,
    { l: [sql.TinyInt, linea], h: [DT, hasta] },
  );
  return f[0] ?? null;
}
