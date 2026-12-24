import { mkdir, readFile, rename, rm, stat, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import sql from 'mssql';
import { ejecutarSp, PlantaError } from '../admin-planta/admin-planta.db';
import { compilarMes, listarCierres, textoMes, type ArchivoCierre, type CierreMes } from '../admin-espacio/admin-espacio.service';
import { enviarCopia, leerConfigCorreo, type ConfigCorreo, type DestinoCorreo } from './correo.cierre';
import { copiarADrive } from './drive';
import { consultar } from './retencion.db';
import { archivarMes, exportarMes, purgarMes, restaurarYComparar, type Destino } from './retencion.service';

/*
 * Cierre de mes desde la consola de Administración, con copias reales (Drive por rclone,
 * correo enviado y comprobado desde el servidor, USB comprobada por la consola). Reutiliza exportarMes, restaurarYComparar, archivarMes y
 * purgarMes. Nunca purga solo: la purga es una orden aparte sobre un mes ARCHIVADO.
 */

export const DESTINOS_CORREO = ['CORREO_1', 'CORREO_2'] as const;
export type EstadoTarea = 'EN_CURSO' | 'LISTO' | 'ERROR' | 'SIN_TAREA';
export type Paso = 'COMPILAR' | 'EXPORTAR' | 'DRIVE' | 'RESTAURAR' | 'ARCHIVAR' | 'CORREO';
interface Tarea { estado: EstadoTarea; paso: Paso | null; mensaje: string | null; actualizado: Date }

const tareas = new Map<string, Tarea>();
/** Meses cuya copia a Drive falló en la última ejecución del cierre */
const driveFallido = new Set<string>();
/** Mes reservado mientras se validan sus reglas (evita dos cierres simultáneos) */
let reservado: string | null = null;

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
  await ejecutarSp('retencion.registrar_copia_archivo', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['archivo_id', sql.Int, archivoId],
    ['destino', sql.VarChar(8), destino],
    ['huella_ok', sql.Bit, huellaOk],
    ['nota', sql.NVarChar(300), nota],
    ['simulada', sql.Bit, false],
  ]);
}

/*
 * Resultado de la restauración de prueba (diferencia 0): archivo pequeño junto a los datos, para que
 * sobreviva a un reinicio. Vale solo si lista exactamente los archivos y huellas registrados hoy.
 */
const rutaRestauracion = (mes: string) => join(directorioRetencion(), `VERTEX_${mes.replace('-', '')}_restauracion.json`);
const firma = (l: { nombre: string; huella: string }[]) => JSON.stringify(l.map((a) => `${a.nombre}:${a.huella.toLowerCase()}`).sort());

async function guardarRestauracion(mes: string, archivos: { nombre: string; huella: string }[]) {
  await mkdir(directorioRetencion(), { recursive: true });
  const ruta = rutaRestauracion(mes);
  await writeFile(`${ruta}.tmp`, JSON.stringify({ mes, fecha: new Date().toISOString(), archivos }));
  await rename(`${ruta}.tmp`, ruta);
}

/** Fecha de la restauración vigente del mes, o null (ausente, ilegible o de otros archivos) */
async function restauracionVigente(c: CierreMes): Promise<string | null> {
  try {
    const j = JSON.parse(await readFile(rutaRestauracion(c.mes), 'utf8')) as { mes: string; fecha: string; archivos: { nombre: string; huella: string }[] };
    const registrados = archivosDatos(c).map((a) => ({ nombre: a.nombreArchivo, huella: a.huellaHex }));
    const vale = registrados.length > 0 && j.mes === c.mes && typeof j.fecha === 'string' && firma(j.archivos) === firma(registrados);
    return vale ? j.fecha : null;
  } catch {
    return null;
  }
}

