import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { getRedC3 } from './red.controller';

export const redRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/energia).
redRouter.get('/c3', authenticate, getRedC3);
