import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './graficas.controller';

export const graficasRouter = Router();

// Pestaña solo del ADMINISTRADOR (401 sin sesión, 403 otros roles)
const admin = [authenticate, authorize('ADMINISTRADOR')];

graficasRouter.get('/objetos', ...admin, c.getObjetos);
graficasRouter.get('/series', ...admin, c.getSeries);
graficasRouter.get('/vistas', ...admin, c.getVistas);
graficasRouter.post('/vistas', ...admin, c.postVista);
graficasRouter.delete('/vistas/:id', ...admin, c.deleteVista);
