import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import * as c from './bandeja.controller';

export const bandejaRouter = Router();

// Lectura: VER BANDEJA; gestionar: EDITAR BANDEJA (permisos por pestaña, leídos de la base)
bandejaRouter.get('/', authenticate, pestana('VER', 'BANDEJA'), c.getBandeja);
bandejaRouter.get('/caso/:id/serie', authenticate, pestana('VER', 'BANDEJA'), c.getSerie);
bandejaRouter.post('/caso/:id/gestionar', authenticate, pestana('EDITAR', 'BANDEJA'), c.postGestionar);
