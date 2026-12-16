import type { Estado, VariableSerie } from '../../contracts/series';

export const DEST: Record<Estado, [string, string]> = {
  ENCENDIDO: ['Encendido', '#5FE29A'],
  APAGADO: ['Apagado', '#7D959B'],
  EVENTO: ['Evento', '#FF1236'],
  MANTENIMIENTO: ['Mantenimiento', '#FF8A4C'],
};
export const DORD: Estado[] = ['ENCENDIDO', 'APAGADO', 'EVENTO', 'MANTENIMIENTO'];
export const DCORTO: Record<Estado, string> = { ENCENDIDO: 'Encend.', APAGADO: 'Apagado', EVENTO: 'Evento', MANTENIMIENTO: 'Mtto.' };
export const DUNI: Record<'h' | 'd' | 's' | 'm', [string, string, number]> = {
  h: ['Horas', 'h', 1],
  d: ['Días', 'd', 24],
  s: ['Sem', 'sem', 168],
  m: ['Meses', 'mes', 720],
};
export const DVAR: { id: VariableSerie; n: string; corto: string; u: string }[] = [
  { id: 'corr', n: 'Corriente', corto: 'Corriente', u: 'A' },
  { id: 'frec', n: 'Frecuencia', corto: 'Frecuencia', u: 'Hz' },
  { id: 'pot', n: 'Potencia', corto: 'Potencia', u: 'kW' },
  { id: 'volt', n: 'Voltaje de salida', corto: 'Voltaje', u: 'V' },
  { id: 'temp', n: 'Temperatura del motor', corto: 'Temperatura', u: '°C' },
  { id: 'sobre', n: 'Sobrecarga térmica', corto: 'Sobrecarga', u: '%' },
  { id: 'rssi', n: 'RSSI del nodo', corto: 'RSSI', u: 'dBm' },
];

/** Número con coma decimal (es-CO) y `dec` decimales; «—» si no hay dato */
export function fx(n: number | null | undefined, dec = 0): string {
  if (n === null || n === undefined || !Number.isFinite(n)) return '—';
  return n.toLocaleString('es-CO', { minimumFractionDigits: dec, maximumFractionDigits: dec });
}
export const enU = (h: number, u: keyof typeof DUNI) => (u === 'h' ? Math.round(h) : Math.round((h / DUNI[u][2]) * 10) / 10);

const fDM = new Intl.DateTimeFormat('es-CO', { timeZone: 'America/Bogota', day: '2-digit', month: '2-digit' });
const fDMA = new Intl.DateTimeFormat('es-CO', { timeZone: 'America/Bogota', day: '2-digit', month: '2-digit', year: 'numeric' });
const fDMH = new Intl.DateTimeFormat('es-CO', { timeZone: 'America/Bogota', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
export const dDMH = (iso: string | number) => {
  const q = Object.fromEntries(fDMH.formatToParts(new Date(iso)).map((x) => [x.type, x.value.padStart(2, '0')]));
  return `${q.day}/${q.month} ${q.hour}:${q.minute}`;
};
export const dDM = (iso: string | number) => fDM.format(new Date(iso));
export const dDMA = (iso: string | number) => fDMA.format(new Date(iso));
