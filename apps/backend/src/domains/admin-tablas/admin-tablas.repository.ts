import sql from 'mssql';
import { resolverTabla, CLAVE_POR_SQL } from './tablas.nombres';
import { ejecutarConsulta, ejecutarSp, traducir, type Parametro } from '../admin-planta/admin-planta.db';

/*
 * Lectura de tablas de la lista blanca. El nombre de tabla llega ya validado contra la lista blanca (servicio) y
 * se pasa SIEMPRE como parámetro; el SELECT dinámico se arma dentro de T-SQL con QUOTENAME sobre nombres leídos de
 * INFORMATION_SCHEMA (esquema v2), con las columnas sensibles excluidas del propio SELECT.
 */

type Fila = Record<string, unknown>;

/** Patrones de columnas que nunca se leen (se comparan sin distinguir mayúsculas) */
export const PATRONES_SENSIBLES = ['hash', 'password', 'contrasena', 'token', 'secret', 'salt'] as const;

const FILTRO_SENSIBLE = PATRONES_SENSIBLES.map((p) => `c.COLUMN_NAME NOT LIKE '%${p}%' COLLATE Latin1_General_CI_AI`).join(' AND ');

/** Conteo aproximado (sys.partitions, index_id 0/1) de todas las tablas del esquema v2 */
export const leerConteos = async (): Promise<Fila[]> =>
  (
    await ejecutarConsulta(`
    SELECT SCHEMA_NAME(t.schema_id) + '.' + t.name AS tabla, SUM(p.rows) AS filas
    FROM sys.tables t
    JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
    GROUP BY t.schema_id, t.name`)
  )
    .map((f) => ({ ...f, tabla: CLAVE_POR_SQL[String(f.tabla).toLowerCase()] }))
    .filter((f) => f.tabla !== undefined);

