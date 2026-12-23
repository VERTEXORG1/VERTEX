/*
 * Días de planta.ResumenDiarioEquipo que valen por las lecturas de 5 minutos (V098). Día = día UTC.
 * Un día se toma del resumen solo si se calculó después de terminar (15 min de margen para las últimas ventanas); si la tarea se
 * atrasa, ese día se lee de red.LecturasInversor5Min y el número sigue siendo exacto, solo tarda más.
 */
/** #dc(fecha), o `tabla`: días ya calculados en [desde, hasta]. Los argumentos son expresiones DATE de SQL (nunca texto del usuario). */
export const sqlDiasCalculados = (desde: string, hasta: string, tabla = '#dc'): string => `
SELECT r.fecha INTO ${tabla} FROM planta.ResumenDiarioEquipo r
WHERE r.fecha >= ${desde} AND r.fecha <= ${hasta}
GROUP BY r.fecha HAVING MIN(r.calculado_en) >= DATEADD(MINUTE, 15, CAST(DATEADD(DAY, 1, r.fecha) AS DATETIME2(3)));
`;
/** Fila del resumen (alias `r`) que da por sí sola la marcha y la energía exactas del equipo ese día: con lecturas, sin atrasadas y con uno o dos inversores. */
export const FILA_EXACTA = 'r.muestras > 0 AND r.seg_marcha_unica IS NOT NULL AND r.lecturas_tarde = 0 AND r.inversor_min_num IS NOT NULL';
