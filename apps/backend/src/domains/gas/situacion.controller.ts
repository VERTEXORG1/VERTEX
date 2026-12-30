import type { Request, Response } from 'express';
import { ReglaError } from '../identity/identity.repository';
import { responderError } from '../identity/responder';
import * as repo from './calculo.repository';
import { leerSituacion } from './calculo.service';

/* Lo calculado por el servidor: situación (en memoria) e historial (en la base). */

const MAX_DIAS = 31;
const ISO_CON_ZONA = /^\d{4}-\d\d-\d\dT\d\d:\d\d(:\d\d(\.\d+)?)?(Z|[+-]\d\d:\d\d)$/;

function instanteDe(v: unknown, nombre: string): Date {
  const d = typeof v === 'string' && ISO_CON_ZONA.test(v) ? new Date(v) : null;
  if (!d || Number.isNaN(d.getTime())) throw new ReglaError(400, `«${nombre}» debe ser una fecha y hora ISO 8601 con zona (Z o ±hh:mm).`);
  return d;
}

/** nombres de columna → camelCase; las fechas salen en ISO */
const fila = (f: Record<string, unknown>) =>
  Object.fromEntries(
    Object.entries(f)
      .filter(([k]) => k !== 'equipo_num' && k !== 'punto_partida')
      .map(([k, v]) => [
        k === 'equipo_codigo' ? 'equipo' : k.replace(/_([a-z0-9])/g, (_, c: string) => c.toUpperCase()),
        k === 'ajuste_id' && v != null ? Number(v) : v instanceof Date ? v.toISOString() : v,
      ]),
  );

/** `vista=1` agrega la vista del motor; con `conocido` igual al último cálculo no se repite */
export const getSituacion = (req: Request, res: Response) => {
  const { vista, ...s } = leerSituacion();
  if (req.query.vista !== '1') return void res.json(s);
  if (s.calculadoEn && req.query.conocido === s.calculadoEn) {
    return void res.json({ calculadoEn: s.calculadoEn, motorVersion: s.motorVersion, fallo: s.fallo, sinCambios: true });
  }
  res.json({ ...s, vista });
};

export const getHistorial = async (req: Request, res: Response) => {
  try {
    const desde = instanteDe(req.query.desde, 'desde');
    const hasta = instanteDe(req.query.hasta, 'hasta');
    if (hasta.getTime() <= desde.getTime()) throw new ReglaError(400, '«hasta» debe ser posterior a «desde».');
    if (hasta.getTime() - desde.getTime() > MAX_DIAS * 86_400_000) throw new ReglaError(400, `El rango no puede pasar de ${MAX_DIAS} días.`);
    const r = await repo.listarCalculos(req.usuario!.userId, desde, hasta);
    res.json({ calculos: r.calculos.map(fila), ajustes: r.ajustes.map(fila) });
  } catch (err) {
    responderError(res, err, 'historial de cálculos de GLP');
  }
};
