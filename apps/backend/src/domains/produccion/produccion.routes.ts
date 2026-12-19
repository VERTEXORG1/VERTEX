import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { pestana } from '../../shared/middleware/pestana';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import * as c from './produccion.controller';
import { getVistaProduccion, getDetalleLote } from './vista.controller';

export const produccionRouter = Router();

/**
 * Permisos por pestaña: lecturas VER PRODUCCION, escrituras EDITAR PRODUCCION (los procedimientos schema produccion
 * vuelven a comprobarlo en la base).
 */
const ver = [authenticate, pestana('VER', 'PRODUCCION')];
const produccion = [authenticate, pestana('EDITAR', 'PRODUCCION')];
const admin = [authenticate, authorize('ADMINISTRADOR')];

produccionRouter.get('/vista', ...ver, getVistaProduccion);
produccionRouter.get('/vista/lote/:loteId', ...ver, getDetalleLote);
produccionRouter.get('/lotes', ...ver, c.getLotes);
produccionRouter.get('/lotes/:id', ...ver, c.getLote);
produccionRouter.post('/programa/validar', ...produccion, c.postValidarPrograma);
// Clave en cada cambio: se valida primero el pedido para no gastar un intento de clave
produccionRouter.post('/programa', ...produccion, c.validarPrograma, reauthenticate, c.postPrograma);
produccionRouter.put('/programa/:id', ...produccion, c.validarModificarPrograma, reauthenticate, c.putPrograma);
produccionRouter.post('/lotes/:id/accion', ...produccion, c.validarAccion, reauthenticate, c.postAccion);
produccionRouter.post('/lotes/:id/cierre', ...produccion, c.validarCierre, reauthenticate, c.postCierre);
produccionRouter.put('/tramos/:id/m2', ...produccion, c.validarM2, reauthenticate, c.putM2);
produccionRouter.get('/config', ...admin, c.getConfig);
produccionRouter.put('/config', ...admin, c.validarConfig, reauthenticate, c.putConfig);
