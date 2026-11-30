import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import { PlantaError } from './admin-planta.db';
import * as svc from './admin-planta.service';

const texto = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
const CAJA = /^L[1-6]-C(0[1-9]|10)$/;
const MAC = /^[0-9A-F]{2}([:-]?[0-9A-F]{2}){5}$/;

function rechazar(res: Response, mensaje: string) {
  res.status(400).json({ error: mensaje, mensaje });
}

/** Errores de los procedimientos: { error, mensaje, codigo? } con el estado HTTP que corresponda */
function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof PlantaError) {
    res.status(err.status).json({ error: err.message, mensaje: err.message, ...(err.codigo ? { codigo: err.codigo } : {}) });
    return;
  }
  responderError(res, err, contexto);
}

const leerCodigo = (v: unknown) => {
  const c = texto(v).toUpperCase();
  return CAJA.test(c) ? c : null;
};

/** MAC en mayusculas y sin separadores (12 hex), o null */
const leerMac = (v: unknown) => {
  const m = texto(v).toUpperCase();
  return MAC.test(m) ? m.replace(/[:-]/g, '') : null;
};

/** Numero entero entre min y max, o null */
const entero = (v: unknown, min: number, max: number) => {
  const n = typeof v === 'string' && v.trim() !== '' ? Number(v) : v;
  return typeof n === 'number' && Number.isInteger(n) && n >= min && n <= max ? n : null;
};

const confirma = (body: { confirmar_traslado?: unknown } | undefined) => body?.confirmar_traslado === true;

/** Envuelve un handler: atrapa los errores y los traduce */
function manejar(contexto: string, fn: (req: Request, res: Response) => Promise<unknown>) {
  return async (req: Request, res: Response) => {
    try {
      await fn(req, res);
    } catch (err) {
      responder(res, err, contexto);
    }
  };
}

/** Caja de la URL y motivo del body; responde 400 y devuelve null si no son validos */
function cajaYMotivo(req: Request, res: Response) {
  const caja = leerCodigo(req.params.codigo);
  const motivo = texto(req.body?.motivo);
  if (!caja) return rechazar(res, 'El código de la caja no es válido (por ejemplo L2-C04).');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  return { caja, motivo };
}

const actor = (req: Request) => req.usuario!.userId;

/** Linea opcional de la consulta (1 a 6); undefined si es invalida (ya respondio 400) */
function leerLinea(req: Request, res: Response): number | null | undefined {
  const v = req.query.linea;
  if (v === undefined || v === '') return null;
  const n = entero(v, 1, 6);
  if (n === null) {
    rechazar(res, 'La línea debe ser un número de 1 a 6.');
    return undefined;
  }
  return n;
}

// ---------- Lecturas ----------

export const getDistribucion = manejar('distribución de planta', async (req, res) => {
  const linea = leerLinea(req, res);
  if (linea !== undefined) res.json(await svc.leerDistribucion(linea));
});

export const getArbol = manejar('árbol de planta', async (req, res) => {
  const linea = leerLinea(req, res);
  if (linea === undefined) return;
  const solo = texto(req.query.solo_activas).toLowerCase();
  res.json(await svc.leerArbol(linea, solo === 'true' || solo === '1'));
});

export const getCaja = manejar('detalle de caja', async (req, res) => {
  const caja = leerCodigo(req.params.codigo);
  if (!caja) return rechazar(res, 'El código de la caja no es válido (por ejemplo L2-C04).');
  res.json(await svc.leerCaja(caja));
});

export const getNodos = manejar('listado de nodos', async (_req, res) => {
  res.json({ nodos: await svc.listarNodos() });
});

export const getNodoHistorial = manejar('historial de nodo', async (req, res) => {
  const mac = leerMac(req.params.mac);
  if (!mac) return rechazar(res, 'La MAC del nodo no es válida (12 caracteres hexadecimales).');
  res.json({ historial: await svc.historialNodo(mac) });
});

// ---------- Cajas ----------

export const postActivarCaja = manejar('activación de caja', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (d) res.json(await svc.activarCaja(actor(req), d.caja, d.motivo, ipDe(req)));
});

export const postDesactivarCaja = manejar('apagado de caja', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (d) res.json(await svc.desactivarCaja(actor(req), d.caja, d.motivo, ipDe(req)));
});

/** Ubicacion y observaciones: el procedimiento reemplaza ambas, asi que la que falte se conserva */
export const patchCaja = manejar('edición de caja', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (!d) return;
  const body = (req.body ?? {}) as Record<string, unknown>;
  const trae = (k: string) => Object.prototype.hasOwnProperty.call(body, k);
  if (!trae('ubicacion') && !trae('observaciones')) return rechazar(res, 'Envía la ubicación o las observaciones.');
  for (const [k, nombre, max] of [
    ['ubicacion', 'La ubicación', 200],
    ['observaciones', 'Las observaciones', 500],
  ] as const) {
    const v = body[k];
    if (trae(k) && v != null && (typeof v !== 'string' || v.trim().length > max)) {
      return rechazar(res, `${nombre} admiten hasta ${max} caracteres.`);
    }
  }
  let ubicacion = trae('ubicacion') ? texto(body.ubicacion) || null : undefined;
  let observaciones = trae('observaciones') ? texto(body.observaciones) || null : undefined;
  if (ubicacion === undefined || observaciones === undefined) {
    const actual = (await svc.leerCaja(d.caja)).caja as { ubicacion?: string | null; observaciones?: string | null } | null;
    ubicacion ??= actual?.ubicacion ?? null;
    observaciones ??= actual?.observaciones ?? null;
  }
  res.json(await svc.editarCaja(actor(req), d.caja, ubicacion, observaciones, d.motivo, ipDe(req)));
});

