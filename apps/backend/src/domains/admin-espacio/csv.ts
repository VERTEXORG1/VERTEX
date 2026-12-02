/*
 * CSV de una línea y mes (Etapa 5): encabezado, separador coma, decimales con punto.
 * Primero las filas por CERO y hora; después, tras una línea en blanco, los lotes.
 */

export interface FilaCero {
  cero: string;
  variable: string;
  hora: Date;
  minimo: number | null;
  promedio: number | null;
  maximo: number | null;
  muestras: number | null;
}

export interface FilaLote {
  lote: string | null;
  producto: string;
  formato: string | null;
  desde: Date;
  hasta: Date;
}

/** Entrecomilla solo si hace falta (coma, comilla o salto de línea) */
export function celda(v: unknown): string {
  if (v == null) return '';
  const t = v instanceof Date ? v.toISOString() : typeof v === 'number' ? (Number.isFinite(v) ? String(v) : '') : String(v);
  return /[",\r\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t;
}

const linea = (cols: unknown[]) => cols.map(celda).join(',');

export function generarCsv(filas: FilaCero[], lotes: FilaLote[]): string {
  const out = [linea(['cero', 'variable', 'hora', 'minimo', 'promedio', 'maximo', 'muestras'])];
  for (const f of filas) out.push(linea([f.cero, f.variable, f.hora, f.minimo, f.promedio, f.maximo, f.muestras]));
  if (lotes.length) {
    out.push('');
    out.push(linea(['lote', 'producto', 'formato', 'desde', 'hasta']));
    for (const l of lotes) out.push(linea([l.lote, l.producto, l.formato, l.desde, l.hasta]));
  }
  return out.join('\r\n') + '\r\n';
}
