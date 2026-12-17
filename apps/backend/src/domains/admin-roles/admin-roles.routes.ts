import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-roles.controller';

export const adminRolesRouter = Router();

// Consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminRolesRouter.get('/roles', ...admin, c.getRoles);
// Antes que /roles/:usuarioId (dos segmentos tras /roles: no chocan, pero queda explícito)
adminRolesRouter.put('/roles/rol/:codigo', ...admin, c.putRol);
adminRolesRouter.put('/roles/:usuarioId', ...admin, c.putRoles);
