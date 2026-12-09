import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-minado.controller';

export const adminMinadoRouter = Router();

// Registro del minado (F07): solo el ADMINISTRADOR, para leer y para escribir.
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminMinadoRouter.get('/minado/resumen', ...admin, c.getResumen);
adminMinadoRouter.get('/minado/errores', ...admin, c.getErrores);
adminMinadoRouter.get('/minado/columnas-fecha', ...admin, c.getColumnasFecha);
adminMinadoRouter.post('/minado/errores/:errorId/accion', ...admin, c.postAccion);
adminMinadoRouter.post('/minado/revisar', ...admin, c.postRevisar);
