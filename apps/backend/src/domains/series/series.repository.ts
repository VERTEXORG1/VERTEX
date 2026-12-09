import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Contrato de series (boceto C3): solo SELECT, parametrizado. Las lecturas de inversor ya traen
 * equipo_num (el CERO vigente de la toma en ese instante, resuelto al minar/capturar con
 * TomaInversorHistorial), asi que se filtra por IX_LectInv5_equipo (equipo_num, instante).
 * El RSSI es del nodo: LecturasNodo5min por (instante, nodo_num) acotado con recibido_en.
 */

export interface FilaCero {
  equipo_id: string;
  equipo_num: number;
  codigo: string;
  nombre: string | null;
  lugar_codigo: string | null;
  lugar_nombre: string | null;
}
export interface FilaToma {
  toma_num: number;
  toma_numero: number;
  caja_codigo: string | null;
  caja_posicion: number | null;
  linea_codigo: string | null;
  inversor_num: number;
  inversor_serie: string;
  nodo_num: number | null;
  funcion_motor_id: number | null;
  funcion_codigo: string | null;
  corriente_programada_ca: number | null;
  potencia_kw: number | null;
  modelo_inversor_id: number | null;
}
export interface FilaPunto { t: Date; v: number | null }
export interface FilaEvento { instante: Date; fin: Date | null; tipo: string; codigo_falla_id: number | null }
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
    `SELECT TOP 1 e.equipo_id, e.equipo_num, e.codigo, e.nombre, lv.lugar_codigo, lv.lugar_nombre
     FROM dbo.Equipos e
     JOIN dbo.TiposEquipo te ON te.tipo_equipo_id = e.tipo_equipo_id AND te.codigo = 'CERO'
     LEFT JOIN dbo.vw_EquipoLugarVigente lv ON lv.equipo_id = e.equipo_id
     WHERE e.codigo = @codigo AND e.activo = 1`,
    { codigo: [sql.VarChar(20), codigo] },
  );
  return f[0] ?? null;
}

export async function tomasDelCero(equipoId: string) {
  return consulta<FilaToma>(
    `SELECT v.toma_num, v.toma_numero, v.caja_codigo, v.caja_posicion, v.linea_codigo, v.inversor_num, v.inversor_serie,
            v.nodo_num, v.funcion_motor_id, fm.codigo AS funcion_codigo,
            i.corriente_motor_programada_ca AS corriente_programada_ca, i.potencia_kw, i.modelo_inversor_id
     FROM dbo.vw_NodoEquiposVigente v
     JOIN dbo.Inversores i ON i.inversor_num = v.inversor_num
     LEFT JOIN dbo.FuncionesMotor fm ON fm.funcion_motor_id = v.funcion_motor_id
     WHERE v.equipo_id = @e
     ORDER BY v.toma_numero`,
    { e: [sql.UniqueIdentifier, equipoId] },
  );
}

/** Puntos de inversor agregados por cubeta de `pasoMin` minutos (solo con el motor en marcha) */
export async function puntosInversor(equipoNum: number, tomaNum: number, variable: string, desde: Date, hasta: Date, pasoMin: number) {
  const col = COLUMNAS_INVERSOR[variable];
  if (!col) throw new Error('variable no permitida');
  return consulta<FilaPunto>(
    `SELECT DATEADD(MINUTE, (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso) * @paso, '2000-01-01') AS t,
            MAX(${col}) AS v
     FROM dbo.LecturasInversor5min
     WHERE equipo_num = @eq AND toma_num = @toma AND instante >= @d AND instante < @h AND seg_marcha > 0 AND ${col} IS NOT NULL
     GROUP BY (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso)
     ORDER BY t`,
    { eq: [sql.SmallInt, equipoNum], toma: [sql.SmallInt, tomaNum], d: [DT, desde], h: [DT, hasta], paso: [sql.Int, pasoMin] },
  );
}

/** Ultima lectura de bateria del nodo con instante <= hasta (solo el prototipo ESP32 la envia; sin lectura: null) */
export async function bateriaNodo(nodoNum: number, hasta: Date) {
  const f = await consulta<{ pct: number; instante: Date }>(
    `SELECT TOP 1 bateria_pct AS pct, instante
     FROM dbo.LecturasNodo5min
     WHERE nodo_num = @nodo AND instante <= @h AND instante >= DATEADD(DAY, -35, @h)
       AND recibido_en >= DATEADD(DAY, -36, @h) AND recibido_en <= DATEADD(DAY, 1, @h) AND bateria_pct IS NOT NULL
     ORDER BY instante DESC`,
    { nodo: [sql.SmallInt, nodoNum], h: [DT, hasta] },
  );
  return f[0] ?? null;
}

/** RSSI del nodo: minimo por cubeta (la peor señal) */
export async function puntosNodo(nodoNum: number, desde: Date, hasta: Date, pasoMin: number) {
  const holgura = 86_400_000;
  return consulta<FilaPunto>(
    `SELECT DATEADD(MINUTE, (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso) * @paso, '2000-01-01') AS t,
            MIN(rssi_min_dbm) AS v
     FROM dbo.LecturasNodo5min
     WHERE nodo_num = @nodo AND recibido_en >= @rd AND recibido_en < @rh AND instante >= @d AND instante < @h AND rssi_min_dbm IS NOT NULL
     GROUP BY (DATEDIFF(MINUTE, '2000-01-01', instante) / @paso)
     ORDER BY t`,
    {
      nodo: [sql.SmallInt, nodoNum], d: [DT, desde], h: [DT, hasta], paso: [sql.Int, pasoMin],
      rd: [DT, new Date(desde.getTime())], rh: [DT, new Date(hasta.getTime() + holgura)],
    },
  );
}

