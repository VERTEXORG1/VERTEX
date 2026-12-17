import express, { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { pestana } from '../../shared/middleware/pestana';
import * as c from './mantenimiento.controller';

export const mantenimientoRouter = Router();

// Lectura: VER MANTENIMIENTO
const ver = [authenticate, pestana('VER', 'MANTENIMIENTO')];
mantenimientoRouter.get('/', ...ver, c.getMantenimiento);
mantenimientoRouter.get('/kpi', ...ver, c.getKpi);
mantenimientoRouter.get('/kpi/tendencia', ...ver, c.getKpiTendencia);

// Carga del Excel de SAP: el cuerpo es el .xlsx (raw, solo en esta ruta, maximo 5 MB).
const XLSX = ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/octet-stream'];
mantenimientoRouter.get('/ordenes/sap/plantilla', authenticate, pestana('EDITAR', 'MANTENIMIENTO'), c.getPlantillaSap);
mantenimientoRouter.post('/ordenes/sap', authenticate, pestana('EDITAR', 'MANTENIMIENTO'), express.raw({ type: XLSX, limit: '5mb' }), c.postOrdenesSap);
