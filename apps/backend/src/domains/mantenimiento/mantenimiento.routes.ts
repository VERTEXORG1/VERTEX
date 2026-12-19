import express, { Router } from 'express';
import { authenticate } from '../../shared/middleware/authenticate';
import { autorizarRoles } from '../../shared/middleware/authorize';
import { pestana } from '../../shared/middleware/pestana';
import { puedeCargarOrdenes } from '../../shared/middleware/cargarOrdenes';
import { reauthenticate } from '../../shared/middleware/reauthenticate';
import * as c from './mantenimiento.controller';

export const mantenimientoRouter = Router();

// Lectura: VER MANTENIMIENTO
const ver = [authenticate, pestana('VER', 'MANTENIMIENTO')];
mantenimientoRouter.get('/', ...ver, c.getMantenimiento);
mantenimientoRouter.get('/kpi', ...ver, c.getKpi);
mantenimientoRouter.get('/kpi/tendencia', ...ver, c.getKpiTendencia);

// Carga del Excel de SAP: el cuerpo es el .xlsx (raw, solo en esta ruta, maximo 5 MB).
/** Roles que pueden cargar la hoja de repuestos (códigos de seguridad.Roles) */
const cargaRepuestos = autorizarRoles('No tienes permiso para cargar repuestos.', 'ADMINISTRADOR', 'ING_MANT_MECANICO', 'ING_MANT_ELECTRICO');
export const RUTA_HOJA = '/api/mantenimiento/repuestos/hoja';
const RUTA_HOJA_LIMITE = '5mb';
const XLSX = ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/octet-stream'];
mantenimientoRouter.get('/ordenes/sap/plantilla', authenticate, puedeCargarOrdenes, c.getPlantillaSap);
mantenimientoRouter.post('/ordenes/sap', authenticate, puedeCargarOrdenes, express.raw({ type: XLSX, limit: '5mb' }), c.postOrdenesSap);
mantenimientoRouter.post('/repuestos/hoja/validar', authenticate, cargaRepuestos, express.raw({ type: XLSX, limit: '5mb' }), c.postValidarHojaRepuestos);
mantenimientoRouter.post('/repuestos/hoja', authenticate, cargaRepuestos, express.json({ limit: RUTA_HOJA_LIMITE }), reauthenticate, c.postHojaRepuestos);
