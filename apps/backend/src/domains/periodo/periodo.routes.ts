import { Router } from 'express';
import { area, ceroDeSuArea } from '../../shared/middleware/area';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './periodo.controller';

export const periodoRouter = Router();

// Lectura para cualquier usuario autenticado (igual que /api/arbol). El momento es de una línea: exige su área.
periodoRouter.get('/momento', authenticate, area('VER', 'LINEAS'), c.getMomento);
periodoRouter.get('/cero', authenticate, ceroDeSuArea((req) => req.query.cero), c.getCero);
