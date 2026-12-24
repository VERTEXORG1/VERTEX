import { randomUUID, createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { ImapFlow, type MessageStructureObject } from 'imapflow';
import { createTransport } from 'nodemailer';
import { PlantaError } from '../admin-planta/admin-planta.db';

/*
 * Copia del cierre de mes por correo: envía los archivos por SMTP y los comprueba descargándolos
 * por IMAP desde Enviados (huella SHA-256). Ni la clave ni las direcciones salen en mensajes o registros:
 * por eso nunca se propaga el texto de los errores de las librerías, solo su código.
 */

export type DestinoCorreo = 'CORREO_1' | 'CORREO_2';
export interface ConfigCorreo { usuario: string; clave: string; para: string; smtp: string; imap: string }
export interface ArchivoCorreo { nombre: string; ruta: string; huella: string }
interface Adjunto extends ArchivoCorreo { tamano: number }

/** Bytes sin codificar por mensaje (Gmail admite 25 MB ya en base64) */
export const TOPE_MENSAJE = 17 * 1024 * 1024;
/** Búsqueda en Enviados: unos 60 s en total */
export const ESPERA_ENVIADOS = { intentos: 21, intervaloMs: 3000 };
const TIEMPOS = { connectionTimeout: 30_000, greetingTimeout: 30_000, socketTimeout: 120_000 };

/** Error con texto propio: es seguro mostrarlo */
export class ErrorCorreo extends Error {}

export function leerConfigCorreo(destino: DestinoCorreo): ConfigCorreo {
  const e = process.env;
  const usuario = e.CORREO_USUARIO?.trim();
  const clave = e.CORREO_CLAVE?.trim();
  const para = e[destino]?.trim();
  if (!usuario || !clave || !para) throw new PlantaError(503, 'El correo no está configurado en el servidor.', null);
  return { usuario, clave, para, smtp: e.CORREO_SMTP_HOST?.trim() || 'smtp.gmail.com', imap: e.CORREO_IMAP_HOST?.trim() || 'imap.gmail.com' };
}

async function huellaDeFlujo(flujo: AsyncIterable<Buffer | string>) {
  const h = createHash('sha256');
  for await (const trozo of flujo) h.update(trozo);
  return h.digest('hex');
}

/** Reparte los archivos, en orden, en grupos que no pasen del tope */
export function agrupar<T extends { nombre: string; tamano: number }>(archivos: T[], tope = TOPE_MENSAJE): T[][] {
  const grupos: T[][] = [];
  let suma = 0;
  for (const a of archivos) {
    if (a.tamano > tope) throw new ErrorCorreo(`El archivo ${a.nombre} es demasiado grande para enviarlo por correo.`);
    if (grupos.length === 0 || suma + a.tamano > tope) {
      grupos.push([]);
      suma = 0;
    }
    grupos[grupos.length - 1].push(a);
    suma += a.tamano;
  }
  return grupos;
}

/** Comprueba cada archivo local contra la huella de la base antes de enviar nada */
async function comprobarLocales(archivos: ArchivoCorreo[]): Promise<Adjunto[]> {
  const salida: Adjunto[] = [];
  for (const a of archivos) {
    let tamano: number;
    let huella: string;
    try {
      tamano = (await stat(a.ruta)).size;
      huella = await huellaDeFlujo(createReadStream(a.ruta));
    } catch {
      throw new ErrorCorreo(`No está el archivo ${a.nombre} en la carpeta de retención. No se envió nada.`);
    }
    if (huella !== a.huella.toLowerCase()) throw new ErrorCorreo(`La huella del archivo ${a.nombre} no coincide con la registrada. No se envió nada.`);
    salida.push({ ...a, tamano });
  }
  return salida;
}

const codigo = (e: unknown) => {
  const c = (e as { code?: unknown } | null)?.code;
  return typeof c === 'string' && /^[A-Z0-9_]+$/.test(c) ? ` (${c})` : '';
};

async function enviar(cfg: ConfigCorreo, mes: string, grupos: Adjunto[][], avisar: (m: string) => void) {
  const smtp = createTransport({ host: cfg.smtp, port: 465, secure: true, auth: { user: cfg.usuario, pass: cfg.clave }, ...TIEMPOS });
  const ids: string[] = [];
  try {
    for (const [i, grupo] of grupos.entries()) {
      const parte = `parte ${i + 1} de ${grupos.length}`;
      avisar(`Enviando ${parte}`);
      const messageId = `<vertex-cierre-${mes}-${randomUUID()}@vertex.local>`;
      const info = await smtp.sendMail({
        from: cfg.usuario,
        to: cfg.para,
        messageId,
        subject: `VERTEX · cierre ${mes} · ${parte}`,
        text: grupo.map((a) => `${a.nombre}\n  tamaño: ${a.tamano} bytes\n  SHA-256: ${a.huella.toLowerCase()}`).join('\n'),
        attachments: grupo.map((a) => ({ filename: a.nombre, path: a.ruta, contentType: 'application/gzip' })),
      });
      if (info.rejected?.length) throw new ErrorCorreo(`El servidor de correo rechazó el destinatario (${parte}).`);
      ids.push(messageId);
    }
  } catch (err) {
    if (err instanceof ErrorCorreo) throw err;
    throw new ErrorCorreo(`No se pudo enviar el correo${codigo(err)}.`);
  } finally {
    smtp.close();
  }
  return ids;
}

/** Partes del mensaje que son adjuntos, por nombre de archivo */
function adjuntos(nodo: MessageStructureObject | undefined, salida = new Map<string, string>()) {
  if (!nodo) return salida;
  const nombre = nodo.dispositionParameters?.filename ?? nodo.parameters?.name;
  if (nombre) salida.set(nombre, nodo.part ?? '1');
  for (const h of nodo.childNodes ?? []) adjuntos(h, salida);
  return salida;
}

async function buscar(imap: ImapFlow, messageId: string) {
  for (let n = 1; ; n++) {
    const uids = await imap.search({ header: { 'message-id': messageId } }, { uid: true });
    if (uids && uids.length > 0) return String(uids[0]);
    if (n >= ESPERA_ENVIADOS.intentos) throw new ErrorCorreo('El mensaje no apareció en Enviados: la copia no se pudo comprobar.');
    await new Promise((r) => setTimeout(r, ESPERA_ENVIADOS.intervaloMs));
    await imap.noop();
  }
}

async function comprobarEnviados(cfg: ConfigCorreo, ids: string[], grupos: Adjunto[][], avisar: (m: string) => void) {
  const imap = new ImapFlow({ host: cfg.imap, port: 993, secure: true, auth: { user: cfg.usuario, pass: cfg.clave }, logger: false, disableAutoIdle: true, ...TIEMPOS });
  // Sin este oyente, un corte de la conexión tumbaría el proceso
  imap.on('error', () => {});
  try {
    await imap.connect();
    const enviados = (await imap.list()).find((b) => b.specialUse === '\\Sent');
    if (!enviados) throw new ErrorCorreo('El buzón no tiene carpeta de Enviados: la copia no se pudo comprobar.');
    const bloqueo = await imap.getMailboxLock(enviados.path);
    try {
      for (const [i, grupo] of grupos.entries()) {
        avisar(`Comprobando en Enviados la parte ${i + 1} de ${grupos.length}`);
        const uid = await buscar(imap, ids[i]);
        const mensaje = await imap.fetchOne(uid, { bodyStructure: true }, { uid: true });
        const partes = adjuntos(mensaje ? mensaje.bodyStructure : undefined);
        for (const a of grupo) {
          const parte = partes.get(a.nombre);
          if (!parte) throw new ErrorCorreo(`Falta el adjunto ${a.nombre} en el mensaje enviado.`);
          const { content } = await imap.download(uid, parte, { uid: true });
          if (!content || (await huellaDeFlujo(content)) !== a.huella.toLowerCase()) throw new ErrorCorreo(`La huella del adjunto ${a.nombre} en Enviados no coincide.`);
        }
      }
    } finally {
      bloqueo.release();
    }
    await imap.logout();
  } catch (err) {
    if (err instanceof ErrorCorreo) throw err;
    throw new ErrorCorreo(`No se pudo comprobar la copia en Enviados${codigo(err)}.`);
  } finally {
    imap.close();
  }
}

/** Envía los archivos del mes y solo termina bien si todos están en Enviados con su huella */
export async function enviarCopia(cfg: ConfigCorreo, mes: string, archivos: ArchivoCorreo[], avisar: (mensaje: string) => void) {
  const grupos = agrupar(await comprobarLocales(archivos));
  const ids = await enviar(cfg, mes, grupos, avisar);
  await comprobarEnviados(cfg, ids, grupos, avisar);
}
