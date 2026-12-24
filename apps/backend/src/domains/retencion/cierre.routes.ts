import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './cierre.controller';

export const cierreRouter = Router();

// Cierre de mes desde la consola: solo ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

cierreRouter.post('/cierres/:mes/cerrar', ...admin, c.postCerrar);
cierreRouter.get('/cierres/:mes/estado', ...admin, c.getEstado);
cierreRouter.post('/cierres/:mes/copias/drive', ...admin, c.postCopiaDrive);
cierreRouter.post('/cierres/:mes/copias/correo', ...admin, c.postCopiaCorreo);
cierreRouter.post('/cierres/:mes/copias', ...admin, c.postCopiaUsb);
cierreRouter.get('/cierres/:mes/archivos/:archivoId/descarga', ...admin, c.getDescarga);
cierreRouter.post('/cierres/:mes/purgar', ...admin, c.postPurgar);
