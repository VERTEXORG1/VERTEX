/** Hora de Colombia (UTC-5, sin horario de verano): la única utilidad de fechas de la consola */
export const ZONA_COLOMBIA = 'America/Bogota';

const formato = new Intl.DateTimeFormat('es-CO', {
  timeZone: ZONA_COLOMBIA,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

function partes(iso: string): Record<string, string> | null {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return null;
  return Object.fromEntries(formato.formatToParts(d).map((p) => [p.type, p.value]));
}

const SOLO_FECHA = /^(\d{4})-(\d{2})-(\d{2})$/;

/** dd/mm/aaaa de un día (AAAA-MM-DD, sin cambio de zona) o de un instante UTC visto en Colombia */
export function fechaColombia(iso: string | null | undefined): string {
  if (!iso) return '—';
  const dia = SOLO_FECHA.exec(iso);
  if (dia) return `${dia[3]}/${dia[2]}/${dia[1]}`;
  const p = partes(iso);
  return p ? `${p.day}/${p.month}/${p.year}` : '—';
}

/** dd/mm/aaaa hh:mm de un instante UTC visto en Colombia (UTC-5) */
export function fechaHoraColombia(iso: string | null | undefined): string {
  if (!iso) return '—';
  if (SOLO_FECHA.test(iso)) return fechaColombia(iso);
  const p = partes(iso);
  return p ? `${p.day}/${p.month}/${p.year} ${p.hour}:${p.minute}` : '—';
}
