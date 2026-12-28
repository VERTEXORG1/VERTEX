import { Router, type NextFunction, type Request, type Response } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { getArchivo, getVersion, postPase } from './gas.controller';

export const gasRouter = Router();

// Solo lectura: estación de GLP
gasRouter.post('/pase', authenticate, postPase);
gasRouter.get('/version', authenticate, getVersion);
gasRouter.get('/ver/:pase/:archivo', getArchivo);

// Una ruta mal codificada no debe llegar al manejador de Express, que muestra rutas del disco
gasRouter.use((_err: unknown, _req: Request, res: Response, _next: NextFunction) => {
  res.status(404).json({ error: 'Archivo no encontrado.' });
});
