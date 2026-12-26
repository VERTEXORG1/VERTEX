import sql from 'mssql';
import { errorDeBase } from './equipos.service';

/*
 * Ficha de un CERO: solo SELECT, todo parametrizado (esquema v2: llaves numericas).
 * - Vigencias: desde <= @hasta y (hasta IS NULL OR hasta > @hasta); fin NULL = vigente. Se mira al cierre del periodo.
 * - Lecturas: red.LecturasInversor5Min (PK instante, inversor_num). Filtro sargable por `instante` con colchon hacia atras
 *   (MARGEN_ATRASO_MIN) y equipo_num (regla de sonda); luego se afina por llegada = instante + atraso_min.
 * - Inversor/caja/sistema vigentes: red.conexiones_en_rango(@hasta, @hasta, equipo).
 * - Unidades del esquema V020: frec *_chz = centi-Hz, corr *_ca = centi-A, temp_motor *_dc = deci-°C,
 *   pot *_w = W, energia_wh = Wh (el servicio convierte).
 */

export const MARGEN_ATRASO_MIN = 1440;
const MAX_EQUIPO_NUM = 32767; // SMALLINT

export interface FilaCeroFicha {
  equipo_num: number;
  codigo: string;
  tiene_postdata: boolean | number | null;
}
export interface FilaMotor {
  motor_id: number;
  funcion_motor_id: number;
  funcion: string;
  codigo: string;
  modelo: string | null;
  marca: string | null;
  fabricante: string | null;
  potencia_kw: number | null;
  corriente_nominal_a: number | null;
  voltaje_nominal_v: number | null;
  frecuencia_nominal_hz: number | null;
  rpm_nominal: number | null;
  placa_verificada: boolean | number | null;
  desde: Date;
}
export interface FilaSonda {
  funcion_motor_id: number | null;
  rom: string;
  alias: string | null;
  desde: Date;
}
export interface FilaToma {
  motor_id: number | null;
  funcion_motor_id: number | null;
  caja_codigo: string | null;
  sistema_codigo: string | null;
  inversor_num: number | null;
  /** Posicion del inversor en su caja (el «punto» de la pantalla) */
  toma: number | null;
  inversor_modelo: string | null;
  inversor_serie: string | null;
  desde: Date;
}
export interface FilaBaliza {
  mac: string;
  pila_pct: number | null;
  ultima_senal: Date | null;
  desde: Date;
}
export interface FilaLugar {
  lugar: string;
  desde: Date;
  hasta: Date | null;
}
export interface FilaSondaHist {
  funcion: string | null;
  rom: string;
  desde: Date;
  hasta: Date | null;
}
export interface FilaTomaHist {
  caja_codigo: string;
  inversor_num: number;
  toma: number;
  desde: Date;
  hasta: Date | null;
}
export interface FilaSenales {
  ventanas: number | null;
  frec_hz: number | null;
  corr_a: number | null;
  pot_kw: number | null;
  temp_c: number | null;
  bus_v: number | null;
  energia_wh: number | null;
  seg_marcha: number | null;
  ultima_llegada: Date | null;
}
export interface FilaUltima {
  inversor_num: number;
  instante: Date;
  seg_marcha: number | null;
  frec_hz: number | null;
  corr_a: number | null;
  pot_kw: number | null;
  temp_c: number | null;
}
export interface FilaSerie {
  t: Date;
  frec_hz: number | null;
  corr_a: number | null;
  pot_kw: number | null;
  temp_c: number | null;
  seg_marcha: number | null;
}
export interface FilaSerieMotor extends FilaSerie {
  inversor_num: number;
}
export interface FilaMantenimiento {
  cada_horas: number | null;
  cada_dias: number | null;
}
export interface FilaOrden {
  codigo: string;
  fecha: Date;
  tipo: string | null;
}
export interface FilaComponente {
  tipo: string;
  serie: string | null;
  desde: Date;
}
export interface DatosFicha {
  rol: string | null;
  motores: FilaMotor[];
  sondas: FilaSonda[];
  tomas: FilaToma[];
  baliza: FilaBaliza | null;
  lugarVigente: { lugar: string | null; desde: Date | null } | null;
  lugarHistorial: FilaLugar[];
  tomaHistorial: FilaTomaHist[];
  sondaHistorial?: FilaSondaHist[];
  senales: FilaSenales | null;
  ultimas?: FilaUltima[];
  serie: FilaSerie[];
  /** Una serie por motor (inversor), mismos cubos que `serie` */
  serieMotor?: FilaSerieMotor[];
  mantenimiento: FilaMantenimiento | null;
  /** Ultimo instante <= hasta con seg_marcha > 0 de cualquier inversor del CERO, sin limite inferior */
  ultimaMarcha?: Date | null;
  ultimaOrden: FilaOrden | null;
  componentes: FilaComponente[];
}

