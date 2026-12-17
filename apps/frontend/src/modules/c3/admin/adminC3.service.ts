import { llamarAdmin } from '../../consola/adminApi';
import type { Espacio } from '../../consola/espacio/espacio.service';
import type { GuardarPermisos, RespuestaRoles } from '../../../contracts/roles';
import type { FormularioTabla, NuevaVigencia, RespuestaCatalogoTablas, RespuestaGuardado, RespuestaParametros, RespuestaTabla, ValoresFila } from '../../../contracts/tablas';

/** Servicios de la pestaña Administración del C3: solo ADMINISTRADOR; las fechas llegan en UTC */

export type DestinoCopia = 'DRIVE' | 'CORREO_1' | 'CORREO_2' | 'USB';
export const DESTINOS: { clave: DestinoCopia; texto: string }[] = [
  { clave: 'DRIVE', texto: 'Drive' },
  { clave: 'CORREO_1', texto: 'Correo 1' },
  { clave: 'CORREO_2', texto: 'Correo 2' },
  { clave: 'USB', texto: 'USB' },
];

export interface CopiaCierre {
  destino: DestinoCopia;
  copiadoEn: string | null;
  verificadoEn: string | null;
  huellaOk: boolean | null;
  referencia: string | null;
  nota: string | null;
}
export interface ArchivoCierre {
  archivoId: number | string;
  linea: number | null;
  lineaCodigo: string | null;
  tipo: string;
  nombreArchivo: string;
  huellaHex: string | null;
  tamanoBytes: number;
  filas: number;
  generadoEn: string | null;
  copiasRequeridas: number;
  copiasVerificadas: number;
  destinosFaltantes: string[];
  copias: CopiaCierre[];
}
export interface Cierre {
  mes: string;
  estado: string;
  archivadoEn: string | null;
  restauracionOk: boolean | null;
  filasDetalle: number | null;
  archivos: ArchivoCierre[];
}

export interface GrupoEspacio {
  codigo: string;
  nombre: string;
  mb: number;
  filas: number;
}
/** /api/admin/espacio con los grupos de tablas y el límite operativo */
export interface EspacioAdmin extends Espacio {
  limiteMb: number;
  grupos: GrupoEspacio[];
  metaPct?: number | null;
  mesesConDetalle?: number | null;
}

export interface RegistroModelo {
  mapaId: number | string;
  variableCodigo: string;
  variableNombre: string | null;
  unidad: string | null;
  registro: number | string | null;
  registroAlto: number | string | null;
  tipoDato: string | null;
  escala: number | string | null;
  columnaLectura: string | null;
  confirmado: boolean;
  vigenteDesde: string | null;
}
export interface ModeloInversor {
  modeloInversorId: number | string;
  marca: string;
  modelo: string;
  protocolo: string | null;
  funcionesModbus: string | null;
  baudios: number | null;
  paridad: string | null;
  notas: string | null;
  activo: boolean;
  inversores: number;
  registros: RegistroModelo[];
}

export interface UsuarioAdmin {
  usuario_id: string;
  username: string;
  nombre: string | null;
  email: string | null;
  activo: boolean;
  roles: string[];
  debe_cambiar_password: boolean;
  bloqueado: boolean;
  ultimo_acceso: string | null;
  creado_en: string | null;
}

export const fetchCierres = () => llamarAdmin<{ cierres: Cierre[] }>('/api/admin/cierres').then((r) => [...r.cierres].sort((a, b) => b.mes.localeCompare(a.mes)));
export const fetchEspacioAdmin = () => llamarAdmin<EspacioAdmin>('/api/admin/espacio');
export const fetchModelos = () => llamarAdmin<{ modelos: ModeloInversor[] }>('/api/admin/modelos').then((r) => r.modelos);
export const fetchUsuarios = () => llamarAdmin<{ usuarios: UsuarioAdmin[] }>('/api/identity/usuarios').then((r) => r.usuarios);
export { leerCompilaciones as fetchCompilaciones } from '../../consola/espacio/espacio.service';

/** Estado de un destino de copia en un cierre: todos los archivos con copia verificada, algunos, o ninguno */
export type EstadoCopia = 'ok' | 'parcial' | 'falta';
export function estadoDestino(c: Cierre, destino: DestinoCopia): EstadoCopia {
  if (!c.archivos.length) return 'falta';
  const bien = c.archivos.filter((a) => a.copias.some((x) => x.destino === destino && !!x.verificadoEn && x.huellaOk !== false)).length;
  return bien === c.archivos.length ? 'ok' : bien > 0 ? 'parcial' : 'falta';
}

/** Roles: matriz de permisos por pestaña (contrato en src/contracts/roles.ts) */
export const fetchRoles = () => llamarAdmin<RespuestaRoles>('/api/admin/roles');
export const guardarRolesRol = (codigo: string, cuerpo: GuardarPermisos) =>
  llamarAdmin<RespuestaRoles>(`/api/admin/roles/rol/${encodeURIComponent(codigo)}`, { method: 'PUT', body: cuerpo });
export const guardarRoles = (usuarioId: string, cuerpo: GuardarPermisos) =>
  llamarAdmin<RespuestaRoles>(`/api/admin/roles/${encodeURIComponent(usuarioId)}`, { method: 'PUT', body: cuerpo });

/** Tablas del C3 (tanda 2b): catálogo, grilla de solo lectura y vigencias de ParametrosHistorial */
export const fetchCatalogoTablas = () => llamarAdmin<RespuestaCatalogoTablas>('/api/admin/tablas').then((r) => r.sectores);
export const fetchTabla = (tabla: string) => llamarAdmin<RespuestaTabla>(`/api/admin/tablas/${encodeURIComponent(tabla)}`);
export function fetchParametros(ambito: string, ambitoId: string, todos: boolean) {
  const q = new URLSearchParams();
  if (ambito) q.set('ambito', ambito);
  if (ambito && ambitoId) q.set('ambitoId', ambitoId);
  q.set('todos', todos ? '1' : '0');
  return llamarAdmin<RespuestaParametros>(`/api/admin/parametros?${q.toString()}`).then((r) => r.filas);
}
export const guardarVigencia = (cuerpo: NuevaVigencia) => llamarAdmin<RespuestaParametros>('/api/admin/parametros', { method: 'POST', body: cuerpo });

/** Tablas del C3 (tanda 2c): formulario de edición, alta de filas y edición de una fila (solo VAE) */
export const fetchFormulario = (tabla: string) => llamarAdmin<FormularioTabla>(`/api/admin/tablas/${encodeURIComponent(tabla)}/formulario`);
export const guardarFilas = (tabla: string, filas: ValoresFila[], motivo: string) =>
  llamarAdmin<RespuestaGuardado>(`/api/admin/tablas/${encodeURIComponent(tabla)}/filas`, { method: 'POST', body: { filas, motivo } });
export const editarFila = (tabla: string, id: number | string, valores: ValoresFila, motivo: string) =>
  llamarAdmin<RespuestaGuardado>(`/api/admin/tablas/${encodeURIComponent(tabla)}/filas/${id}`, { method: 'PUT', body: { valores, motivo } });
