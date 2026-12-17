import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import { getRedC3 } from './red.controller';

export const redRouter = Router();

// Solo lectura: VER RED
redRouter.get('/c3', authenticate, pestana('VER', 'RED'), getRedC3);
