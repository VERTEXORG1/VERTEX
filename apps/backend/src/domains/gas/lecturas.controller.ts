import type { Request, Response } from 'express';
import { ReglaError } from '../identity/identity.repository';
import { ipDe, responderError } from '../identity/responder';
import * as repo from './lecturas.repository';

/*
 * Rutas de lecturas de GLP. Aquí solo se valida la forma (400 sin llegar a la base); los rangos de cada medición, la
 * fecha futura y «al menos una medición» los decide el procedimiento. El actor sale siempre de la sesión.
 */

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_CON_ZONA = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)(?::(\d\d)(?:\.\d+)?)?(Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$/;
const MAX_DIAS = 400;

type Cuerpo = Record<string, unknown>;

const malo = (mensaje: string) => new ReglaError(400, mensaje);

function cuerpoDe(req: Request): Cuerpo {
  const c: unknown = req.body;
  if (typeof c !== 'object' || c === null || Array.isArray(c)) throw malo('El cuerpo de la petición debe ser un objeto JSON.');
  return c as Cuerpo;
}

/** Fecha ISO 8601 con zona, en segundos enteros (la base guarda DATETIME2(0)) */
function instanteDe(v: unknown, nombre: string): Date {
  const error = malo(`«${nombre}» debe ser una fecha y hora ISO 8601 con zona (Z o ±hh:mm).`);
  const m = typeof v === 'string' ? ISO_CON_ZONA.exec(v) : null;
  if (!m) throw error;
  const [anio, mes, dia, hora, minuto, segundo] = m.slice(1, 7).map((x) => Number(x ?? 0));
  // Date acepta 30 de febrero corriéndolo a marzo: se compara con lo escrito
  const escrita = new Date(Date.UTC(anio, mes - 1, dia));
  const existe = escrita.getUTCMonth() === mes - 1 && escrita.getUTCDate() === dia;
  if (anio < 1900 || anio > 9998 || !existe || hora > 23 || minuto > 59 || segundo > 59) throw error;
  const d = new Date(m[0]);
  d.setUTCMilliseconds(0);
  return d;
}

function medicionDe(c: Cuerpo, nombre: string): number | null {
  const v = c[nombre];
  if (v === undefined || v === null) return null;
  if (typeof v !== 'number' || !Number.isFinite(v)) throw malo(`«${nombre}» debe ser un número.`);
  if (Math.abs(v) > 9999) throw malo(`«${nombre}» está fuera de rango.`);
  // Sin esto el tipo decimal redondearía en silencio
  if (Number(v.toFixed(1)) !== v) throw malo(`«${nombre}» admite un solo decimal.`);
  return v;
}

function equipoDe(v: unknown): string {
  const equipo = typeof v === 'string' ? v.trim() : '';
  if (!equipo || equipo.length > 30) throw malo('Indique el equipo (de 1 a 30 caracteres).');
  return equipo;
}

function lecturaIdDe(c: Cuerpo): number {
  const v = c.lecturaId;
  if (typeof v !== 'number' || !Number.isSafeInteger(v) || v <= 0) throw malo('«lecturaId» debe ser un número entero positivo.');
  return v;
}

function medidasDe(c: Cuerpo): repo.Medidas {
  const { clave, origen = 'PAGINA', estimado = false } = c;
  if (typeof clave !== 'string' || !UUID.test(clave)) throw malo('La clave del envío debe ser un UUID.');
  if (origen !== 'PAGINA' && origen !== 'CHAT') throw malo('El origen debe ser PAGINA o CHAT.');
  if (typeof estimado !== 'boolean') throw malo('«estimado» debe ser verdadero o falso.');
  return {
    clave,
    origen,
    estimado,
    instante: instanteDe(c.instante, 'instante'),
    nivelIzq: medicionDe(c, 'nivelIzq'),
    nivelDer: medicionDe(c, 'nivelDer'),
    magnatel: medicionDe(c, 'magnatel'),
    presionPsi: medicionDe(c, 'presionPsi'),
    temperaturaC: medicionDe(c, 'temperaturaC'),
  };
}

/** Valida, llama y responde; los errores salen por responderError */
const ruta = (contexto: string, atender: (req: Request, res: Response) => Promise<void>) => async (req: Request, res: Response) => {
  try {
    await atender(req, res);
  } catch (err) {
    responderError(res, err, contexto);
  }
};

export const getLecturas = ruta('listar lecturas de GLP', async (req, res) => {
  const desde = instanteDe(req.query.desde, 'desde');
  const hasta = instanteDe(req.query.hasta, 'hasta');
  if (hasta.getTime() - desde.getTime() > MAX_DIAS * 86_400_000) throw malo(`El rango no puede pasar de ${MAX_DIAS} días.`);
  const equipo = req.query.equipo === undefined ? null : equipoDe(req.query.equipo);
  res.json({ lecturas: await repo.listarLecturas(req.usuario!.userId, desde, hasta, equipo, req.query.anuladas === '1') });
});

export const postLectura = ruta('registrar lectura de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const r = await repo.registrarLectura(req.usuario!.userId, ipDe(req), equipoDe(c.equipo), medidasDe(c));
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postCorregirLectura = ruta('corregir lectura de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const r = await repo.corregirLectura(req.usuario!.userId, ipDe(req), lecturaIdDe(c), medidasDe(c));
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postAnularLectura = ruta('anular lectura de GLP', async (req, res) => {
  const lecturaId = lecturaIdDe(cuerpoDe(req));
  res.json({ lectura: await repo.anularLectura(req.usuario!.userId, ipDe(req), lecturaId) });
});
