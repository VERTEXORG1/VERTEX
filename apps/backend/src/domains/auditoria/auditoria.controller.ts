import type { Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { responderError } from '../identity/responder';
import * as svc from './auditoria.service';

function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof PlantaError) {
    res.status(err.status).json({ error: err.message, mensaje: err.message, ...(err.codigo ? { codigo: err.codigo } : {}) });
    return;
  }
  responderError(res, err, contexto);
}

function rechazar(res: Response, mensaje: string) {
  res.status(400).json({ error: mensaje, mensaje });
}

const DIA = /^(\d{4})-(\d{2})-(\d{2})$/;
const HORAS_COLOMBIA = 5; // UTC-5, sin horario de verano

/** Día AAAA-MM-DD de Colombia a su 00:00 en UTC (+ offsetDias); null si no es una fecha real */
function diaAUtc(valor: string, offsetDias = 0): Date | null {
  const m = DIA.exec(valor);
  if (!m) return null;
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const real = new Date(Date.UTC(y, mo - 1, d));
  if (real.getUTCFullYear() !== y || real.getUTCMonth() !== mo - 1 || real.getUTCDate() !== d) return null;
  return new Date(Date.UTC(y, mo - 1, d + offsetDias, HORAS_COLOMBIA));
}

/** Valor de la query como texto (vacío = null); undefined si llegó repetido o como objeto */
function q(req: Request, nombre: string): string | null | undefined {
  const v: unknown = req.query[nombre];
  if (v == null || v === '') return null;
  return typeof v === 'string' ? v.trim() || null : undefined;
}

export async function getAuditoria(req: Request, res: Response) {
  try {
    for (const nombre of ['desde', 'hasta', 'area', 'desplazar', 'tam', 'usuario', 'categoria', 'cero', 'resultado', 'ingresos']) {
      if (q(req, nombre) === undefined) return rechazar(res, `El filtro «${nombre}» no es válido.`);
    }

    const sDesde = q(req, 'desde') ?? null;
    const sHasta = q(req, 'hasta') ?? null;
    const desde = sDesde ? diaAUtc(sDesde) : null;
    const hasta = sHasta ? diaAUtc(sHasta, 1) : null;
    if (sDesde && !desde) return rechazar(res, 'La fecha «desde» debe ser un día válido con formato AAAA-MM-DD.');
    if (sHasta && !hasta) return rechazar(res, 'La fecha «hasta» debe ser un día válido con formato AAAA-MM-DD.');
    if (desde && hasta && desde.getTime() >= hasta.getTime()) return rechazar(res, 'La fecha «desde» no puede ser posterior a «hasta».');

    const sArea = q(req, 'area')?.toUpperCase() ?? null;
    if (sArea && !svc.AREAS.includes(sArea as svc.Area)) return rechazar(res, 'El área debe ser SEG, PLA, AJU, PRO o MAN.');

    const sDes = q(req, 'desplazar') ?? null;
    const desplazar = sDes == null ? 0 : /^\d+$/.test(sDes) ? Number(sDes) : NaN;
    if (!Number.isSafeInteger(desplazar)) return rechazar(res, 'El desplazamiento debe ser un entero mayor o igual a 0.');

    const sTam = q(req, 'tam') ?? null;
    const tam = sTam == null ? 25 : /^\d+$/.test(sTam) ? Number(sTam) : NaN;
    if (!Number.isInteger(tam) || tam < 1 || tam > 200) return rechazar(res, 'El tamaño debe ser un entero entre 1 y 200.');

    const sIng = q(req, 'ingresos') ?? null;
    if (sIng != null && sIng !== '0' && sIng !== '1') return rechazar(res, 'El filtro «ingresos» debe ser 0 o 1.');

    const usuario = q(req, 'usuario') ?? null;
    const categoria = q(req, 'categoria') ?? null;
    const cero = q(req, 'cero') ?? null;
    const resultado = q(req, 'resultado') ?? null;
    if (usuario && usuario.length > 50) return rechazar(res, 'El usuario admite hasta 50 caracteres.');
    if (categoria && categoria.length > 30) return rechazar(res, 'La categoría admite hasta 30 caracteres.');
    if (cero && cero.length > 30) return rechazar(res, 'El CERO admite hasta 30 caracteres.');
    if (resultado && resultado.length > 20) return rechazar(res, 'El resultado admite hasta 20 caracteres.');

    res.json(
      await svc.listar({
        desde,
        hasta,
        area: sArea as svc.Area | null,
        desplazar,
        tam,
        usuario,
        categoria,
        cero,
        resultado,
        ingresos: sIng !== '0',
      }),
    );
  } catch (err) {
    responder(res, err, 'registro de cambios');
  }
}
