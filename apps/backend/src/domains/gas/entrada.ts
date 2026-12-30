import type { Request, Response } from 'express';
import { ReglaError } from '../identity/identity.repository';
import { responderError } from '../identity/responder';

/*
 * Validadores de forma comunes a las rutas de GLP (400 sin llegar a la base).
 */

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_CON_ZONA = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)(?::(\d\d)(?:\.\d+)?)?(Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$/;
const MAS_DE_MILISEGUNDOS = /\.\d{4}/;
const MAX_DIAS = 400;

export type Cuerpo = Record<string, unknown>;

export const malo = (mensaje: string) => new ReglaError(400, mensaje);

export function cuerpoDe(req: Request): Cuerpo {
  const c: unknown = req.body;
  if (typeof c !== 'object' || c === null || Array.isArray(c)) throw malo('El cuerpo de la petición debe ser un objeto JSON.');
  return c as Cuerpo;
}

function fechaDe(v: unknown, nombre: string): Date {
  const error = malo(`«${nombre}» debe ser una fecha y hora ISO 8601 con zona (Z o ±hh:mm).`);
  const m = typeof v === 'string' ? ISO_CON_ZONA.exec(v) : null;
  if (!m) throw error;
  const [anio, mes, dia, hora, minuto, segundo] = m.slice(1, 7).map((x) => Number(x ?? 0));
  // Date acepta 30 de febrero corriéndolo a marzo: se compara con lo escrito
  const escrita = new Date(Date.UTC(anio, mes - 1, dia));
  const existe = escrita.getUTCMonth() === mes - 1 && escrita.getUTCDate() === dia;
  if (anio < 1900 || anio > 9998 || !existe || hora > 23 || minuto > 59 || segundo > 59) throw error;
  return new Date(m[0]);
}

/** Fecha ISO 8601 con zona, en segundos enteros (columnas DATETIME2(0)) */
export function instanteDe(v: unknown, nombre: string): Date {
  const d = fechaDe(v, nombre);
  d.setUTCMilliseconds(0);
  return d;
}

/** Igual, conservando milisegundos (columnas DATETIME2(3)); más precisión se rechaza en vez de recortarla */
export function instanteMsDe(v: unknown, nombre: string): Date {
  const d = fechaDe(v, nombre);
  if (MAS_DE_MILISEGUNDOS.test(v as string)) throw malo(`«${nombre}» admite hasta milisegundos.`);
  return d;
}

/** Número con un solo decimal; ausente o null = null */
export function decimalDe(c: Cuerpo, nombre: string, maximo = 9999): number | null {
  const v = c[nombre];
  if (v === undefined || v === null) return null;
  if (typeof v !== 'number' || !Number.isFinite(v)) throw malo(`«${nombre}» debe ser un número.`);
  if (Math.abs(v) > maximo) throw malo(`«${nombre}» está fuera de rango.`);
  // Sin esto el tipo decimal redondearía en silencio
  if (Number(v.toFixed(1)) !== v) throw malo(`«${nombre}» admite un solo decimal.`);
  return v;
}

export function equipoDe(v: unknown): string {
  const equipo = typeof v === 'string' ? v.trim() : '';
  if (!equipo || equipo.length > 30) throw malo('Indique el equipo (de 1 a 30 caracteres).');
  return equipo;
}

export function idDe(c: Cuerpo, nombre: string, maximo = Number.MAX_SAFE_INTEGER): number {
  const v = c[nombre];
  if (typeof v !== 'number' || !Number.isSafeInteger(v) || v <= 0 || v > maximo) throw malo(`«${nombre}» debe ser un número entero positivo.`);
  return v;
}

export function claveDe(v: unknown): string {
  if (typeof v !== 'string' || !UUID.test(v)) throw malo('La clave del envío debe ser un UUID.');
  return v;
}

export function booleanoDe(v: unknown, nombre: string): boolean {
  if (typeof v !== 'boolean') throw malo(`«${nombre}» debe ser verdadero o falso.`);
  return v;
}

/** Al corregir, un dato ausente lo borraría: tiene que venir (con valor o null) */
export function exigir(c: Cuerpo, nombres: string[]): void {
  const faltan = nombres.filter((n) => c[n] === undefined);
  if (faltan.length) throw malo(`Al corregir envíe todos los datos (null si no aplica): falta ${faltan.map((n) => `«${n}»`).join(', ')}.`);
}

/** Rango de consulta de los listados: ?desde&hasta */
export function rangoDe(req: Request): { desde: Date; hasta: Date } {
  const desde = instanteDe(req.query.desde, 'desde');
  const hasta = instanteDe(req.query.hasta, 'hasta');
  if (hasta.getTime() - desde.getTime() > MAX_DIAS * 86_400_000) throw malo(`El rango no puede pasar de ${MAX_DIAS} días.`);
  return { desde, hasta };
}

/** Valida, llama y responde; los errores salen por responderError */
export const ruta = (contexto: string, atender: (req: Request, res: Response) => Promise<void>) => async (req: Request, res: Response) => {
  try {
    await atender(req, res);
  } catch (err) {
    responderError(res, err, contexto);
  }
};
