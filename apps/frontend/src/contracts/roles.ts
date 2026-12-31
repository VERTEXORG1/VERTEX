/**
 * Contrato de Administración › Roles de las pantallas (fijado por el orquestador, 10/12/2026). El backend lo copia tal cual.
 * Boceto: BOCETO_C3/boceto_C3_aprobado.html, rolesMatriz() (líneas 2102–2109), atajos (3421), TABS/ROLES/VER_COSTOS (925–938).
 *
 * 28/12/2026: el rol da ÁREAS del árbol y el usuario tiene sus propias PESTAÑAS (docs/fases/F07_implementacion/CONTRATO_PERMISOS_AREAS.md).
 *   PUT /api/admin/roles/rol/:codigo recibe GuardarAreas. Ya no hay «HEREDA» (400).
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
  cargarOrdenes: boolean;          // columna «Cargar órdenes»: acción CARGAR_ORDENES_MANT (admin = true)
  niveles: Record<string, NivelPestana>; // clave = PestanaCatalogo.codigo; nivel GUARDADO del usuario (sin fila = 'NO')
  /** Insumos de gas por usuario: propio null = sigue al rol; el valor del usuario manda sobre el del rol */
  gas: { propio: NivelPestana | null; rol: NivelPestana };
}

/** Área del árbol (planta.Secciones activas) */
export interface AreaCatalogo {
  codigo: string;   // PASTA, ESMALTE, PRENSAS, LINEAS, HORNOS, SELECCION_EMPAQUE, INSUMOS_GAS, MANTENIMIENTO
  nombre: string;
  orden: number;
}

/** Un rol con su nivel guardado por área (sin fila = 'NO') */
export interface FilaRol {
  codigo: string;
  nombre: string;
  esAdmin: boolean;
  verCostos: boolean;
  cargarOrdenes: boolean;          // el rol tiene CARGAR_ORDENES_MANT en EDITAR
  areas: Record<string, NivelPestana>;
}

export interface RespuestaRoles {
  areas: AreaCatalogo[];
  pestanas: PestanaCatalogo[];
  filas: FilaPermisos[];
  roles: FilaRol[];
}

/** PUT /api/admin/roles/:usuarioId. Solo se envían las pestañas que cambian. */
export interface GuardarPermisos {
  matriz: { pestana: string; nivel: NivelPestana }[];
  motivo: string;
}

/** PUT /api/admin/roles/rol/:codigo. Solo se envían las áreas que cambian. */
export interface GuardarAreas {
  matriz: { area: string; nivel: NivelPestana }[];
  motivo: string;
}

/** PUT /api/admin/roles/area-usuario → RespuestaRoles. nivel null = vuelve a seguir al rol. */
export interface GuardarAreaUsuario {
  usuarioId: string;
  area: 'INSUMOS_GAS';
  nivel: NivelPestana | null;
}

/** Atajos del boceto (línea 3421), en códigos de la base */
export const ATAJOS = {
  todo: (p: string): NivelPestana => (p === 'ADMINISTRACION' ? 'NO' : 'EDITAR'),
  pye: (p: string): NivelPestana => (['DASHBOARD', 'PLANTA', 'EQUIPOS'].includes(p) ? 'VER' : 'NO'),
  prod: (p: string): NivelPestana => (p === 'PRODUCCION' ? 'EDITAR' : 'NO'),
} as const;

/**
 * PUT /api/admin/roles/accion → RespuestaRoles (solo ADMINISTRADOR; pide password_actual).
 * Cuerpo: rolCodigo O usuarioId (uno solo), accion (lista blanca: 'CARGAR_ORDENES_MANT'), permitido, password_actual.
 */
export interface GuardarAccion {
  rolCodigo?: string;
  usuarioId?: string;
  accion: 'CARGAR_ORDENES_MANT';
  permitido: boolean;
  password_actual: string;
}
