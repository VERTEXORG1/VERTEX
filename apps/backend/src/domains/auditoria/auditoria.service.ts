import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';

/*
 * Registro de cambios (F04): Auditoria + cambios de estado del sistema.
 * Las reglas viven en dbo.sp_vx_auditoria_listar_v2; aquí solo se llama.
 */

export const AREAS = ['SEG', 'PLA', 'AJU', 'PRO', 'MAN'] as const;
export type Area = (typeof AREAS)[number];

export interface FiltroAuditoria {
  desde: Date | null; // UTC, inclusivo
  hasta: Date | null; // UTC, exclusivo
  area: Area | null;
  desplazar: number;
  tam: number;
  usuario: string | null;
  categoria: string | null;
  cero: string | null;
  resultado: string | null;
  ingresos: boolean;
}

const aIso = (v: unknown) => (v instanceof Date ? v.toISOString() : v == null ? null : String(v));
const texto = (v: unknown) => (v == null ? null : String(v));
const n = (v: unknown) => Number(v ?? 0);

export async function listar(f: FiltroAuditoria) {
  const { recordsets } = await ejecutarSp('dbo.sp_vx_auditoria_listar_v2', [
    ['desde', sql.DateTime2(3), f.desde],
    ['hasta', sql.DateTime2(3), f.hasta],
    ['area', sql.Char(3), f.area],
    ['desplazar', sql.Int, f.desplazar],
    ['tam', sql.Int, f.tam],
    ['usuario', sql.NVarChar(50), f.usuario],
    ['categoria', sql.VarChar(30), f.categoria],
    ['cero', sql.VarChar(30), f.cero],
    ['resultado', sql.VarChar(20), f.resultado],
    ['incluir_ingresos', sql.Bit, f.ingresos],
  ]);
  const [filas, contadores, porArea] = recordsets as unknown as Record<string, unknown>[][];
  const c = contadores?.[0] ?? {};
  const a = porArea?.[0] ?? {};
  return {
    filas: (filas ?? []).map((r) => ({
      id: String(r.id),
      fuente: r.fuente,
      fecha: aIso(r.fecha),
      accion: r.accion,
      categoria: texto(r.categoria),
      area: texto(r.area),
      origen: texto(r.origen),
      resultado: r.resultado,
      usuario: texto(r.usuario),
      entidad: texto(r.entidad),
      entidad_id: texto(r.entidad_id),
      cero: texto(r.cero),
      caja: texto(r.caja),
      sonda: texto(r.sonda),
      valor_anterior: texto(r.valor_anterior),
      valor_nuevo: texto(r.valor_nuevo),
      detalle: texto(r.detalle),
      motivo: texto(r.motivo),
    })),
    contadores: { cambios: n(c.cambios), manuales: n(c.manuales), automaticos: n(c.automaticos), fallos: n(c.fallos) },
    porArea: { todo: n(a.todo), SEG: n(a.seg), PLA: n(a.pla), AJU: n(a.aju), PRO: n(a.pro), MAN: n(a.man) },
    desplazar: f.desplazar,
    tam: f.tam,
  };
}
