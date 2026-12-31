import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import * as c from './admin-roles.controller';

export const adminRolesRouter = Router();

// Consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminRolesRouter.get('/roles', ...admin, c.getRoles);
// Antes que /roles/:usuarioId (dos segmentos tras /roles: no chocan, pero queda explícito)
// Acciones marcables (p. ej. CARGAR_ORDENES_MANT): pide la clave del administrador. Antes de /roles/:usuarioId
adminRolesRouter.put('/roles/accion', ...admin, reauthenticate, c.putAccion);
// Nivel del área por usuario (manda sobre el del rol). Antes de /roles/:usuarioId
adminRolesRouter.put('/roles/area-usuario', ...admin, c.putAreaUsuario);
adminRolesRouter.put('/roles/rol/:codigo', ...admin, c.putRol);
adminRolesRouter.put('/roles/:usuarioId', ...admin, c.putRoles);
