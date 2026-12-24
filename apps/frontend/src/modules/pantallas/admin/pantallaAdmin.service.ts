import { ErrorAdmin, llamarAdmin } from '../../consola/adminApi';
import { API_URL } from '../../../shared/api';
import { getStoredToken } from '../../auth/auth.service';
import type { Espacio } from '../../consola/espacio/espacio.service';
import type { GuardarAccion, GuardarPermisos, RespuestaRoles } from '../../../contracts/roles';
import type { FormularioTabla, NuevaVigencia, RespuestaCatalogoTablas, RespuestaGuardado, RespuestaParametros, RespuestaTabla, ValoresFila } from '../../../contracts/tablas';

/** Servicios de la pestaña Administración de las pantallas: solo ADMINISTRADOR; las fechas llegan en UTC */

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
  compilado: boolean;
  pasos: Record<'compilar' | 'archivos' | 'drive' | 'restauracion', HitoCierre>;
  enCurso: PasoCierre | null;
  puedeCerrar: boolean;
  /** Por qué no se puede cerrar («Primero julio», «Mes sin terminar»…) */
  motivo: string | null;
}
export interface HitoCierre {
  hecho: boolean;
  fecha: string | null;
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
/** Marca o desmarca una acción (p. ej. cargar órdenes) por rol o usuario; pide la clave del administrador */
export const guardarAccionRol = (cuerpo: GuardarAccion) =>
  llamarAdmin<RespuestaRoles>('/api/admin/roles/accion', { method: 'PUT', body: cuerpo });
export const guardarRoles = (usuarioId: string, cuerpo: GuardarPermisos) =>
  llamarAdmin<RespuestaRoles>(`/api/admin/roles/${encodeURIComponent(usuarioId)}`, { method: 'PUT', body: cuerpo });

/** Tablas de las pantallas (tanda 2b): catálogo, grilla de solo lectura y vigencias de ParametrosHistorial */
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

/** Tablas de las pantallas (tanda 2c): formulario de edición, alta de filas y edición de una fila (solo VAE) */
export const fetchFormulario = (tabla: string) => llamarAdmin<FormularioTabla>(`/api/admin/tablas/${encodeURIComponent(tabla)}/formulario`);
export const guardarFilas = (tabla: string, filas: ValoresFila[], motivo: string) =>
  llamarAdmin<RespuestaGuardado>(`/api/admin/tablas/${encodeURIComponent(tabla)}/filas`, { method: 'POST', body: { filas, motivo } });
export const editarFila = (tabla: string, id: number | string, valores: ValoresFila, motivo: string) =>
  llamarAdmin<RespuestaGuardado>(`/api/admin/tablas/${encodeURIComponent(tabla)}/filas/${id}`, { method: 'PUT', body: { valores, motivo } });

/** Cierre de mes desde la consola: tarea de fondo con paso en curso (contrato del backend, 17/12/2026) */
export type PasoCierre = 'COMPILAR' | 'EXPORTAR' | 'DRIVE' | 'CORREO' | 'RESTAURAR' | 'ARCHIVAR';
export interface EstadoTareaCierre {
  mes: string;
  estado: 'EN_CURSO' | 'LISTO' | 'ERROR' | 'SIN_TAREA';
  paso: PasoCierre | null;
  mensaje: string | null;
  actualizado: string;
}
const rutaCierre = (mes: string, resto: string) => `/api/admin/cierres/${encodeURIComponent(mes)}${resto}`;
export const cerrarMes = (mes: string) => llamarAdmin<{ mes: string; estado: string }>(rutaCierre(mes, '/cerrar'), { method: 'POST' });
export const fetchEstadoCierre = (mes: string) => llamarAdmin<EstadoTareaCierre>(rutaCierre(mes, '/estado'));
export const reintentarDrive = (mes: string) => llamarAdmin<{ copias: unknown[] }>(rutaCierre(mes, '/copias/drive'), { method: 'POST' });
/** Envío real por correo: tarea de fondo que se sigue con fetchEstadoCierre */
export const copiarPorCorreo = (mes: string, destino: 'CORREO_1' | 'CORREO_2') =>
  llamarAdmin<{ mes: string; estado: string }>(rutaCierre(mes, '/copias/correo'), { method: 'POST', body: { destino } }).catch((e: unknown) => {
    if (e instanceof ErrorAdmin && e.status === 503) throw new ErrorAdmin('El correo no está configurado en el servidor.', 503);
    throw e;
  });
/** Anota la copia en USB, solo después de comprobar las huellas (copiaUsb.ts) */
export const registrarCopia = (mes: string, destino: 'USB') =>
  llamarAdmin<{ copias: unknown[]; archivado: boolean }>(rutaCierre(mes, '/copias'), { method: 'POST', body: { destino, huellaConfirmada: true } });
export const purgarMes = (mes: string) => llamarAdmin<object>(rutaCierre(mes, '/purgar'), { method: 'POST', body: { confirmar: 'PURGAR' } });

/** Pide un archivo del cierre con el token */
export async function bajarArchivoCierre(mes: string, archivoId: number | string): Promise<Response> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}${rutaCierre(mes, `/archivos/${encodeURIComponent(String(archivoId))}/descarga`)}`, {
      headers: { Authorization: `Bearer ${getStoredToken() ?? ''}` },
    });
  } catch {
    throw new ErrorAdmin('No se pudo descargar el archivo. Intenta de nuevo.');
  }
  if (!res.ok) throw new ErrorAdmin('No se pudo descargar el archivo.', res.status);
  return res;
}

/** Descarga un archivo del cierre y lo guarda con su nombre */
export async function descargarArchivoCierre(mes: string, archivoId: number | string, nombre: string): Promise<void> {
  const res = await bajarArchivoCierre(mes, archivoId);
  const url = URL.createObjectURL(await res.blob());
  const enlace = document.createElement('a');
  enlace.href = url;
  enlace.download = nombre;
  document.body.appendChild(enlace);
  enlace.click();
  enlace.remove();
  URL.revokeObjectURL(url);
}

/** Gráfica guardada de una línea y mes (SVG que sirve el backend): se pide con el token y se muestra como blob */
export async function fetchGraficaSvg(mes: string, linea: number): Promise<Blob> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/admin/compilaciones/${mes}/lineas/${linea}/grafica.svg`, { headers: { Authorization: `Bearer ${getStoredToken() ?? ''}` } });
  } catch {
    throw new ErrorAdmin('No se pudo cargar la gráfica. Intenta de nuevo.');
  }
  if (!res.ok) throw new ErrorAdmin(res.status === 404 ? 'Esa gráfica aún no existe.' : 'No se pudo cargar la gráfica. Intenta de nuevo.', res.status);
  return res.blob();
}
