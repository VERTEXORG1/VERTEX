import type { Espacio } from './espacio.service';

const f1 = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 1, minimumFractionDigits: 1 });

/** MB → "12,0 GB" (o "512 MB" si es menos de 1 GB) */
export function tamano(mb: number): string {
  return mb >= 1024 ? `${f1.format(mb / 1024)} GB` : `${Math.round(mb)} MB`;
}

export type Nivel = 'ok' | 'atencion' | 'alto';

/** Color según cercanía al umbral; sin umbral («nunca») se usan 70 % y 85 % del espacio */
export function nivelEspacio(porcentaje: number, umbral: number | null): Nivel {
  if (umbral === null) return porcentaje >= 85 ? 'alto' : porcentaje >= 70 ? 'atencion' : 'ok';
  const cerca = porcentaje / umbral;
  return cerca >= 0.95 ? 'alto' : cerca >= 0.8 ? 'atencion' : 'ok';
}

export const textoLimite = (e: Espacio) => (e.limite === 'DISCO' ? 'el espacio libre del disco' : 'el tope de 50 GB de SQL Server Express');

/** Texto del título (tooltip) y de la etiqueta accesible de la barra */
export function resumenEspacio(e: Espacio): string {
  const partes = [
    `${f1.format(e.porcentaje)} % ocupado`,
    `datos ${tamano(e.datosUsadosMb)} de ${tamano(e.capacidadMb)}`,
    `log ${tamano(e.logUsadosMb)}`,
    e.discoLibreMb === null ? 'disco libre sin dato' : `disco libre ${tamano(e.discoLibreMb)}`,
    `límite: ${textoLimite(e)}`,
    e.umbralPct === null ? 'purga automática: nunca' : `purga al ${e.umbralPct} %`,
  ];
  return partes.join(' · ');
}

export const pct = (n: number) => f1.format(n);

/** 2026-11 → "noviembre 2026" */
export function nombreMes(mes: string): string {
  const [a, m] = mes.split('-').map(Number);
  const t = new Date(Date.UTC(a, m - 1, 1)).toLocaleDateString('es-CO', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  return t;
}
