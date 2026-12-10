import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { getEnergiaC3 } from './energia.controller';

export const energiaRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/mantenimiento y /api/bandeja).
energiaRouter.get('/c3', authenticate, getEnergiaC3);
