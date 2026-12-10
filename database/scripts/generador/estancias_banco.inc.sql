-- estancias_banco.inc.sql : ESTANCIAS EN EL BANCO DE MANTENIMIENTO (escenario E4), deterministas. Requiere DECLARE @seed y el calendario ya cargado.
-- 44 preventivos trimestrales (22 en julio, 22 en agosto) sobre CEROS con toma; se excluyen los 6 CEROS «revisar antes de usar» (012, 054, 068, 019, 028, 022).
-- El dia se elige entre los dias en que la linea del CERO esta APAGADA todo el dia (calendario): el CERO sale a las 07:00-13:00 hora Colombia, llega al banco 15-45 min
-- despues, trabaja 180-420 min y regresa; 1 de cada 5 espera repuesto 1-3 dias mas; los dos ultimos (rk 43 y 44) siguen en el banco al cierre (reg NULL).
-- Mientras el CERO esta en el banco (ret, reg]: su toma de linea NO tiene lecturas (20_lecturas) y la orden se registra con estas mismas horas (50_mantenimiento).
CREATE TABLE #est (equipo_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, codigo VARCHAR(30) NOT NULL, linea_id UNIQUEIDENTIFIER NOT NULL, rk INT NOT NULL, dia DATE NOT NULL,
                   ret DATETIME2(0) NOT NULL, lle DATETIME2(0) NOT NULL, reg DATETIME2(0) NULL, trabajo_n INT NOT NULL, espera_n INT NOT NULL);
;WITH ce AS (
    SELECT e.equipo_id, e.codigo, c.linea_id
    FROM dbo.EquiposCero e JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL
    JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    WHERE e.activo = 1 AND e.codigo NOT IN ('CERO-012', 'CERO-054', 'CERO-068', 'CERO-019', 'CERO-028', 'CERO-022')
    GROUP BY e.equipo_id, e.codigo, c.linea_id),
r AS (SELECT ce.*, ROW_NUMBER() OVER (ORDER BY H(ce.codigo, 'prev'), ce.codigo) AS rk FROM ce),
s AS (SELECT r.*, CASE WHEN r.rk <= 22 THEN CAST('2026-07-01' AS DATE) ELSE CAST('2026-08-01' AS DATE) END AS m0 FROM r WHERE r.rk <= 44),
dd AS (SELECT s.equipo_id, s.codigo, s.linea_id, s.rk, x.d,
              ROW_NUMBER() OVER (PARTITION BY s.equipo_id ORDER BY CASE WHEN x.d >= s.m0 AND x.d < DATEADD(MONTH, 1, s.m0) THEN 0 ELSE 1 END, H(s.codigo, 'dia', x.d)) AS o
       FROM s CROSS JOIN (SELECT TOP (62) DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, CAST('2026-07-01' AS DATE)) AS d FROM sys.all_objects) x
       WHERE NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = s.linea_id AND c.estado = 'ACTIVA'
                         AND c.desde < DATEADD(HOUR, 29, CAST(x.d AS DATETIME2(0))) AND ISNULL(c.hasta, '9999-12-31') > DATEADD(HOUR, 5, CAST(x.d AS DATETIME2(0)))))
INSERT #est (equipo_id, codigo, linea_id, rk, dia, ret, lle, reg, trabajo_n, espera_n)
SELECT dd.equipo_id, dd.codigo, dd.linea_id, dd.rk, dd.d, rt.ret, DATEADD(MINUTE, 15 + H(dd.codigo, 'lle') % 31, rt.ret),
       CASE WHEN dd.rk >= 43 THEN NULL
            ELSE DATEADD(MINUTE, 15 + H(dd.codigo, 'lle') % 31 + 180 + H(dd.codigo, 'trab') % 241 + CASE WHEN dd.rk % 5 = 0 AND dd.rk < 39 THEN 1440 + H(dd.codigo, 'esp') % 2881 ELSE 0 END, rt.ret) END,
       180 + H(dd.codigo, 'trab') % 241, CASE WHEN dd.rk % 5 = 0 AND dd.rk < 39 THEN 1440 + H(dd.codigo, 'esp') % 2881 ELSE 0 END
FROM dd CROSS APPLY (SELECT DATEADD(MINUTE, 720 + H(dd.codigo, 'hora') % 360, CAST(dd.d AS DATETIME2(0))) AS ret) rt
WHERE dd.o = 1;
IF (SELECT COUNT(*) FROM #est) <> 44 THROW 50007, N'Estancias en banco: no se encontro dia de linea apagada para los 44 CEROS (corre antes 10_calendario_programa).', 1;
