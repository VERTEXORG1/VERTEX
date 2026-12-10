/**
 * Presentación de fechas y horas en hora de Colombia (America/Bogota, UTC-5, sin horario de verano).
 * Los datos de la API siguen en UTC; solo se cambia lo que ve el usuario.
 */
export const ZONA_COLOMBIA = 'America/Bogota';
/** Colombia = UTC − 5 h */
export const OFFSET_COLOMBIA_MS = 5 * 3600_000;

const formato = new Intl.DateTimeFormat('es-CO', {
  timeZone: ZONA_COLOMBIA,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

type Entrada = string | number | Date | null | undefined;

function partes(v: Entrada): Record<string, string> | null {
  if (v === null || v === undefined || v === '') return null;
  const d = v instanceof Date ? v : new Date(v);
  if (Number.isNaN(d.getTime())) return null;
  return Object.fromEntries(formato.formatToParts(d).map((p) => [p.type, p.value]));
}

/** dd/mm/aaaa hh:mm en Colombia; «—» si no hay fecha válida */
export function formatearFechaHora(v: Entrada): string {
  const p = partes(v);
  return p ? `${p.day}/${p.month}/${p.year} ${p.hour}:${p.minute}` : '—';
}

/** hh:mm en Colombia; «—» si no hay fecha válida */
export function formatearHora(v: Entrada): string {
  const p = partes(v);
  return p ? `${p.hour}:${p.minute}` : '—';
}

/** dd/mm/aaaa en Colombia; «—» si no hay fecha válida */
export function formatearFecha(v: Entrada): string {
  const p = partes(v);
  return p ? `${p.day}/${p.month}/${p.year}` : '—';
}

/** dd/mm en Colombia; «—» si no hay fecha válida */
export function formatearDiaMes(v: Entrada): string {
  const p = partes(v);
  return p ? `${p.day}/${p.month}` : '—';
}

/** Hora (0-23) en Colombia de un instante, para agrupar ejes */
export function horaDelDiaColombia(v: Entrada): number {
  const p = partes(v);
  return p ? Number(p.hour) : 0;
}

/** Hora de Colombia escrita por el usuario (AAAA-MM-DDThh:mm) → instante UTC ISO (UTC = Colombia + 5 h) */
export function colombiaAUtc(local: string): string | null {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(local)) return null;
  const t = new Date(`${local.slice(0, 16)}:00-05:00`);
  return Number.isNaN(t.getTime()) ? null : t.toISOString();
}