const SQL_CERO_COD = `SELECT TOP 1 equipo_num, codigo, tiene_postdata FROM planta.Equipos WHERE codigo = @ref OR equipo_num = @num ORDER BY CASE WHEN codigo = @ref THEN 0 ELSE 1 END`;

/** ref: codigo del CERO (CERO-011) o su equipo_num (entero positivo) */
export async function buscarCero(ref: string): Promise<FilaCeroFicha | null> {
  try {
    const num = /^\d{1,5}$/.test(ref) && Number(ref) >= 1 && Number(ref) <= MAX_EQUIPO_NUM ? Number(ref) : -1;
    const rq = new sql.Request();
    rq.input('ref', sql.VarChar(30), ref);
    rq.input('num', sql.SmallInt, num);
    return ((await rq.query(SQL_CERO_COD)).recordset as unknown as FilaCeroFicha[])[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

const SQL_ROL = `
SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
WHERE r.equipo_num = @equipo_num AND r.sistema_id IS NOT NULL AND r.desde <= @hasta AND (r.hasta IS NULL OR r.hasta > @hasta)
ORDER BY r.desde DESC`;

const SQL_MOTORES = `
SELECT m.motor_id, COALESCE(h.funcion_motor_id, m.funcion_motor_id) AS funcion_motor_id, fm.nombre AS funcion, m.codigo, m.modelo, m.marca, m.fabricante,
       m.potencia_kw, m.corriente_nominal_a, m.voltaje_nominal_v, m.frecuencia_nominal_hz, m.rpm_nominal,
       m.placa_verificada, h.desde
FROM planta.AsignacionesEquipo h
JOIN planta.Equipos e ON e.equipo_num = h.equipo_num
JOIN mantenimiento.Motores m ON m.motor_id = h.motor_id
JOIN mantenimiento.FuncionesMotor fm ON fm.tipo_equipo_num = e.tipo_equipo_num AND fm.funcion_motor_id = COALESCE(h.funcion_motor_id, m.funcion_motor_id)
WHERE h.equipo_num = @equipo_num AND h.motor_id IS NOT NULL AND h.desde <= @hasta AND (h.hasta IS NULL OR h.hasta > @hasta)
ORDER BY fm.funcion_motor_id, h.desde DESC`;

// rom = la huella de 64 bits como 16 caracteres hexadecimales (como la guardaba la tabla vieja)
const SQL_SONDAS = `
SELECT a.funcion_motor_id, CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2) AS rom, s.alias, a.desde
FROM planta.AsignacionesEquipo a
JOIN red.Sondas s ON s.sonda_id = a.sonda_id
WHERE a.equipo_num = @equipo_num AND a.sonda_id IS NOT NULL AND a.desde <= @hasta AND (a.hasta IS NULL OR a.hasta > @hasta)
ORDER BY a.desde DESC`;

// Todas las sondas que ha tenido el CERO hasta el fin del periodo: por motor, la mas reciente primero
const SQL_SONDA_HIST = `
SELECT TOP (50) fm.nombre AS funcion, CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2) AS rom, a.desde, a.hasta
FROM planta.AsignacionesEquipo a
JOIN red.Sondas s ON s.sonda_id = a.sonda_id
JOIN planta.Equipos e ON e.equipo_num = a.equipo_num
LEFT JOIN mantenimiento.FuncionesMotor fm ON fm.tipo_equipo_num = e.tipo_equipo_num AND fm.funcion_motor_id = a.funcion_motor_id
WHERE a.equipo_num = @equipo_num AND a.sonda_id IS NOT NULL AND a.desde <= @hasta
ORDER BY a.funcion_motor_id, a.desde DESC`;

const SQL_TOMAS = `
SELECT c.motor_id, mo.funcion_motor_id, c.caja_codigo, c.sistema_codigo, c.inversor_num, c.posicion_en_caja AS toma,
       mi.modelo AS inversor_modelo, iv.serie AS inversor_serie, COALESCE(mv.desde, c.desde_efectivo) AS desde
FROM red.conexiones_en_rango(@hasta, @hasta, @equipo_num) c
JOIN red.Inversores iv ON iv.inversor_num = c.inversor_num
LEFT JOIN planta.MovimientosEquipo mv ON mv.movimiento_num = c.movimiento_num
LEFT JOIN mantenimiento.Motores mo ON mo.motor_id = c.motor_id
LEFT JOIN red.ModelosInversor mi ON mi.modelo_inversor_id = iv.modelo_inversor_id
WHERE c.inversor_num IS NOT NULL
ORDER BY COALESCE(mv.desde, c.desde_efectivo) DESC`;

const SQL_BALIZA = `
SELECT TOP 1 b.mac, b.pila_pct, b.ultima_senal, a.desde
FROM planta.AsignacionesEquipo a
JOIN red.Balizas b ON b.baliza_id = a.baliza_id
WHERE a.equipo_num = @equipo_num AND a.baliza_id IS NOT NULL AND a.desde <= @hasta AND (a.hasta IS NULL OR a.hasta > @hasta)
ORDER BY a.desde DESC`;

// Lugar al cierre del periodo (@hasta), por red.conexiones_en_rango: en un inversor, la ubicacion LINEA de su sistema; si no, la ubicacion del movimiento (banco, disponibles).
const SQL_LUGAR_VIGENTE = `
SELECT TOP 1 COALESCE(ul.nombre, uu.nombre) AS lugar, mv.desde
FROM red.conexiones_en_rango(@hasta, @hasta, @equipo_num) c
LEFT JOIN planta.MovimientosEquipo mv ON mv.movimiento_num = c.movimiento_num
LEFT JOIN planta.Ubicaciones uu ON uu.ubicacion_id = c.ubicacion_id
OUTER APPLY (SELECT TOP 1 x.nombre FROM planta.Ubicaciones x
             WHERE c.inversor_num IS NOT NULL AND x.sistema_id = c.sistema_id AND x.activa = 1
             ORDER BY CASE WHEN x.tipo = 'LINEA' THEN 0 ELSE 1 END, x.ubicacion_id) ul
ORDER BY CASE WHEN c.inversor_num IS NOT NULL THEN 0 ELSE 1 END, mv.desde DESC`;

const SQL_LUGAR_HIST = `
SELECT TOP (50) l.nombre AS lugar, u.desde, u.hasta
FROM planta.MovimientosEquipo u
JOIN planta.Ubicaciones l ON l.ubicacion_id = u.ubicacion_id
WHERE u.equipo_num = @equipo_num AND u.ubicacion_id IS NOT NULL
ORDER BY u.desde DESC`;

const SQL_TOMA_HIST = `
SELECT TOP (50) cj.codigo AS caja_codigo, iv.inversor_num, iv.posicion_en_caja AS toma, h.desde, h.hasta
FROM planta.MovimientosEquipo h
JOIN red.Inversores iv ON iv.inversor_num = h.inversor_num
JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
WHERE h.equipo_num = @equipo_num AND h.inversor_num IS NOT NULL
ORDER BY h.desde DESC`;

// Las lecturas del CERO se leen UNA vez (IX_LectInv5_equipo) a #lx y de ahi salen senales, series y ultimas; solo vive dentro del mismo lote.
// @instante_min <= @desde, asi que #lx cubre tambien las ultimas lecturas.
const SQL_CARGA_LECTURAS = `
SET NOCOUNT ON;
SELECT equipo_num, instante, inversor_num, atraso_min, seg_marcha, frec_prom_chz, corr_prom_ca, pot_prom_w, temp_motor_prom_dc, bus_dc_prom_v, energia_wh
INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK)
WHERE equipo_num = @equipo_num AND instante >= @instante_min AND instante <= @hasta;
CREATE CLUSTERED INDEX ix_lx ON #lx (instante, inversor_num);`;

// Promedios solo de ventanas en marcha (seg_marcha > 0); energia y segundos, suma de todas.
const SQL_SENALES = `
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta`;

// Última lectura de cada motor (inversor) en el período: solo los inversores que reportaron en los 15 min finales de los datos del CERO.
const SQL_ULTIMAS = `
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num`;

// Serie de la maquina: promedios de los motores; segundos de marcha una vez por instante (doble motor: el que mas marcho).
const SERIE_SELECT = (cubo: string) => `
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT ${cubo} AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t`;
// Igual, pero una serie por motor (inversor): mismos cubos y conversiones.
const SERIE_MOTOR_SELECT = (cubo: string) => `
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT ${cubo} AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t`;
// Constantes fijas (sin datos del usuario): ventana de 5 min por llegada, o agregada por hora.
const CUBO_5MIN = 'x.llegada';
const CUBO_HORA = `DATEADD(HOUR, DATEDIFF(HOUR, CAST('19000101' AS DATETIME2(0)), x.llegada), CAST('19000101' AS DATETIME2(0)))`;
const SQL_SERIE_5MIN = SERIE_SELECT(CUBO_5MIN);
const SQL_SERIE_HORA = SERIE_SELECT(CUBO_HORA);
const SQL_SERIE_MOTOR_5MIN = SERIE_MOTOR_SELECT(CUBO_5MIN);
const SQL_SERIE_MOTOR_HORA = SERIE_MOTOR_SELECT(CUBO_HORA);

// Plan de mantenimiento; las horas y dias del ciclo al corte salen de domains/mantenimiento (cicloDeCero).
const SQL_MANT = `
SELECT TOP 1 c.cada_horas, c.cada_dias FROM mantenimiento.CicloEquipo c WHERE c.equipo_num = @equipo_num`;

/** Un solo lote: carga #lx y devuelve, en este orden, senales, serie, serie por motor y ultimas. */
const sqlLecturas = (porHora: boolean) =>
  [
    SQL_CARGA_LECTURAS,
    SQL_SENALES,
    porHora ? SQL_SERIE_HORA : SQL_SERIE_5MIN,
    porHora ? SQL_SERIE_MOTOR_HORA : SQL_SERIE_MOTOR_5MIN,
    SQL_ULTIMAS,
  ].join(';\n') + ';\nDROP TABLE #lx;';

// Ultima marcha: instante mas reciente <= hasta con algun inversor en marcha, sin limite inferior (si estuvo apagado todo el periodo, da la anterior).
const SQL_ULTIMA_MARCHA = `
SELECT TOP 1 li.instante FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante <= @hasta AND li.seg_marcha > 0 ORDER BY li.instante DESC`;

const SQL_ORDEN = `
SELECT TOP 1 COALESCE(im.numero_sap, CONVERT(VARCHAR(36), im.intervencion_num)) AS codigo,
       COALESCE(im.fecha_fin, im.fecha_inicio) AS fecha, im.clase AS tipo
FROM mantenimiento.Intervenciones im
WHERE im.equipo_num = @equipo_num AND im.estado = 'CERRADA' AND im.fecha_inicio <= @hasta
ORDER BY COALESCE(im.fecha_fin, im.fecha_inicio) DESC`;

const SQL_COMPONENTES = `
SELECT r.nombre AS tipo, c.serie, h.desde
FROM planta.AsignacionesEquipo h
JOIN mantenimiento.Componentes c ON c.componente_id = h.componente_id
JOIN mantenimiento.Repuestos r ON r.repuesto_id = c.repuesto_id
WHERE h.equipo_num = @equipo_num AND h.componente_id IS NOT NULL AND h.desde <= @hasta AND (h.hasta IS NULL OR h.hasta > @hasta)
ORDER BY r.nombre, h.desde DESC`;

export async function leerFicha(cero: FilaCeroFicha, desde: Date, hasta: Date, porHora: boolean): Promise<DatosFicha> {
  try {
    const peticion = () => {
      const rq = new sql.Request();
      rq.input('equipo_num', sql.SmallInt, cero.equipo_num);
      rq.input('hasta', sql.DateTime2(3), hasta);
      return rq;
    };
    const consulta = async <T>(texto: string) => (await peticion().query(texto)).recordset as unknown as T[];
    const consultaLecturas = async () => {
      const rq = peticion();
      rq.input('desde', sql.DateTime2(3), desde);
      rq.input('instante_min', sql.DateTime2(3), new Date(desde.getTime() - MARGEN_ATRASO_MIN * 60_000));
      return (await rq.query(sqlLecturas(porHora))).recordsets as unknown as [FilaSenales[], FilaSerie[], FilaSerieMotor[], FilaUltima[]];
    };
    const [rol, motores, sondas, tomas, baliza, lugarV, lugarH, tomaH, lecturas, mant, orden, comps, sondaH, marcha] = await Promise.all([
      consulta<{ rol: string }>(SQL_ROL),
      consulta<FilaMotor>(SQL_MOTORES),
      consulta<FilaSonda>(SQL_SONDAS),
      consulta<FilaToma>(SQL_TOMAS),
      consulta<FilaBaliza>(SQL_BALIZA),
      consulta<{ lugar: string | null; desde: Date | null }>(SQL_LUGAR_VIGENTE),
      consulta<FilaLugar>(SQL_LUGAR_HIST),
      consulta<FilaTomaHist>(SQL_TOMA_HIST),
      consultaLecturas(),
      consulta<FilaMantenimiento>(SQL_MANT),
      consulta<FilaOrden>(SQL_ORDEN),
      consulta<FilaComponente>(SQL_COMPONENTES),
      consulta<FilaSondaHist>(SQL_SONDA_HIST),
      consulta<{ instante: Date }>(SQL_ULTIMA_MARCHA),
    ]);
    const [senales, serie, serieMotor, ultimas] = lecturas;
    return {
      rol: rol[0]?.rol ?? null,
      motores,
      sondas,
      tomas,
      baliza: baliza[0] ?? null,
      lugarVigente: lugarV[0] ?? null,
      lugarHistorial: lugarH,
      tomaHistorial: tomaH,
      sondaHistorial: sondaH,
      senales: senales[0] ?? null,
      ultimas,
      serie,
      serieMotor,
      mantenimiento: mant[0] ?? null,
      ultimaMarcha: marcha[0]?.instante ?? null,
      ultimaOrden: orden[0] ?? null,
      componentes: comps,
    };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
