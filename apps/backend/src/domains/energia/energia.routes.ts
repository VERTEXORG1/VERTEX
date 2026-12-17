import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import { getEnergiaC3 } from './energia.controller';

export const energiaRouter = Router();

// Solo lectura: VER ENERGIA
energiaRouter.get('/c3', authenticate, pestana('VER', 'ENERGIA'), getEnergiaC3);
