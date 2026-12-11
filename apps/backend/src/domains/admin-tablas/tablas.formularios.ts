/* Tanda 2c-1 (Energía): definición de los formularios de edición. Cada campo = un parámetro del SP (sin «@»).
   Todo el SQL es fijo; los valores de la petición solo viajan como parámetros tipados de mssql. */
import sql from 'mssql';
import { ReglaError } from '../identity/identity.repository';
import type { Parametro } from '../admin-planta/admin-planta.db';
import type { CampoFormulario, Edicion, ValoresFila } from './admin-tablas.types';

/** Tipo SQL del parámetro: int · guid · bit · date · varchar:N · nvarchar:N · dec:P:S */
export interface CampoDef extends CampoFormulario {
  sql: string;
  /** Fuente de opciones leídas de la base (repositorio.leerOpciones) */
  fuente?: string;
  /** 2c-2: '' (cadena vacía enviada) se manda tal cual al SP, que lo entiende como «desligar»; ausente/null = sin cambio */
  vacioDesliga?: boolean;
  /** 2c-3: '' (cadena vacía enviada) se manda al SP como este valor (p. ej. -1 = quitar el lugar); ausente/null = sin cambio */
  vacioValor?: number | string;
  /** 2c-3: rango entero permitido para tipo 'numero' con sql 'int' */
  min?: number;
  max?: number;
}

export interface FormularioDef {
  tabla: string;
  edicion: Edicion;
  sp: string;
  campos: CampoDef[];
  /** Parámetro del SP que lleva el :id del PUT (solo VAE) */
  idParam?: string;
  /** 2c-2: el PUT lee la fila por :id (repo.leerFilasEditables) y toma de ella los campos `clave`; el cuerpo no los cambia */
  porFila?: boolean;
  /** 2c-2: el SP además recibe @planta_codigo (de la fila) aunque no sea un campo del formulario */
  plantaDeFila?: boolean;
  /** Nombre del parámetro del motivo (por defecto «motivo»; sp_vx_equipo_mover lo recibe como «nota») */
  motivoParam?: string;
  /** 2c-3: elige el SP y los parámetros de campo según los valores de la fila (p. ej. asignar o retirar caja) */
  spSegun?: (params: Parametro[]) => { sp: string; params: Parametro[] };
}

const LISTA_FIJA = (valores: string[]) => valores.map((v) => ({ valor: v, etiqueta: v }));
const fecha = (nombre: string, etiqueta: string, obligatorio: boolean, ayuda?: string): CampoDef => ({ nombre, etiqueta, tipo: 'fecha', obligatorio, sql: 'date', ...(ayuda ? { ayuda } : {}) });
const fuenteTexto: CampoDef = { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'texto', obligatorio: true, sql: 'nvarchar:300' };
const estimado: CampoDef = { nombre: 'es_estimado', etiqueta: 'Estimado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' };
const plantaOpc = (obligatorio: boolean): CampoDef => ({ nombre: 'planta_id', etiqueta: 'Planta', tipo: 'lista', obligatorio, sql: 'guid', fuente: 'plantas' });
const num = (nombre: string, etiqueta: string, obligatorio: boolean, p: number, s: number, ayuda?: string): CampoDef =>
  ({ nombre, etiqueta, tipo: 'numero', obligatorio, sql: `dec:${p}:${s}`, ...(ayuda ? { ayuda } : {}) });

const txt = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'texto', obligatorio, sql: spec, ...extra });
const lista = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, fuente: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'lista', obligatorio, sql: spec, fuente, ...extra });
const ent = (nombre: string, etiqueta: string, obligatorio: boolean, spec: string, extra: Partial<CampoDef> = {}): CampoDef =>
  ({ nombre, etiqueta, tipo: 'numero', obligatorio, sql: spec, ...extra });