// ---------- Nodos ----------

export const postNodo = manejar('registro de nodo', async (req, res) => {
  const b = (req.body ?? {}) as Record<string, unknown>;
  const mac = leerMac(b.mac);
  const motivo = texto(b.motivo);
  if (!mac) return rechazar(res, 'La MAC del nodo es obligatoria (12 caracteres hexadecimales).');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  const nombre = texto(b.nombre) || null;
  if (nombre && nombre.length > 100) return rechazar(res, 'El nombre admite hasta 100 caracteres.');
  let fecha: Date | null = null;
  if (b.fecha_instalacion != null && b.fecha_instalacion !== '') {
    const f = texto(b.fecha_instalacion);
    fecha = /^\d{4}-\d{2}-\d{2}$/.test(f) ? new Date(`${f}T00:00:00Z`) : null;
    if (!fecha || Number.isNaN(fecha.getTime())) return rechazar(res, 'La fecha de instalación debe ser AAAA-MM-DD.');
  }
  let intervalo: number | null = null;
  if (b.intervalo_envio_min != null && b.intervalo_envio_min !== '') {
    intervalo = entero(b.intervalo_envio_min, 1, 1440);
    if (intervalo === null) return rechazar(res, 'El intervalo de envío debe estar entre 1 y 1440 minutos.');
  }
  // '' quita el enlace con el dispositivo; ausente lo conserva
  const disp = b.dispositivo_codigo == null ? null : texto(b.dispositivo_codigo);
  if (disp && disp.length > 50) return rechazar(res, 'El código del dispositivo admite hasta 50 caracteres.');
  const r = await svc.registrarNodo(
    actor(req),
    { mac, nombre, fecha_instalacion: fecha, intervalo_envio_min: intervalo, dispositivo_codigo: disp },
    motivo,
    ipDe(req),
  );
  res.status(r?.creado ? 201 : 200).json(r);
});

export const postAsignarNodo = manejar('asignación de nodo', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (!d) return;
  const mac = leerMac(req.body?.mac);
  if (!mac) return rechazar(res, 'La MAC del nodo es obligatoria (12 caracteres hexadecimales).');
  res.json(await svc.asignarNodo(actor(req), mac, d.caja, d.motivo, confirma(req.body), ipDe(req)));
});

export const postRetirarNodo = manejar('retiro de nodo', async (req, res) => {
  const mac = leerMac(req.params.mac);
  const motivo = texto(req.body?.motivo);
  if (!mac) return rechazar(res, 'La MAC del nodo no es válida (12 caracteres hexadecimales).');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  res.json(await svc.retirarNodo(actor(req), mac, motivo, ipDe(req)));
});

// ---------- Tomas e inversores ----------

export const postToma = manejar('configuración de toma', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (!d) return;
  const accion = texto(req.body?.accion).toUpperCase();
  if (accion !== 'AGREGAR' && accion !== 'QUITAR') return rechazar(res, 'La acción debe ser AGREGAR o QUITAR.');
  let numero: number | null = null;
  if (req.body?.numero != null && req.body.numero !== '') {
    numero = entero(req.body.numero, 1, 8);
    if (numero === null) return rechazar(res, 'El número de toma debe estar entre 1 y 8.');
  }
  if (accion === 'QUITAR' && numero === null) return rechazar(res, 'Indica el número de la toma que se quita.');
  res.json(await svc.configurarToma(actor(req), d.caja, accion, numero, d.motivo, ipDe(req)));
});

export const postInversor = manejar('registro de inversor', async (req, res) => {
  const b = (req.body ?? {}) as Record<string, unknown>;
  const modelo = texto(b.modelo);
  const serie = texto(b.serie).toUpperCase();
  const motivo = texto(b.motivo);
  if (!modelo || !serie) return rechazar(res, 'El modelo y la serie del inversor son obligatorios.');
  if (modelo.length > 100 || serie.length > 50) return rechazar(res, 'El modelo admite 100 caracteres y la serie 50.');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  const perfil = texto(b.perfil_codigo) || null;
  if (perfil && perfil.length > 30) return rechazar(res, 'El código de perfil admite hasta 30 caracteres.');
  const r = await svc.registrarInversor(actor(req), modelo, serie, perfil, motivo, ipDe(req));
  res.status(r?.creado ? 201 : 200).json(r);
});

export const postAsignarInversor = manejar('asignación de inversor', async (req, res) => {
  const d = cajaYMotivo(req, res);
  if (!d) return;
  const toma = entero(req.params.numero, 1, 8);
  const serie = texto(req.body?.serie).toUpperCase();
  const cero = texto(req.body?.cero_codigo) || null;
  if (toma === null) return rechazar(res, 'El número de toma debe estar entre 1 y 8.');
  if (!serie || serie.length > 50) return rechazar(res, 'La serie del inversor es obligatoria (hasta 50 caracteres).');
  if (cero && cero.length > 30) return rechazar(res, 'El código del CERO admite hasta 30 caracteres.');
  res.json(await svc.asignarInversor(actor(req), serie, d.caja, toma, cero, d.motivo, confirma(req.body), ipDe(req)));
});