const TIPOS_MARCA = `('FALLA','SOBRECARGA','ALARMA','REARME')`;
export function eventosDelCero(equipoNum: number, desde: Date, hasta: Date) {
  return consulta<FilaEvento>(
    `SELECT instante, fin, tipo, codigo_falla_id FROM dbo.EventosInversor
     WHERE equipo_num = @eq AND instante >= @d AND instante < @h AND tipo IN ${TIPOS_MARCA} ORDER BY instante`,
    { eq: [sql.SmallInt, equipoNum], d: [DT, desde], h: [DT, hasta] },
  );
}

/** Nominal/umbral configurados: UmbralesInversor (por inversor, si no por modelo) y ConfiguracionVariables */
export async function umbralesDe(codigoVariable: string, inversorId: number | null, modeloId: number | null) {
  const u = await consulta<{ umbral_min: number | null; umbral_max: number | null }>(
    `SELECT TOP 1 u.umbral_min, u.umbral_max
     FROM dbo.UmbralesInversor u JOIN dbo.Variables v ON v.variable_id = u.variable_id
     WHERE v.codigo = @cod AND u.habilitado = 1 AND u.vigente_hasta IS NULL
       AND ((u.ambito = 'MODELO' AND u.modelo_inversor_id = @mod) OR (u.ambito <> 'MODELO' AND u.inversor_id IN
            (SELECT inversor_id FROM dbo.Inversores WHERE inversor_num = @inv)))
     ORDER BY CASE WHEN u.ambito = 'MODELO' THEN 1 ELSE 0 END`,
    { cod: [sql.VarChar(50), codigoVariable], mod: [sql.SmallInt, modeloId], inv: [sql.SmallInt, inversorId] },
  );
  const c = await consulta<{ clave: string; valor: string | number }>(
    `SELECT c.clave, c.valor FROM dbo.ConfiguracionVariables c JOIN dbo.Variables v ON v.variable_id = c.variable_id
     WHERE v.codigo = @cod AND c.clave IN ('NOMINAL','UMBRAL_MIN','UMBRAL_MAX')`,
    { cod: [sql.VarChar(50), codigoVariable] },
  );
  const cfg = Object.fromEntries(c.map((x) => [x.clave, Number(x.valor)]));
  return { umbral: u[0] ?? null, nominalCfg: cfg.NOMINAL ?? null, minCfg: cfg.UMBRAL_MIN ?? null, maxCfg: cfg.UMBRAL_MAX ?? null };
}

export async function rssiDebil() {
  const f = await consulta<{ valor: string | number }>(`SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'RSSI_DEBIL_DBM'`);
  return f[0] ? Number(f[0].valor) : null;
}

/* ---------- dashboard/resumen ---------- */

export function sesionesDelCero(equipoNum: number, desde: Date, hasta: Date) {
  return consulta<FilaIntervalo>(
    `SELECT inicio, COALESCE(fin, ultima_lectura) AS fin FROM dbo.SesionesMarcha
     WHERE equipo_num = @eq AND estado <> 'DESCARTADA' AND inicio < @h AND COALESCE(fin, ultima_lectura) > @d ORDER BY inicio`,
    { eq: [sql.SmallInt, equipoNum], d: [DT, desde], h: [DT, hasta] },
  );
}

/** Mantenimientos con el equipo fuera de servicio (retiro → regreso) y todos los cortes de ciclo hasta `hasta` */
export function mantenimientosDelCero(equipoId: string, hasta: Date) {
  return consulta<FilaMtto>(
    `SELECT COALESCE(retirado_en, fecha_inicio) AS inicio, COALESCE(regreso_en, fecha_fin) AS fin,
            reinicia_ciclo, fecha_corte_ciclo AS corte, subtipo
     FROM dbo.IntervencionesMantenimiento
     WHERE equipo_id = @e AND estado <> 'ANULADA' AND COALESCE(retirado_en, fecha_inicio) < @h ORDER BY 1`,
    { e: [sql.UniqueIdentifier, equipoId], h: [DT, hasta] },
  );
}

export async function primerDato(equipoNum: number) {
  const f = await consulta<{ t: Date | null }>(
    `SELECT MIN(instante) AS t FROM dbo.LecturasInversor5min WHERE equipo_num = @eq`, { eq: [sql.SmallInt, equipoNum] });
  return f[0]?.t ?? null;
}

export function sondasDelCero(equipoId: string, hasta: Date) {
  return consulta<FilaSonda>(
    `SELECT s.alias, s.estado, fm.codigo AS funcion_codigo, a.desde, a.hasta
     FROM dbo.AsignacionSondaCero a JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id
     LEFT JOIN dbo.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id
     WHERE a.equipo_id = @e AND a.desde <= @h AND (a.hasta IS NULL OR a.hasta > @h) ORDER BY a.funcion_motor_id`,
    { e: [sql.UniqueIdentifier, equipoId], h: [DT, hasta] },
  );
}

/** Lote de la linea del CERO que corria al final del periodo (el ultimo iniciado antes de `hasta`) */
export async function loteDe(linea: number, hasta: Date) {
  const f = await consulta<FilaLote>(
    `SELECT TOP 1 pl.codigo, pp.nombre AS producto, pl.inicio_real, pl.fin_real
     FROM dbo.ProduccionLotes pl LEFT JOIN dbo.ProduccionProductos pp ON pp.producto_id = pl.producto_id
     WHERE pl.linea = @l AND pl.estado IN ('EN_PROCESO','TERMINADO') AND pl.inicio_real < @h
       AND (pl.fin_real IS NULL OR pl.fin_real >= @h)
     ORDER BY pl.inicio_real DESC`,
    { l: [sql.TinyInt, linea], h: [DT, hasta] },
  );
  return f[0] ?? null;
}
