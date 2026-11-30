import type { DonutSegment } from '../../contracts/dashboard';

/** Demo mode (no backend): the CEROS of the fixed tree */
export const CERO_OPTIONS = ['CERO-010', 'CERO-011', 'CERO-012', 'CERO-013'] as const;
/** dbo.EquiposCero.codigo, e.g. CERO-021 (the real list comes from GET /api/equipos) */
export type CeroId = string;

export interface DonutData {
  segments: DonutSegment[];
  totalHours: number;
  totalLabel: string;
}
