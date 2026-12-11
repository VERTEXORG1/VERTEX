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
  /** 2c-5: '' y también null/ausente se mandan como '' (con vacioDesliga): «retirar» en un historial */
  nuloDesliga?: boolean;
  /** 2c-5: el valor 'marca|modelo' (exactamente un '|') se parte en los parámetros @marca y @modelo; el campo no es parámetro */
  marcaModelo?: boolean;
  /** 2c-6: el campo solo viaja al agregar (POST); en el PUT se ignora (rol, principal, dueño y base del plan) */
  soloAlAgregar?: boolean;
  /** 2c-6: el campo solo viaja al editar (PUT); en el POST se ignora */
  soloAlEditar?: boolean;
  /** 2c-8: fecha 'AAAA-MM-DD' = día de Colombia; se manda como datetime2 'AAAA-MM-DDT05:00:00' UTC (sql 'datetime2') */
  fechaColombia?: boolean;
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
  /** 2c-5: igual que spSegun pero para el PUT (editar); si falta, el PUT usa `sp` */
  spEditarSegun?: (params: Parametro[]) => { sp: string; params: Parametro[] };
  /** 2c-6: el SP no recibe @motivo: el motivo se pide y se valida igual, pero no viaja (hoy ninguna tabla lo usa) */
  sinMotivo?: boolean;
  /** F07: tabla VAE sin alta desde Tablas (Usuarios): el POST responde 405 */
  sinAlta?: boolean;
  /** 2c-6: el POST añade @planta_codigo = la única planta activa (si hay linea_codigo y no hay una sola, 400) */
  plantaUnica?: boolean;
  /** 2c-8: parámetros fijos que el POST añade siempre (p. ej. @origen = 'MANUAL'); no son campos del formulario */
  fijos?: Parametro[];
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

  // ───── Tanda 2c-5 (Eléctrico) ─────
  Motores: {
    tabla: 'Motores', edicion: 'VAE', sp: 'dbo.sp_vx_motor_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('funcion_codigo', 'Función', true, 'varchar:20', 'funciones_motor'),
      lista('tipo_equipo_codigo', 'Tipo de equipo', false, 'varchar:30', 'tipos_equipo', { ayuda: 'solo si la función existe en varios tipos' }),
      txt('marca', 'Marca', false, 'nvarchar:40'),
      txt('modelo', 'Modelo', false, 'nvarchar:100'),
      txt('fabricante', 'Fabricante', false, 'nvarchar:100'),
      num('potencia_kw', 'Potencia (kW)', false, 8, 3),
      num('rpm_nominal', 'RPM nominal', false, 8, 2),
      { nombre: 'tiene_reductor', etiqueta: 'Tiene reductor', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      num('corriente_nominal_a', 'Corriente nominal (A)', false, 6, 2),
      ent('voltaje_nominal_v', 'Voltaje nominal (V)', false, 'smallint'),
      num('frecuencia_nominal_hz', 'Frecuencia nominal (Hz)', false, 4, 1),
      ent('polos', 'Polos', false, 'tinyint'),
      num('factor_potencia', 'Factor de potencia', false, 3, 2),
      num('eficiencia_pct', 'Eficiencia (%)', false, 4, 1),
      num('factor_servicio', 'Factor de servicio', false, 3, 2),
      { nombre: 'placa_verificada', etiqueta: 'Placa verificada', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'exige la corriente nominal' },
      { nombre: 'conexion', etiqueta: 'Conexión', tipo: 'lista', obligatorio: false, sql: 'varchar:4', opciones: LISTA_FIJA(['Y', 'D', 'D_Y']) },
      num('corriente_nominal_alt_a', 'Corriente nominal alterna (A)', false, 6, 2),
      ent('voltaje_trabajo_v', 'Voltaje de trabajo (V)', false, 'smallint'),
      txt('clase_eficiencia', 'Clase de eficiencia', false, 'varchar:4'),
      txt('montaje', 'Montaje', false, 'varchar:12'),
      txt('grado_ip', 'Grado IP', false, 'varchar:4'),
      txt('clase_aislamiento', 'Clase de aislamiento', false, 'varchar:1'),
      txt('servicio', 'Servicio', false, 'varchar:8'),
      txt('rodamiento_de', 'Rodamiento DE', false, 'varchar:20'),
      txt('rodamiento_nde', 'Rodamiento NDE', false, 'varchar:20'),
      num('peso_kg', 'Peso (kg)', false, 5, 1),
      txt('fabricado', 'Fabricado', false, 'varchar:7', { ayuda: 'aaaa-mm' }),
      bool('activo', 'Activo'),
    ],
  },
  FuncionesMotor: {
    tabla: 'FuncionesMotor', edicion: 'VAE', sp: 'dbo.sp_vx_funcion_motor_guardar', porFila: true,
    campos: [
      lista('tipo_equipo_codigo', 'Tipo de equipo', true, 'varchar:30', 'tipos_equipo', { clave: true }),
      txt('codigo', 'Código', true, 'varchar:20', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:60'),
      bool('activo', 'Activo'),
    ],
  },
  ModelosInversor: {
    tabla: 'ModelosInversor', edicion: 'VAE', sp: 'dbo.sp_vx_modelo_inversor_guardar', porFila: true,
    campos: [
      txt('marca', 'Marca', true, 'nvarchar:60', { clave: true }),
      txt('modelo', 'Modelo', true, 'nvarchar:60', { clave: true }),
      { nombre: 'protocolo', etiqueta: 'Protocolo', tipo: 'lista', obligatorio: false, sql: 'varchar:12', opciones: LISTA_FIJA(['MODBUS_RTU', 'MODBUS_TCP', 'OTRO']), ayuda: 'obligatorio al crear' },
      txt('funciones_modbus', 'Funciones Modbus', false, 'varchar:20'),
      ent('baudios', 'Baudios', false, 'int', { min: 1, max: 4000000 }),
      { nombre: 'paridad', etiqueta: 'Paridad', tipo: 'lista', obligatorio: false, sql: 'varchar:1', opciones: LISTA_FIJA(['N', 'E', 'O']) },
      txt('notas', 'Notas', false, 'nvarchar:300'),
      bool('activo', 'Activo'),
    ],
  },
  MapaRegistrosInversor: {
    tabla: 'MapaRegistrosInversor', edicion: 'H', sp: 'dbo.sp_vx_mapa_registros_guardar',
    campos: [
      lista('modelo_inversor', 'Modelo de inversor', true, 'nvarchar:121', 'modelos_inversor', { marcaModelo: true }),
      lista('variable_codigo', 'Variable', true, 'varchar:60', 'variables_cod'),
      txt('registro', 'Registro', false, 'varchar:12', { ayuda: 'obligatorio al crear (p. ej. U1-03 o 0x0031)' }),
      txt('registro_alto', 'Registro alto', false, 'varchar:12'),
      { nombre: 'tipo_dato', etiqueta: 'Tipo de dato', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['UINT16', 'INT16', 'UINT32', 'BITS']) },
      num('escala', 'Escala', false, 12, 6),
      txt('columna_lectura', 'Columna de lectura', false, 'nvarchar:128'),
      { nombre: 'confirmado', etiqueta: 'Confirmado', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
  },
  CodigosFallaInversor: {
    tabla: 'CodigosFallaInversor', edicion: 'VAE', sp: 'dbo.sp_vx_codigo_falla_guardar', porFila: true,
    campos: [
      lista('modelo_inversor', 'Modelo de inversor', true, 'nvarchar:121', 'modelos_inversor', { marcaModelo: true, clave: true }),
      txt('sigla', 'Sigla', true, 'varchar:8', { clave: true }),
      txt('descripcion', 'Descripción', false, 'nvarchar:200', { ayuda: 'obligatoria al crear' }),
      { nombre: 'grupo', etiqueta: 'Grupo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['SOBRECORRIENTE', 'TENSION', 'TERMICA', 'SOBRECARGA', 'COMUNICACION', 'OTRA']), ayuda: 'obligatorio al crear' },
      { nombre: 'es_alarma', etiqueta: 'Es alarma', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      ent('valor_registro', 'Valor del registro', false, 'smallint'),
    ],
  },
  Inversores: {
    tabla: 'Inversores', edicion: 'VAE', sp: 'dbo.sp_vx_inversor_registrar', porFila: true,
    campos: [
      txt('serie', 'Serie', true, 'varchar:50', { clave: true }),
      lista('modelo', 'Modelo', true, 'nvarchar:100', 'modelos_inversor_nombre'),
      txt('marca', 'Marca', false, 'nvarchar:60', { ayuda: 'solo para desambiguar si el modelo existe en varias marcas' }),
      ent('corriente_nominal_ca', 'Corriente nominal CA (A)', false, 'smallint'),
      ent('corriente_motor_programada_ca', 'Corriente de motor programada CA (A)', false, 'smallint'),
      ent('direccion_modbus', 'Dirección Modbus', false, 'tinyint', { min: 1, max: 247 }),
      num('potencia_kw', 'Potencia (kW)', false, 6, 2),
      txt('firmware', 'Firmware', false, 'varchar:20'),
      lista('motor_codigo', 'Motor de tramo', false, 'varchar:30', 'motores', { ayuda: 'vacío = desligar el motor', vacioDesliga: true }),
    ],
  },
  UmbralesInversor: {
    tabla: 'UmbralesInversor', edicion: 'H', sp: 'dbo.sp_vx_umbral_inversor_guardar',
    // 11/12: la fila muestra modelo e inversor a la vez; el SP rechaza los dos juntos → solo viaja el del ámbito
    spSegun: (p) => {
      const ambito = p.find((x) => x[0] === 'ambito')?.[2];
      const fuera = ambito === 'INVERSOR' ? 'modelo_inversor_id' : ambito === 'MODELO' ? 'inversor_id' : null;
      return { sp: 'dbo.sp_vx_umbral_inversor_guardar', params: p.map((x) => (x[0] === fuera ? ([x[0], x[1], null] as typeof x) : x)) };
    },
    campos: [
      { nombre: 'ambito', etiqueta: 'Ámbito', tipo: 'lista', obligatorio: true, sql: 'varchar:8', opciones: LISTA_FIJA(['MODELO', 'INVERSOR']) },
      lista('variable_codigo', 'Variable', true, 'varchar:50', 'variables_cod'),
      lista('modelo_inversor_id', 'Modelo de inversor', false, 'smallint', 'modelos_inversor_id', { ayuda: 'si el ámbito es MODELO' }),
      lista('inversor_id', 'Inversor', false, 'guid', 'inversores_id', { ayuda: 'si el ámbito es INVERSOR' }),
      num('umbral_min', 'Umbral mínimo', false, 18, 6),
      num('umbral_max', 'Umbral máximo', false, 18, 6),
      { nombre: 'habilitado', etiqueta: 'Habilitado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'true' },
      num('umbral_paro', 'Umbral de paro', false, 18, 6, 'vacío = solo aviso'),
      num('histeresis', 'Histéresis', false, 18, 6),
    ],
  },
  Sondas: {
    tabla: 'Sondas', edicion: 'VAE', sp: 'dbo.sp_vx_sonda_registrar', porFila: true,
    campos: [
      txt('rom', 'ROM', true, 'varchar:16', { clave: true, ayuda: '16 caracteres hexadecimales' }),
      txt('alias', 'Alias', false, 'nvarchar:100'),
      { nombre: 'dar_de_baja', etiqueta: 'Dar de baja', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false', ayuda: 'en una sonda existente: dar de baja en vez de editar el alias' },
    ],
    // POST: registrar (sin dar_de_baja; el SP no recibe ese campo)
    spSegun: (params) => {
      if (params.find((p) => p[0] === 'dar_de_baja')?.[2] === true) throw new ReglaError(400, 'Una sonda nueva no puede registrarse dada de baja.');
      return { sp: 'dbo.sp_vx_sonda_registrar', params: params.filter((p) => p[0] !== 'dar_de_baja') };
    },
    // PUT: dar_de_baja → sp_vx_sonda_baja (solo rom); si no → sp_vx_sonda_editar (rom, alias). La fila nunca se borra
    spEditarSegun: (params) => {
      if (params.find((p) => p[0] === 'dar_de_baja')?.[2] === true) return { sp: 'dbo.sp_vx_sonda_baja', params: params.filter((p) => p[0] === 'rom') };
      return { sp: 'dbo.sp_vx_sonda_editar', params: params.filter((p) => p[0] === 'rom' || p[0] === 'alias') };
    },
  },
  TomaInversorHistorial: {
    tabla: 'TomaInversorHistorial', edicion: 'H', sp: 'dbo.sp_vx_inversor_asignar_toma',
    campos: [
      lista('serie', 'Inversor', true, 'varchar:50', 'inversores'),
      lista('caja_codigo', 'Caja', true, 'varchar:8', 'cajas_activas'),
      ent('toma_numero', 'Número de toma', true, 'tinyint'),
      lista('cero_codigo', 'Equipo (CERO)', false, 'varchar:30', 'equipos_cero', { ayuda: 'vacío = toma sin CERO' }),
      lista('motor_codigo', 'Motor', false, 'varchar:30', 'motores'),
      ent('numero_en_caja', 'Número en la caja', false, 'tinyint'),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false' },
    ],
  },
  AsignacionSondaCero: {
    tabla: 'AsignacionSondaCero', edicion: 'H', sp: 'dbo.sp_vx_sonda_asignar',
    campos: [
      lista('rom', 'Sonda', true, 'varchar:16', 'sondas_activas'),
      lista('equipo_codigo', 'Equipo (CERO)', false, 'varchar:30', 'equipos_cero', { ayuda: 'vacío = desasignar la sonda' }),
      lista('funcion_codigo', 'Función', false, 'varchar:20', 'funciones_motor_activas'),
      { nombre: 'confirmar_traslado', etiqueta: 'Confirmar traslado', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false' },
    ],
    spSegun: (params) => {
      const equipo = params.find((p) => p[0] === 'equipo_codigo')?.[2];
      if (equipo == null || equipo === '') return { sp: 'dbo.sp_vx_sonda_desasignar', params: params.filter((p) => p[0] === 'rom') };
      return { sp: 'dbo.sp_vx_sonda_asignar', params };
    },
  },
  EquipoMotorHistorial: {
    tabla: 'EquipoMotorHistorial', edicion: 'H', sp: 'dbo.sp_vx_motor_guardar',
    campos: [
      lista('codigo', 'Motor', true, 'varchar:30', 'motores'),
      lista('equipo_codigo', 'Equipo', false, 'varchar:30', 'equipos', { ayuda: 'vacío = retirar el motor de su equipo', vacioDesliga: true, nuloDesliga: true }),
    ],
  },
  // ───── Tanda 2c-6 (Mecánico y mantenimiento) ─────
  Equipos: {
    tabla: 'Equipos', edicion: 'VAE', sp: 'dbo.sp_vx_equipo_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', false, 'varchar:30', { clave: true, ayuda: 'vacío al agregar = el SP lo genera con el prefijo del tipo' }),
      lista('tipo_equipo_codigo', 'Tipo de equipo', true, 'varchar:30', 'tipos_equipo', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      lista('perfil_codigo', 'Perfil', false, 'varchar:30', 'perfiles_tipo', { ayuda: 'vacío al agregar = el del SP' }),
      lista('planta_codigo', 'Planta', false, 'varchar:20', 'plantas_cod'),
      lista('area_codigo', 'Área', false, 'varchar:30', 'areas_cod'),
      lista('linea_codigo', 'Línea', false, 'varchar:30', 'lineas_cod', { ayuda: 'solo equipos móviles' }),
      lista('tramo_codigo', 'Tramo', false, 'varchar:20', 'tramos_cod', { ayuda: 'equipos fijos: obligatorio al crear' }),
      txt('descripcion', 'Descripción', false, 'nvarchar:300'),
      txt('num_serie', 'Serie', false, 'varchar:50'),
      txt('fabricante', 'Fabricante', false, 'nvarchar:100'),
      txt('modelo', 'Modelo', false, 'nvarchar:100'),
      ent('anio_fabricacion', 'Año de fabricación', false, 'smallint', { min: 1950, max: 2100 }),
      { nombre: 'tiene_postdata', etiqueta: 'Tiene POSTDATA', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      bool('activo', 'Activo'),
      { nombre: 'rol', etiqueta: 'Rol', tipo: 'lista', obligatorio: false, sql: 'varchar:9', opciones: LISTA_FIJA(['PRINCIPAL', 'AUXILIAR', 'RESERVA']), soloAlAgregar: true, ayuda: 'solo al agregar; después se cambia en EquipoRolHistorial' },
      lista('principal_codigo', 'Principal', false, 'varchar:30', 'equipos', { soloAlAgregar: true, ayuda: 'solo para AUXILIAR' }),
    ],
  },
  TiposComponente: {
    tabla: 'TiposComponente', edicion: 'VAE', sp: 'dbo.sp_vx_tipo_componente_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      { nombre: 'es_serializado', etiqueta: 'Serializado', tipo: 'booleano', obligatorio: false, sql: 'bit' },
      lista('tipo_equipo_codigo', 'Tipo de equipo', false, 'varchar:30', 'tipos_equipo', { ayuda: 'vacío = aplica a todos', vacioDesliga: true, nuloDesliga: true }),
      lista('perfil_codigo', 'Perfil', false, 'varchar:30', 'perfiles_tipo', { ayuda: 'vacío = aplica a todos', vacioDesliga: true, nuloDesliga: true }),
    ],
  },
  Componentes: {
    tabla: 'Componentes', edicion: 'VAE', sp: 'dbo.sp_vx_componente_guardar', idParam: 'componente_id', porFila: true,
    campos: [
      lista('tipo_componente_codigo', 'Tipo de componente', true, 'varchar:30', 'tipos_componente', { clave: true }),
      txt('serie', 'Serie', false, 'varchar:50', { clave: true, ayuda: 'obligatoria si el tipo es serializado' }),
      txt('descripcion', 'Descripción', false, 'nvarchar:200'),
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['ACTIVO', 'BAJA']), ayuda: 'BAJA retira la pieza de su equipo' },
    ],
  },
  EquipoComponenteHistorial: {
    tabla: 'EquipoComponenteHistorial', edicion: 'H', sp: 'dbo.sp_vx_componente_guardar',
    campos: [
      lista('componente_id', 'Pieza', true, 'int', 'componentes_activos'),
      lista('equipo_codigo', 'Equipo', false, 'varchar:30', 'equipos', { ayuda: 'vacío = retirar la pieza', vacioDesliga: true, nuloDesliga: true }),
    ],
  },
  EquipoRolHistorial: {
    tabla: 'EquipoRolHistorial', edicion: 'H', sp: 'dbo.sp_vx_equipo_rol_cambiar', plantaUnica: true,
    campos: [
      lista('equipo_codigo', 'Equipo', true, 'varchar:30', 'equipos_roles'),
      { nombre: 'rol', etiqueta: 'Rol', tipo: 'lista', obligatorio: true, sql: 'varchar:9', opciones: LISTA_FIJA(['PRINCIPAL', 'AUXILIAR', 'RESERVA']) },
      lista('principal_codigo', 'Principal', false, 'varchar:30', 'equipos_roles', { ayuda: 'solo para AUXILIAR' }),
      lista('linea_codigo', 'Línea', false, 'varchar:30', 'lineas_cod', { ayuda: 'vacío = sin línea' }),
    ],
  },
  CapacidadLineaFormato: {
    tabla: 'CapacidadLineaFormato', edicion: 'H', sp: 'dbo.sp_vx_capacidad_linea_formato_guardar',
    campos: [
      lista('linea_id', 'Línea', true, 'guid', 'lineas_activas'),
      lista('formato_id', 'Formato', true, 'int', 'formatos'),
      { ...num('piezas_min', 'Piezas por minuto', true, 7, 2, 'mayor que 0'), min: 0 },
      fecha('vigente_desde', 'Vigente desde', false, 'vacío = hoy'),
    ],
  },
  CalendarioLineas: {
    tabla: 'CalendarioLineas', edicion: 'H', sp: 'dbo.sp_vx_calendario_lineas_guardar', fijos: [['origen', sql.VarChar(10), 'MANUAL']],
    campos: [
      lista('linea_id', 'Línea', true, 'guid', 'lineas_activas'),
      { nombre: 'desde', etiqueta: 'Desde', tipo: 'fecha', obligatorio: true, sql: 'datetime2', fechaColombia: true },
      { nombre: 'hasta', etiqueta: 'Hasta', tipo: 'fecha', obligatorio: false, sql: 'datetime2', fechaColombia: true, ayuda: 'vacío = sin fin; excluido' },
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: true, sql: 'varchar:16', opciones: LISTA_FIJA(['ACTIVA', 'APAGADA_PROGRAMA', 'PARO_PROGRAMADO']) },
    ],
  },
  Personal: {
    tabla: 'Personal', edicion: 'VAE', sp: 'dbo.sp_vx_personal_guardar', idParam: 'personal_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:20', { clave: true, ayuda: 'TEC-nn' }),
      lista('rol', 'Rol', false, 'varchar:30', 'cat:ROL_PERSONAL', { ayuda: 'obligatorio al crear' }),
      lista('especialidad', 'Especialidad', false, 'varchar:30', 'cat:ESPECIALIDAD'),
      lista('usuario_id', 'Usuario', false, 'guid', 'usuarios_activos'),
      bool('activo', 'Activo'),
    ],
  },
  Repuestos: {
    tabla: 'Repuestos', edicion: 'VAE', sp: 'dbo.sp_vx_repuesto_guardar', idParam: 'repuesto_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:150'),
      lista('tipo_componente', 'Tipo de componente', false, 'varchar:30', 'tipos_componente'),
      txt('unidad', 'Unidad', false, 'varchar:6', { ayuda: 'UND, M, KG…' }),
      lista('tipo_equipo_id', 'Tipo de equipo', false, 'smallint', 'tipos_equipo_num'),
      lista('perfil_id', 'Perfil', false, 'guid', 'perfiles_id'),
      txt('codigo_sap', 'Código SAP', false, 'varchar:20'),
      bool('activo', 'Activo'),
    ],
  },
  PlanesMantenimiento: {
    tabla: 'PlanesMantenimiento', edicion: 'VAE', sp: 'dbo.sp_vx_plan_mantenimiento_guardar', idParam: 'plan_id', porFila: true,
    campos: [
      lista('perfil_id', 'Perfil', false, 'guid', 'perfiles_id', { soloAlAgregar: true, ayuda: 'exactamente uno: perfil o equipo' }),
      lista('equipo_id', 'Equipo', false, 'guid', 'equipos_guid', { soloAlAgregar: true, ayuda: 'exactamente uno: perfil o equipo' }),
      { nombre: 'base', etiqueta: 'Base', tipo: 'lista', obligatorio: false, sql: 'varchar:10', opciones: LISTA_FIJA(['CALENDARIO', 'HORAS']), soloAlAgregar: true },
      ent('cada_dias', 'Cada (días)', false, 'smallint', { ayuda: 'base CALENDARIO' }),
      ent('cada_horas', 'Cada (horas)', false, 'int', { ayuda: 'base HORAS' }),
      { ...fecha('vigente_desde', 'Vigente desde', false, 'vacío = hoy'), soloAlAgregar: true },
      fecha('vigente_hasta', 'Vigente hasta', false, 'solo al editar'),
    ],
    spSegun: (params) => {
      const dueños = ['perfil_id', 'equipo_id'].filter((n) => params.find((p) => p[0] === n)?.[2] != null).length;
      if (dueños !== 1) throw new ReglaError(400, 'Indica exactamente uno: perfil o equipo.');
      return { sp: 'dbo.sp_vx_plan_mantenimiento_guardar', params: params.filter((p) => p[0] !== 'vigente_hasta') };
    },
  },
  CausasParo: {
    tabla: 'CausasParo', edicion: 'VAE', sp: 'dbo.sp_vx_causa_paro_guardar', idParam: 'causa_id', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:30', { clave: true }),
      txt('nombre', 'Nombre', true, 'nvarchar:100'),
      { nombre: 'grupo', etiqueta: 'Grupo', tipo: 'lista', obligatorio: false, sql: 'varchar:14', opciones: LISTA_FIJA(['PRODUCCION', 'CALIDAD', 'MANTENIMIENTO', 'FALLA', 'OPERACION', 'ENERGIA', 'PROGRAMA', 'PENDIENTE']), ayuda: 'obligatorio al crear' },
      { nombre: 'planificado', etiqueta: 'Planificado', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      { nombre: 'es_falla', etiqueta: 'Es falla', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'obligatorio al crear' },
      txt('firma', 'Firma', false, 'nvarchar:300'),
      bool('activo', 'Activo'),
    ],
  },
  Balizas: {
    tabla: 'Balizas', edicion: 'VAE', sp: 'dbo.sp_vx_baliza_guardar', porFila: true,
    campos: [
      txt('mac', 'MAC', true, 'varchar:17', { clave: true, ayuda: '12 hexadecimales, con o sin separadores' }),
      txt('modelo', 'Modelo', false, 'nvarchar:60', { ayuda: 'obligatorio al crear' }),
      txt('pila_tipo', 'Tipo de pila', false, 'varchar:10'),
      fecha('pila_instalada_en', 'Pila instalada en', false),
      { nombre: 'estado', etiqueta: 'Estado', tipo: 'lista', obligatorio: false, sql: 'varchar:6', opciones: LISTA_FIJA(['ACTIVA', 'BAJA']) },
      ent('pila_pct', 'Pila (%)', false, 'tinyint', { min: 0, max: 100 }),
      { nombre: 'es_referencia', etiqueta: 'Es referencia', tipo: 'booleano', obligatorio: false, sql: 'bit', ayuda: 'exige un lugar' },
      lista('lugar_id', 'Lugar', false, 'int', 'lugares_id'),
    ],
  },
  // ───── Tanda 2c-7 (Usuarios y roles): Roles por código (sin @rol_id); el PUT toma el código de la fila (porFila) ─────
  Roles: {
    tabla: 'Roles', edicion: 'VAE', sp: 'dbo.sp_vx_rol_guardar', porFila: true,
    campos: [
      txt('codigo', 'Código', true, 'varchar:50', { clave: true, ayuda: '3–50: A–Z, 0–9 y _' }),
      txt('nombre', 'Nombre', false, 'nvarchar:100', { ayuda: 'obligatorio al crear' }),
      txt('descripcion', 'Descripción', false, 'nvarchar:500'),
      bool('activo', 'Activo'),
    ],
  },
  // ───── F07: Usuarios (solo editar; el alta sigue en Administración › Usuarios), Productos y Formatos de producción ─────
  Usuarios: {
    tabla: 'Usuarios', edicion: 'VAE', sp: 'dbo.sp_vx_usuario_guardar', porFila: true, sinAlta: true,
    campos: [
      txt('username', 'Usuario', true, 'varchar:50', { clave: true, ayuda: 'no se cambia' }),
      txt('nombre', 'Nombre', false, 'nvarchar:100'),
      txt('email', 'Correo', false, 'nvarchar:150', { vacioDesliga: true, ayuda: 'vacío = quitar el correo' }),
      lista('rol_codigo', 'Rol', false, 'varchar:50', 'roles_activos', { ayuda: 'el usuario queda con este único rol' }),
      { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
  },
  ProduccionProductos: {
    tabla: 'ProduccionProductos', edicion: 'VAE', sp: 'dbo.sp_vx_producto_guardar', idParam: 'producto_id', porFila: true,
    campos: [
      txt('nombre', 'Nombre', false, 'nvarchar:100', { ayuda: 'obligatorio al crear; único' }),
      { ...num('espesor_mm', 'Espesor (mm)', false, 4, 1, 'mayor que 0'), min: 0 },
      { ...num('esmalte_g_m2', 'Esmalte (g/m²)', false, 6, 1, 'mayor que 0'), min: 0 },
      txt('absorcion', 'Absorción', false, 'varchar:20'),
      { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, sql: 'bit' },
    ],
  },
  ProduccionFormatos: {
    tabla: 'ProduccionFormatos', edicion: 'VAE', sp: 'dbo.sp_vx_formato_guardar', idParam: 'formato_id', porFila: true,
    campos: [
      ent('ancho_cm', 'Ancho (cm)', false, 'smallint', { min: 1, max: 999, ayuda: '1–999; obligatorio al crear' }),
      ent('largo_cm', 'Largo (cm)', false, 'smallint', { min: 1, max: 999, ayuda: '1–999; obligatorio al crear' }),
    ],
  },
  AsignacionBalizaEquipo: {
    tabla: 'AsignacionBalizaEquipo', edicion: 'H', sp: 'dbo.sp_vx_baliza_asignar',
    campos: [
      lista('mac', 'Baliza', true, 'varchar:17', 'balizas_asignables'),
      lista('equipo_codigo', 'Equipo (CERO)', false, 'varchar:30', 'ceros_activos', { ayuda: 'vacío = retirar la baliza', vacioDesliga: true, nuloDesliga: true }),
      { nombre: 'confirmar_reemplazo', etiqueta: 'Confirmar reemplazo', tipo: 'booleano', obligatorio: false, sql: 'bit', porDefecto: 'false' },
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
    case 'datetime2': return sql.DateTime2(0);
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
    const mn = c.min ?? 0, mx = c.max ?? (t === 'tinyint' ? 255 : 32767);
    if (!Number.isInteger(n) || n < mn || n > mx) throw malo(`debe ser un entero entre ${mn} y ${mx}.`);
    return n;
  }
  if (c.tipo === 'numero') {
    const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v.trim().replace(',', '.')) : Number.NaN;
    if (!Number.isFinite(n)) throw malo('debe ser un número.');
    if (c.min !== undefined && n <= c.min) throw malo(`debe ser mayor que ${c.min}.`);
    if (Math.abs(n) >= 10 ** (Number(a) - Number(b))) throw malo('el número es demasiado grande.');
    return n;
  }
  if (c.tipo === 'fecha') {
    const s = typeof v === 'string' ? v.trim() : '';
    const d = /^\d{4}-\d{2}-\d{2}$/.test(s) ? new Date(`${s}T00:00:00Z`) : null;
    if (!d || Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) throw malo("debe ser una fecha 'AAAA-MM-DD'.");
    return c.fechaColombia ? new Date(`${s}T05:00:00Z`) : d;
  }
  const s = typeof v === 'string' ? v.trim() : typeof v === 'number' ? String(v) : '';
  if (!s) throw malo('valor no válido.');
  if (c.tipo === 'lista' && c.opciones && !c.opciones.some((o) => o.valor === s)) throw malo('opción no válida.');
  if (t === 'guid') { if (!GUID.test(s)) throw malo('opción no válida.'); return s; }
  if (t === 'int') { if (!/^\d{1,9}$/.test(s)) throw malo('opción no válida.'); return Number(s); }
  if (t === 'smallint' || t === 'tinyint') { if (!/^\d{1,5}$/.test(s) || Number(s) > (t === 'tinyint' ? 255 : 32767)) throw malo('opción no válida.'); return Number(s); }
  if ((t === 'varchar' || t === 'nvarchar') && s.length > Number(a)) throw malo(`es demasiado largo (máximo ${a} caracteres).`);
  return s;
}

/** Valida una fila contra la definición y arma los parámetros del SP (sin actor, ip ni motivo) */
export function validarFilaTabla(def: FormularioDef, valores: unknown, modo?: 'agregar' | 'editar'): Parametro[] {
  if (valores === null || typeof valores !== 'object' || Array.isArray(valores)) throw new ReglaError(400, 'La fila no es válida.');
  const v = valores as ValoresFila;
  const conocidos = new Set(def.campos.map((c) => c.nombre));
  const raro = Object.keys(v).find((k) => !conocidos.has(k));
  if (raro) throw new ReglaError(400, `Campo desconocido: ${raro}.`);
  const out: Parametro[] = [];
  for (const c of def.campos) {
    if ((modo === 'editar' && c.soloAlAgregar) || (modo === 'agregar' && c.soloAlEditar)) continue;
    let crudo: unknown = v[c.nombre];
    if (c.marcaModelo) {
      if (vacio(crudo)) throw new ReglaError(400, `${c.etiqueta}: es obligatorio.`);
      const partes = typeof crudo === 'string' ? crudo.split('|') : [];
      const [marca, modelo] = partes.map((x) => x.trim());
      if (partes.length !== 2 || !marca || !modelo) throw new ReglaError(400, `${c.etiqueta}: debe ser «marca|modelo».`);
      if (marca.length > 60 || modelo.length > 60) throw new ReglaError(400, `${c.etiqueta}: es demasiado largo (máximo 60 caracteres por parte).`);
      out.push(['marca', sql.NVarChar(60), marca], ['modelo', sql.NVarChar(60), modelo]);
      continue;
    }
    if (vacio(crudo)) {
      if (c.porDefecto != null) crudo = c.porDefecto;
      else if (c.obligatorio) throw new ReglaError(400, `${c.etiqueta}: es obligatorio.`);
      else if (c.vacioValor !== undefined && typeof crudo === 'string') { out.push([c.nombre, tipoSql(c.sql), c.vacioValor]); continue; }
      else if (c.vacioDesliga && (typeof crudo === 'string' || c.nuloDesliga)) { out.push([c.nombre, tipoSql(c.sql), '']); continue; }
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
