import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './series.controller';

// Lectura para cualquier usuario autenticado (como /api/arbol)
export const seriesRouter = Router();
seriesRouter.get('/', authenticate, c.getSeries);

export const dashboardRouter = Router();
dashboardRouter.get('/resumen', authenticate, c.getResumen);
