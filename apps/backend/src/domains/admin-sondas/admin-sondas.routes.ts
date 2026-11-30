import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { reautenticarSiConfirma } from '../../shared/middleware/reauthenticate';
import * as c from './admin-sondas.controller';

export const adminSondasRouter = Router();

// Decisión D1: la consola es solo del ADMINISTRADOR, para leer y para escribir.
// Confirmar el traslado de una sonda (confirmarTraslado = true) exige la
// contraseña propia (password_actual).
const leer = [authenticate, authorize('ADMINISTRADOR')];
const escribir = [authenticate, authorize('ADMINISTRADOR')];

adminSondasRouter.get('/opcion', ...leer, c.getOpcion);
adminSondasRouter.put('/opcion', ...escribir, c.putOpcion);
adminSondasRouter.get('/sondas', ...leer, c.getSondas);
adminSondasRouter.post('/sondas', ...escribir, c.postSonda);
adminSondasRouter.post('/ceros/:codigo/sonda', ...escribir, reautenticarSiConfirma, c.postAsignar);
adminSondasRouter.post('/sondas/:rom/desasignar', ...escribir, c.postDesasignar);
adminSondasRouter.post('/sondas/:rom/baja', ...escribir, c.postBaja);
adminSondasRouter.get('/sondas/:rom/historial', ...leer, c.getHistorial);
