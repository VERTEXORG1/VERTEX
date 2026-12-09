import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-modelos.controller';

export const adminModelosRouter = Router();

// Consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminModelosRouter.get('/modelos', ...admin, c.getModelos);
