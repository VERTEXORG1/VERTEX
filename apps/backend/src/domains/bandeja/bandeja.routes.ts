import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './bandeja.controller';

export const bandejaRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/periodo).
bandejaRouter.get('/', authenticate, c.getBandeja);
bandejaRouter.get('/caso/:id/serie', authenticate, c.getSerie);

const GESTORES = ['ADMINISTRADOR', 'ING_MANTENIMIENTO', 'TECNICO', 'TECNICO_ELECTRICO', 'TECNICO_MECANICO', 'DIRECTOR_PRODUCCION'] as const;
bandejaRouter.post('/caso/:id/gestionar', authenticate, authorize(...GESTORES), c.postGestionar);
