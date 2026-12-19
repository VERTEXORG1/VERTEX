/**
 * Contrato de Administración › Tablas de la vista, tanda 2b (fijado por el orquestador, 10/12/2026). El backend lo copia tal cual.
 * Boceto: BOCETO_C3/boceto_C3_aprobado.html — TAB_SEC (2111–2142: 8 sectores), tabT (2143), configAdmin (2245–2256),
 * Parametros (antes ParametrosHistorial) (2228–2229, «Ámbito» + «Parámetros vigentes»).
 * 2b = SOLO LECTURA de todas las tablas + «+ Agregar vigencia» en Parametros (así PORCENTAJE_EVENTO es editable).
 * Editar/Agregar en las demás tablas queda para otra tanda: el botón se muestra deshabilitado con title «Tanda siguiente».
 * Todo solo ADMINISTRADOR (401 sin sesión, 403 sin rol).
 *
 * GET /api/admin/tablas → RespuestaCatalogoTablas
 *   Sectores y tablas = TAB_SEC del boceto, copiado literal del boceto (sectores, tabla, qué guarda, edición,
 *   vacía) en el backend como lista blanca `tablas.catalogo.ts`: 65 tablas v2.* (schema_migrations vive fuera de v2 y no se lista).
 *   filas = conteo aproximado de sys.partitions (index_id IN (0,1)) de las tablas del esquema v2.
 *
 * GET /api/admin/tablas/:tabla?limite=200 → RespuestaTabla
 *   :tabla debe estar en la lista blanca (si no, 404). Columnas de INFORMATION_SCHEMA.COLUMNS (esquema v2) en su orden, EXCEPTO las
 *   sensibles: nombre que contenga hash, password, contrasena, token, secret, salt (no se envían jamás). SELECT TOP (limite ≤ 500)
 *   ordenado por la clave primaria DESC (si no hay, por la 1.ª columna). Valores: fechas ISO UTC, binarios → «(binario)»,
 *   uniqueidentifier → texto. Nombre de tabla y columnas siempre con QUOTENAME, nunca concatenados desde la petición.
 *
 * GET /api/admin/parametros?ambito=&ambitoId=&todos=0 → RespuestaParametros
 *   sistema.Parametros: por defecto solo vigentes (vigente_hasta IS NULL); todos=1 trae el historial. Filtro por ámbito opcional.
 *   Orden: clave, ambito, ambito_id, vigente_desde DESC.
 *
 * POST /api/admin/parametros → RespuestaParametros (vigentes, tras guardar)
 *   Cuerpo NuevaVigencia. Llama sistema.guardar_parametro (@clave, @ambito, @ambito_id NULL si GLOBAL, @valor, @motivo,
 *   @usuario_id = sesión, @vigente_desde (NULL → ahora), @ip_origen, @sin_auditoria = 0). La fila nueva cierra la vigente.
 *   THROW 50400 → 400, 50403 → 403, 50404 → 404, con { error } = mensaje del SP.
 */

export type Edicion = 'VAE' | 'VA' | 'H' | 'V'; // ver·agregar·editar | ver·agregar | historial (solo se agrega) | solo ver

export interface TablaCatalogo {
  tabla: string;
  queGuarda: string;     // texto del boceto
  edicion: Edicion;
  vaciaPermitida: boolean;
  filas: number | null;  // null si no se pudo contar
  conEditor: boolean;    // tanda 2c: Agregar/Editar habilitados
}

export interface SectorTablas {
  codigo: string;        // ele, mec, pro, ene, pla, red, usr, par
  nombre: string;        // Eléctrico, Mecánico y mantenimiento, …
  tablas: TablaCatalogo[];
}

export interface RespuestaCatalogoTablas { sectores: SectorTablas[]; }

export interface ColumnaTabla { nombre: string; tipo: string; nula: boolean; esClave: boolean; }

export interface RespuestaTabla {
  tabla: string;
  columnas: ColumnaTabla[];
  filas: (string | number | boolean | null)[][]; // en el orden de `columnas`
  total: number | null;  // conteo de sys.partitions
  limite: number;
}

export const AMBITOS = ['GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'NODO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE'] as const;
export type Ambito = (typeof AMBITOS)[number];

export interface ParametroFila {
  id: number;            // parametro_num (sistema.Parametros)
  clave: string;
  valor: string;
  ambito: string;
  ambitoId: string | null; // texto del número del ámbito: planta_num, sistema_id (LINEA), equipo_num, inversor_num, modelo_inversor_id, variable_num, caja_num (NODO)
  vigenteDesde: string;  // ISO UTC
  vigenteHasta: string | null;
  motivo: string | null;
  cambiadoPor: string | null; // username si se puede unir con Usuarios, si no null
}

export interface RespuestaParametros { filas: ParametroFila[]; }

export interface NuevaVigencia {
  clave: string;
  ambito: Ambito;
  ambitoId: string | null;
  valor: string;
  vigenteDesde: string | null; // ISO UTC; el formulario manda el día de Colombia a las 05:00Z
  motivo: string;
}

// ── Tanda 2c (contrato fijado por el orquestador, 11/12/2026; copiado tal cual del frontend) ──
export type TipoCampo = 'texto' | 'numero' | 'fecha' | 'lista' | 'booleano';

export interface OpcionCampo { valor: string; etiqueta: string; }

export interface CampoFormulario {
  nombre: string;          // = nombre del parámetro del SP sin «@» (codigo, alcance, linea_id, kwh, desde…)
  etiqueta: string;        // texto en español para la cabecera
  tipo: TipoCampo;
  obligatorio: boolean;
  opciones?: OpcionCampo[]; // solo tipo 'lista'
  porDefecto?: string | null;
  ayuda?: string;          // title del input (p. ej. «vacío = vigencia abierta»)
  clave?: boolean;         // 2c-2: parte de la clave de la fila; en «Editar» va en solo lectura (el PUT la ignora)
}

export type ValorCampo = string | number | boolean | null;
export type ValoresFila = Record<string, ValorCampo>; // clave = CampoFormulario.nombre

export interface FilaEditable { id: number | string; valores: ValoresFila; } // string = PK GUID (solo Roles y Usuarios; el resto es numérico)

export interface PrecioCelda {
  productoId: number | null;   // null = precio general
  formatoId: number | null;
  productoFormato: string;     // «Kalahari Beige 60×60» o «General»
  calidad: string;             // PRIMERA, SEGUNDA, TERCERA
  calidadActiva: boolean;      // TERCERA = false (V044): fila visible, input deshabilitado «sin precio · desactivada»
  copM2: number | null;        // vigente; null = sin precio
  desde: string | null;        // 'AAAA-MM-DD'
  hasta: string | null;
}

export interface FormularioTabla {
  tabla: string;
  edicion: Edicion;
  campos: CampoFormulario[];
  filasEditables?: FilaEditable[]; // solo VAE
  precios?: PrecioCelda[];         // solo PreciosProducto: combinaciones de lotes con programa ∪ PreciosProducto vigentes
  ivaPct?: number | null;          // solo PreciosProducto
  sinAlta?: boolean;               // reservado: VAE solo para editar (el POST responde 405). Usuarios ya no lo usa: el alta es solo de técnicos (ficha = TECNICO)
}

export interface GuardarFilas { filas: ValoresFila[]; motivo: string; }
export interface EditarFila { valores: ValoresFila; motivo: string; }
export interface RespuestaGuardado { guardadas: number; }
