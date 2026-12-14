/*
 * Validadores de identificadores numericos (esquema v2: llaves SMALLINT/INT/BIGINT en lugar de uuid).
 * Retrocompatible: los validadores de uuid de cada dominio siguen donde estan hasta que nadie los use.
 */

/** Entero positivo en texto o numero (1..max). Devuelve el numero o null si no es valido. */
export function enteroPositivo(valor: unknown, max = 2_147_483_647): number | null {
  const s = typeof valor === 'number' ? String(valor) : typeof valor === 'string' ? valor.trim() : '';
  if (!/^\d{1,18}$/.test(s)) return null;
  const n = Number(s);
  return Number.isSafeInteger(n) && n >= 1 && n <= max ? n : null;
}

export const esEnteroPositivo = (valor: unknown, max?: number): boolean => enteroPositivo(valor, max) !== null;

/** Limites de los tipos SQL de las llaves v2 */
export const MAX_SMALLINT = 32_767;
export const MAX_TINYINT = 255;
