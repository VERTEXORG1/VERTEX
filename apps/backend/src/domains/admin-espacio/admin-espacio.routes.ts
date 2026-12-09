import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './admin-espacio.controller';

export const adminEspacioRouter = Router();

// Consola solo del ADMINISTRADOR
const admin = [authenticate, authorize('ADMINISTRADOR')];

adminEspacioRouter.get('/espacio', ...admin, c.getEspacio);
adminEspacioRouter.put('/espacio/umbral', ...admin, c.putUmbral);
adminEspacioRouter.get('/cierres', ...admin, c.getCierres);
adminEspacioRouter.get('/compilaciones', ...admin, c.getCompilaciones);
adminEspacioRouter.post('/compilaciones/:mes', ...admin, c.postCompilar);
adminEspacioRouter.get('/compilaciones/:mes/lineas/:linea/grafica.svg', ...admin, c.getGrafica);
adminEspacioRouter.get('/compilaciones/:mes/lineas/:linea/datos.csv', ...admin, c.getCsv);
