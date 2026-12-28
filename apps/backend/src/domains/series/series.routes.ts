import { Router } from 'express';
import { ceroDeSuArea } from '../../shared/middleware/area';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import * as c from './series.controller';

// Lectura para cualquier usuario autenticado (como /api/arbol)
export const seriesRouter = Router();
const cero = ceroDeSuArea((req) => req.query.cero);
seriesRouter.get('/', authenticate, cero, c.getSeries);

export const dashboardRouter = Router();
dashboardRouter.get('/resumen', authenticate, pestana('VER', 'DASHBOARD'), cero, c.getResumen);
