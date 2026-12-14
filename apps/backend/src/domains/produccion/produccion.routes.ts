import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import * as c from './produccion.controller';
import { getC3, getC3Lote } from './c3.controller';

export const produccionRouter = Router();

/**
 * Programa de producción (diseño E6): el ADMINISTRADOR y el director de producción.
 * Los procedimientos vuelven a comprobar el rol en la base (cada procedimiento sp_vx_produccion_*_v2 lo hace).
 */
export const ROLES_PRODUCCION = ['ADMINISTRADOR', 'DIRECTOR_PRODUCCION'] as const;

const produccion = [authenticate, authorize(...ROLES_PRODUCCION)];
const admin = [authenticate, authorize('ADMINISTRADOR')];

// Solo lectura del C3, para cualquier usuario autenticado (igual que mantenimiento)
produccionRouter.get('/c3', authenticate, getC3);
produccionRouter.get('/c3/lote/:loteId', authenticate, getC3Lote);
produccionRouter.get('/lotes', ...produccion, c.getLotes);
produccionRouter.get('/lotes/:id', ...produccion, c.getLote);
produccionRouter.post('/programa/validar', ...produccion, c.postValidarPrograma);
// Clave en cada cambio: se valida primero el pedido para no gastar un intento de clave
produccionRouter.post('/programa', ...produccion, c.validarPrograma, reauthenticate, c.postPrograma);
produccionRouter.put('/programa/:id', ...produccion, c.validarModificarPrograma, reauthenticate, c.putPrograma);
produccionRouter.post('/lotes/:id/accion', ...produccion, c.validarAccion, reauthenticate, c.postAccion);
produccionRouter.put('/tramos/:id/m2', ...produccion, c.validarM2, reauthenticate, c.putM2);
produccionRouter.get('/config', ...admin, c.getConfig);
produccionRouter.put('/config', ...admin, c.validarConfig, reauthenticate, c.putConfig);
