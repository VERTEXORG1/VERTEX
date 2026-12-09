import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as repo from './admin-minado.repository';

const MES = /^\d{4}-(0[1-9]|1[0-2])$/;
const texto = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
const rechazar = (res: Response, mensaje: string) => void res.status(400).json({ error: mensaje });

export async function getResumen(req: Request, res: Response) {
  const mes = texto(req.query.mes);
  if (!MES.test(mes)) return rechazar(res, 'El mes debe tener el formato AAAA-MM.');
  try {
    res.json(await repo.resumenAbiertos(mes));
  } catch (err) {
    responderError(res, err, 'resumen del minado');
  }
}

export async function getErrores(req: Request, res: Response) {
  const mes = texto(req.query.mes);
  if (!MES.test(mes)) return rechazar(res, 'El mes debe tener el formato AAAA-MM.');
  const codigo = texto(req.query.codigo) || null;
  if (codigo && !/^[A-Za-z0-9_]{1,40}$/.test(codigo)) return rechazar(res, 'El código no es válido.');
  const estado = texto(req.query.estado).toUpperCase() || 'ABIERTO';
  if (!['ABIERTO', 'CORREGIDO', 'CANCELADO', 'ELIMINADO'].includes(estado)) return rechazar(res, 'El estado no es válido.');
  try {
    res.json(await repo.listarErrores(mes, codigo, estado));
  } catch (err) {
    responderError(res, err, 'errores del minado');
  }
}

export function getColumnasFecha(_req: Request, res: Response) {
  res.json(repo.COLUMNAS_FECHA);
}

export async function postAccion(req: Request, res: Response) {
  const idTxt = texto(req.params.errorId);
  if (!/^\d{1,18}$/.test(idTxt)) return rechazar(res, 'El identificador del error debe ser un entero.');
  const errorId = Number(idTxt);
  if (!Number.isSafeInteger(errorId) || errorId < 1) return rechazar(res, 'El identificador del error debe ser un entero.');

  const accion = texto(req.body?.accion) as repo.Accion;
  if (!repo.ACCIONES.includes(accion)) return rechazar(res, `La acción debe ser una de: ${repo.ACCIONES.join(', ')}.`);

  let columna: string | null = null;
  let nuevaFecha: Date | null = null;
  if (accion === 'CAMBIAR_FECHA') {
    columna = texto(req.body?.columna);
    if (!columna) return rechazar(res, 'Falta la columna de fecha.');
    if (!Object.values(repo.COLUMNAS_FECHA).some((cols) => cols.includes(columna as string))) {
      return rechazar(res, 'La columna no es de las permitidas.');
    }
    const f = texto(req.body?.nuevaFecha);
    // ISO 8601 en UTC (termina en Z)
    if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?Z$/.test(f) || Number.isNaN(Date.parse(f))) {
      return rechazar(res, 'La fecha nueva debe ser ISO 8601 en UTC (AAAA-MM-DDTHH:MM:SSZ).');
    }
    nuevaFecha = new Date(f);
  }

  try {
    const usuario = req.usuario!.username || req.usuario!.email || req.usuario!.userId;
    const r = await repo.aplicarAccion(errorId, accion, columna, nuevaFecha, String(usuario).slice(0, 100));
    res.status(r.ok ? 200 : 422).json(r);
  } catch (err) {
    responderError(res, err, 'acción del minado');
  }
}

export async function postRevisar(req: Request, res: Response) {
  const mes = texto(req.body?.mes);
  if (!MES.test(mes)) return rechazar(res, 'El mes debe tener el formato AAAA-MM.');
  // La revisión puede tardar ~1 min: se amplía el tiempo de espera del socket
  req.setTimeout(300_000);
  res.setTimeout(300_000);
  try {
    res.json(await repo.revisarMes(mes));
  } catch (err) {
    responderError(res, err, 'revisión del minado');
  }
}
