import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import { getVistaRed } from './red.controller';

export const redRouter = Router();

// Solo lectura: VER RED
redRouter.get('/vista', authenticate, pestana('VER', 'RED'), getVistaRed);
