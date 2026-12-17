import { stat } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import sql from 'mssql';
import { ejecutarSp, PlantaError } from '../admin-planta/admin-planta.db';
import { listarCierres, type ArchivoCierre, type CierreMes } from '../admin-espacio/admin-espacio.service';
import { copiarADrive } from './drive';
import { archivarMes, exportarMes, purgarMes, restaurarYComparar, type Destino } from './retencion.service';

/*
 * Cierre de mes desde la consola de Administración, con copias reales (Drive por rclone,
 * correos y USB confirmados a mano). Reutiliza exportarMes, restaurarYComparar, archivarMes y
 * purgarMes. Nunca purga solo: la purga es una orden aparte sobre un mes ARCHIVADO.
 */

export const MANUALES = ['CORREO_1', 'CORREO_2', 'USB'] as const;
export type EstadoTarea = 'EN_CURSO' | 'LISTO' | 'ERROR' | 'SIN_TAREA';
export type Paso = 'EXPORTAR' | 'DRIVE' | 'RESTAURAR' | 'ARCHIVAR';
interface Tarea { estado: EstadoTarea; paso: Paso | null; mensaje: string | null; actualizado: Date }

const tareas = new Map<string, Tarea>();
/** Mes → la restauración de prueba dio diferencia 0 en este proceso (permite archivar tras una copia manual) */
const restauraciones = new Set<string>();

export const directorioRetencion = () => resolve(process.env.RETENCION_DIR || './retencion');

function fijar(mes: string, estado: EstadoTarea, paso: Paso | null, mensaje: string | null) {
  tareas.set(mes, { estado, paso, mensaje, actualizado: new Date() });
}

export function estadoCierre(mes: string) {
  const t = tareas.get(mes);
  return { mes, estado: t?.estado ?? 'SIN_TAREA', paso: t?.paso ?? null, mensaje: t?.mensaje ?? null, actualizado: (t?.actualizado ?? new Date()).toISOString() };
}

/** El mes tiene que estar compilado (COMPILADO, o ARCHIVADO/PURGADO si se pide permitirlo) */
export async function obtenerCierre(mes: string, permitidos: string[] = ['COMPILADO']): Promise<CierreMes> {
  const c = (await listarCierres()).find((x) => x.mes === mes);
  if (!c) throw new PlantaError(404, `El mes ${mes} no está compilado.`, null);
  if (!permitidos.includes(c.estado)) throw new PlantaError(409, `El mes ${mes} está ${c.estado}; se esperaba ${permitidos.join(' o ')}.`, null);
  return c;
}

const archivosDatos = (c: CierreMes): ArchivoCierre[] => c.archivos.filter((a) => a.tipo === 'DATOS_5MIN');

async function registrar(actorId: string, archivoId: number, destino: Destino, huellaOk: boolean, nota: string | null) {
  await ejecutarSp('dbo.sp_vx_copia_archivo_registrar_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['archivo_id', sql.Int, archivoId],
    ['destino', sql.VarChar(8), destino],
    ['huella_ok', sql.Bit, huellaOk],
    ['nota', sql.NVarChar(300), nota],
    ['simulada', sql.Bit, false],
  ]);
}

/** Archiva si la restauración fue correcta; si faltan copias (409 del procedimiento) devuelve el motivo sin error */
async function intentarArchivar(actorId: string, mes: string): Promise<{ archivado: boolean; motivo: string | null }> {
  if (!restauraciones.has(mes)) {
    // Tras un reinicio no se re-exporta (borraría las copias ya registradas): se restaura con los archivos que ya están
    const c = await obtenerCierre(mes);
    const locales = archivosDatos(c).map((a) => ({ ruta: join(directorioRetencion(), a.nombreArchivo), huella: Buffer.from(a.huellaHex, 'hex') }));
    for (const l of locales) if (!(await existe(l.ruta))) return { archivado: false, motivo: `Falta ${l.ruta}: ejecuta el cierre de nuevo.` };
    const r = await restaurarYComparar(mes, locales);
    if (r.diferencias.length > 0) return { archivado: false, motivo: `La restauración tiene ${r.diferencias.length} diferencia(s).` };
    restauraciones.add(mes);
  }
  try {
    await archivarMes(actorId, mes, true, `Cierre ${mes} desde la consola: restauración con diferencia 0`);
    return { archivado: true, motivo: null };
  } catch (err) {
    if (err instanceof PlantaError && err.status === 409) return { archivado: false, motivo: err.message };
    throw err;
  }
}

const texto = (e: unknown) => (e instanceof Error ? e.message : String(e));

/** Arranca el cierre en segundo plano (exportar → Drive → restaurar → archivar). Nunca purga */
export async function iniciarCierre(actorId: string, mes: string) {
  if (tareas.get(mes)?.estado === 'EN_CURSO') throw new PlantaError(409, `Ya hay un cierre de ${mes} en curso.`, null);
  await obtenerCierre(mes);
  fijar(mes, 'EN_CURSO', 'EXPORTAR', 'Exportando el detalle del mes');
  restauraciones.delete(mes);
  void ejecutarCierre(actorId, mes);
  return { mes, estado: 'EN_CURSO' as const };
}

