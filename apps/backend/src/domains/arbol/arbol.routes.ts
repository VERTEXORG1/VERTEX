import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import * as c from './arbol.controller';

export const arbolRouter = Router();

// Lectura para cualquier usuario autenticado (sin exigir rol): alimenta todas las pestañas.
arbolRouter.get('/', authenticate, c.getArbol);
