SET NOCOUNT ON; SET LOCK_TIMEOUT 5000;
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-12T05:00:00.000',@desde='2026-07-01T05:00:00.000',@instante_min='2026-06-30T05:00:00.000'; PRINT CONCAT('## ficha-todo variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q0 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM red.LecturasInversor5Min li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q1 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM red.LecturasInversor5Min li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q2 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM red.LecturasInversor5Min l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov hoy q3 ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SELECT * INTO #lx FROM red.LecturasInversor5Min WITH (INDEX(IX_LectInv5_equipo), FORCESEEK) WHERE equipo_num=@equipo_num AND instante>=CASE WHEN @instante_min<@desde THEN @instante_min ELSE @desde END AND instante<=@hasta;
CREATE CLUSTERED INDEX c ON #lx(instante,inversor_num);

SELECT COUNT(*) AS ventanas,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.bus_dc_prom_v AS FLOAT) END) AS bus_v,
       SUM(CAST(l.energia_wh AS BIGINT)) AS energia_wh,
       -- Horas de la máquina: una vez por instante (doble motor: el que más marchó)
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS BIGINT) END) AS seg_marcha,
       MAX(x.llegada) AS ultima_llegada
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta;

WITH l AS (
  SELECT li.inversor_num, li.instante, li.seg_marcha, li.frec_prom_chz, li.corr_prom_ca, li.pot_prom_w, li.temp_motor_prom_dc,
         ROW_NUMBER() OVER (PARTITION BY li.inversor_num ORDER BY li.instante DESC) AS orden, MAX(li.instante) OVER () AS ultimo
  FROM #lx li
  WHERE li.equipo_num = @equipo_num AND li.instante >= @desde AND li.instante <= @hasta
)
SELECT l.inversor_num, l.instante, l.seg_marcha, l.frec_prom_chz / 100.0 AS frec_hz, l.corr_prom_ca / 100.0 AS corr_a,
       l.pot_prom_w / 1000.0 AS pot_kw, l.temp_motor_prom_dc / 10.0 AS temp_c
FROM l WHERE l.orden = 1 AND l.instante >= DATEADD(MINUTE, -15, l.ultimo)
ORDER BY l.inversor_num;

SELECT y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CASE WHEN l.orden = 1 THEN CAST(l.seg_marcha AS INT) END) AS seg_marcha
FROM (SELECT li.*, ROW_NUMBER() OVER (PARTITION BY li.instante ORDER BY li.seg_marcha DESC, li.inversor_num) AS orden
      FROM #lx li WHERE li.equipo_num = @equipo_num AND li.instante >= @instante_min AND li.instante <= @hasta) l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY y.t
ORDER BY y.t;

SELECT l.inversor_num, y.t,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.frec_prom_chz AS FLOAT) END) / 100.0 AS frec_hz,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.corr_prom_ca AS FLOAT) END) / 100.0 AS corr_a,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.pot_prom_w AS FLOAT) END) / 1000.0 AS pot_kw,
       AVG(CASE WHEN l.seg_marcha > 0 THEN CAST(l.temp_motor_prom_dc AS FLOAT) END) / 10.0 AS temp_c,
       SUM(CAST(l.seg_marcha AS INT)) AS seg_marcha
FROM #lx l
CROSS APPLY (SELECT DATEADD(MINUTE, l.atraso_min, l.instante) AS llegada) x
CROSS APPLY (SELECT DATEADD(HOUR, DATEDIFF(HOUR, CAST(''19000101'' AS DATETIME2(0)), x.llegada), CAST(''19000101'' AS DATETIME2(0))) AS t) y
WHERE l.equipo_num = @equipo_num
  AND l.instante >= @instante_min AND l.instante <= @hasta
  AND x.llegada >= @desde AND x.llegada <= @hasta
