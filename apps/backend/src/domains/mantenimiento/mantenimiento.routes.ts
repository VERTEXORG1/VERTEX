import express, { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { authorize } from '../../shared/middleware/authorize';
import * as c from './mantenimiento.controller';

export const mantenimientoRouter = Router();

// Solo lectura, para cualquier usuario autenticado (igual que /api/periodo y /api/bandeja).
mantenimientoRouter.get('/', authenticate, c.getMantenimiento);
mantenimientoRouter.get('/kpi', authenticate, c.getKpi);
mantenimientoRouter.get('/kpi/tendencia', authenticate, c.getKpiTendencia);

// Carga del Excel de SAP: el cuerpo es el .xlsx (raw, solo en esta ruta, maximo 5 MB).
const XLSX = ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/octet-stream'];
mantenimientoRouter.get('/ordenes/sap/plantilla', authenticate, c.getPlantillaSap);
mantenimientoRouter.post('/ordenes/sap', authenticate, authorize('ADMINISTRADOR', 'ING_MANTENIMIENTO'), express.raw({ type: XLSX, limit: '5mb' }), c.postOrdenesSap);