/** Columnas de INFORMATION_SCHEMA en su orden, con marca de clave primaria */
export async function leerColumnas(tabla: string): Promise<Fila[]> {
  try {
    const d = resolverTabla(tabla);
    const r = await new sql.Request().input('esquema', sql.NVarChar(128), d.esquema).input('tabla', sql.NVarChar(128), d.nombre).query(`
      SELECT c.COLUMN_NAME AS nombre, c.DATA_TYPE AS tipo,
             CAST(CASE WHEN c.IS_NULLABLE = 'YES' THEN 1 ELSE 0 END AS BIT) AS nula,
             CAST(CASE WHEN EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
                                    JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc
                                      ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
                                    WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = c.TABLE_SCHEMA
                                      AND k.TABLE_NAME = c.TABLE_NAME AND k.COLUMN_NAME = c.COLUMN_NAME)
                       THEN 1 ELSE 0 END AS BIT) AS es_clave
      FROM INFORMATION_SCHEMA.COLUMNS c
      WHERE c.TABLE_SCHEMA = @esquema AND c.TABLE_NAME = @tabla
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
WHERE c.TABLE_SCHEMA = @esquema AND c.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
SELECT @orden = STRING_AGG(CAST(QUOTENAME(k.COLUMN_NAME) + N' DESC' AS nvarchar(max)), N',') WITHIN GROUP (ORDER BY k.ORDINAL_POSITION)
FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE k
JOIN INFORMATION_SCHEMA.TABLE_CONSTRAINTS tc ON tc.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND tc.TABLE_SCHEMA = k.TABLE_SCHEMA
JOIN INFORMATION_SCHEMA.COLUMNS c ON c.TABLE_SCHEMA = k.TABLE_SCHEMA AND c.TABLE_NAME = k.TABLE_NAME AND c.COLUMN_NAME = k.COLUMN_NAME
WHERE tc.CONSTRAINT_TYPE = 'PRIMARY KEY' AND k.TABLE_SCHEMA = @esquema AND k.TABLE_NAME = @tabla AND ${FILTRO_SENSIBLE};
IF @orden IS NULL
  SELECT @orden = QUOTENAME(c.COLUMN_NAME) FROM INFORMATION_SCHEMA.COLUMNS c
  WHERE c.TABLE_SCHEMA = @esquema AND c.TABLE_NAME = @tabla AND c.ORDINAL_POSITION = (
    SELECT MIN(c2.ORDINAL_POSITION) FROM INFORMATION_SCHEMA.COLUMNS c2 WHERE c2.TABLE_SCHEMA = @esquema AND c2.TABLE_NAME = @tabla);
IF @cols IS NULL RETURN;
SET @q = N'SELECT TOP (' + CAST(@limite AS nvarchar(10)) + N') ' + @cols + N' FROM ' + QUOTENAME(@esquema) + N'.' + QUOTENAME(@tabla) + N' ORDER BY ' + @orden;
EXEC sys.sp_executesql @q;`;

/** Filas en arreglos (en el orden de las columnas no sensibles) */
export async function leerFilas(tabla: string, limite: number): Promise<unknown[][]> {
  try {
    const req = new sql.Request();
    (req as unknown as { arrayRowMode: boolean }).arrayRowMode = true;
    const d = resolverTabla(tabla);
    req.input('esquema', sql.NVarChar(128), d.esquema).input('tabla', sql.NVarChar(128), d.nombre).input('limite', sql.Int, limite);
    const r = await req.query(SQL_FILAS);
    return (r.recordset ?? []) as unknown as unknown[][];
  } catch (err) {
    throw traducir(err);
  }
}

/** sistema.Parametros con el username de quien cambió; por defecto solo vigentes */
export async function leerParametros(ambito: string | null, ambitoId: string | null, todos: boolean): Promise<Fila[]> {
  try {
    const r = await new sql.Request()
      .input('ambito', sql.VarChar(16), ambito)
      .input('ambito_id', sql.VarChar(40), ambitoId)
      .input('todos', sql.Bit, todos ? 1 : 0).query(`
      SELECT h.parametro_num, h.clave, h.ambito, h.ambito_id, h.valor, h.vigente_desde, h.vigente_hasta, h.motivo,
             u.username AS cambiado_por
      FROM sistema.Parametros h
      LEFT JOIN seguridad.Usuarios u ON u.usuario_id = h.cambiado_por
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
  await ejecutarSp('sistema.guardar_parametro', [
    ['clave', sql.VarChar(80), p.clave],
    ['ambito', sql.VarChar(16), p.ambito],
    ['ambito_id', sql.VarChar(40), p.ambitoId],
    ['valor', sql.NVarChar(1000), p.valor],
    ['motivo', sql.NVarChar(300), p.motivo],
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['vigente_desde', sql.DateTime2, p.vigenteDesde],
    ['ip_origen', sql.VarChar(45), ip],
    ['sin_auditoria', sql.Bit, 0],
  ]);
}

/* ───────────── Formularios de edición. SQL fijo; los valores van como parámetros. Todo contra el esquema v2 ───────────── */

type Opc = { valor: string; etiqueta: string };

const SQL_OPCIONES: Record<string, string> = {
  plantas: `SELECT CAST(planta_num AS VARCHAR(12)) AS valor, nombre AS etiqueta FROM planta.Plantas ORDER BY planta_num`,
  sistemas_activos: `SELECT CAST(sistema_id AS VARCHAR(12)) AS valor, codigo AS etiqueta FROM planta.Sistemas WHERE activo = 1 ORDER BY numero, codigo`,
  sistemas_lineas: `SELECT CAST(sistema_id AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.Sistemas ORDER BY numero, codigo`,
  productos: `SELECT CAST(producto_id AS VARCHAR(12)) AS valor, nombre AS etiqueta FROM produccion.Productos WHERE activo = 1 ORDER BY nombre`,
  formatos: `SELECT CAST(formato_id AS VARCHAR(12)) AS valor, codigo AS etiqueta FROM produccion.Formatos ORDER BY ancho_cm, largo_cm`,
  plantas_cod: `SELECT codigo AS valor, nombre AS etiqueta FROM planta.Plantas ORDER BY planta_num`,
  plantas_cod_activas: `SELECT codigo AS valor, nombre AS etiqueta FROM planta.Plantas WHERE activa = 1 ORDER BY planta_num`,
  secciones_cod: `SELECT codigo AS valor, nombre AS etiqueta FROM planta.Secciones ORDER BY orden, codigo`,
  sistemas_cod: `SELECT codigo AS valor, 'L' + CAST(numero AS VARCHAR(10)) + N' · ' + nombre AS etiqueta FROM planta.Sistemas ORDER BY numero, codigo`,
  tramos_cod: `SELECT t.codigo AS valor, s.codigo + N' · ' + t.codigo AS etiqueta
    FROM planta.Tramos t JOIN planta.Sistemas s ON s.sistema_id = t.sistema_id ORDER BY s.numero, t.orden`,
  ubicaciones_cod: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.Ubicaciones ORDER BY codigo`,
  ubicaciones_id: `SELECT CAST(ubicacion_id AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.Ubicaciones WHERE activa = 1 ORDER BY codigo`,
  cajas_activas: `SELECT c.codigo AS valor, c.codigo AS etiqueta FROM red.Cajas c JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id WHERE c.activa = 1 ORDER BY s.numero, c.posicion`,
  tipos_equipo_grupo: `SELECT DISTINCT grupo AS valor, grupo AS etiqueta FROM planta.TiposEquipo ORDER BY grupo`,
  tipos_equipo_codigo: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.TiposEquipo ORDER BY codigo`,
  tipos_equipo_num: `SELECT CAST(tipo_equipo_num AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.TiposEquipo ORDER BY codigo`,
  modelos_inversor: `SELECT marca + N'|' + modelo AS valor, marca + N' ' + modelo AS etiqueta FROM red.ModelosInversor ORDER BY marca, modelo`,
  modelos_inversor_nombre: `SELECT DISTINCT modelo AS valor, modelo AS etiqueta FROM red.ModelosInversor ORDER BY modelo`,
  modelos_inversor_id: `SELECT CAST(modelo_inversor_id AS VARCHAR(12)) AS valor, marca + N' ' + modelo AS etiqueta FROM red.ModelosInversor ORDER BY marca, modelo`,
  variables_num: `SELECT CAST(variable_num AS VARCHAR(12)) AS valor, codigo + ISNULL(N' · ' + nombre, N'') AS etiqueta FROM red.Variables ORDER BY codigo`,
  variables_cod: `SELECT codigo AS valor, codigo + ISNULL(N' · ' + nombre, N'') AS etiqueta FROM red.Variables ORDER BY codigo`,
  inversores: `SELECT serie AS valor, serie AS etiqueta FROM red.Inversores ORDER BY serie`,
  inversores_num: `SELECT CAST(i.inversor_num AS VARCHAR(12)) AS valor, c.codigo + N' · T' + CAST(i.posicion_en_caja AS VARCHAR(3)) + N' · ' + i.serie AS etiqueta
    FROM red.Inversores i JOIN red.Cajas c ON c.caja_num = i.caja_num ORDER BY c.codigo, i.posicion_en_caja`,
  motores: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM mantenimiento.Motores ORDER BY codigo`,
  motores_id: `SELECT CAST(motor_id AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM mantenimiento.Motores WHERE activo = 1 ORDER BY codigo`,
  equipos: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.Equipos ORDER BY codigo`,
  equipos_cero: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM planta.Equipos e
    JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.grupo = 'CERO' ORDER BY e.codigo`,
  funciones_motor: `SELECT DISTINCT codigo AS valor, codigo AS etiqueta FROM mantenimiento.FuncionesMotor ORDER BY codigo`,
  funciones_motor_activas: `SELECT DISTINCT codigo AS valor, codigo AS etiqueta FROM mantenimiento.FuncionesMotor WHERE activo = 1 ORDER BY codigo`,
  sondas_activas: `SELECT CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), huella_64), 2) AS valor,
    CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), huella_64), 2) + ISNULL(N' · ' + alias, N'') AS etiqueta FROM red.Sondas WHERE estado <> 'baja' ORDER BY huella_64`,
  repuestos: `SELECT CAST(repuesto_id AS VARCHAR(12)) AS valor, codigo + N' — ' + nombre AS etiqueta FROM mantenimiento.Repuestos ORDER BY codigo`,
  repuestos_cod: `SELECT codigo AS valor, codigo + N' — ' + nombre AS etiqueta FROM mantenimiento.Repuestos WHERE activo = 1 ORDER BY codigo`,
  perfiles_tipo: `SELECT p.codigo AS valor, p.grupo + N' · ' + p.codigo AS etiqueta FROM planta.TiposEquipo p WHERE p.activo = 1 ORDER BY p.grupo, p.codigo`,
  componentes_activos: `SELECT CAST(c.componente_id AS VARCHAR(12)) AS valor, r.codigo + N' · ' + ISNULL(c.serie, N'sin serie') AS etiqueta
    FROM mantenimiento.Componentes c JOIN mantenimiento.Repuestos r ON r.repuesto_id = c.repuesto_id WHERE c.estado = 'ACTIVO' ORDER BY r.codigo, c.serie`,
  equipos_num: `SELECT CAST(equipo_num AS VARCHAR(12)) AS valor, codigo + N' · ' + nombre AS etiqueta FROM planta.Equipos WHERE activo = 1 ORDER BY codigo`,
  equipos_roles: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM planta.Equipos e
    JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.usa_roles = 1 AND e.activo = 1 ORDER BY e.codigo`,
  roles_activos: `SELECT codigo AS valor, codigo + N' · ' + nombre AS etiqueta FROM seguridad.Roles WHERE activo = 1 ORDER BY codigo`,
  usuarios_activos: `SELECT CAST(usuario_id AS VARCHAR(36)) AS valor, username AS etiqueta FROM seguridad.Usuarios WHERE activo = 1 ORDER BY username`,
  balizas_asignables: `SELECT RTRIM(mac) AS valor, RTRIM(mac) + ISNULL(N' · ' + modelo, N'') AS etiqueta FROM red.Balizas
    WHERE estado = 'ACTIVA' AND es_referencia = 0 ORDER BY mac`,
  ceros_activos: `SELECT e.codigo AS valor, e.codigo + N' · ' + e.nombre AS etiqueta FROM planta.Equipos e
    JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.grupo = 'CERO' AND e.activo = 1 ORDER BY e.codigo`,
};

/** Opciones de una lista: fuente fija ('plantas', 'sistemas_activos'…) o catálogo activo ('cat:NOMBRE') */
export async function leerOpciones(fuente: string): Promise<Opc[]> {
  try {
    const req = new sql.Request();
    let texto = SQL_OPCIONES[fuente];
    if (fuente.startsWith('cat:')) {
      req.input('catalogo', sql.VarChar(30), fuente.slice(4));
      texto = `SELECT codigo AS valor, nombre AS etiqueta FROM sistema.Catalogos WHERE catalogo = @catalogo AND activo = 1 ORDER BY orden, codigo`;
    }
    if (!texto) return [];
    const r = await req.query(texto);
    return ((r.recordset ?? []) as Fila[]).map((f) => ({ valor: String(f.valor), etiqueta: String(f.etiqueta) }));
  } catch (err) {
    throw traducir(err);
  }
}

/** Filas editables por tabla; cada consulta devuelve `id` + una columna por campo del formulario (en códigos) */
const SQL_FILAS_EDITABLES: Record<string, string> = {
  Plantas: `SELECT p.planta_num AS id, p.codigo, p.nombre, p.ciudad, p.zona_horaria, p.moneda, p.opera_24_7, p.activa AS activo
    FROM planta.Plantas p`,
  Secciones: `SELECT a.seccion_id AS id, a.codigo, p.codigo AS planta_codigo, a.nombre, a.orden, a.activa AS activo
    FROM planta.Secciones a JOIN planta.Plantas p ON p.planta_num = a.planta_num`,
  Sistemas: `SELECT l.sistema_id AS id, l.codigo, p.codigo AS planta_codigo, l.numero, l.nombre, a.codigo AS area_codigo, l.lado AS lado_codigo,
    l.centro_costo, l.tipo, l.activo
    FROM planta.Sistemas l JOIN planta.Secciones a ON a.seccion_id = l.seccion_id JOIN planta.Plantas p ON p.planta_num = a.planta_num`,
  Tramos: `SELECT t.tramo_id AS id, t.codigo, l.codigo AS linea_codigo, p.codigo AS planta_codigo, t.nombre, t.orden, t.tipo, t.longitud_m,
    t.velocidad_nominal AS velocidad_nominal_m_min, t.m_min_por_hz, t.activo
    FROM planta.Tramos t JOIN planta.Sistemas l ON l.sistema_id = t.sistema_id JOIN planta.Secciones a ON a.seccion_id = l.seccion_id
    JOIN planta.Plantas p ON p.planta_num = a.planta_num`,
  Cajas: `SELECT c.caja_num AS id, c.codigo, l.codigo AS sistema_codigo, p.codigo AS planta_codigo, c.posicion, t.codigo AS tramo_codigo,
    c.observaciones, c.riel AS guardamotor_riel, c.activa, c.mac, c.firmware, c.intervalo_envio_min
    FROM red.Cajas c JOIN planta.Sistemas l ON l.sistema_id = c.sistema_id JOIN planta.Secciones a ON a.seccion_id = l.seccion_id
    JOIN planta.Plantas p ON p.planta_num = a.planta_num LEFT JOIN planta.Tramos t ON t.tramo_id = c.tramo_id`,
  Ubicaciones: `SELECT g.ubicacion_id AS id, g.codigo, g.nombre, g.tipo AS tipo_codigo, pd.codigo AS padre_codigo, l.codigo AS linea_codigo,
    g.referencia, g.plano_x AS x_m, g.plano_y AS y_m, g.plano_ancho AS ancho_m, g.plano_largo AS alto_m, g.activa
    FROM planta.Ubicaciones g LEFT JOIN planta.Ubicaciones pd ON pd.ubicacion_id = g.padre_id LEFT JOIN planta.Sistemas l ON l.sistema_id = g.sistema_id`,
  PuntosAcceso: `SELECT a.ap_id AS id, p.codigo AS planta_codigo, a.nombre, a.bssid, a.lado AS lado_codigo, a.referencia, a.activo
    FROM red.PuntosAcceso a JOIN planta.Plantas p ON p.planta_num = a.planta_num`,
  Catalogos: `SELECT c.catalogo_id AS id, c.catalogo, c.codigo, c.nombre, c.orden, c.activo FROM sistema.Catalogos c`,
  TiposEquipo: `SELECT t.tipo_equipo_num AS id, t.codigo, t.grupo AS tipo_equipo_codigo, t.nombre, t.descripcion, t.motores_esperados, t.sondas_esperadas,
    t.inversores_esperados,
    (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo) FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = t.tipo_equipo_num AND f.activo = 1) AS funciones,
    t.es_movil, t.usa_roles, t.prefijo_codigo, t.activo
    FROM planta.TiposEquipo t`,
  Motores: `SELECT m.motor_id AS id, m.codigo, m.nombre, f.codigo AS funcion_codigo, t.grupo AS tipo_equipo_codigo, m.marca, m.modelo,
    m.fabricante, m.potencia_kw, m.rpm_nominal, m.tiene_reductor, m.corriente_nominal_a, m.voltaje_nominal_v, m.frecuencia_nominal_hz, m.polos,
    m.factor_potencia, m.eficiencia_pct, m.factor_servicio, m.placa_verificada, m.conexion, m.regimen_alterno_json, m.corriente_nominal_alt_a, m.voltaje_trabajo_v,
    m.clase_eficiencia, m.montaje, m.ip AS grado_ip, m.clase_aislamiento, m.servicio, m.rodamiento_de, m.rodamiento_nde, m.peso_kg, m.fabricado, m.activo
    FROM mantenimiento.Motores m LEFT JOIN mantenimiento.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
      AND f.tipo_equipo_num = (SELECT MIN(f2.tipo_equipo_num) FROM mantenimiento.FuncionesMotor f2 WHERE f2.funcion_motor_id = m.funcion_motor_id)
    LEFT JOIN planta.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_num`,
  FuncionesMotor: `SELECT CAST(f.tipo_equipo_num AS INT) * 1000 + f.funcion_motor_id AS id, t.codigo AS tipo_equipo_codigo, f.codigo, f.nombre, f.activo
    FROM mantenimiento.FuncionesMotor f JOIN planta.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_num`,
  ModelosInversor: `SELECT mi.modelo_inversor_id AS id, mi.marca, mi.modelo, mi.protocolo, mi.funciones_modbus, mi.baudios, mi.paridad, mi.notas, mi.activo
    FROM red.ModelosInversor mi`,
  CodigosFalla: `SELECT c.codigo_falla_id AS id, mi.marca + N'|' + mi.modelo AS modelo_inversor, c.sigla, c.descripcion, c.grupo, c.es_alarma, c.valor_registro
    FROM red.CodigosFallaInversor c JOIN red.ModelosInversor mi ON mi.modelo_inversor_id = c.modelo_inversor_id`,
  Inversores: `SELECT i.inversor_num AS id, i.serie, mi.modelo, mi.marca, i.corriente_nominal_ca, i.corriente_programada_ca AS corriente_motor_programada_ca,
    i.direccion_modbus, i.kw AS potencia_kw, i.firmware, c.codigo AS caja_codigo, i.posicion_en_caja
    FROM red.Inversores i JOIN red.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id
    JOIN red.Cajas c ON c.caja_num = i.caja_num`,
  Sondas: `SELECT s.sonda_id AS id, CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2) AS rom, s.alias FROM red.Sondas s`,
  // Mecánico
  Equipos: `SELECT e.equipo_num AS id, e.codigo, t.grupo AS tipo_equipo_codigo, e.nombre, t.codigo AS perfil_codigo,
    p.codigo AS planta_codigo, s.codigo AS sistema_codigo, tr.codigo AS tramo_codigo,
    e.serie, e.fabricante, e.modelo, e.anio_fabricacion, e.tiene_postdata, e.activo
    FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    LEFT JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id LEFT JOIN planta.Secciones a ON a.seccion_id = s.seccion_id
    LEFT JOIN planta.Plantas p ON p.planta_num = a.planta_num LEFT JOIN planta.Tramos tr ON tr.tramo_id = e.tramo_id`,
  Componentes: `SELECT c.componente_id AS id, r.codigo AS tipo_componente_codigo, c.serie, c.descripcion, c.estado
    FROM mantenimiento.Componentes c JOIN mantenimiento.Repuestos r ON r.repuesto_id = c.repuesto_id`,
  Usuarios: `SELECT CAST(u.usuario_id AS VARCHAR(36)) AS id, u.username, u.nombre, u.email,
    (SELECT TOP (1) r.codigo FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE ur.usuario_id = u.usuario_id ORDER BY r.codigo) AS rol_codigo,
    u.activo, u.personal_codigo, rp.codigo AS rol_personal, es.codigo AS especialidad
    FROM seguridad.Usuarios u LEFT JOIN sistema.Catalogos rp ON rp.catalogo_id = u.rol_personal_id LEFT JOIN sistema.Catalogos es ON es.catalogo_id = u.especialidad_id`,
  Repuestos: `SELECT r.repuesto_id AS id, r.codigo, r.nombre, g.codigo AS generico, r.unidad, r.grupo_equipo, CAST(r.tipo_equipo_num AS VARCHAR(12)) AS tipo_equipo_num,
    r.es_serializado, r.codigo_sap, r.activo
    FROM mantenimiento.Repuestos r LEFT JOIN mantenimiento.Repuestos g ON g.repuesto_id = r.generico_id`,
  PlanesMantenimiento: `SELECT x.plan_id AS id, CAST(x.tipo_equipo_num AS VARCHAR(12)) AS tipo_equipo_num, CAST(x.equipo_num AS VARCHAR(12)) AS equipo_num, x.base,
    x.cada_dias, x.cada_horas, CAST(x.variable_num AS VARCHAR(12)) AS variable_num, x.limite, x.sentido, x.duracion_min,
    CONVERT(VARCHAR(10), x.vigente_desde, 23) AS vigente_desde, CONVERT(VARCHAR(10), x.vigente_hasta, 23) AS vigente_hasta
    FROM mantenimiento.PlanesMantenimiento x`,
  CausasParo: `SELECT c.causa_id AS id, c.codigo, c.nombre, c.grupo, c.planificado, c.es_falla, c.firma, c.activo FROM bandeja.CausasParo c`,
  Balizas: `SELECT b.baliza_id AS id, RTRIM(b.mac) AS mac, b.modelo, b.pila_tipo, CONVERT(VARCHAR(10), b.pila_fecha, 23) AS pila_fecha,
    b.estado, b.pila_pct, b.es_referencia, CAST(b.ubicacion_id AS VARCHAR(12)) AS ubicacion_id FROM red.Balizas b`,
  Roles: `SELECT CAST(r.rol_id AS VARCHAR(36)) AS id, r.codigo, r.nombre, r.descripcion, r.activo FROM seguridad.Roles r`,
  ProduccionProductos: `SELECT p.producto_id AS id, p.nombre, p.activo FROM produccion.Productos p`,
  ProduccionFormatos: `SELECT f.formato_id AS id, f.ancho_cm, f.largo_cm FROM produccion.Formatos f`,
};

/** Orden de las filas editables cuando no basta el id (Catalogos puede pasar de 500 filas) */
const ORDEN_FILAS_EDITABLES: Record<string, string> = {
  Catalogos: 'x.catalogo, x.orden, x.id',
  Motores: 'x.codigo', Inversores: 'x.serie', Sondas: 'x.rom',
  Equipos: 'x.codigo', PlanesMantenimiento: 'x.id DESC', Balizas: 'x.mac', Roles: 'x.codigo', Usuarios: 'x.username', ProduccionProductos: 'x.nombre', ProduccionFormatos: 'x.ancho_cm, x.largo_cm',
};

/** Filas editables (≤ 500) de una tabla con editor, o solo la de `id`; [] si la tabla no tiene consulta */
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
  SELECT l.producto_id, l.formato_id FROM produccion.Lotes l WHERE l.programa_id IS NOT NULL AND l.producto_id IS NOT NULL
  UNION
  SELECT p.producto_id, p.formato_id FROM produccion.PreciosProducto p WHERE p.hasta IS NULL OR p.hasta >= @hoy)
SELECT c.producto_id, c.formato_id, pr.nombre AS producto, f.codigo AS formato, cv.codigo AS calidad, cv.activo AS calidad_activa,
       v.cop_m2, v.desde, v.hasta
FROM combos c
CROSS JOIN (SELECT catalogo_id, codigo, orden, activo FROM sistema.Catalogos WHERE catalogo = 'CALIDAD_PRODUCTO') cv
LEFT JOIN produccion.Productos pr ON pr.producto_id = c.producto_id
LEFT JOIN produccion.Formatos f ON f.formato_id = c.formato_id
OUTER APPLY (SELECT TOP (1) x.cop_m2, x.desde, x.hasta FROM produccion.PreciosProducto x
             WHERE x.calidad_catalogo_id = cv.catalogo_id AND ISNULL(x.producto_id, -1) = ISNULL(c.producto_id, -1)
               AND ISNULL(x.formato_id, -1) = ISNULL(c.formato_id, -1) AND x.desde <= @hoy AND (x.hasta IS NULL OR x.hasta >= @hoy)
             ORDER BY x.desde DESC, x.precio_id DESC) v
ORDER BY CASE WHEN c.producto_id IS NULL AND c.formato_id IS NULL THEN 1 ELSE 0 END, pr.nombre, f.ancho_cm, f.largo_cm, cv.orden`;

export const leerPreciosMatriz = (): Promise<Fila[]> => ejecutarConsulta(SQL_PRECIOS_MATRIZ);

/** IVA_PCT vigente GLOBAL (texto) o null */
export async function leerIva(): Promise<string | null> {
  const f = await ejecutarConsulta(`SELECT TOP (1) valor FROM sistema.Parametros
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