GROUP BY l.inversor_num, y.t
ORDER BY l.inversor_num, y.t',N'@equipo_num SMALLINT,@hasta DATETIME2(3),@desde DATETIME2(3),@instante_min DATETIME2(3)',@equipo_num='155',@hasta='2026-12-01T05:00:00.000',@desde='2026-11-01T05:00:00.000',@instante_min='2026-10-31T05:00:00.000'; PRINT CONCAT('## ficha-nov variante(4 juntas) ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'SET NOCOUNT ON;
SELECT q.* INTO #s FROM (
  SELECT g.evento_id, g.instante, CASE WHEN DATEADD(MINUTE, @corte, g.ultima) > SYSUTCDATETIME() THEN NULL ELSE g.ultima END AS fin,
         g.tipo, g.valor_antes, g.valor_despues, g.origen_frecuencia, g.caudal_lh, g.codigo_falla_id, g.motivo_valor_id,
         g.equipo_num, g.inversor_num, g.lecturas, g.ultima AS ultima_lectura, g.todos_cerrados
  FROM (
    SELECT k.*, ROW_NUMBER() OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso ORDER BY k.instante, k.evento_id) AS ord,
           MAX(k.instante) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS ultima,
           COUNT(*) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS lecturas,
           MIN(k.cerrado) OVER (PARTITION BY k.inversor_num, k.equipo_num, k.caso) AS todos_cerrados
    FROM (
      SELECT s.*, SUM(s.nuevo) OVER (PARTITION BY s.inversor_num, s.equipo_num ORDER BY s.instante, s.evento_id ROWS UNBOUNDED PRECEDING) AS caso
      FROM (
        SELECT v.evento_id, v.instante, v.tipo, v.valor_antes, v.valor_despues, v.origen_frecuencia, v.caudal_lh, v.codigo_falla_id,
               v.motivo_valor_id, v.equipo_num, v.inversor_num,
               CASE WHEN EXISTS (SELECT 1 FROM bandeja.CasosGestion gv WHERE gv.origen = ''EV'' AND gv.clave = CAST(v.evento_id AS BIGINT)
                                   AND gv.estado IN (''CERRADO'', ''DESCARTADO'')) THEN 1 ELSE 0 END AS cerrado,
               CASE WHEN LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id) IS NULL
                         OR DATEDIFF(SECOND, LAG(v.instante) OVER (PARTITION BY v.inversor_num, v.equipo_num ORDER BY v.instante, v.evento_id), v.instante) > @corte * 60
                    THEN 1 ELSE 0 END AS nuevo
        FROM bandeja.EventosInversor v
        WHERE v.tipo = ''SOBRECARGA'' AND v.instante >= DATEADD(DAY, -1, @desde) AND v.instante < @hasta
      ) s
    ) k
  ) g
  WHERE g.ord = 1 AND g.ultima >= @desde
) q;
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM #s e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.evento_id IS NOT NULL;
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(ISNULL(e.todos_cerrados, 0) AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username, e.lecturas, e.ultima_lectura
FROM #s e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.evento_id IS NOT NULL',N'@desde DATETIME2(3),@hasta DATETIME2(3),@corte INT',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000',@corte='60'; PRINT CONCAT('## bandeja q0 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pp.nombre AS producto, pf.codigo AS formato
             FROM produccion.Lotes pl
             LEFT JOIN produccion.Productos pp ON pp.producto_id = pl.producto_id
             LEFT JOIN produccion.Formatos pf ON pf.formato_id = pl.formato_id
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM produccion.CorridasLote tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM produccion.PreciosProducto pr
             JOIN sistema.Catalogos cq ON cq.catalogo_id = pr.calidad_catalogo_id AND cq.catalogo = ''CALIDAD_PRODUCTO'' AND cq.codigo = ''PRIMERA''
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 hoy ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
DECLARE @t DATETIME2(3);
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
SET @t=SYSUTCDATETIME(); EXEC sp_executesql N'
SET NOCOUNT ON;
SELECT e.evento_id AS k, CAST(e.instante AS DATETIME2(3)) AS t, e.equipo_num AS e, e.inversor_num AS i INTO #k
FROM bandeja.EventosInversor e LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
WHERE e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA'';
SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja INTO #f
FROM #k k CROSS APPLY red.conexion_en_instante_de_equipo(k.t, k.e) c WHERE k.e IS NOT NULL AND 1 = 1;
INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
FROM #k k
CROSS APPLY (SELECT TOP 1 li.equipo_num FROM red.LecturasInversor5Min li
             WHERE li.inversor_num = k.i AND li.instante <= k.t AND li.equipo_num IS NOT NULL ORDER BY li.instante DESC) u
CROSS APPLY red.conexion_en_instante_de_equipo(k.t, u.equipo_num) c
WHERE k.e IS NULL AND k.i IS NOT NULL AND c.inversor_num = k.i AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
IF EXISTS (SELECT 1 FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k))
BEGIN
  SELECT m.t, a.inversor_num AS i, eq.equipo_num AS e INTO #c
  FROM (SELECT DISTINCT k.t FROM #k k WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k)) m
  CROSS JOIN planta.Equipos eq
  CROSS APPLY (SELECT TOP 1 li.inversor_num FROM red.LecturasInversor5Min li
               WHERE li.equipo_num = eq.equipo_num AND li.instante <= m.t ORDER BY li.instante DESC) a
  WHERE eq.activo = 1;
  INSERT #f SELECT k.k, c.caja_num, c.caja_codigo, c.sistema_id, c.posicion_en_caja
  FROM #k k
  CROSS APPLY (SELECT TOP 1 x.* FROM #c q CROSS APPLY red.conexion_en_instante_de_equipo(k.t, q.e) x WHERE q.t = k.t AND q.i = k.i AND x.inversor_num = k.i) c
  WHERE k.e IS NULL AND k.i IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #f f WHERE f.k = k.k);
END;

SELECT pl.lote_id,pl.codigo,pl.producto_id,pl.formato_id,pl.sistema_id,CAST(pl.inicio_real AS DATETIME2(3)) inicio_real,CAST(pl.fin_real AS DATETIME2(3)) fin_real,pp.nombre AS producto,pf.codigo AS formato INTO #lt
FROM produccion.Lotes pl LEFT JOIN produccion.Productos pp ON pp.producto_id=pl.producto_id LEFT JOIN produccion.Formatos pf ON pf.formato_id=pl.formato_id WHERE pl.inicio_real IS NOT NULL;
CREATE CLUSTERED INDEX c ON #lt(sistema_id,inicio_real);
SELECT tr.lote_id,tr.inicio_real,tr.piezas_prom,tr.area_m2 INTO #tc FROM produccion.CorridasLote tr WHERE tr.inicio_real IS NOT NULL; CREATE CLUSTERED INDEX c ON #tc(lote_id,inicio_real);
SELECT pr.* INTO #pc FROM produccion.PreciosProducto pr JOIN sistema.Catalogos cq ON cq.catalogo_id=pr.calidad_catalogo_id AND cq.catalogo=''CALIDAD_PRODUCTO'' AND cq.codigo=''PRIMERA''; CREATE CLUSTERED INDEX c ON #pc(producto_id,desde);
SELECT ''EVENTO_INVERSOR'' AS origen, CONVERT(VARCHAR(36), e.evento_id) AS clave, e.instante AS instante, e.fin AS fin,
       e.tipo AS tipo_raw, CAST(NULL AS VARCHAR(12)) AS estado_raw,
       CAST(CASE WHEN g.estado IN (''CERRADO'', ''DESCARTADO'') THEN 1 ELSE 0 END AS BIT) AS resuelto,
       CAST(NULL AS VARCHAR(6)) AS prioridad, CAST(NULL AS NVARCHAR(600)) AS detalle,
       g.causa_id AS causa_id, CAST(NULL AS SMALLINT) AS causa_sugerida_id, CAST(NULL AS VARCHAR(30)) AS causa_codigo,
       CAST(NULL AS TINYINT) AS refuerzos, e.valor_antes, e.valor_despues, e.origen_frecuencia, mv.nombre AS motivo, e.caudal_lh,
       cf.sigla AS falla_sigla, cf.descripcion AS falla_descripcion,
       e.equipo_num, e.inversor_num, 
       COALESCE(eq.codigo, em.codigo) AS cero, CAST(CASE WHEN eq.codigo IS NULL AND em.codigo IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS cero_asignado,
       f.caja_num AS caja_num, f.caja_codigo AS caja,
       ln.numero AS linea, f.posicion_en_caja AS posicion_en_caja,
       rl.rol, lt.codigo AS lote_codigo, lt.producto, lt.formato, pc.cop_m2 AS precio_m2,
       tc.piezas_prom AS piezas_min, tc.area_m2,
       g.estado AS g_estado, g.nota AS g_nota, COALESCE(g.gestionado_en, CAST(NULL AS DATETIME2(3))) AS cierre_en,
       COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER)) AS cierre_usuario_id, cu.nombre AS cierre_usuario_nombre, cu.username AS cierre_username
FROM bandeja.EventosInversor e
LEFT JOIN planta.Equipos eq ON eq.equipo_num = e.equipo_num
LEFT JOIN bandeja.CasosGestion g ON g.origen = ''EV'' AND g.clave = CAST(e.evento_id AS BIGINT)
LEFT JOIN planta.Equipos em ON em.equipo_num = g.equipo_num_asignado
LEFT JOIN seguridad.Usuarios cu ON cu.usuario_id = COALESCE(g.usuario_id, CAST(NULL AS UNIQUEIDENTIFIER))
LEFT JOIN red.CodigosFallaInversor cf ON cf.codigo_falla_id = e.codigo_falla_id
LEFT JOIN sistema.Catalogos mv ON mv.catalogo_id = e.motivo_valor_id
LEFT JOIN #f f ON f.k = e.evento_id
LEFT JOIN planta.Sistemas ln ON ln.sistema_id = f.sistema_id

OUTER APPLY (SELECT TOP 1 r.rol FROM planta.AsignacionesEquipo r
             WHERE r.equipo_num = COALESCE(eq.equipo_num, g.equipo_num_asignado) AND r.rol IS NOT NULL AND r.desde <= e.instante AND (r.hasta IS NULL OR r.hasta > e.instante)
             ORDER BY r.desde DESC) rl
OUTER APPLY (SELECT TOP 1 pl.lote_id, pl.codigo, pl.producto_id, pl.formato_id, pl.producto, pl.formato
             FROM #lt pl
             WHERE pl.sistema_id = ln.sistema_id AND pl.inicio_real IS NOT NULL
               AND pl.inicio_real <= e.instante AND (pl.fin_real IS NULL OR pl.fin_real >= e.instante)
             ORDER BY pl.inicio_real DESC) lt
OUTER APPLY (SELECT TOP 1 tr.piezas_prom, tr.area_m2 FROM #tc tr
             WHERE tr.lote_id = lt.lote_id AND tr.inicio_real <= e.instante
             ORDER BY tr.inicio_real DESC) tc
OUTER APPLY (SELECT TOP 1 pr.cop_m2 FROM #pc pr
             WHERE pr.producto_id = lt.producto_id AND (pr.formato_id IS NULL OR pr.formato_id = lt.formato_id)
               AND pr.desde <= CAST(e.instante AS DATE) AND (pr.hasta IS NULL OR pr.hasta >= CAST(e.instante AS DATE))
             ORDER BY pr.desde DESC) pc
WHERE e.tipo <> ''POSTURA'' AND e.instante >= @desde AND e.instante < @hasta AND e.tipo <> ''SOBRECARGA''',N'@desde DATETIME2(3),@hasta DATETIME2(3)',@desde='2026-07-01T05:00:00.000',@hasta='2026-12-12T05:00:00.000'; PRINT CONCAT('## bandeja q1 variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()),' ms');
GO
