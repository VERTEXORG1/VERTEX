import { Router } from 'express';
import { authenticate, authenticateCambioPendiente } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import { cambiarPassword, login } from './identity.controller';
import { getPermisos } from './permisos.controller';
import { ROLES_ADMIN_USUARIOS } from './types/auth.types';
import { crear, editar, eliminar, listar, reactivar, restablecer, roles, suspender } from './usuarios.controller';

export const identityRouter = Router();

identityRouter.post('/login', login);
// Nivel efectivo por pestaña del usuario de la sesión
identityRouter.get('/permisos', authenticate, getPermisos);
// Also with a temporary password: it is how the user gets rid of it
identityRouter.post('/password/cambiar', authenticateCambioPendiente, cambiarPassword);

// User administration (ADR 0007): only ADMINISTRADOR (16/12/2026); the
// changes also need the admin's own password
const admin = [authenticate, authorize(...ROLES_ADMIN_USUARIOS)];
identityRouter.get('/usuarios', ...admin, listar);
identityRouter.get('/roles', ...admin, roles);
identityRouter.post('/usuarios', ...admin, reauthenticate, crear);
identityRouter.post('/usuarios/:id/restablecer', ...admin, reauthenticate, restablecer);
identityRouter.put('/usuarios/:id', ...admin, reauthenticate, editar);
identityRouter.post('/usuarios/:id/suspender', ...admin, reauthenticate, suspender);
identityRouter.post('/usuarios/:id/reactivar', ...admin, reauthenticate, reactivar);
identityRouter.delete('/usuarios/:id', ...admin, reauthenticate, eliminar);
