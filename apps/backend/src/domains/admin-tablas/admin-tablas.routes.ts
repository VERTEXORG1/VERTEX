import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-tablas.controller';

export const adminTablasRouter = Router();

// Consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminTablasRouter.get('/tablas', ...admin, c.getCatalogo);
adminTablasRouter.get('/tablas/:tabla/formulario', ...admin, c.getFormulario);
adminTablasRouter.post('/tablas/:tabla/filas', ...admin, c.postFilas);
adminTablasRouter.put('/tablas/:tabla/filas/:id', ...admin, c.putFila);
adminTablasRouter.get('/tablas/:tabla', ...admin, c.getTabla);
adminTablasRouter.get('/parametros', ...admin, c.getParametros);
adminTablasRouter.post('/parametros', ...admin, c.postParametros);
