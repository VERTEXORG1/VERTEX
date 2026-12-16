import type { ClaveBanco } from './arbol';

/** GET /api/periodo/cero?cero=CERO-060[&desde=ISO&hasta=ISO]: dónde trabajó un CERO (404: no existe) */
export interface PeriodoCero {
  cero: string;
  /** Último día (Colombia) en que trabajó y en qué línea; null si nunca trabajó */
  ultimo: { dia: string; linea: number } | null;
  /** Lo del período pedido; null si no se pidió período */
  enPeriodo: {
    /** Última línea donde trabajó en el período */
    linea: number | null;
    lineas: number[];
    /** Línea donde estaba, si no trabajó */
    lugarLinea: number | null;
    banco: ClaveBanco | null;
  } | null;
}
