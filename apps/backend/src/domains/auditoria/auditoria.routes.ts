import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './auditoria.controller';

export const auditoriaRouter = Router();

// Registro de cambios: consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

auditoriaRouter.get('/auditoria', ...admin, c.getAuditoria);
