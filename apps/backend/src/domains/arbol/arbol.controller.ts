import type { Request, Response } from 'express';
import { areaNegada } from '../../shared/middleware/area';
import { permisosDe } from '../../shared/permisos';
import { responderError } from '../identity/responder';
import { fechaIso } from '../periodo/periodo.service';
import * as svc from './arbol.service';

export async function getArbol(req: Request, res: Response) {
  try {
    const arbol = await svc.leerArbol(fechaIso(req.query.hasta, 'hasta'), fechaIso(req.query.desde, 'desde'), svc.modoArbol(req.query.modo));
    // Sin el área de líneas no salen las líneas; sin la de mantenimiento, ni bancos ni disponibles
    const negada = areaNegada(await permisosDe(req.usuario!.userId));
    res.json(negada === 'LINEAS' ? { ...arbol, lineas: [] } : negada === 'MANTENIMIENTO' ? { ...arbol, fuera: [] } : arbol);
  } catch (err) {
    responderError(res, err, 'árbol de planta');
  }
}