/** Archiva si la restauración fue correcta; si faltan copias (409 del procedimiento) devuelve el motivo sin error */
async function intentarArchivar(actorId: string, mes: string): Promise<{ archivado: boolean; motivo: string | null }> {
  const c = await obtenerCierre(mes);
  if (!(await restauracionVigente(c))) {
    // Sin restauración vigente no se re-exporta (borraría las copias ya registradas): se restaura con los archivos que ya están
    const locales = archivosDatos(c).map((a) => ({ ruta: join(directorioRetencion(), a.nombreArchivo), huella: Buffer.from(a.huellaHex, 'hex') }));
    for (const l of locales) if (!(await existe(l.ruta))) return { archivado: false, motivo: `Falta ${l.ruta}: ejecuta el cierre de nuevo.` };
    const r = await restaurarYComparar(mes, locales);
    if (r.diferencias.length > 0) return { archivado: false, motivo: `La restauración tiene ${r.diferencias.length} diferencia(s).` };
    await guardarRestauracion(mes, archivosDatos(c).map((a) => ({ nombre: a.nombreArchivo, huella: a.huellaHex })));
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

/** Arranca el cierre en segundo plano (compilar si falta → exportar → Drive → restaurar → archivar). Nunca purga */
export async function iniciarCierre(actorId: string, mes: string) {
  // La reserva va antes del primer await: dos peticiones simultáneas no abren dos cierres
  if (reservado !== null || hayCierreEnCurso()) throw new PlantaError(409, 'Cierre en curso', null);
  reservado = mes;
  try {
    const fila = (await listarCierresPantalla()).find((x) => x.mes === mes);
    if (!fila) throw new PlantaError(404, `El mes ${mes} no tiene datos.`, null);
    if (!fila.puedeCerrar) throw new PlantaError(409, fila.motivo ?? `El mes ${mes} no se puede cerrar.`, null);
    await rm(rutaRestauracion(mes), { force: true });
    driveFallido.delete(mes);
    if (fila.compilado) fijar(mes, 'EN_CURSO', 'EXPORTAR', 'Exportando el detalle del mes');
    else fijar(mes, 'EN_CURSO', 'COMPILAR', 'Compilando el mes y sus gráficas');
    void ejecutarCierre(actorId, mes, !fila.compilado);
    return { mes, estado: 'EN_CURSO' as const };
  } finally {
    reservado = null;
  }
}

async function ejecutarCierre(actorId: string, mes: string, compilar: boolean) {
  let errorDrive: string | null = null;
  try {
    if (compilar) {
      await compilarMes(mes);
      fijar(mes, 'EN_CURSO', 'EXPORTAR', 'Exportando el detalle del mes');
    }
    const archivos = await exportarMes(actorId, mes, directorioRetencion());
    if (archivos.length === 0) throw new Error(`El mes ${mes} no tiene detalle de 5 min para archivar`);
    fijar(mes, 'EN_CURSO', 'DRIVE', `Copiando ${archivos.length} archivo(s) a Drive`);
    for (const a of archivos) {
      try {
        const r = await copiarADrive(a.ruta, a.nombre, mes, a.huella);
        await registrar(actorId, a.archivoId, 'DRIVE', r.huellaOk, null);
        if (!r.huellaOk) {
          errorDrive = `La huella en Drive de ${a.nombre} no coincide`;
          driveFallido.add(mes);
          break;
        }
      } catch (err) {
        errorDrive = texto(err);
        driveFallido.add(mes);
        break;
      }
    }
    fijar(mes, 'EN_CURSO', 'RESTAURAR', 'Restauración de prueba en una base temporal');
    const r = await restaurarYComparar(mes, archivos.map((a) => ({ ruta: a.ruta, huella: a.huella })));
    if (r.diferencias.length > 0) return fijar(mes, 'ERROR', 'RESTAURAR', `La restauración tiene ${r.diferencias.length} diferencia(s): el mes no se archiva`);
    await guardarRestauracion(mes, archivos.map((a) => ({ nombre: a.nombre, huella: a.huella.toString('hex') })));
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

/** Registro de la copia en USB: el navegador ya copió y comprobó el SHA-256 */
export async function registrarCopiaUsb(actorId: string, mes: string) {
  const c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO']);
  const archivos = archivosDatos(c);
  if (archivos.length === 0) throw new PlantaError(409, `El mes ${mes} no tiene archivos exportados.`, null);
  const copias: { archivoId: number; destino: Destino; huellaOk: boolean }[] = [];
  for (const a of archivos) {
    await registrar(actorId, a.archivoId, 'USB', true, 'USB verificada por la consola');
    copias.push({ archivoId: a.archivoId, destino: 'USB', huellaOk: true });
  }
  const archivado = c.estado === 'COMPILADO' ? (await intentarArchivar(actorId, mes)).archivado : false;
  // Si hay un envío por correo en curso, su estado (que excluye otro cierre) no se toca
  if (archivado && tareas.get(mes)?.estado !== 'EN_CURSO') fijar(mes, 'LISTO', 'ARCHIVAR', `Mes ${mes} archivado`);
  return { copias, archivado };
}

const NOMBRE_DESTINO: Record<string, string> = { DRIVE: 'Drive', CORREO_1: 'Correo 1', CORREO_2: 'Correo 2', USB: 'USB' };

/** Envía en segundo plano la copia del mes a un correo y la registra solo si se comprueba. Nunca purga */
export async function iniciarCopiaCorreo(actorId: string, mes: string, destino: DestinoCorreo) {
  if (reservado !== null || hayCierreEnCurso()) throw new PlantaError(409, 'Cierre en curso', null);
  reservado = mes;
  try {
    const cfg = leerConfigCorreo(destino);
    const c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO']);
    const archivos = archivosDatos(c);
    if (archivos.length === 0) throw new PlantaError(409, `El mes ${mes} no tiene archivos exportados.`, null);
    fijar(mes, 'EN_CURSO', 'CORREO', 'Comprobando los archivos antes de enviar');
    void ejecutarCopiaCorreo(actorId, mes, destino, cfg, archivos);
    return { mes, estado: 'EN_CURSO' as const };
  } finally {
    reservado = null;
  }
}

async function ejecutarCopiaCorreo(actorId: string, mes: string, destino: DestinoCorreo, cfg: ConfigCorreo, archivos: ArchivoCierre[]) {
  const nombre = NOMBRE_DESTINO[destino];
  let registrada = false;
  try {
    const locales = archivos.map((a) => ({ nombre: a.nombreArchivo, ruta: join(directorioRetencion(), a.nombreArchivo), huella: a.huellaHex }));
    await enviarCopia(cfg, mes, locales, (m) => fijar(mes, 'EN_CURSO', 'CORREO', `${nombre}: ${m}`));
    for (const a of archivos) await registrar(actorId, a.archivoId, destino, true, 'Enviado por correo desde la consola; huella comprobada en la copia enviada');
    registrada = true;
    // Se vuelve a leer: mientras se enviaba, otra copia pudo haber archivado el mes
    let c = await obtenerCierre(mes, ['COMPILADO', 'ARCHIVADO']);
    let motivo: string | null = null;
    if (c.estado === 'COMPILADO') {
      fijar(mes, 'EN_CURSO', 'CORREO', `${nombre} verificado; revisando si el mes se puede archivar`);
      const r = await intentarArchivar(actorId, mes);
      if (r.archivado) return fijar(mes, 'LISTO', 'CORREO', `${nombre} verificado. Mes ${mes} archivado`);
      motivo = r.motivo;
      c = await obtenerCierre(mes);
    } else {
      return fijar(mes, 'LISTO', 'CORREO', `${nombre} verificado. El mes ${mes} ya está archivado`);
    }
    const faltan = [...new Set(archivosDatos(c).flatMap((a) => a.destinosFaltantes))].map((d) => NOMBRE_DESTINO[d] ?? d);
    const resto = faltan.length > 0 ? `Faltan copias en: ${faltan.join(', ')}` : (motivo ?? 'El mes aún no se archivó');
    fijar(mes, 'LISTO', 'CORREO', `${nombre} verificado. ${resto}`);
  } catch (err) {
    fijar(mes, 'ERROR', 'CORREO', registrada ? `${nombre} quedó registrado, pero no se pudo archivar: ${texto(err)}` : texto(err));
  }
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

/* ── Pantalla «Cierres mensuales»: cada mes con datos y solo lo ejecutado de verdad en este servidor ── */

export interface PasoCierre {
  hecho: boolean;
  fecha: string | null;
}
type ClavePaso = 'compilar' | 'archivos' | 'drive' | 'restauracion';

export interface CierrePantalla extends CierreMes {
  compilado: boolean;
  pasos: Record<ClavePaso, PasoCierre>;
  enCurso: Paso | null;
  puedeCerrar: boolean;
  motivo: string | null;
}

const CLAVES: ClavePaso[] = ['compilar', 'archivos', 'drive', 'restauracion'];
const ORDEN: Paso[] = ['COMPILAR', 'EXPORTAR', 'DRIVE', 'RESTAURAR', 'ARCHIVAR'];
const NOMBRES_MES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

const paso = (hecho: boolean, fecha: string | null | undefined): PasoCierre => ({ hecho, fecha: hecho ? (fecha ?? null) : null });
const mayor = (fechas: (string | null | undefined)[]) => fechas.filter((f): f is string => !!f).sort().at(-1) ?? null;
const hayCierreEnCurso = () => [...tareas.values()].some((t) => t.estado === 'EN_CURSO');
const archivado = (estado: string) => estado === 'ARCHIVADO' || estado === 'PURGADO';

/** Meses 'AAAA-MM' del primero al último con resúmenes diarios */
async function mesesConDatos(): Promise<string[]> {
  const r = await consultar('SELECT MIN(fecha) AS desde, MAX(fecha) AS hasta FROM planta.ResumenDiarioEquipo');
  const desde = textoMes(r.recordset[0]?.desde);
  const hasta = textoMes(r.recordset[0]?.hasta);
  const meses: string[] = [];
  if (!desde || !hasta) return meses;
  for (const d = new Date(`${desde}-01T00:00:00Z`); d.toISOString().slice(0, 7) <= hasta; d.setUTCMonth(d.getUTCMonth() + 1)) meses.push(d.toISOString().slice(0, 7));
  return meses;
}

async function archivosEnDisco(archivos: ArchivoCierre[]) {
  for (const a of archivos) {
    try {
      const s = await stat(join(directorioRetencion(), a.nombreArchivo));
      if (!s.isFile() || s.size !== a.tamanoBytes) return false;
    } catch {
      return false;
    }
  }
  return archivos.length > 0;
}

async function pasosDeLaBase(c: CierreMes): Promise<Record<ClavePaso, PasoCierre>> {
  const archivos = archivosDatos(c);
  const enDrive = archivos.map((a) => a.copias.find((k) => k.destino === 'DRIVE' && k.huellaOk === true));
  // En un mes archivado o purgado se confía en la base: los archivos ya pueden no estar en disco
  const exportado = archivado(c.estado) || (await archivosEnDisco(archivos));
  const restaurado = await restauracionVigente(c);
  return {
    compilar: paso(true, c.compiladoEn),
    archivos: paso(exportado, mayor(archivos.map((a) => a.generadoEn))),
    drive: paso(exportado && archivos.length > 0 && enDrive.every(Boolean), mayor(enDrive.map((k) => k?.verificadoEn))),
    restauracion: paso(archivado(c.estado) || restaurado !== null, restaurado ?? c.archivadoEn),
  };
}

/** Con un cierre en curso los pasos salen de la tarea: hechos solo los anteriores al actual */
function pasosEnCurso(c: CierreMes, base: Record<ClavePaso, PasoCierre>, fechaRestauracion: string | null, actual: Paso) {
  const fechas: Record<ClavePaso, string | null | undefined> = {
    compilar: c.compiladoEn,
    archivos: mayor(archivosDatos(c).map((a) => a.generadoEn)),
    drive: base.drive.fecha,
    restauracion: fechaRestauracion,
  };
  const i = ORDEN.indexOf(actual);
  return Object.fromEntries(CLAVES.map((k, n) => [k, paso(n < i && !(k === 'drive' && driveFallido.has(c.mes)), fechas[k])])) as Record<ClavePaso, PasoCierre>;
}

/** Un mes por fila (más reciente primero), compilado o no, con sus pasos y si se puede cerrar */
export async function listarCierresPantalla(): Promise<CierrePantalla[]> {
  const [conDatos, compilados] = await Promise.all([mesesConDatos(), listarCierres()]);
  const meses = [...new Set([...conDatos, ...compilados.map((c) => c.mes)])].sort();
  const mesActual = new Date().toISOString().slice(0, 7);
  const filas: CierrePantalla[] = [];
  let pendiente: string | null = null; // primer mes (el más antiguo) sin cerrar
  for (const mes of meses) {
    const comp = compilados.find((c) => c.mes === mes);
    const c: CierreMes = comp ?? { mes, estado: 'SIN_COMPILAR', archivadoEn: null, compiladoEn: null, restauracionOk: false, filasDetalle: null, archivos: [] };
    let pasos = comp ? await pasosDeLaBase(comp) : (Object.fromEntries(CLAVES.map((k) => [k, paso(false, null)])) as Record<ClavePaso, PasoCierre>);
    const t = tareas.get(mes);
    const enCurso = t?.estado === 'EN_CURSO' ? t.paso : null;
    // El envío por correo no rehace ningún paso: se muestran los que ya están hechos
    if (enCurso && enCurso !== 'CORREO') pasos = pasosEnCurso(c, pasos, await restauracionVigente(c), enCurso);
    const cerrado = archivado(c.estado) || (pasos.drive.hecho && pasos.restauracion.hecho);
    let motivo: string | null = null;
    if (archivado(c.estado)) motivo = 'Mes archivado';
    else if (hayCierreEnCurso()) motivo = 'Cierre en curso';
    else if (cerrado) motivo = 'Mes cerrado';
    else if (mes >= mesActual) motivo = 'Mes sin terminar';
    else if (pendiente) {
      const anio = pendiente.slice(0, 4) === mes.slice(0, 4) ? '' : ` ${pendiente.slice(0, 4)}`;
      motivo = `Primero ${NOMBRES_MES[Number(pendiente.slice(5)) - 1]}${anio}`;
    }
    if (!cerrado) pendiente ??= mes;
    // Sin archivos en este servidor, los registrados (copiados con la base) no se muestran como válidos
    const archivos = c.estado === 'COMPILADO' && !pasos.archivos.hecho ? [] : c.archivos;
    filas.push({ ...c, archivos, compilado: !!comp, pasos, enCurso, puedeCerrar: motivo === null, motivo });
  }
  return filas.reverse();
}
