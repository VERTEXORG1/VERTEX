import { createHash } from 'node:crypto';
import { readFile, stat } from 'node:fs/promises';
import path from 'node:path';
import vm from 'node:vm';
import jwt from 'jsonwebtoken';

/* Maqueta 3D de la estación de GLP: se lee (nunca se escribe) de GLP_DIR, que otra herramienta regenera en cualquier momento. */

export const HTML = 'ESTACION_GLP.html';
export const DATOS = 'ESTACION_DATOS.js';
export type NombreArchivo = typeof HTML | typeof DATOS;

export class NoDisponible extends Error {}

interface Copia {
  clave: string;
  texto: string;
  huella: string;
  /** ESTACION_VERSION en el HTML; 0 en el JS */
  numero: number;
}

const copias = new Map<string, Copia>();

/** Devuelve null si el contenido está a medias */
function validar(nombre: NombreArchivo, texto: string): number | null {
  if (nombre === HTML) {
    const version = /ESTACION_VERSION\s*=\s*(\d+)/.exec(texto);
    return version && /<\/html>$/i.test(texto.trimEnd()) ? Number(version[1]) : null;
  }
  if (!texto.trim()) return null;
  try {
    new vm.Script(texto); // solo compila, no ejecuta
    return 0;
  } catch {
    return null;
  }
}

/** Última copia válida del archivo; relee solo si cambió la fecha o el tamaño */
export async function leerArchivo(nombre: NombreArchivo): Promise<Copia> {
  const carpeta = process.env.GLP_DIR;
  if (!carpeta) throw new NoDisponible();
  const ruta = path.join(carpeta, nombre);
  const anterior = copias.get(ruta);
  try {
    const info = await stat(ruta);
    const clave = `${info.mtimeMs}:${info.size}`;
    if (anterior?.clave === clave) return anterior;
    const texto = await readFile(ruta, 'utf8');
    const numero = validar(nombre, texto);
    if (numero !== null) {
      const huella = createHash('sha256').update(texto).digest('hex').slice(0, 16);
      const copia = { clave, texto, huella, numero };
      copias.set(ruta, copia);
      return copia;
    }
  } catch (err) {
    // Si el archivo no existe no está disponible; otro fallo (ocupado) deja la copia anterior
    if ((err as NodeJS.ErrnoException).code === 'ENOENT') throw new NoDisponible();
  }
  if (anterior) return anterior;
  throw new NoDisponible();
}

/** Pase para el iframe: vence con la sesión y no sirve como sesión (no lleva userId ni rol) */
export function firmarPase(version: number, exp: number): string {
  return jwt.sign({ tipo: 'gas', v: version, exp }, process.env.JWT_SECRET as string, { algorithm: 'HS256' });
}

/** Versión que tenía el HTML al emitir el pase; null si el pase no sirve */
export function versionDelPase(pase: string): number | null {
  try {
    const p = jwt.verify(pase, process.env.JWT_SECRET as string, { algorithms: ['HS256'] }) as { tipo?: unknown; v?: unknown };
    return p.tipo === 'gas' && typeof p.v === 'number' ? p.v : null;
  } catch {
    return null;
  }
}

/** ESTACION_DATOS.js pide recargar la página si es más vieja que la versión que exige; ahí se entrega vacío */
export function datosParaPase(texto: string, versionPagina: number): string {
  const exige = /^\s*(?:(?:\/\*[\s\S]*?\*\/|\/\/[^\n]*)\s*)*if\s*\(\s*\(\s*window\.ESTACION_VERSION\s*\|\|\s*0\s*\)\s*<\s*(\d+)\s*\)/.exec(texto);
  return exige && Number(exige[1]) > versionPagina
    ? '/* Hay una versión nueva de la estación: vuelve a abrirla para ver sus datos. */\n'
    : texto;
}
