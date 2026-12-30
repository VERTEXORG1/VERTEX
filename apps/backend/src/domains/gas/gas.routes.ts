import { Router, type NextFunction, type Request, type Response } from 'express';
import { area } from '../../shared/middleware/area';
import { authenticate } from '../../shared/middleware/authenticate';
import { getArchivo, getVersion, postPase } from './gas.controller';
import { getLecturas, postAnularLectura, postCorregirLectura, postLectura } from './lecturas.controller';

export const gasRouter = Router();

// Estación de GLP (solo lectura) y lecturas de los tanques (anotar, corregir y anular exigen EDITAR)
const ver = [authenticate, area('VER', 'INSUMOS_GAS')];
gasRouter.post('/pase', ...ver, postPase);
gasRouter.get('/version', ...ver, getVersion);
gasRouter.get('/ver/:pase/:archivo', getArchivo);
gasRouter.get('/lecturas', ...ver, getLecturas);
const editar = [authenticate, area('EDITAR', 'INSUMOS_GAS')];
gasRouter.post('/lecturas', ...editar, postLectura);
gasRouter.post('/lecturas/corregir', ...editar, postCorregirLectura);
gasRouter.post('/lecturas/anular', ...editar, postAnularLectura);

// Una ruta mal codificada no debe llegar al manejador de Express, que muestra rutas del disco
gasRouter.use((_err: unknown, _req: Request, res: Response, _next: NextFunction) => {
  res.status(404).json({ error: 'Archivo no encontrado.' });
});
