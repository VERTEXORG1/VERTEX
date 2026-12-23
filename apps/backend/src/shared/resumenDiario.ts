/*
 * Días de planta.ResumenDiarioEquipo que valen por las lecturas de 5 minutos (V098). Día = día UTC.
 * Un día se toma del resumen solo si se calculó después de terminar (15 min de margen para las últimas ventanas); si la tarea se
 * atrasa, ese día se lee de red.LecturasInversor5Min y el número sigue siendo exacto, solo tarda más.
 */
/** #dc(fecha), o `tabla`: días ya calculados en [desde, hasta] según `resumen`. Los argumentos son expresiones DATE o nombres fijos de SQL (nunca texto del usuario). */
export const sqlDiasCalculados = (desde: string, hasta: string, tabla = '#dc', resumen = 'planta.ResumenDiarioEquipo'): string => `
SELECT r.fecha INTO ${tabla} FROM ${resumen} r
WHERE r.fecha >= ${desde} AND r.fecha <= ${hasta}
GROUP BY r.fecha HAVING MIN(r.calculado_en) >= DATEADD(MINUTE, 15, CAST(DATEADD(DAY, 1, r.fecha) AS DATETIME2(3)));
`;
/** Fila del resumen (alias `r`) que da por sí sola la marcha y la energía exactas del equipo ese día: con lecturas, sin atrasadas y con uno o dos inversores. */
export const FILA_EXACTA = 'r.muestras > 0 AND r.seg_marcha_unica IS NOT NULL AND r.lecturas_tarde = 0 AND r.inversor_min_num IS NOT NULL';
/**
 * Parte cada ventana de #w(k, a, b) con los días de #dc: #vd(k, fecha, a, b) son los días UTC enteros (salen del resumen) y
 * #g(k, a, b) los tramos restantes (bordes y días sin calcular), disjuntos, que se leen de las lecturas.
 */
export const SQL_PARTIR_VENTANAS = `
SELECT w.k, d.fecha, CAST(d.fecha AS DATETIME2(3)) AS a, DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) AS b INTO #vd
FROM #w w JOIN #dc d ON CAST(d.fecha AS DATETIME2(3)) >= w.a AND DATEADD(DAY, 1, CAST(d.fecha AS DATETIME2(3))) <= w.b;
SELECT z.k, z.a, z.b INTO #g
FROM (SELECT u.k, LAG(u.y) OVER (PARTITION BY u.k ORDER BY u.x, u.y) AS a, u.x AS b
      FROM (SELECT k, a AS x, a AS y FROM #w UNION ALL SELECT k, a, b FROM #vd UNION ALL SELECT k, b, b FROM #w) u) z
WHERE z.b > z.a;
`;
/** Sin recompilar en cada petición (costaba 0,1–0,4 s y era lo que más pesaba en periodos cortos). Las lecturas van con FORCESEEK: el mismo plan sirve para un día y para seis meses. */
export const PLAN_FIJO = 'OPTION (KEEPFIXED PLAN)';