async function ejecutarCierre(actorId: string, mes: string) {
  let errorDrive: string | null = null;
  try {
    const archivos = await exportarMes(actorId, mes, directorioRetencion());
    if (archivos.length === 0) throw new Error(`El mes ${mes} no tiene detalle de 5 min para archivar`);
    fijar(mes, 'EN_CURSO', 'DRIVE', `Copiando ${archivos.length} archivo(s) a Drive`);
    for (const a of archivos) {
      try {
        const r = await copiarADrive(a.ruta, a.nombre, mes, a.huella);
        await registrar(actorId, a.archivoId, 'DRIVE', r.huellaOk, null);
        if (!r.huellaOk) {
          errorDrive = `La huella en Drive de ${a.nombre} no coincide`;
          break;
        }
      } catch (err) {
        errorDrive = texto(err);
        break;
      }
    }
    fijar(mes, 'EN_CURSO', 'RESTAURAR', 'Restauración de prueba en una base temporal');
    const r = await restaurarYComparar(mes, archivos.map((a) => ({ ruta: a.ruta, huella: a.huella })));
    if (r.diferencias.length > 0) return fijar(mes, 'ERROR', 'RESTAURAR', `La restauración tiene ${r.diferencias.length} diferencia(s): el mes no se archiva`);
    restauraciones.add(mes);
    fijar(mes, 'EN_CURSO', 'ARCHIVAR', 'Archivando el mes');
    const a = await intentarArchivar(actorId, mes);
    if (a.archivado) return fijar(mes, 'LISTO', 'ARCHIVAR', `Mes ${mes} archivado`);
    if (errorDrive) return fijar(mes, 'ERROR', 'DRIVE', `Drive: ${errorDrive}. Restauración correcta; reintenta la copia a Drive.`);
    fijar(mes, 'LISTO', 'ARCHIVAR', `Restauración correcta; en espera de copias: ${a.motivo ?? ''}`.trim());
  } catch (err) {
    // Un fallo de Drive anterior no se pierde si después falla otro paso
    fijar(mes, 'ERROR', tareas.get(mes)?.paso ?? null, texto(err) + (errorDrive ? ` · Drive: ${errorDrive}` : ''));
  }
}

/** Reintenta solo la copia a Drive de los archivos del mes (síncrono) */
export async function reintentarDrive(actorId: string, mes: string) {
  const c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO']);
  const archivos = archivosDatos(c);
  if (archivos.length === 0) throw new PlantaError(409, `El mes ${mes} no tiene archivos exportados.`, null);
  const copias: { archivoId: number; destino: 'DRIVE'; huellaOk: boolean }[] = [];
  for (const a of archivos) {
    const ruta = join(directorioRetencion(), a.nombreArchivo);
    if (!(await existe(ruta))) throw new PlantaError(404, `No está el archivo ${a.nombreArchivo} en la carpeta de retención.`, null);
    const r = await copiarADrive(ruta, a.nombreArchivo, mes, Buffer.from(a.huellaHex, 'hex'));
    await registrar(actorId, a.archivoId, 'DRIVE', r.huellaOk, null);
    copias.push({ archivoId: a.archivoId, destino: 'DRIVE', huellaOk: r.huellaOk });
  }
  const archivado = c.estado === 'COMPILADO' && copias.every((x) => x.huellaOk) ? (await intentarArchivar(actorId, mes)).archivado : false;
  return { copias, archivado };
}

/** Registro manual (correo 1, correo 2 o USB): el administrador confirma que el SHA-256 coincide */
export async function registrarCopiaManual(actorId: string, mes: string, destino: (typeof MANUALES)[number]) {
  const c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO']);
  const archivos = archivosDatos(c);
  if (archivos.length === 0) throw new PlantaError(409, `El mes ${mes} no tiene archivos exportados.`, null);
  const copias: { archivoId: number; destino: Destino; huellaOk: boolean }[] = [];
  for (const a of archivos) {
    await registrar(actorId, a.archivoId, destino, true, 'Registro manual; huella confirmada por el administrador');
    copias.push({ archivoId: a.archivoId, destino, huellaOk: true });
  }
  const archivado = c.estado === 'COMPILADO' ? (await intentarArchivar(actorId, mes)).archivado : false;
  if (archivado) fijar(mes, 'LISTO', 'ARCHIVAR', `Mes ${mes} archivado`);
  return { copias, archivado };
}

async function existe(ruta: string) {
  try {
    return (await stat(ruta)).isFile();
  } catch {
    return false;
  }
}

/** Ruta del archivo comprimido del mes (solo nombres registrados en la base: sin rutas libres) */
export async function archivoParaDescarga(mes: string, archivoId: number) {
  const c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO', 'PURGADO']);
  const a = archivosDatos(c).find((x) => x.archivoId === archivoId);
  if (!a) throw new PlantaError(404, 'El archivo no pertenece a ese mes.', null);
  const ruta = join(directorioRetencion(), a.nombreArchivo);
  if (!(await existe(ruta))) throw new PlantaError(404, `El archivo ${a.nombreArchivo} no está en la carpeta de retención del servidor.`, null);
  return { ruta, nombre: a.nombreArchivo };
}

/** Purga del detalle de un mes ARCHIVADO (el procedimiento vuelve a exigir copias y filas) */
export async function purgarMesArchivado(mes: string) {
  await obtenerCierre(mes, ['ARCHIVADO']);
  return purgarMes(mes);
}
