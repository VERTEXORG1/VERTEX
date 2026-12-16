import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './periodo.controller';

export const periodoRouter = Router();

// Lectura para cualquier usuario autenticado (igual que /api/arbol).
periodoRouter.get('/momento', authenticate, c.getMomento);
periodoRouter.get('/cero', authenticate, c.getCero);
