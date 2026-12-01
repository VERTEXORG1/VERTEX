import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './cambios-estado.controller';

export const cambiosEstadoRouter = Router();

// Consola solo del ADMINISTRADOR (decisión D1)
const admin = [authenticate, authorize('ADMINISTRADOR')];

cambiosEstadoRouter.get('/cambios-estado', ...admin, c.getCambios);
cambiosEstadoRouter.post('/cambios-estado/:id/clasificar', ...admin, c.postClasificar);
