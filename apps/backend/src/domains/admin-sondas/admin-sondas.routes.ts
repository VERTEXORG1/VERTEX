import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-sondas.controller';

export const adminSondasRouter = Router();

// Decisión D1: la consola es solo del ADMINISTRADOR, para leer y para escribir.
// Pendiente: reautenticacion (password_actual) en el traslado de sonda; el
// frontend de la consola aun no pide la contrasena.
const leer = [authenticate, authorize('ADMINISTRADOR')];
const escribir = [authenticate, authorize('ADMINISTRADOR')];

adminSondasRouter.get('/opcion', ...leer, c.getOpcion);
adminSondasRouter.put('/opcion', ...escribir, c.putOpcion);
adminSondasRouter.get('/sondas', ...leer, c.getSondas);
adminSondasRouter.post('/sondas', ...escribir, c.postSonda);
adminSondasRouter.post('/ceros/:codigo/sonda', ...escribir, c.postAsignar);
adminSondasRouter.post('/sondas/:rom/desasignar', ...escribir, c.postDesasignar);
adminSondasRouter.post('/sondas/:rom/baja', ...escribir, c.postBaja);
adminSondasRouter.get('/sondas/:rom/historial', ...leer, c.getHistorial);
