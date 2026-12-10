import sql from 'mssql';
import { errorDeBase } from './equipos.service';

/*
 * Ficha de un CERO: solo SELECT, todo parametrizado.
 * - Vigencias: desde <= @hasta y (hasta IS NULL OR hasta > @hasta); fin NULL = vigente. Se mira al cierre del periodo.
 * - Lecturas: LecturasInversor5min (PK instante, toma_num). Filtro sargable por `instante` con colchon hacia atras
 *   (MARGEN_ATRASO_MIN) y equipo_num (regla de sonda); luego se afina por llegada = instante + atraso_min.
 * - Toma/caja/linea vigentes: dbo.fn_vx_conexion_en(@hasta).
 * - Unidades asumidas del esquema V020: frec *_chz = centi-Hz, corr *_ca = centi-A, temp_motor *_dc = deci-°C,
 *   pot *_w = W, energia_wh = Wh (el servicio convierte).
 */

export const MARGEN_ATRASO_MIN = 1440;
const ES_GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface FilaCeroFicha {
  equipo_id: string;
  codigo: string;
  equipo_num: number;
  tiene_postdata: boolean | number | null;
}
export interface FilaMotor {
  motor_id: string;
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
  funcion_motor_id: number;
  rom: string;
  alias: string | null;
  desde: Date;
}
export interface FilaToma {
  motor_id: string | null;
  funcion_motor_id: number | null;
  caja_codigo: string | null;
  linea_codigo: string | null;
  toma: number | null;
  inversor_modelo: string | null;
  inversor_serie: string | null;
  desde: Date;
}
export interface FilaBaliza {
  mac: string;
  pila_pct: number | null;
  ultima_lectura_en: Date | null;
  desde: Date;
}
export interface FilaLugar {
  lugar: string;
  desde: Date;
  hasta: Date | null;
}
export interface FilaTomaHist {
  caja_codigo: string;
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
export interface FilaSerie {
  t: Date;
  frec_hz: number | null;
  corr_a: number | null;
  pot_kw: number | null;
  temp_c: number | null;
  seg_marcha: number | null;
}
export interface FilaMantenimiento {
  cada_horas: number | null;
  cada_dias: number | null;
  horas_ciclo: number | null;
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
  senales: FilaSenales | null;
  serie: FilaSerie[];
  mantenimiento: FilaMantenimiento | null;
  ultimaOrden: FilaOrden | null;
  componentes: FilaComponente[];
}

const SQL_CERO_ID = `SELECT TOP 1 equipo_id, codigo, equipo_num, tiene_postdata FROM dbo.Equipos WHERE equipo_id = @ref`;
const SQL_CERO_COD = `SELECT TOP 1 equipo_id, codigo, equipo_num, tiene_postdata FROM dbo.Equipos WHERE codigo = @ref OR equipo_num = @num ORDER BY CASE WHEN codigo = @ref THEN 0 ELSE 1 END`;

export async function buscarCero(ref: string): Promise<FilaCeroFicha | null> {
  try {
    const rq = new sql.Request();
    let texto: string;
    if (ES_GUID.test(ref)) {
      rq.input('ref', sql.UniqueIdentifier, ref);
      texto = SQL_CERO_ID;
    } else {
      rq.input('ref', sql.VarChar(30), ref);
      rq.input('num', sql.Int, /^\d{1,5}$/.test(ref) ? Number(ref) : -1);
      texto = SQL_CERO_COD;
    }
    return ((await rq.query(texto)).recordset as unknown as FilaCeroFicha[])[0] ?? null;
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

const SQL_ROL = `
SELECT TOP 1 r.rol FROM dbo.EquipoRolHistorial r
WHERE r.equipo_id = @equipo_id AND r.desde <= @hasta AND (r.hasta IS NULL OR r.hasta > @hasta)
ORDER BY r.desde DESC`;

const SQL_MOTORES = `
SELECT m.motor_id, h.funcion_motor_id, fm.nombre AS funcion, m.codigo, m.modelo, m.marca, m.fabricante,
       m.potencia_kw, m.corriente_nominal_a, m.voltaje_nominal_v, m.frecuencia_nominal_hz, m.rpm_nominal,
       m.placa_verificada, h.fecha_inicio AS desde
FROM dbo.EquipoMotorHistorial h
JOIN dbo.Motores m ON m.motor_id = h.motor_id
JOIN dbo.FuncionesMotor fm ON fm.funcion_motor_id = h.funcion_motor_id
WHERE h.equipo_id = @equipo_id AND h.fecha_inicio <= @hasta AND (h.fecha_fin IS NULL OR h.fecha_fin > @hasta)
ORDER BY fm.funcion_motor_id, h.fecha_inicio DESC`;

const SQL_SONDAS = `
SELECT a.funcion_motor_id, s.rom, s.alias, a.desde
FROM dbo.AsignacionSondaCero a
JOIN dbo.Sondas s ON s.sonda_id = a.sonda_id
WHERE a.equipo_id = @equipo_id AND a.desde <= @hasta AND (a.hasta IS NULL OR a.hasta > @hasta)
ORDER BY a.desde DESC`;

const SQL_TOMAS = `
SELECT c.motor_id, c.funcion_motor_id, c.caja_codigo, c.linea_codigo, c.toma_numero AS toma,
       iv.modelo AS inversor_modelo, c.inversor_serie, c.conectado_desde AS desde
FROM dbo.fn_vx_conexion_en(@hasta) c
LEFT JOIN dbo.Inversores iv ON iv.inversor_id = c.inversor_id
WHERE c.equipo_id = @equipo_id
ORDER BY c.conectado_desde DESC`;

const SQL_BALIZA = `
SELECT TOP 1 b.mac, b.pila_pct, b.ultima_lectura_en, a.desde
FROM dbo.AsignacionBalizaEquipo a
JOIN dbo.Balizas b ON b.baliza_id = a.baliza_id
WHERE a.equipo_id = @equipo_id AND a.desde <= @hasta AND (a.hasta IS NULL OR a.hasta > @hasta)
ORDER BY a.desde DESC`;

const SQL_LUGAR_VIGENTE = `SELECT TOP 1 v.lugar_nombre AS lugar, v.desde FROM dbo.vw_EquipoLugarVigente v WHERE v.equipo_id = @equipo_id`;

const SQL_LUGAR_HIST = `
SELECT TOP (50) l.nombre AS lugar, u.desde, u.hasta
FROM dbo.UbicacionesActivo u
JOIN dbo.Lugares l ON l.lugar_id = u.lugar_id
WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = @equipo_id_txt
ORDER BY u.desde DESC`;

const SQL_TOMA_HIST = `
SELECT TOP (50) cj.codigo AS caja_codigo, tm.numero AS toma, h.desde, h.hasta
FROM dbo.TomaInversorHistorial h
JOIN dbo.Tomas tm ON tm.toma_id = h.toma_id
JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
WHERE h.equipo_id = @equipo_id
ORDER BY h.desde DESC`;

// Promedios solo de ventanas en marcha (seg_marcha > 0); energia y segundos, suma de todas.
const SQL_SENALES = `
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       SUM(CAST(l.seg_marcha AS BIGINT)) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM dbo.LecturasInversor5min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta`;

const SERIE_SELECT = (cubo: string) => `
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM dbo.LecturasInversor5min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT ${cubo} AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t`;
// Constantes fijas (sin datos del usuario): ventana de 5 min por llegada, o agregada por hora.
const SQL_SERIE_5MIN = SERIE_SELECT('x.llegada');
const SQL_SERIE_HORA = SERIE_SELECT(`DATEADD(HOUR, DATEDIFF(HOUR, CAST('19000101' AS DATETIME2(0)), x.llegada), CAST('19000101' AS DATETIME2(0)))`);

// Plan y horas desde el ultimo mantenimiento que reinicia ciclo (vista del ciclo de mantenimiento).
const SQL_MANT = `SELECT TOP 1 c.cada_horas, c.cada_dias, c.horas_ciclo FROM dbo.vw_CicloEquipo c WHERE c.equipo_id = @equipo_id`;

const SQL_ORDEN = `
SELECT TOP 1 COALESCE(im.numero_sap, CONVERT(VARCHAR(36), im.intervencion_id)) AS codigo,
       COALESCE(im.fecha_fin, im.fecha_inicio) AS fecha, im.clase AS tipo
FROM dbo.IntervencionesMantenimiento im
WHERE im.equipo_id = @equipo_id AND im.estado = 'CERRADA' AND im.fecha_inicio <= @hasta
ORDER BY COALESCE(im.fecha_fin, im.fecha_inicio) DESC`;

const SQL_COMPONENTES = `
SELECT tc.nombre AS tipo, c.serie, h.desde
FROM dbo.EquipoComponenteHistorial h
JOIN dbo.Componentes c ON c.componente_id = h.componente_id
JOIN dbo.TiposComponente tc ON tc.tipo_componente_id = c.tipo_componente_id
WHERE h.equipo_id = @equipo_id AND h.desde <= @hasta AND (h.hasta IS NULL OR h.hasta > @hasta)
ORDER BY tc.nombre, h.desde DESC`;

export async function leerFicha(cero: FilaCeroFicha, desde: Date, hasta: Date, porHora: boolean): Promise<DatosFicha> {
  try {
    const consulta = async <T>(texto: string, conLecturas = false, conTexto = false) => {
      const rq = new sql.Request();
      rq.input('equipo_id', sql.UniqueIdentifier, cero.equipo_id);
      rq.input('hasta', sql.DateTime2(3), hasta);
      if (conTexto) rq.input('equipo_id_txt', sql.VarChar(40), cero.equipo_id.toUpperCase());
      if (conLecturas) {
        rq.input('equipo_num', sql.SmallInt, cero.equipo_num);
        rq.input('desde', sql.DateTime2(3), desde);
        rq.input('instante_min', sql.DateTime2(3), new Date(desde.getTime() - MARGEN_ATRASO_MIN * 60_000));
      }
      return (await rq.query(texto)).recordset as unknown as T[];
    };
    const [rol, motores, sondas, tomas, baliza, lugarV, lugarH, tomaH, senales, serie, mant, orden, comps] = await Promise.all([
      consulta<{ rol: string }>(SQL_ROL),
      consulta<FilaMotor>(SQL_MOTORES),
      consulta<FilaSonda>(SQL_SONDAS),
      consulta<FilaToma>(SQL_TOMAS),
      consulta<FilaBaliza>(SQL_BALIZA),
      consulta<{ lugar: string | null; desde: Date | null }>(SQL_LUGAR_VIGENTE),
      consulta<FilaLugar>(SQL_LUGAR_HIST, false, true),
      consulta<FilaTomaHist>(SQL_TOMA_HIST),
      consulta<FilaSenales>(SQL_SENALES, true),
      consulta<FilaSerie>(porHora ? SQL_SERIE_HORA : SQL_SERIE_5MIN, true),
      consulta<FilaMantenimiento>(SQL_MANT),
      consulta<FilaOrden>(SQL_ORDEN),
      consulta<FilaComponente>(SQL_COMPONENTES),
    ]);
    return {
      rol: rol[0]?.rol ?? null,
      motores,
      sondas,
      tomas,
      baliza: baliza[0] ?? null,
      lugarVigente: lugarV[0] ?? null,
      lugarHistorial: lugarH,
      tomaHistorial: tomaH,
      senales: senales[0] ?? null,
      serie,
      mantenimiento: mant[0] ?? null,
      ultimaOrden: orden[0] ?? null,
      componentes: comps,
    };
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}
