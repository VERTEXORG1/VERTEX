import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './bandeja.controller';

export const bandejaRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/periodo).
bandejaRouter.get('/', authenticate, c.getBandeja);
bandejaRouter.get('/caso/:id/serie', authenticate, c.getSerie);
