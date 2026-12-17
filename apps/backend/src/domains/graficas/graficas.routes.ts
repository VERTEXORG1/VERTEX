import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import * as c from './graficas.controller';

export const graficasRouter = Router();

// Lectura: VER GRAFICAS; guardar o borrar vistas: EDITAR GRAFICAS
const ver = [authenticate, pestana('VER', 'GRAFICAS')];
const editar = [authenticate, pestana('EDITAR', 'GRAFICAS')];

graficasRouter.get('/objetos', ...ver, c.getObjetos);
graficasRouter.get('/series', ...ver, c.getSeries);
graficasRouter.get('/vistas', ...ver, c.getVistas);
graficasRouter.post('/vistas', ...editar, c.postVista);
graficasRouter.delete('/vistas/:id', ...editar, c.deleteVista);
