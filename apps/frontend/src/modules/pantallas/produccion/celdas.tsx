import type { ReactNode } from 'react';
import { formatearFecha, formatearHora } from '../../../shared/hora/horaColombia';

/** Fecha (dd/mm) arriba y hora (HH:MM) abajo, atenuada; «—» si no hay. Sin hora en el dato (solo aaaa-mm-dd): solo la fecha. */
export function CeldaFecha({ v, pasa = false, cls = '', marca }: { v: string | null | undefined; pasa?: boolean; cls?: string; marca?: ReactNode }) {
  if (!v) return <td className={cls || undefined}>—{marca}</td>;
  const soloFecha = v.length <= 10;
  return <td className={['prd-fh', pasa ? 'prd-pasa' : '', cls].filter(Boolean).join(' ')}><span>{formatearFecha(v)}</span>{!soloFecha && <small>{formatearHora(v)}</small>}{marca}</td>;
}

/** Producto de dos palabras o más: la primera arriba y el resto debajo */
export function CeldaProducto({ nombre, cls, marca }: { nombre: string; cls?: string; marca?: ReactNode }) {
  const t = nombre.trim(), i = t.indexOf(' ');
  return <td className={cls || undefined}>{i < 0 ? t : <span className="prd-prod"><span>{t.slice(0, i)}</span><span>{t.slice(i + 1)}</span></span>}{marca}</td>;
}
