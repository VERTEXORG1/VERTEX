import type { Caja, EstadoCaja, LineaPlanta, Punto } from './planta.types';

/** ROM corto como en el boceto: 28-A1F4…10 (el completo va en el title) */
export const romCorto = (rom: string) => (rom.length > 8 ? `${rom.slice(0, 2)}-${rom.slice(2, 6)}…${rom.slice(-2)}` : rom);

export interface FilaPunto {
  caja: Caja;
  punto: Punto;
}

export const puntosDe = (lineas: LineaPlanta[], linea: number | null): FilaPunto[] =>
  lineas
    .filter((l) => linea === null || l.linea === linea)
    .flatMap((l) => l.cajas.filter((c) => c.activa).flatMap((c) => c.puntos.map((t) => ({ caja: c, punto: t }))));

export const CHIP_CAJA: Record<EstadoCaja, { clase: 'ok' | 'y' | 'g'; texto: string }> = {
  ACTIVA_CON_NODO: { clase: 'ok', texto: '● Activa con nodo' },
  ACTIVA_SIN_NODO: { clase: 'y', texto: '◐ Activa sin nodo' },
  APAGADA: { clase: 'g', texto: '○ Apagada' },
};

/** Descarga una tabla como CSV (con BOM para que Excel lea los acentos) */
export function exportarCsv(nombre: string, encabezados: string[], filas: string[][]): void {
  const celda = (v: string) => `"${v.replace(/"/g, '""')}"`;
  const texto = [encabezados, ...filas].map((f) => f.map(celda).join(';')).join('\r\n');
  const url = URL.createObjectURL(new Blob(['﻿' + texto], { type: 'text/csv;charset=utf-8' }));
  const a = document.createElement('a');
  a.href = url;
  a.download = `${nombre}.csv`;
  a.click();
  URL.revokeObjectURL(url);
}
