import { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import { authorize } from '../../shared/middleware/authorize';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import { getVistaEnergia, putPrecioProducto, putTarifa } from './energia.controller';

export const energiaRouter = Router();

// Solo lectura: VER ENERGIA
energiaRouter.get('/vista', authenticate, pestana('VER', 'ENERGIA'), getVistaEnergia);

// Escritura: solo ADMINISTRADOR, con su clave (password_actual) y motivo
energiaRouter.put('/precios-producto', authenticate, authorize('ADMINISTRADOR'), reauthenticate, putPrecioProducto);
energiaRouter.put('/tarifas', authenticate, authorize('ADMINISTRADOR'), reauthenticate, putTarifa);
