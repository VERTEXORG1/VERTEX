import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import * as svc from './admin-roles.service';

export async function getRoles(_req: Request, res: Response) {
  try {
    res.json(await svc.listarRoles());
  } catch (err) {
    responderError(res, err, 'roles');
  }
}

export async function putRoles(req: Request, res: Response) {
  try {
    res.json(await svc.guardarRoles(req.usuario!.userId, String(req.params.usuarioId), req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar roles');
  }
}

export async function putRol(req: Request, res: Response) {
  try {
    res.json(await svc.guardarRol(req.usuario!.userId, String(req.params.codigo), req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar rol');
  }
}

export async function putAccion(req: Request, res: Response) {
  try {
    res.json(await svc.guardarAccion(req.usuario!.userId, req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar acción');
  }
}

export async function putAreaUsuario(req: Request, res: Response) {
  try {
    res.json(await svc.guardarAreaUsuario(req.usuario!.userId, req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar área de usuario');
  }
}
