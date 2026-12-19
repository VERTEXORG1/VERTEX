/**
 * Contrato de Administración › Roles de la vista (fijado por el orquestador, 10/12/2026). El backend lo copia tal cual.
 * Boceto: BOCETO_C3/boceto_C3_aprobado.html, rolesMatriz() (líneas 2102–2109), atajos (3421), TABS/ROLES/VER_COSTOS (925–938).
 *
 * GET /api/admin/roles            → RespuestaRoles   (solo ADMINISTRADOR; 401 sin sesión, 403 sin rol)
 *   Fuente: seguridad.listar_permisos_pestana (@usuario_objetivo_id NULL) + UsuarioRoles/Roles (rol base = primer rol por
 *   prioridad ADMINISTRADOR > resto alfabético) + RolPermisos/Permisos (verCostos = el usuario tiene VER_COSTOS por algún rol,
 *   o es ADMINISTRADOR). Columnas = catálogo PESTANA activo en su `orden` (hoy 10, incluye GRAFICAS).
 *   nivel NULL en la base (sin fila) → 'NO'.
 *
 * PUT /api/admin/roles/:usuarioId → RespuestaRoles   (solo ADMINISTRADOR)
 *   Cuerpo: GuardarPermisos. Llama seguridad.guardar_permisos_pestana con @matriz_json (todo o nada), @actor_id = usuario de la
 *   sesión, @ip_origen. El motivo lo arma el frontend como en el registro del boceto, p. ej.
 *   «tec.l2: Mantenimiento pasa a «Editar»» o «tec.l2: atajo «Solo Producción»» (≥ 10 caracteres; el SP lo exige).
 *   Errores del SP: 50400 → 400, 50404 → 404, con el mensaje del SP en `error`. Un administrador no se edita (el SP lo rechaza):
 *   su fila se muestra con todo en «Editar» y deshabilitada.
 */

export type NivelPestana = 'NO' | 'VER' | 'EDITAR';

/** Nivel que se envía al guardar a un usuario: HEREDA borra su fila propia (vuelve a lo que da su rol) */
export type NivelGuardar = NivelPestana | 'HEREDA';

export interface PestanaCatalogo {
  codigo: string;   // DASHBOARD, PLANTA, EQUIPOS, BANDEJA, MANTENIMIENTO, PRODUCCION, ENERGIA, RED, GRAFICAS, ADMINISTRACION
  nombre: string;   // texto del catálogo (CatalogosValores.nombre); el frontend puede abreviar como el boceto
  orden: number;
}

export interface FilaPermisos {
  usuarioId: string;
  username: string;
  rolBase: string | null;          // código del rol (p. ej. TECNICO); null si no tiene
  esAdmin: boolean;                // true → fila de solo lectura, todo EDITAR
  verCostos: boolean;              // columna «Pesos»: ● si true, 🔒 si false
  cargarOrdenes: boolean;          // columna «Cargar órdenes»: seguridad.tiene_accion(usuario, 'CARGAR_ORDENES_MANT')
  /** Nivel EFECTIVO por pestaña (clave = PestanaCatalogo.codigo) */
  niveles: Record<string, NivelPestana>;
  /** Pestañas con fila propia del usuario (mandan sobre su rol) */
  propios: string[];
}

/** Un rol activo con su nivel guardado por pestaña (sin fila = 'NO') */
export interface FilaRol {
  codigo: string;
  nombre: string;
  esAdmin: boolean;
  verCostos: boolean;
  cargarOrdenes: boolean;          // fila de rol con CARGAR_ORDENES_MANT en EDITAR
  niveles: Record<string, NivelPestana>;
}

export interface RespuestaRoles {
  pestanas: PestanaCatalogo[];
  filas: FilaPermisos[];
  roles: FilaRol[];
}

export interface GuardarPermisos {
  matriz: { pestana: string; nivel: NivelGuardar }[];
  motivo: string;
}

/** Atajos del boceto (línea 3421), en códigos de la base */
export const ATAJOS = {
  todo: (p: string): NivelPestana => (p === 'ADMINISTRACION' ? 'NO' : 'EDITAR'),
  pye: (p: string): NivelPestana => (['DASHBOARD', 'PLANTA', 'EQUIPOS'].includes(p) ? 'VER' : 'NO'),
  prod: (p: string): NivelPestana => (p === 'PRODUCCION' ? 'EDITAR' : 'NO'),
} as const;

/** Acciones marcables por rol o por usuario (lista blanca de PUT /api/admin/roles/accion) */
export const ACCIONES_PERMITIDAS = ['CARGAR_ORDENES_MANT'] as const;
export type AccionPermiso = (typeof ACCIONES_PERMITIDAS)[number];

/** Cuerpo de PUT /api/admin/roles/accion: rolCodigo O usuarioId (uno solo) + password_actual (reauthenticate) */
export interface GuardarAccion {
  rolCodigo?: string;
  usuarioId?: string;
  accion: AccionPermiso;
  permitido: boolean;
}
