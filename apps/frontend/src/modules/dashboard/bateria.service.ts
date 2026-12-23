/** GET /api/equipos/:codigo/bateria: battery of the CERO's capture prototype */
export interface BateriaData {
  /** Latest reading, 0–100 % (null: the prototype has not sent one yet) */
  nivel: number | null;
  /** event_time of that reading, ISO UTC (null: none) */
  event_time: string | null;
  /** Warn at or below this level (ConfiguracionSistema.BATERIA_AVISO_PCT; null: not configured) */
  aviso_pct: number | null;
}
