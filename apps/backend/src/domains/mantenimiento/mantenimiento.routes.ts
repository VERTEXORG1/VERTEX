import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './mantenimiento.controller';

export const mantenimientoRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/periodo y /api/bandeja).
mantenimientoRouter.get('/', authenticate, c.getMantenimiento);
mantenimientoRouter.get('/kpi', authenticate, c.getKpi);
