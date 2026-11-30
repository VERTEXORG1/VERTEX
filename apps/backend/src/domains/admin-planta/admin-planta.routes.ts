import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { reautenticarSiConfirma } from '../../shared/middleware/reauthenticate';
import * as c from './admin-planta.controller';

export const adminPlantaRouter = Router();

// Decisión D1: la consola es solo del ADMINISTRADOR, para leer y para escribir.
// Confirmar un traslado o un reemplazo (confirmar_traslado = true) exige además
// la contraseña propia (password_actual).
const admin = [authenticate, authorize('ADMINISTRADOR')];
const confirmable = [...admin, reautenticarSiConfirma];

adminPlantaRouter.get('/distribucion', ...admin, c.getDistribucion);
adminPlantaRouter.get('/arbol', ...admin, c.getArbol);

adminPlantaRouter.get('/cajas/:codigo', ...admin, c.getCaja);
adminPlantaRouter.patch('/cajas/:codigo', ...admin, c.patchCaja);
adminPlantaRouter.post('/cajas/:codigo/activar', ...admin, c.postActivarCaja);
adminPlantaRouter.post('/cajas/:codigo/desactivar', ...admin, c.postDesactivarCaja);
adminPlantaRouter.post('/cajas/:codigo/nodo', ...confirmable, c.postAsignarNodo);
adminPlantaRouter.post('/cajas/:codigo/tomas', ...admin, c.postToma);
adminPlantaRouter.post('/cajas/:codigo/tomas/:numero/inversor', ...confirmable, c.postAsignarInversor);

adminPlantaRouter.get('/nodos', ...admin, c.getNodos);
adminPlantaRouter.post('/nodos', ...admin, c.postNodo);
adminPlantaRouter.get('/nodos/:mac/historial', ...admin, c.getNodoHistorial);
adminPlantaRouter.post('/nodos/:mac/retirar', ...admin, c.postRetirarNodo);

adminPlantaRouter.post('/inversores', ...admin, c.postInversor);
