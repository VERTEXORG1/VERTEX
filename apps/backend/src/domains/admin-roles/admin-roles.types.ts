/**
 * Administración › Roles (contrato V105: docs/fases/F07_implementacion/CONTRATO_PERMISOS_AREAS.md). Solo ADMINISTRADOR.
 * PUT /roles/area-usuario (nivel de INSUMOS_GAS por usuario) → RespuestaRoles.
 * GET /api/admin/roles → RespuestaRoles. PUT /roles/rol/:codigo (áreas del rol) y PUT /roles/:usuarioId (pestañas del usuario) → RespuestaRoles.
 * El motivo (≥ 10 caracteres, lo exige el SP) lo arma el frontend.
 */

export type NivelPestana = 'NO' | 'VER' | 'EDITAR';

/** Pestaña o área del catálogo */
export interface PestanaCatalogo {
  codigo: string;
  nombre: string;
  orden: number;
}

export interface FilaPermisos {
  usuarioId: string;
  username: string;
  rolBase: string | null;          // código del rol (p. ej. TECNICO); null si no tiene
  esAdmin: boolean;                // true → fila de solo lectura, todo EDITAR
  verCostos: boolean;              // columna «Pesos»: ● si true, 🔒 si false
  cargarOrdenes: boolean;          // columna «Cargar órdenes»: seguridad.tiene_accion(usuario, 'CARGAR_ORDENES_MANT')
  /** Nivel GUARDADO del usuario por pestaña (no el efectivo) */
  niveles: Record<string, NivelPestana>;
  /** Área INSUMOS_GAS: propio = nivel guardado del usuario (null = sigue al rol; manda sobre el rol); rol = el mayor de sus roles activos */
  gas: { propio: NivelPestana | null; rol: NivelPestana };
}

/** Un rol activo con su nivel por área (sin fila = 'NO') */
export interface FilaRol {
  codigo: string;
  nombre: string;
  esAdmin: boolean;
  verCostos: boolean;
  cargarOrdenes: boolean;          // fila de rol con CARGAR_ORDENES_MANT en EDITAR
  areas: Record<string, NivelPestana>;
}

export interface RespuestaRoles {
  areas: PestanaCatalogo[];
  pestanas: PestanaCatalogo[];
  filas: FilaPermisos[];
  roles: FilaRol[];
}

export interface GuardarPermisos {
  matriz: { pestana: string; nivel: NivelPestana }[];
  motivo: string;
}

/** matriz de un rol; area admite además VER_COSTOS (NO / EDITAR) */
export interface GuardarAreasRol {
  matriz: { area: string; nivel: NivelPestana }[];
  motivo: string;
}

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

/** Áreas con nivel por usuario (lista blanca de PUT /api/admin/roles/area-usuario) */
export const AREAS_POR_USUARIO = ['INSUMOS_GAS'] as const;
export type AreaPorUsuario = (typeof AREAS_POR_USUARIO)[number];

/** Cuerpo de PUT /api/admin/roles/area-usuario; nivel null = seguir al rol */
export interface GuardarAreaUsuario {
  usuarioId: string;
  area: AreaPorUsuario;
  nivel: NivelPestana | null;
}
