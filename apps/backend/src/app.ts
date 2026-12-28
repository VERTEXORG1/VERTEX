import cors from 'cors';
import express from 'express';
import { adminEspacioRouter } from './domains/admin-espacio/admin-espacio.routes';
import { cierreRouter } from './domains/retencion/cierre.routes';
import { adminModelosRouter } from './domains/admin-modelos/admin-modelos.routes';
import { adminRolesRouter } from './domains/admin-roles/admin-roles.routes';
import { adminTablasRouter } from './domains/admin-tablas/admin-tablas.routes';
import { adminPlantaRouter } from './domains/admin-planta/admin-planta.routes';
import { adminSondasRouter } from './domains/admin-sondas/admin-sondas.routes';
import { cambiosEstadoRouter } from './domains/cambios-estado/cambios-estado.routes';
import { auditoriaRouter } from './domains/auditoria/auditoria.routes';
import { arbolRouter } from './domains/arbol/arbol.routes';
import { bandejaRouter } from './domains/bandeja/bandeja.routes';
import { periodoRouter } from './domains/periodo/periodo.routes';
import { mantenimientoRouter, RUTA_HOJA } from './domains/mantenimiento/mantenimiento.routes';
import { energiaRouter } from './domains/energia/energia.routes';
import { redRouter } from './domains/red/red.routes';
import { gasRouter } from './domains/gas/gas.routes';
import { graficasRouter } from './domains/graficas/graficas.routes';
import { capturaRouter } from './domains/captura/captura.routes';
import { equiposRouter } from './domains/equipos/equipos.routes';
import { identityRouter } from './domains/identity/identity.routes';
import { produccionRouter } from './domains/produccion/produccion.routes';
import { dashboardRouter, seriesRouter } from './domains/series/series.routes';
import { estadoBase } from './shared/db';

/** Express app: JSON bodies, CORS, health check and the domain routes */
export function createApp() {
  const app = express();

  // On the server, nginx (local) forwards the visitor's IP in X-Forwarded-For;
  // without this, every login would come from 127.0.0.1 and the per-IP lockout
  // would block everyone at once. Direct local requests are unaffected.
  app.set('trust proxy', 'loopback');

  // Comma-separated list of allowed origins; defaults to the Vite dev server
  const origins = (process.env.CORS_ORIGIN ?? 'http://localhost:5173')
    .split(',')
    .map((o) => o.trim());

  app.use(cors({ origin: origins }));
  // La hoja de repuestos (JSON de varios cientos de filas) trae su propio parser de 5 MB en la ruta
  const json100 = express.json({ limit: '100kb' });
  app.use((req, res, next) => (req.path === RUTA_HOJA ? next() : json100(req, res, next)));

  // The backend answers; `db` is the real state of SQL Server (SELECT 1)
  app.get('/health', async (_req, res) => {
    res.json({ status: 'ok', db: await estadoBase() });
  });

  app.use('/api/identity', identityRouter);
  app.use('/api/equipos', equiposRouter);
  app.use('/api/captura', capturaRouter);
  app.use('/api/admin', adminSondasRouter);
  app.use('/api/admin', adminPlantaRouter);
  app.use('/api/admin', cambiosEstadoRouter);
  app.use('/api/admin', auditoriaRouter);
  app.use('/api/admin', adminEspacioRouter);
  app.use('/api/admin', cierreRouter);
  app.use('/api/admin', adminModelosRouter);
  app.use('/api/admin', adminRolesRouter);
  app.use('/api/admin', adminTablasRouter);
  app.use('/api/produccion', produccionRouter);
  app.use('/api/arbol', arbolRouter);
  app.use('/api/periodo', periodoRouter);
  app.use('/api/bandeja', bandejaRouter);
  app.use('/api/mantenimiento', mantenimientoRouter);
  app.use('/api/energia', energiaRouter);
  app.use('/api/red', redRouter);
  app.use('/api/gas', gasRouter);
  app.use('/api/graficas', graficasRouter);
  app.use('/api/series', seriesRouter);
  app.use('/api/dashboard', dashboardRouter);

  return app;
}
