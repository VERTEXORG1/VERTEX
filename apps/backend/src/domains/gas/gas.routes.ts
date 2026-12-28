import { Router, type NextFunction, type Request, type Response } from 'express';
import { area } from '../../shared/middleware/area';
import { authenticate } from '../../shared/middleware/authenticate';
import { getArchivo, getVersion, postPase } from './gas.controller';

export const gasRouter = Router();

// Solo lectura: estación de GLP
const ver = [authenticate, area('VER', 'INSUMOS_GAS')];
gasRouter.post('/pase', ...ver, postPase);
gasRouter.get('/version', ...ver, getVersion);
gasRouter.get('/ver/:pase/:archivo', getArchivo);

// Una ruta mal codificada no debe llegar al manejador de Express, que muestra rutas del disco
gasRouter.use((_err: unknown, _req: Request, res: Response, _next: NextFunction) => {
  res.status(404).json({ error: 'Archivo no encontrado.' });
});
