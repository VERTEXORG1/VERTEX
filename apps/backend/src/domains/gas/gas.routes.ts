import { Router, type NextFunction, type Request, type Response } from 'express';
import { area } from '../../shared/middleware/area';
import { authenticate } from '../../shared/middleware/authenticate';
import { postAnularDescargue, postCorregirDescargue, postDescargue } from './descargues.controller';
import { getEstados, postAnularEstado, postCorregirEstado, postEstado } from './estados.controller';
import { getArchivo, getVersion, postPase } from './gas.controller';
import { getLecturas, postAnularLectura, postCorregirLectura, postLectura } from './lecturas.controller';
import { getHistorial, getSituacion } from './situacion.controller';

export const gasRouter = Router();

// Estación de GLP y sus datos: consultar exige VER; anotar, corregir y anular, EDITAR
const ver = [authenticate, area('VER', 'INSUMOS_GAS')];
gasRouter.post('/pase', ...ver, postPase);
gasRouter.get('/version', ...ver, getVersion);
gasRouter.get('/ver/:pase/:archivo', getArchivo);
gasRouter.get('/lecturas', ...ver, getLecturas);
gasRouter.get('/estados', ...ver, getEstados);
gasRouter.get('/situacion', ...ver, getSituacion);
gasRouter.get('/historial', ...ver, getHistorial);
const editar = [authenticate, area('EDITAR', 'INSUMOS_GAS')];
gasRouter.post('/lecturas', ...editar, postLectura);
gasRouter.post('/lecturas/corregir', ...editar, postCorregirLectura);
gasRouter.post('/lecturas/anular', ...editar, postAnularLectura);
gasRouter.post('/estados', ...editar, postEstado);
gasRouter.post('/estados/corregir', ...editar, postCorregirEstado);
gasRouter.post('/estados/anular', ...editar, postAnularEstado);
gasRouter.post('/descargues', ...editar, postDescargue);
gasRouter.post('/descargues/corregir', ...editar, postCorregirDescargue);
gasRouter.post('/descargues/anular', ...editar, postAnularDescargue);

// Una ruta mal codificada no debe llegar al manejador de Express, que muestra rutas del disco
gasRouter.use((_err: unknown, _req: Request, res: Response, _next: NextFunction) => {
  res.status(404).json({ error: 'Archivo no encontrado.' });
});
