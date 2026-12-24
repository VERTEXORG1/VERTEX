import { ErrorAdmin } from '../../consola/adminApi';
import { bajarArchivoCierre, registrarCopia } from './pantallaAdmin.service';
import type { ArchivoCierre } from './pantallaAdmin.service';

/** Copia de los archivos de un mes a la memoria USB con la huella comprobada; sin React */

export const CARPETA_USB = 'VERTEX_cierres';

/** Lo mínimo de File System Access API que se usa (showDirectoryPicker no está en lib.dom) */
export interface ArchivoUsb {
  getFile(): Promise<{ arrayBuffer(): Promise<ArrayBuffer> }>;
  createWritable(): Promise<{ write(datos: ArrayBuffer): Promise<void>; close(): Promise<void>; abort(): Promise<void> }>;
}
export interface CarpetaUsb {
  name: string;
  getDirectoryHandle(nombre: string, opciones?: { create?: boolean }): Promise<CarpetaUsb>;
  getFileHandle(nombre: string, opciones?: { create?: boolean }): Promise<ArchivoUsb>;
}
type ConSelector = { showDirectoryPicker?: (opciones: { mode: 'readwrite' }) => Promise<CarpetaUsb> };

const nombreError = (e: unknown) => (e as { name?: string } | null)?.name;

async function huellaDe(datos: ArrayBuffer): Promise<string> {
  const resumen = await crypto.subtle.digest('SHA-256', new Uint8Array(datos));
  return [...new Uint8Array(resumen)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

const huellaEnDisco = async (archivo: ArchivoUsb) => huellaDe(await (await archivo.getFile()).arrayBuffer());

async function existente(carpeta: CarpetaUsb, nombre: string): Promise<ArchivoUsb | null> {
  try {
    return await carpeta.getFileHandle(nombre);
  } catch (e) {
    if (nombreError(e) === 'NotFoundError') return null;
    throw e;
  }
}

async function copiarArchivo(mes: string, f: ArchivoCierre, carpeta: CarpetaUsb): Promise<void> {
  const esperada = (f.huellaHex ?? '').toLowerCase();
  const previo = await existente(carpeta, f.nombreArchivo);
  if (previo && (await huellaEnDisco(previo)) === esperada) return;
  const datos = await (await bajarArchivoCierre(mes, f.archivoId)).arrayBuffer();
  if ((await huellaDe(datos)) !== esperada) throw new ErrorAdmin(`La huella de ${f.nombreArchivo} descargado no coincide. No se registró la copia.`);
  const archivo = previo ?? (await carpeta.getFileHandle(f.nombreArchivo, { create: true }));
  const salida = await archivo.createWritable();
  try {
    await salida.write(datos);
    await salida.close();
  } catch (e) {
    await salida.abort().catch(() => undefined);
    throw e;
  }
  if ((await huellaEnDisco(archivo)) !== esperada) throw new ErrorAdmin(`La huella de ${f.nombreArchivo} en la USB no coincide. No se registró la copia.`);
}

/**
 * Debe llamarse directamente desde la pulsación: el selector de carpeta exige el gesto del usuario.
 * Devuelve false si el usuario cancela; true si todo quedó copiado, comprobado y registrado.
 */
export async function copiarAUsb(mes: string, archivos: ArchivoCierre[], onAvance?: (actual: number, total: number) => void): Promise<boolean> {
  const ventana = window as unknown as ConSelector;
  if (!ventana.showDirectoryPicker) throw new ErrorAdmin('Abre esta pantalla en Chrome o Edge para copiar a la USB.');
  let elegida: CarpetaUsb;
  try {
    elegida = await ventana.showDirectoryPicker({ mode: 'readwrite' });
  } catch (e) {
    if (nombreError(e) === 'AbortError') return false;
    throw new ErrorAdmin('No se pudo abrir la carpeta de la USB. No se registró la copia.');
  }
  if (!archivos.length) throw new ErrorAdmin('Este mes no tiene archivos para copiar. No se registró la copia.');
  const sinHuella = archivos.find((f) => !f.huellaHex);
  if (sinHuella) throw new ErrorAdmin(`${sinHuella.nombreArchivo} no tiene huella SHA-256. No se registró la copia.`);
  try {
    const raiz = elegida.name.toLowerCase() === CARPETA_USB.toLowerCase() ? elegida : await elegida.getDirectoryHandle(CARPETA_USB, { create: true });
    const carpeta = await raiz.getDirectoryHandle(mes, { create: true });
    for (const [i, f] of archivos.entries()) {
      onAvance?.(i + 1, archivos.length);
      await copiarArchivo(mes, f, carpeta);
    }
  } catch (e) {
    if (e instanceof ErrorAdmin) throw e;
    throw new ErrorAdmin('No se pudo escribir en la USB. Revisa que siga conectada e intenta de nuevo; no se registró la copia.');
  }
  await registrarCopia(mes, 'USB');
  return true;
}
