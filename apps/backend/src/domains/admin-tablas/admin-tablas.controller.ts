import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import { vaciarCachePermisos } from '../../shared/permisos';
import * as svc from './admin-tablas.service';

export async function getCatalogo(_req: Request, res: Response) {
  try {
    res.json(await svc.listarCatalogo());
  } catch (err) {
    responderError(res, err, 'catálogo de tablas');
  }
}

export async function getTabla(req: Request, res: Response) {
  try {
    res.json(await svc.leerTabla(String(req.params.tabla), req.query.limite));
  } catch (err) {
    responderError(res, err, 'leer tabla');
  }
}

export async function getParametros(req: Request, res: Response) {
  try {
    res.json(await svc.listarParametros(req.query.ambito, req.query.ambitoId, req.query.todos));
  } catch (err) {
    responderError(res, err, 'parámetros');
  }
}

export async function postParametros(req: Request, res: Response) {
  try {
    res.json(await svc.guardarVigencia(req.usuario!.userId, req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar parámetro');
  }
}

export async function getFormulario(req: Request, res: Response) {
  try {
    res.json(await svc.formulario(String(req.params.tabla)));
  } catch (err) {
    responderError(res, err, 'formulario de tabla');
  }
}

export async function postFilas(req: Request, res: Response) {
  try {
    res.json(await svc.guardarFilas(req.usuario!.userId, String(req.params.tabla), req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar filas');
  } finally {
    vaciarCachePermisos(); // pudo cambiar un usuario, rol o permiso
  }
}

export async function putFila(req: Request, res: Response) {
  try {
    res.json(await svc.editarFila(req.usuario!.userId, String(req.params.tabla), req.params.id, req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'editar fila');
  } finally {
    vaciarCachePermisos();
  }
}