const bool = (nombre: string, etiqueta: string): CampoDef => ({ nombre, etiqueta, tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' });
const plantaCod: CampoDef = lista('planta_codigo', 'Planta', false, 'varchar:20', 'plantas_cod', { clave: true });

export const FORMULARIOS: Record<string, FormularioDef> = {
  MedidoresEnergia: {
    tabla: 'MedidoresEnergia', edicion: 'VAE', sp: 'dbo.sp_vx_medidor_guardar', idParam: 'medidor_id',
    campos: [
      { nombre: 'codigo', etiqueta: 'Código', tipo: 'texto', obligatorio: true, sql: 'varchar:20' },
      { nombre: 'alcance', etiqueta: 'Alcance', tipo: 'lista', obligatorio: true, sql: 'varchar:6', opciones: LISTA_FIJA(['LINEA', 'AREA', 'PLANTA']) },
      plantaOpc(false),
      { nombre: 'linea_id', etiqueta: 'Línea', tipo: 'lista', obligatorio: false, sql: 'guid', fuente: 'lineas' },
      { nombre: 'area_id', etiqueta: 'Área', tipo: 'lista', obligatorio: false, sql: 'guid', fuente: 'areas' },
      { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' },
    ],
  },
  LecturasMedidorEnergia: {
    tabla: 'LecturasMedidorEnergia', edicion: 'H', sp: 'dbo.sp_vx_medidor_lectura_registrar',
    campos: [
      { nombre: 'medidor_id', etiqueta: 'Medidor', tipo: 'lista', obligatorio: true, sql: 'int', fuente: 'medidores' },
      fecha('periodo_desde', 'Periodo desde', true),
      fecha('periodo_hasta', 'Periodo hasta', true),
      num('kwh', 'kWh', true, 12, 1),
      { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'lista', obligatorio: true, sql: 'varchar:10', opciones: LISTA_FIJA(['CONTADOR', 'FACTURA', 'MINADO']) },
    ],
  },
  TarifasEnergia: {
    tabla: 'TarifasEnergia', edicion: 'H', sp: 'dbo.sp_vx_tarifa_energia_guardar',
    campos: [
      plantaOpc(true),
      { nombre: 'franja', etiqueta: 'Franja', tipo: 'lista', obligatorio: false, sql: 'varchar:30', fuente: 'cat:FRANJA_TARIFA', porDefecto: 'UNICA' },
      num('cop_kwh', 'COP/kWh', true, 10, 2),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, estimado,
    ],
  },
  CostosUnitarios: {
    tabla: 'CostosUnitarios', edicion: 'H', sp: 'dbo.sp_vx_costo_unitario_guardar',
    campos: [
      { nombre: 'concepto', etiqueta: 'Concepto', tipo: 'lista', obligatorio: true, sql: 'varchar:30', fuente: 'cat:CONCEPTO_COSTO' },
      num('valor_cop', 'Valor COP', false, 12, 2, 'valor único o rango mínimo–máximo'),
      num('valor_min_cop', 'Mínimo COP', false, 12, 2, 'valor único o rango mínimo–máximo'),
      num('valor_max_cop', 'Máximo COP', false, 12, 2, 'valor único o rango mínimo–máximo'),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, estimado, plantaOpc(false),
    ],
  },
  PreciosProducto: {
    tabla: 'PreciosProducto', edicion: 'H', sp: 'dbo.sp_vx_precio_producto_guardar',
    campos: [
      { nombre: 'producto_id', etiqueta: 'Producto', tipo: 'lista', obligatorio: false, sql: 'int', fuente: 'productos' },
      { nombre: 'formato_id', etiqueta: 'Formato', tipo: 'lista', obligatorio: false, sql: 'int', fuente: 'formatos' },
      { nombre: 'calidad', etiqueta: 'Calidad', tipo: 'lista', obligatorio: true, sql: 'varchar:30', fuente: 'cat:CALIDAD_PRODUCTO' },
      num('cop_m2', 'COP/m² (sin IVA)', true, 12, 2),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, estimado,
    ],
  },
  PreciosRepuesto: {
    tabla: 'PreciosRepuesto', edicion: 'H', sp: 'dbo.sp_vx_precio_repuesto_guardar',
    campos: [
      { nombre: 'repuesto_id', etiqueta: 'Repuesto', tipo: 'lista', obligatorio: true, sql: 'int', fuente: 'repuestos' },
      num('cop_unidad', 'COP/unidad', true, 12, 2),
      fecha('desde', 'Desde', true),
      fecha('hasta', 'Hasta', false, 'vacío = vigencia abierta'),
      fuenteTexto, plantaOpc(false),
    ],
  },
  // ───── Tanda 2c-2 (Planta): los SP se identifican por códigos; el PUT toma las claves de la fila (porFila) ─────
  Plantas: {
    tabla: 'Plantas', edicion: 'VAE', sp: 'dbo.sp_vx_planta_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('ciudad', 'Ciudad', false, 'nvarchar:80'),
      txt('descripcion', 'Descripción', false, 'nvarchar:300'),
      txt('zona_horaria', 'Zona horaria', false, 'varchar:40'),
      txt('moneda', 'Moneda', false, 'varchar:3'),
      bool('opera_24_7', 'Opera 24/7'),
      bool('activo', 'Activo'),
    ],
  },
  Areas: {
    tabla: 'Areas', edicion: 'VAE', sp: 'dbo.sp_vx_area_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      { ...plantaCod },
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('descripcion', 'Descripción', false, 'nvarchar:300'),
      bool('activo', 'Activo'),
      bool('tiene_totalizador', 'Tiene totalizador'),
    ],
  },
  Lineas: {
    tabla: 'Lineas', edicion: 'VAE', sp: 'dbo.sp_vx_linea_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      { ...plantaCod },
      ent('numero', 'Número', false, 'tinyint', { ayuda: 'vacío = el siguiente de la planta' }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('area_codigo', 'Área', false, 'varchar:30', 'areas_cod'),
      lista('lado_codigo', 'Lado', false, 'varchar:30', 'cat:LADO_PLANTA'),
      txt('centro_costo', 'Centro de costo', false, 'varchar:20'),
      txt('descripcion', 'Descripción', false, 'nvarchar:300'),
      bool('activo', 'Activo'),
    ],
  },
  TramosLinea: {
    tabla: 'TramosLinea', edicion: 'VAE', sp: 'dbo.sp_vx_tramo_guardar', porFila: true, plantaDeFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      lista('linea_codigo', 'Línea', true, 'varchar:30', 'lineas_cod', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      ent('orden', 'Orden', false, 'smallint', { ayuda: 'vacío = el siguiente de la línea' }),
      txt('proceso', 'Proceso', false, 'nvarchar:60'),
      num('longitud_m', 'Longitud (m)', false, 7, 2),
      num('velocidad_nominal_m_min', 'Velocidad nominal (m/min)', false, 6, 2),
      num('m_min_por_hz', 'm/min por Hz', false, 8, 4, 'vacío = velocidad ÷ frecuencia nominal de la línea'),
      bool('activo', 'Activo'),
    ],
  },
  CajasInversores: {
    tabla: 'CajasInversores', edicion: 'VAE', sp: 'dbo.sp_vx_caja_guardar', porFila: true, plantaDeFila: true,
    campos: [
      lista('linea_codigo', 'Línea', true, 'varchar:30', 'lineas_cod', { clave: true }),
      ent('posicion', 'Posición', true, 'tinyint', { clave: true }),
      ent('tomas', 'Tomas', false, 'tinyint', { ayuda: 'tomas activas de la caja' }),
      lista('tramo_codigo', 'Tramo', false, 'varchar:20', 'tramos_cod', { ayuda: 'vacío = sin tramo', vacioDesliga: true }),
      txt('ubicacion', 'Ubicación', false, 'nvarchar:200'),
      txt('observaciones', 'Observaciones', false, 'nvarchar:500'),
      txt('guardamotor_riel', 'Guardamotor / riel', false, 'nvarchar:40'),
      bool('activa', 'Activa'),
    ],
  },
  Lugares: {
    tabla: 'Lugares', edicion: 'VAE', sp: 'dbo.sp_vx_lugar_guardar', idParam: 'lugar_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('tipo_codigo', 'Tipo', true, 'varchar:30', 'cat:TIPO_LUGAR'),
      lista('padre_codigo', 'Dentro de', false, 'varchar:20', 'lugares_cod', { ayuda: 'vacío = sin padre', vacioDesliga: true }),
      lista('linea_codigo', 'Línea', false, 'varchar:30', 'lineas_cod', { vacioDesliga: true }),
      txt('caja_codigo', 'Caja', false, 'varchar:8', { vacioDesliga: true }),
      lista('tramo_codigo', 'Tramo', false, 'varchar:20', 'tramos_cod', { vacioDesliga: true }),
      txt('referencia', 'Referencia', false, 'nvarchar:200'),
      num('x_m', 'X (m)', false, 7, 2), num('y_m', 'Y (m)', false, 7, 2),
      num('ancho_m', 'Ancho (m)', false, 7, 2), num('alto_m', 'Alto (m)', false, 7, 2),
      bool('activa', 'Activa'),
    ],
  },
  UbicacionesActivo: {
    tabla: 'UbicacionesActivo', edicion: 'H', sp: 'dbo.sp_vx_equipo_mover', motivoParam: 'nota',
    campos: [
      { nombre: 'tipo_activo', etiqueta: 'Tipo de activo', tipo: 'lista', obligatorio: true, sql: 'varchar:10', opciones: LISTA_FIJA(['EQUIPO', 'NODO', 'CAJA', 'COMPONENTE']) },
      txt('activo_id', 'Activo', true, 'varchar:40', { ayuda: 'código del equipo o la caja, MAC del nodo o GUID' }),
      lista('lugar_id', 'Lugar', true, 'int', 'lugares_id'),
      { nombre: 'fuente', etiqueta: 'Fuente', tipo: 'lista', obligatorio: false, sql: 'varchar:7', opciones: LISTA_FIJA(['MANUAL', 'BALIZA', 'SONDA']), porDefecto: 'MANUAL' },
      fecha('desde', 'Desde', false, 'vacío = ahora'),
      ent('confianza_pct', 'Confianza (%)', false, 'tinyint', { ayuda: 'obligatoria si la fuente es BALIZA o SONDA (0–100)' }),
      txt('inversor_serie', 'Serie del inversor', false, 'varchar:50', { ayuda: 'solo si el lugar es una caja' }),
      ent('toma_numero', 'Número de toma', false, 'tinyint', { ayuda: 'solo si el lugar es una caja' }),
    ],
  },
  // ───── Tanda 2c-3 (Red) ─────
  Nodos: {
    tabla: 'Nodos', edicion: 'VAE', sp: 'dbo.sp_vx_nodo_registrar_editar', porFila: true,
    campos: [
      txt('mac', 'MAC', true, 'varchar:17', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      { nombre: 'tipo', etiqueta: 'Tipo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['CAJA', 'PILOTO', 'RECEPTOR_BANCO']) },
      fecha('fecha_instalacion', 'Fecha de instalación', false, 'vacío = hoy al registrar'),
      ent('intervalo_envio_min', 'Intervalo de envío (min)', false, 'int', { min: 1, max: 1440, ayuda: 'de 1 a 1440; vacío = parámetro INTERVALO_REGISTRO_MIN' }),
      lista('dispositivo_codigo', 'Dispositivo', false, 'varchar:50', 'dispositivos_nodo'),
      lista('lugar_id', 'Lugar', false, 'int', 'lugares_id', { ayuda: 'vacío = quitar el lugar al editar', vacioValor: -1 }),
    ],
  },
  AsignacionNodoCaja: {
    tabla: 'AsignacionNodoCaja', edicion: 'H', sp: 'dbo.sp_vx_nodo_asignar_caja',
    campos: [
      lista('mac', 'Nodo', true, 'varchar:17', 'nodos_caja'),
      lista('caja_codigo', 'Caja', false, 'varchar:8', 'cajas_activas', { ayuda: 'vacío = retirar el nodo de su caja' }),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false' },
    ],
    spSegun: (params) => {
      const caja = params.find((p) => p[0] === 'caja_codigo')?.[2];
      if (caja == null || caja === '') return { sp: 'dbo.sp_vx_nodo_retirar_caja', params: params.filter((p) => p[0] === 'mac') };
      return { sp: 'dbo.sp_vx_nodo_asignar_caja', params };
    },
  },
  PuntosAcceso: {
    tabla: 'PuntosAcceso', edicion: 'VAE', sp: 'dbo.sp_vx_punto_acceso_guardar', porFila: true,
    campos: [
      { ...plantaCod },
      txt('nombre', 'Nombre', true, 'varchar:20', { clave: true }),
      txt('bssid', 'BSSID', false, 'varchar:17'),
      lista('lado_codigo', 'Lado', false, 'varchar:30', 'cat:LADO_PLANTA'),
      txt('referencia', 'Referencia', false, 'nvarchar:200'),
      bool('activo', 'Activo'),
    ],
  },
  // ───── Tanda 2c-4 (Parámetros y catálogos): SP por código; el PUT toma las claves de la fila (porFila) ─────
  CatalogosValores: {
    tabla: 'CatalogosValores', edicion: 'VAE', sp: 'dbo.sp_vx_catalogo_valor_guardar', porFila: true,
    campos: [
      txt('catalogo', 'Catálogo', true, 'varchar:30', { clave: true, ayuda: 'LADO_PLANTA, TIPO_LUGAR…; uno nuevo nace con su primer valor' }),
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      ent('orden', 'Orden', false, 'smallint', { ayuda: 'vacío = el siguiente' }),
      bool('activo', 'Activo'),
    ],
  },
  TiposEquipo: {
    tabla: 'TiposEquipo', edicion: 'VAE', sp: 'dbo.sp_vx_tipo_equipo_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('descripcion', 'Descripción', false, 'nvarchar:300'),
      { nombre: 'es_movil', etiqueta: 'Es móvil', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' }, // DEFAULT de tabla = 1 (V018)
      { nombre: 'usa_roles', etiqueta: 'Usa roles', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false' }, // DEFAULT de tabla = 0 (V018)
      txt('prefijo_codigo', 'Prefijo de código', false, 'varchar:10'),
      bool('activo', 'Activo'),
    ],
  },
  PerfilesEquipo: {
    tabla: 'PerfilesEquipo', edicion: 'VAE', sp: 'dbo.sp_vx_perfil_equipo_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      lista('tipo_equipo_codigo', 'Tipo de equipo', true, 'varchar:30', 'tipos_equipo', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      txt('descripcion', 'Descripción', false, 'nvarchar:500'),
      ent('motores_esperados', 'Motores esperados', false, 'tinyint'),
      ent('sondas_esperadas', 'Sondas esperadas', false, 'tinyint'),
      ent('tomas_esperadas', 'Tomas esperadas', false, 'tinyint'),
      txt('funciones', 'Funciones', false, 'varchar:400', { ayuda: 'códigos de FuncionesMotor separados por coma; si se envía reemplaza las del perfil' }),
      bool('activo', 'Activo'),
    ],
  },
};

const GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const vacio = (v: unknown) => v === undefined || v === null || (typeof v === 'string' && v.trim() === '');

function tipoSql(spec: string): sql.ISqlType {
  const [t, a, b] = spec.split(':');
  switch (t) {
    case 'int': return sql.Int();
    case 'tinyint': return sql.TinyInt();
    case 'smallint': return sql.SmallInt();
    case 'guid': return sql.UniqueIdentifier();
    case 'bit': return sql.Bit();
    case 'date': return sql.Date();
    case 'varchar': return sql.VarChar(Number(a));
    case 'nvarchar': return sql.NVarChar(Number(a));
    default: return sql.Decimal(Number(a), Number(b));
  }
}

/** Convierte y valida un valor; lanza ReglaError 400 con el nombre en español del campo */
function convertir(c: CampoDef, v: unknown): unknown {
  const [t, a, b] = c.sql.split(':');
  const malo = (m: string) => new ReglaError(400, `${c.etiqueta}: ${m}`);
  if (c.tipo === 'booleano') {
    if (typeof v === 'boolean') return v;
    if (v === 'true' || v === 1) return true;
    if (v === 'false' || v === 0) return false;
    throw malo('debe ser sí o no.');
  }
  if (c.tipo === 'numero' && t === 'int') {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    const mn = c.min ?? 0, mx = c.max ?? 2147483647;
    if (!Number.isInteger(n) || n < mn || n > mx) throw malo(`debe ser un entero entre ${mn} y ${mx}.`);
    return n;
  }
  if (c.tipo === 'numero' && (t === 'tinyint' || t === 'smallint')) {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    const max = t === 'tinyint' ? 255 : 32767;
    if (!Number.isInteger(n) || n < 0 || n > max) throw malo(`debe ser un entero entre 0 y ${max}.`);
    return n;
  }
  if (c.tipo === 'numero') {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    if (!Number.isFinite(n)) throw malo('debe ser un número.');
    if (Math.abs(n) >= 10 ** (Number(a) - Number(b))) throw malo('el número es demasiado grande.');
    return n;
  }
  if (c.tipo === 'fecha') {
    const s = typeof v === 'string' ? v.trim() : '';
    const d = /^\d{4}-\d{2}-\d{2}$/.test(s) ? new Date(`${s}T00:00:00Z`) : null;
    if (!d || Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) throw malo("debe ser una fecha 'AAAA-MM-DD'.");
    return d;
  }
  const s = typeof v === 'string' ? v.trim() : typeof v === 'number' ? String(v) : '';
  if (!s) throw malo('valor no válido.');
  if (c.tipo === 'lista' && c.opciones && !c.opciones.some((o) => o.valor === s)) throw malo('opción no válida.');
  if (t === 'guid') { if (!GUID.test(s)) throw malo('opción no válida.'); return s; }
  if (t === 'int') { if (!/^\d{1,9}$/.test(s)) throw malo('opción no válida.'); return Number(s); }
  if ((t === 'varchar' || t === 'nvarchar') && s.length > Number(a)) throw malo(`es demasiado largo (máximo ${a} caracteres).`);
  return s;
}

/** Valida una fila contra la definición y arma los parámetros del SP (sin actor, ip ni motivo) */
export function validarFilaTabla(def: FormularioDef, valores: unknown): Parametro[] {
  if (valores === null || typeof valores !== 'object' || Array.isArray(valores)) throw new ReglaError(400, 'La fila no es válida.');
  const v = valores as ValoresFila;
  const conocidos = new Set(def.campos.map((c) => c.nombre));
  const raro = Object.keys(v).find((k) => !conocidos.has(k));
  if (raro) throw new ReglaError(400, `Campo desconocido: ${raro}.`);
  const out: Parametro[] = [];
  for (const c of def.campos) {
    let crudo: unknown = v[c.nombre];
    if (vacio(crudo)) {
      if (c.porDefecto != null) crudo = c.porDefecto;
      else if (c.obligatorio) throw new ReglaError(400, `${c.etiqueta}: es obligatorio.`);
      else if (c.vacioValor !== undefined && typeof crudo === 'string') { out.push([c.nombre, tipoSql(c.sql), c.vacioValor]); continue; }
      else if (c.vacioDesliga && typeof crudo === 'string') { out.push([c.nombre, tipoSql(c.sql), '']); continue; }
      else { out.push([c.nombre, tipoSql(c.sql), null]); continue; }
    }
    out.push([c.nombre, tipoSql(c.sql), convertir(c, crudo)]);
  }
  return out;
}

/** Motivo: trim ≥ 10 y ≤ 300 */
export function validarMotivo(m: unknown): string {
  const motivo = typeof m === 'string' ? m.trim() : '';
  if (motivo.length < 10) throw new ReglaError(400, 'El motivo debe tener al menos 10 caracteres.');
  if (motivo.length > 300) throw new ReglaError(400, 'El motivo es demasiado largo (máximo 300 caracteres).');
  return motivo;
}
