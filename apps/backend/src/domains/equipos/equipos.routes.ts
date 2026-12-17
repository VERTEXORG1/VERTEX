import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import { getFicha } from './ficha.controller';
import { getBateria, getBloques, getEquipo, getEquipos, getMediciones, getResumen } from './equipos.controller';

export const equiposRouter = Router();

// Every data route needs a signed-in user. The ESP32 does not use this router:
// it sends its data to /api/captura/lotes with its own device key.
equiposRouter.use(authenticate);

equiposRouter.get('/', getEquipos);
equiposRouter.get('/:codigo', getEquipo);
equiposRouter.get('/:codigo/bateria', getBateria);
equiposRouter.get('/:codigo/bloques', getBloques);
equiposRouter.get('/:codigo/resumen', getResumen);
equiposRouter.get('/:codigo/mediciones', getMediciones);
// Ficha del CERO (solo lectura): :cero = codigo o equipo_num
equiposRouter.get('/:cero/ficha', pestana('VER', 'EQUIPOS', 'PLANTA', 'DASHBOARD'), getFicha);
