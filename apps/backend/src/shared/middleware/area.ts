import type { NextFunction, Request, Response } from 'express';
import sql from 'mssql';
import { DbUnavailableError, errorDeBase } from '../../domains/equipos/equipos.service';
import { responderError } from '../../domains/identity/responder';
import { permisosDe, RANGO, type Area, type NivelPestana, type PermisosUsuario } from '../permisos';

/*
 * Áreas de planta. Quien tiene solo una de LINEAS / MANTENIMIENTO no ve los datos de la otra: un CERO ubicado hoy en una
 * línea es de LINEAS; en un banco o disponible, de MANTENIMIENTO.
 */

const SIN_AREA = 'No tienes permiso para esta área.';

/** El área de planta que el usuario no tiene (null: tiene las dos; sin ninguna ya lo para authenticate) */
export function areaNegada(p: PermisosUsuario): 'LINEAS' | 'MANTENIMIENTO' | null {
  if (p.esAdmin) return null;
  return p.areas.LINEAS === 'NO' ? 'LINEAS' : p.areas.MANTENIMIENTO === 'NO' ? 'MANTENIMIENTO' : null;
}

const areaDeLugar = (lugar: unknown) => (String(lugar ?? '').startsWith('LINEA_') ? 'LINEAS' : 'MANTENIMIENTO');

/** Códigos de los CEROS ubicados hoy en `area` (uno solo si se pide `codigo`); vacío si no es un CERO */
export async function cerosDeArea(area: 'LINEAS' | 'MANTENIMIENTO', codigo: string | null = null): Promise<Set<string>> {
  try {
    const r = await new sql.Request().input('c', sql.NVarChar(50), codigo).query(`
      SELECT e.codigo, lv.ubicacion_codigo AS lugar
      FROM planta.Equipos e
      JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
      LEFT JOIN planta.EquipoUbicacionVigente lv ON lv.equipo_num = e.equipo_num
      WHERE @c IS NULL OR e.codigo = @c`);
    return new Set(r.recordset.filter((f) => areaDeLugar(f.lugar) === area).map((f) => String(f.codigo).toUpperCase()));
  } catch (err) {
    throw errorDeBase(err) ?? new DbUnavailableError(err);
  }
}

function guardia(revisar: (req: Request, p: PermisosUsuario) => Promise<boolean> | boolean) {
  return async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!(await revisar(req, await permisosDe(req.usuario!.userId)))) {
        res.status(403).json({ error: SIN_AREA });
        return;
      }
    } catch (err) {
      responderError(res, err instanceof DbUnavailableError ? err : new DbUnavailableError(err), 'área');
      return;
    }
    next();
  };
}

/** After authenticate: exige al menos `nivel` en el área */
export const area = (nivel: Exclude<NivelPestana, 'NO'>, codigo: Area) => guardia((_req, p) => RANGO[p.areas[codigo]] >= RANGO[nivel]);

/** After authenticate: 403 si el CERO que se pide está hoy en el área que el usuario no tiene */
export const ceroDeSuArea = (codigoDe: (req: Request) => unknown) =>
  guardia(async (req, p) => {
    const negada = areaNegada(p);
    const codigo = String(codigoDe(req) ?? '').trim().toUpperCase();
    return !negada || !codigo || !(await cerosDeArea(negada, codigo)).has(codigo);
  });
