import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, traducir, type Parametro } from '../admin-planta/admin-planta.db';

/*
 * Lectura de tablas de la lista blanca. El nombre de tabla llega ya validado contra la lista blanca (servicio) y
 * se pasa SIEMPRE como parámetro; el SELECT dinámico se arma dentro de T-SQL con QUOTENAME sobre nombres leídos de
 * INFORMATION_SCHEMA, con las columnas sensibles excluidas del propio SELECT.
 */

type Fila = Record<string, unknown>;

/** Patrones de columnas que nunca se leen (se comparan sin distinguir mayúsculas) */
export const PATRONES_SENSIBLES = ['hash', 'password', 'contrasena', 'token', 'secret', 'salt'] as const;

const FILTRO_SENSIBLE = PATRONES_SENSIBLES.map((p) => `c.COLUMN_NAME NOT LIKE '%${p}%' COLLATE Latin1_General_CI_AI`).join(' AND ');

/** Conteo aproximado (sys.partitions, index_id 0/1) de todas las tablas de dbo */
export const leerConteos = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT t.name AS tabla, SUM(p.rows) AS filas
    FROM sys.tables t
    JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
    WHERE t.schema_id = SCHEMA_ID('dbo')
    GROUP BY t.name`);

/** Columnas de INFORMATION_SCHEMA en su orden, con marca de clave primaria */
export async function leerColumnas(tabla: string): Promise<Fila[]> {
  try {
    const r = await new sql.Request().input('tabla', sql.NVarChar(128), tabla).query(`
      SELECT c.COLUMN_NAME AS nombre, c.DATA_TYPE AS tipo,
             CAST(CASE WHEN c.IS_NULLABLE = 'YES' THEN 1 ELSE 0 END AS BIT) AS nula,
             CAST(CASE WHEN EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
                                    JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
                                      ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
                                    WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = c.TABLE_SCHEMA
                                      AND k.TABLE_NAME = c.TABLE_NAME AND k.COLUMN_NAME = c.COLUMN_NAME)
                       THEN 1 ELSE 0 END AS BIT) AS es_clave
      FROM INFORMATION_SCHEMA.COLUMNS c
      WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla
      ORDER BY c.ORDINAL_POSITION`);
    return (r.recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

/** SELECT dinámico: TOP (@limite), columnas no sensibles, orden por clave primaria DESC (o 1.ª columna) */
export const SQL_FILAS = `
DECLARE @cols nvarchar(max), @orden nvarchar(max), @q nvarchar(max);
SELECT @cols = STRING_AGG(CAST(QUOTENAME(c.COLUMN_NAME) AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY c.ORDINAL_POSITION)
FROM INFORMATION_SCHEMA.COLUMNS c
WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
SELECT @orden = STRING_AGG(CAST(QUOTENAME(k.COLUMN_NAME) + N' DESC' AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY k.ORDINAL_POSITION)
FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
JOIN INFORMATION_SCHEMA.COLUMNS c ON c.TABLE_SCHEMA = k.TABLE_SCHEMA AND c.TABLE_NAME = k.TABLE_NAME AND c.COLUMN_NAME = k.COLUMN_NAME
WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = 'dbo' AND k.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
IF @orden IS NULL
  SELECT @orden = QUOTENAME(c.COLUMN_NAME) FROM INFORMATION_SCHEMA.COLUMNS c
  WHERE c.TABLE_SCHEMA = 'dbo' AND c.TABLE_NAME = @tabla AND c.ORDINAL_POSITION = (
    SELECT MIN(c2.ORDINAL_POSITION) FROM INFORMATION_SCHEMA.COLUMNS c2 WHERE c2.TABLE_SCHEMA = 'dbo' AND c2.TABLE_NAME = @tabla);
IF @cols IS NULL RETURN;
SET @q = N'SELECT TOP (' + CAST(@limite AS nvarchar(10)) + N') ' + @cols + N' FROM dbo.' + QUOTENAME(@tabla) + N' ORDER BY ' + @orden;
EXEC sys.sp_executesql @q;`;

/** Filas en arreglos (en el orden de las columnas no sensibles) */
export async function leerFilas(tabla: string, limite: number): Promise<unknown[][]> {
  try {
    const req = new sql.Request();
    (req as unknown as { arrayRowMode: boolean }).arrayRowMode = true;
    req.input('tabla', sql.NVarChar(128), tabla).input('limite', sql.Int, limite);
    const r = await req.query(SQL_FILAS);
    return (r.recordset ?? []) as unknown as unknown[][];
  } catch (err) {
    throw traducir(err);
  }
}

/** ParametrosHistorial con el username de quien cambió; por defecto solo vigentes */
export async function leerParametros(ambito: string | null, ambitoId: string | null, todos: boolean): Promise<Fila[]> {
  try {
    const r = await new sql.Request()
      .input('ambito', sql.VarChar(16), ambito)
      .input('ambito_id', sql.VarChar(40), ambitoId)
      .input('todos', sql.Bit, todos ? 1 : 0).query(`
      SELECT h.param_hist_id, h.clave, h.ambito, h.ambito_id, h.valor, h.vigente_desde, h.vigente_hasta, h.motivo,
             u.username AS cambiado_por
      FROM dbo.ParametrosHistorial h
      LEFT JOIN dbo.Usuarios u ON u.usuario_id = h.cambiado_por
      WHERE (@todos = 1 OR h.vigente_hasta IS NULL)
        AND (@ambito IS NULL OR h.ambito = @ambito)
        AND (@ambito_id IS NULL OR h.ambito_id = @ambito_id)
      ORDER BY h.clave, h.ambito, h.ambito_id, h.vigente_desde DESC`);
    return (r.recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

export async function guardarParametro(
  usuarioId: string,
  p: { clave: string; ambito: string; ambitoId: string | null; valor: string; motivo: string; vigenteDesde: Date | null },
  ip: string | null,
): Promise<void> {
  await ejecutarSp('dbo.sp_vx_parametro_guardar', [
    ['clave', sql.VarChar(80), p.clave],
    ['ambito', sql.VarChar(16), p.ambito],
    ['ambito_id', sql.VarChar(40), p.ambitoId],
    ['valor', sql.NVarChar(500), p.valor],
    ['motivo', sql.NVarChar(300), p.motivo],
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['vigente_desde', sql.DateTime2, p.vigenteDesde],
    ['ip_origen', sql.VarChar(45), ip],
    ['sin_auditoria', sql.Bit, 0],
  ]);
}

/* ───────────── Tanda 2c-1: formularios de edición (Energía). SQL fijo; los valores van como parámetros ───────────── */

type Opc = { valor: string; etiqueta: string };

const SQL_OPCIONES: Record<string, string> = {
  plantas: `SELECT CAST(planta_id AS VARCHAR(36)) AS valor, nombre AS etiqueta FROM dbo.Plantas ORDER BY planta_num`,
  lineas: `SELECT CAST(linea_id AS VARCHAR(36)) AS valor, 'L' + CAST(numero AS VARCHAR(10)) AS etiqueta FROM dbo.Lineas ORDER BY numero`,
  lineas_activas: `SELECT CAST(linea_id AS VARCHAR(36)) AS valor, codigo AS etiqueta FROM dbo.Lineas WHERE activo = 1 ORDER BY numero`,
  areas: `SELECT CAST(area_id AS VARCHAR(36)) AS valor, nombre AS etiqueta FROM dbo.Areas ORDER BY nombre`,
  medidores: `SELECT CAST(medidor_id AS VARCHAR(12)) AS valor, codigo AS etiqueta FROM dbo.MedidoresEnergia WHERE activo = 1 ORDER BY codigo`,
  productos: `SELECT CAST(producto_id AS VARCHAR(12)) AS valor, nombre AS etiqueta FROM dbo.ProduccionProductos WHERE activo = 1 ORDER BY nombre`,
  formatos: `SELECT CAST(formato_id AS VARCHAR(12)) AS valor, codigo AS etiqueta FROM dbo.ProduccionFormatos ORDER BY ancho_cm, largo_cm`,
  plantas_cod: `SELECT codigo AS valor, nombre AS etiqueta FROM dbo.Plantas ORDER BY planta_num`,
  plantas_cod_activas: `SELECT codigo AS valor, nombre AS etiqueta FROM dbo.Plantas WHERE activo = 1 ORDER BY planta_num`,
  areas_cod: `SELECT codigo AS valor, nombre AS etiqueta FROM dbo.Areas ORDER BY nombre`,
  lineas_cod: `SELECT codigo AS valor, 'L' + CAST(numero AS VARCHAR(10)) + N' · ' + nombre AS etiqueta FROM dbo.Lineas ORDER BY numero`,
  tramos_cod: `SELECT t.codigo AS valor, 'L' + CAST(l.numero AS VARCHAR(10)) + N' · ' + t.codigo AS etiqueta
    FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id ORDER BY l.numero, t.orden`,
  lugares_cod: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Lugares ORDER BY codigo`,
  lugares_id: `SELECT CAST(lugar_id AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Lugares WHERE activa = 1 ORDER BY codigo`,
  nodos_caja: `SELECT mac AS valor, mac + N' · ' + nombre AS etiqueta FROM dbo.Nodos WHERE tipo <> 'RECEPTOR_BANCO' ORDER BY mac`,
  cajas_activas: `SELECT codigo AS valor, codigo AS etiqueta FROM dbo.CajasInversores WHERE activa = 1 ORDER BY linea, posicion`,
  dispositivos_nodo: `SELECT d.codigo AS valor, d.codigo + N' · ' + d.nombre AS etiqueta FROM dbo.Dispositivos d
    WHERE d.tipo = 'NODO' AND ((d.activo = 1 AND NOT EXISTS (SELECT 1 FROM dbo.Nodos n WHERE n.dispositivo_id = d.dispositivo_id))
      OR EXISTS (SELECT 1 FROM dbo.Nodos n2 WHERE n2.dispositivo_id = d.dispositivo_id)) ORDER BY d.codigo`,
  tipos_equipo: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.TiposEquipo ORDER BY codigo`,
  // 2c-5 (Eléctrico)
  modelos_inversor: `SELECT marca + N'|' + modelo AS valor, marca + N' ' + modelo AS etiqueta FROM dbo.ModelosInversor ORDER BY marca, modelo`,
  modelos_inversor_nombre: `SELECT DISTINCT modelo AS valor, modelo AS etiqueta FROM dbo.ModelosInversor ORDER BY modelo`,
  modelos_inversor_id: `SELECT CAST(modelo_inversor_id AS VARCHAR(12)) AS valor, marca + N' ' + modelo AS etiqueta FROM dbo.ModelosInversor ORDER BY marca, modelo`,
  variables_cod: `SELECT codigo AS valor, codigo + ISNULL(N' · ' + nombre, N'') AS etiqueta FROM dbo.Variables ORDER BY codigo`,
  inversores: `SELECT serie AS valor, serie AS etiqueta FROM dbo.Inversores ORDER BY serie`,
  inversores_id: `SELECT CAST(inversor_id AS VARCHAR(36)) AS valor, serie AS etiqueta FROM dbo.Inversores ORDER BY serie`,
  motores: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Motores ORDER BY codigo`,
  equipos: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Equipos ORDER BY codigo`,
  equipos_cero: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM dbo.Equipos e
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.codigo = 'CERO' ORDER BY e.codigo`,
  funciones_motor: `SELECT DISTINCT codigo AS valor, codigo AS etiqueta FROM dbo.FuncionesMotor ORDER BY codigo`,
  funciones_motor_activas: `SELECT DISTINCT codigo AS valor, codigo AS etiqueta FROM dbo.FuncionesMotor WHERE activo = 1 ORDER BY codigo`,
  sondas_activas: `SELECT rom AS valor, rom + ISNULL(N' · ' + alias, N'') AS etiqueta FROM dbo.Sondas WHERE estado <> 'baja' ORDER BY rom`,
  repuestos: `SELECT CAST(repuesto_id AS VARCHAR(12)) AS valor, codigo + N' — ' + nombre AS etiqueta FROM dbo.Repuestos ORDER BY codigo`,
  // 2c-6 (Mecánico)
  perfiles_tipo: `SELECT p.codigo AS valor, t.codigo + N' · ' + p.codigo AS etiqueta FROM dbo.PerfilesEquipo p
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = p.tipo_equipo_num WHERE p.activo = 1 ORDER BY t.codigo, p.codigo`,
  perfiles_id: `SELECT CAST(p.perfil_id AS VARCHAR(36)) AS valor, t.codigo + N' · ' + p.codigo AS etiqueta FROM dbo.PerfilesEquipo p
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = p.tipo_equipo_num WHERE p.activo = 1 ORDER BY t.codigo, p.codigo`,
  tipos_equipo_num: `SELECT CAST(tipo_equipo_num AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.TiposEquipo ORDER BY codigo`,
  tipos_componente: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.TiposComponente ORDER BY codigo`,
  componentes_activos: `SELECT CAST(c.componente_id AS VARCHAR(12)) AS valor, t.codigo + N' · ' + ISNULL(c.serie, N'sin serie') AS etiqueta
    FROM dbo.Componentes c JOIN dbo.TiposComponente t ON t.tipo_componente_id = c.tipo_componente_id WHERE c.estado = 'ACTIVO' ORDER BY t.codigo, c.serie`,
  equipos_guid: `SELECT CAST(equipo_id AS VARCHAR(36)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Equipos WHERE activo = 1 ORDER BY codigo`,
  equipos_roles: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM dbo.Equipos e
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.usa_roles = 1 AND e.activo = 1 ORDER BY e.codigo`,
  roles_activos: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM dbo.Roles WHERE activo = 1 ORDER BY codigo`,
  usuarios_activos: `SELECT CAST(usuario_id AS VARCHAR(36)) AS valor, username AS etiqueta FROM dbo.Usuarios WHERE activo = 1 ORDER BY username`,
  balizas_asignables: `SELECT RTRIM(mac) AS valor, RTRIM(mac) + ISNULL(N' · ' + modelo, N'') AS etiqueta FROM dbo.Balizas
    WHERE estado = 'ACTIVA' AND es_referencia = 0 ORDER BY mac`,
  ceros_activos: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM dbo.Equipos e
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.codigo = 'CERO' AND e.activo = 1 ORDER BY e.codigo`,
};

/** Opciones de una lista: fuente fija ('plantas', 'lineas'…) o catálogo activo ('cat:NOMBRE') */
export async function leerOpciones(fuente: string): Promise<Opc[]> {
  try {
    const req = new sql.Request();
    let texto = SQL_OPCIONES[fuente];
    if (fuente.startsWith('cat:')) {
      req.input('catalogo', sql.VarChar(30), fuente.slice(4));
      texto = `SELECT codigo AS valor, nombre AS etiqueta FROM dbo.CatalogosValores WHERE catalogo = @catalogo AND activo = 1 ORDER BY orden, codigo`;
    }
    if (!texto) return [];
    const r = await req.query(texto);
    return ((r.recordset ?? []) as Fila[]).map((f) => ({ valor: String(f.valor), etiqueta: String(f.etiqueta) }));
  } catch (err) {
    throw traducir(err);
  }
}

/** Todas las filas de MedidoresEnergia (≤ 500) para el editor VAE */
export async function leerMedidores(): Promise<Fila[]> {
  return ejecutarConsulta(`SELECT TOP (500) medidor_id, CAST(planta_id AS VARCHAR(36)) AS planta_id, codigo, alcance,
    CAST(linea_id AS VARCHAR(36)) AS linea_id, CAST(area_id AS VARCHAR(36)) AS area_id, activo
    FROM dbo.MedidoresEnergia ORDER BY medidor_id`);
}

/** Tanda 2c-2: filas editables por tabla; cada consulta devuelve `id` + una columna por campo del formulario (en códigos) */
const SQL_FILAS_EDITABLES: Record<string, string> = {
  Plantas: `SELECT p.planta_num AS id, p.codigo, p.nombre, p.ciudad, p.descripcion, p.zona_horaria, p.moneda, p.opera_24_7, p.activo
    FROM dbo.Plantas p`,
  Areas: `SELECT CAST(a.area_id AS VARCHAR(36)) AS id, a.codigo, p.codigo AS planta_codigo, a.nombre, a.descripcion, a.activo, a.tiene_totalizador
    FROM dbo.Areas a JOIN dbo.Plantas p ON p.planta_id = a.planta_id`,
  Lineas: `SELECT l.linea_num AS id, l.codigo, p.codigo AS planta_codigo, l.numero, l.nombre, a.codigo AS area_codigo, v.codigo AS lado_codigo,
    l.centro_costo, l.descripcion, l.activo
    FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    LEFT JOIN dbo.Areas a ON a.area_id = l.area_id LEFT JOIN dbo.CatalogosValores v ON v.valor_id = l.lado_valor_id`,
  TramosLinea: `SELECT t.tramo_id AS id, t.codigo, l.codigo AS linea_codigo, p.codigo AS planta_codigo, t.nombre, t.orden, t.proceso, t.longitud_m,
    t.velocidad_nominal_m_min, t.m_min_por_hz, t.activo
    FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id JOIN dbo.Plantas p ON p.planta_id = l.planta_id`,
  CajasInversores: `SELECT c.caja_num AS id, l.codigo AS linea_codigo, p.codigo AS planta_codigo, c.posicion,
    (SELECT COUNT(*) FROM dbo.Tomas x WHERE x.caja_id = c.caja_id AND x.activa = 1) AS tomas, t.codigo AS tramo_codigo,
    c.ubicacion, c.observaciones, c.guardamotor_riel, c.activa
    FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id JOIN dbo.Plantas p ON p.planta_id = l.planta_id
    LEFT JOIN dbo.TramosLinea t ON t.tramo_id = c.tramo_id`,
  Lugares: `SELECT g.lugar_id AS id, g.codigo, g.nombre, tv.codigo AS tipo_codigo, pd.codigo AS padre_codigo, l.codigo AS linea_codigo,
    c.codigo AS caja_codigo, t.codigo AS tramo_codigo, g.referencia, g.x_m, g.y_m, g.ancho_m, g.alto_m, g.activa
    FROM dbo.Lugares g JOIN dbo.CatalogosValores tv ON tv.valor_id = g.tipo_valor_id
    LEFT JOIN dbo.Lugares pd ON pd.lugar_id = g.padre_lugar_id LEFT JOIN dbo.Lineas l ON l.linea_id = g.linea_id
    LEFT JOIN dbo.CajasInversores c ON c.caja_id = g.caja_id LEFT JOIN dbo.TramosLinea t ON t.tramo_id = g.tramo_id`,
  Nodos: `SELECT CAST(n.nodo_id AS VARCHAR(36)) AS id, n.mac, n.nombre, n.tipo, CONVERT(VARCHAR(10), n.fecha_instalacion, 23) AS fecha_instalacion,
    n.intervalo_envio_min, d.codigo AS dispositivo_codigo, CAST(n.lugar_id AS VARCHAR(12)) AS lugar_id
    FROM dbo.Nodos n LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id`,
  PuntosAcceso: `SELECT a.ap_id AS id, p.codigo AS planta_codigo, a.nombre, a.bssid, v.codigo AS lado_codigo, a.referencia, a.activo
    FROM dbo.PuntosAcceso a JOIN dbo.Plantas p ON p.planta_id = a.planta_id LEFT JOIN dbo.CatalogosValores v ON v.valor_id = a.lado_valor_id`,
  CatalogosValores: `SELECT c.valor_id AS id, c.catalogo, c.codigo, c.nombre, c.orden, c.activo FROM dbo.CatalogosValores c`,
  TiposEquipo: `SELECT CAST(t.tipo_equipo_id AS VARCHAR(36)) AS id, t.codigo, t.nombre, t.descripcion, t.es_movil, t.usa_roles, t.prefijo_codigo, t.activo
    FROM dbo.TiposEquipo t`,
  // 2c-5 (Eléctrico)
  Motores: `SELECT CAST(m.motor_id AS VARCHAR(36)) AS id, m.codigo, m.nombre, f.codigo AS funcion_codigo, t.codigo AS tipo_equipo_codigo, m.marca, m.modelo,
    m.fabricante, m.potencia_kw, m.rpm_nominal, m.tiene_reductor, m.corriente_nominal_a, m.voltaje_nominal_v, m.frecuencia_nominal_hz, m.polos,
    m.factor_potencia, m.eficiencia_pct, m.factor_servicio, m.placa_verificada, m.conexion, m.corriente_nominal_alt_a, m.voltaje_trabajo_v,
    m.clase_eficiencia, m.montaje, m.ip AS grado_ip, m.clase_aislamiento, m.servicio, m.rodamiento_de, m.rodamiento_nde, m.peso_kg, m.fabricado, m.activo
    FROM dbo.Motores m LEFT JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
    LEFT JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id`,
  FuncionesMotor: `SELECT f.funcion_motor_id AS id, t.codigo AS tipo_equipo_codigo, f.codigo, f.nombre, f.activo
    FROM dbo.FuncionesMotor f JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_id`,
  ModelosInversor: `SELECT mi.modelo_inversor_id AS id, mi.marca, mi.modelo, mi.protocolo, mi.funciones_modbus, mi.baudios, mi.paridad, mi.notas, mi.activo
    FROM dbo.ModelosInversor mi`,
  CodigosFallaInversor: `SELECT c.codigo_falla_id AS id, mi.marca + N'|' + mi.modelo AS modelo_inversor, c.sigla, c.descripcion, c.grupo, c.es_alarma, c.valor_registro
    FROM dbo.CodigosFallaInversor c JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id = c.modelo_inversor_id`,
  Inversores: `SELECT CAST(i.inversor_id AS VARCHAR(36)) AS id, i.serie, mi.modelo, mi.marca, i.corriente_nominal_ca, i.corriente_motor_programada_ca,
    i.direccion_modbus, i.potencia_kw, i.firmware, m.codigo AS motor_codigo
    FROM dbo.Inversores i JOIN dbo.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
    LEFT JOIN dbo.Motores m ON m.motor_id = i.motor_id`,
  Sondas: `SELECT CAST(s.sonda_id AS VARCHAR(36)) AS id, s.rom, s.alias FROM dbo.Sondas s`,
  PerfilesEquipo: `SELECT CAST(p.perfil_id AS VARCHAR(36)) AS id, p.codigo, t.codigo AS tipo_equipo_codigo, p.nombre, p.descripcion,
    p.motores_esperados, p.sondas_esperadas, p.tomas_esperadas,
    (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo)
       FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = pf.funcion_motor_id
       WHERE pf.perfil_id = p.perfil_id) AS funciones, p.activo
    FROM dbo.PerfilesEquipo p JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = p.tipo_equipo_num`,
  // 2c-6 (Mecánico)
  Equipos: `SELECT CAST(e.equipo_id AS VARCHAR(36)) AS id, e.codigo, t.codigo AS tipo_equipo_codigo, e.nombre, pe.codigo AS perfil_codigo,
    p.codigo AS planta_codigo, a.codigo AS area_codigo, l.codigo AS linea_codigo, tr.codigo AS tramo_codigo, e.descripcion, e.num_serie,
    e.fabricante, e.modelo, e.[año_fabricacion] AS anio_fabricacion, e.tiene_postdata, e.activo
    FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    LEFT JOIN dbo.PerfilesEquipo pe ON pe.perfil_id = e.perfil_id LEFT JOIN dbo.Plantas p ON p.planta_id = e.planta_id
    LEFT JOIN dbo.Areas a ON a.area_id = e.area_id LEFT JOIN dbo.Lineas l ON l.linea_id = e.linea_id
    LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = e.tramo_id`,
  TiposComponente: `SELECT x.tipo_componente_id AS id, x.codigo, x.nombre, x.es_serializado, t.codigo AS tipo_equipo_codigo, pe.codigo AS perfil_codigo
    FROM dbo.TiposComponente x LEFT JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = x.tipo_equipo_id
    LEFT JOIN dbo.PerfilesEquipo pe ON pe.perfil_id = x.perfil_id`,
  Componentes: `SELECT c.componente_id AS id, t.codigo AS tipo_componente_codigo, c.serie, c.descripcion, c.estado
    FROM dbo.Componentes c JOIN dbo.TiposComponente t ON t.tipo_componente_id = c.tipo_componente_id`,
  Personal: `SELECT p.personal_id AS id, p.codigo, r.codigo AS rol, es.codigo AS especialidad, CAST(p.usuario_id AS VARCHAR(36)) AS usuario_id, p.activo
    FROM dbo.Personal p LEFT JOIN dbo.CatalogosValores r ON r.valor_id = p.rol_valor_id
    LEFT JOIN dbo.CatalogosValores es ON es.valor_id = p.especialidad_valor_id`,
  Repuestos: `SELECT r.repuesto_id AS id, r.codigo, r.nombre, tc.codigo AS tipo_componente, r.unidad, CAST(r.tipo_equipo_id AS VARCHAR(12)) AS tipo_equipo_id,
    CAST(r.perfil_id AS VARCHAR(36)) AS perfil_id, r.codigo_sap, r.activo
    FROM dbo.Repuestos r LEFT JOIN dbo.TiposComponente tc ON tc.tipo_componente_id = r.tipo_componente_id`,
  PlanesMantenimiento: `SELECT x.plan_id AS id, CAST(x.perfil_id AS VARCHAR(36)) AS perfil_id, CAST(x.equipo_id AS VARCHAR(36)) AS equipo_id, x.base,
    x.cada_dias, x.cada_horas, CONVERT(VARCHAR(10), x.vigente_desde, 23) AS vigente_desde, CONVERT(VARCHAR(10), x.vigente_hasta, 23) AS vigente_hasta
    FROM dbo.PlanesMantenimiento x`,
  CausasParo: `SELECT c.causa_id AS id, c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM dbo.CausasParo c`,
  Balizas: `SELECT b.baliza_id AS id, RTRIM(b.mac) AS mac, b.modelo, b.pila_tipo, CONVERT(VARCHAR(10), b.pila_instalada_en, 23) AS pila_instalada_en,
    b.estado, b.pila_pct, b.es_referencia, CAST(b.lugar_id AS VARCHAR(12)) AS lugar_id FROM dbo.Balizas b`,
  Usuarios: `SELECT CAST(u.usuario_id AS VARCHAR(36)) AS id, u.username, u.nombre, u.email,
    (SELECT TOP (1) r.codigo FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = u.usuario_id ORDER BY r.codigo) AS rol_codigo,
    u.activo FROM dbo.Usuarios u`,
  ProduccionProductos: `SELECT p.producto_id AS id, p.nombre, p.espesor_mm, p.esmalte_g_m2, p.absorcion, p.activo FROM dbo.ProduccionProductos p`,
  ProduccionFormatos: `SELECT f.formato_id AS id, f.ancho_cm, f.largo_cm FROM dbo.ProduccionFormatos f`,
  Roles: `SELECT CAST(r.rol_id AS VARCHAR(36)) AS id, r.codigo, r.nombre, r.descripcion, r.activo FROM dbo.Roles r`,
};

/** Orden de las filas editables cuando no basta el id (CatalogosValores puede pasar de 500 filas) */
const ORDEN_FILAS_EDITABLES: Record<string, string> = {
  CatalogosValores: 'x.catalogo, x.orden, x.id',
  Motores: 'x.codigo', Inversores: 'x.serie', Sondas: 'x.rom',
  Equipos: 'x.codigo', PlanesMantenimiento: 'x.id DESC', Balizas: 'x.mac', Roles: 'x.codigo', Usuarios: 'x.username', ProduccionProductos: 'x.nombre', ProduccionFormatos: 'x.ancho_cm, x.largo_cm',
};

/** Filas editables (≤ 500) de una tabla 2c-2, o solo la de `id`; [] si la tabla no tiene consulta */
export async function leerFilasEditables(tabla: string, id?: number | string): Promise<Fila[]> {
  const base = Object.prototype.hasOwnProperty.call(SQL_FILAS_EDITABLES, tabla) ? SQL_FILAS_EDITABLES[tabla] : undefined;
  if (!base) return [];
  try {
    const req = new sql.Request();
    let donde = '';
    if (id !== undefined) {
      if (typeof id === 'string') req.input('id', sql.VarChar(36), id);
      else req.input('id', sql.BigInt, id);
      donde = 'WHERE x.id = @id';
    }
    const r = await req.query(`SELECT TOP (500) x.* FROM (${base}) x ${donde} ORDER BY ${Object.prototype.hasOwnProperty.call(ORDEN_FILAS_EDITABLES, tabla) ? ORDEN_FILAS_EDITABLES[tabla] : 'x.id'}`);
    return (r.recordset ?? []) as Fila[];
  } catch (err) {
    throw traducir(err);
  }
}

/** Matriz de precios: (producto, formato) de lotes con programa ∪ precios vigentes, por cada calidad, con el precio vigente hoy (Colombia) */
export const SQL_PRECIOS_MATRIZ = `
DECLARE @hoy DATE = CAST(DATEADD(HOUR, -5, SYSUTCDATETIME()) AS DATE);
WITH combos AS (
  SELECT l.producto_id, l.formato_id FROM dbo.ProduccionLotes l WHERE l.programa_id IS NOT NULL AND l.producto_id IS NOT NULL
  UNION
  SELECT p.producto_id, p.formato_id FROM dbo.PreciosProducto p WHERE p.hasta IS NULL OR p.hasta >= @hoy)
SELECT c.producto_id, c.formato_id, pr.nombre AS producto, f.codigo AS formato, cv.codigo AS calidad, cv.activo AS calidad_activa,
       v.cop_m2, v.desde, v.hasta
FROM combos c
CROSS JOIN (SELECT valor_id, codigo, orden, activo FROM dbo.CatalogosValores WHERE catalogo = 'CALIDAD_PRODUCTO') cv
LEFT JOIN dbo.ProduccionProductos pr ON pr.producto_id = c.producto_id
LEFT JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id
OUTER APPLY (SELECT TOP (1) x.cop_m2, x.desde, x.hasta FROM dbo.PreciosProducto x
             WHERE x.calidad_valor_id = cv.valor_id AND ISNULL(x.producto_id, -1) = ISNULL(c.producto_id, -1)
               AND ISNULL(x.formato_id, -1) = ISNULL(c.formato_id, -1) AND x.desde <= @hoy AND (x.hasta IS NULL OR x.hasta >= @hoy)
             ORDER BY x.desde DESC, x.precio_id DESC) v
ORDER BY CASE WHEN c.producto_id IS NULL AND c.formato_id IS NULL THEN 1 ELSE 0 END, pr.nombre, f.ancho_cm, f.largo_cm, cv.orden`;

export const leerPreciosMatriz = (): Promise<Fila[]> => ejecutarConsulta(SQL_PRECIOS_MATRIZ);

/** IVA_PCT vigente GLOBAL (texto) o null */
export async function leerIva(): Promise<string | null> {
  const f = await ejecutarConsulta(`SELECT TOP (1) valor FROM dbo.ParametrosHistorial
    WHERE clave = 'IVA_PCT' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL ORDER BY vigente_desde DESC`);
  return f.length ? String(f[0].valor) : null;
}

/** Transacción de varias filas: ejecutar(sp, parámetros) · commit · rollback (tolera una transacción ya abortada por el SP) */
export interface TransaccionSp {
  ejecutar(sp: string, parametros: Parametro[]): Promise<void>;
  commit(): Promise<void>;
  rollback(): Promise<void>;
}

export async function abrirTransaccion(): Promise<TransaccionSp> {
  const tx = new sql.Transaction();
  try {
    await tx.begin();
  } catch (err) {
    throw traducir(err);
  }
  let abierta = true;
  return {
    async ejecutar(sp, parametros) {
      try {
        const req = new sql.Request(tx);
        for (const [n, t, v] of parametros) req.input(n, t, v);
        await req.execute(sp);
      } catch (err) {
        throw traducir(err);
      }
    },
    async commit() {
      await tx.commit();
      abierta = false;
    },
    async rollback() {
      if (!abierta) return;
      abierta = false;
      try {
        await tx.rollback(); // el SP (XACT_ABORT) pudo cerrarla ya: se ignora ese error
      } catch {
        /* transacción ya revertida */
      }
    },
  };
}

/** Solo para pruebas: texto del SQL fijo de filas editables y de opciones */
export const SQL_FILAS_EDITABLES_TEST = SQL_FILAS_EDITABLES;
export const SQL_OPCIONES_TEST = SQL_OPCIONES;
