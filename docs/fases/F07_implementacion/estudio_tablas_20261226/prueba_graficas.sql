SET NOCOUNT ON; SET LOCK_TIMEOUT 5000;
DECLARE @t DATETIME2(3), @k INT=0, @q NVARCHAR(MAX)=N'
DECLARE @cajas TABLE (caja_num SMALLINT PRIMARY KEY); INSERT @cajas SELECT c.caja_num FROM red.Cajas c JOIN planta.Sistemas s ON s.sistema_id=c.sistema_id WHERE @l IS NULL OR s.codigo=@l;
SELECT g.t,u.v,u.x FROM (
 SELECT DATEADD(HOUR,5,CAST(CAST(DATEADD(HOUR,-5,li.instante) AS DATE) AS DATETIME2(0))) t,
  AVG(li.corr_prom_ca/100.0E0) corr, MAX(li.corr_pico_arranque_ca/100.0E0) corrp, AVG(li.frec_prom_chz/100.0E0) frec, AVG(li.frec_ref_chz/100.0E0) fref, AVG(li.pot_prom_w/1000.0E0) pot,
  AVG(li.volt_sal_prom_dv/10.0E0) volt, MIN(li.bus_dc_min_v*1.0E0) busdc, AVG(li.par_prom_dpct/10.0E0) par, MAX(li.sobrecarga_max_dpct/10.0E0) sobre, MAX(li.t_disipador_max_c*1.0E0) tdis,
  SUM(li.energia_wh/1000.0E0) kwh, SUM(li.seg_marcha/60.0E0) marcha, SUM(li.arranques*1.0E0) arr, MAX(li.temp_motor_max_dc/10.0E0) temp
 FROM red.LecturasInversor5Min li JOIN red.Inversores iv ON iv.inversor_num=li.inversor_num JOIN @cajas c ON c.caja_num=iv.caja_num
 WHERE li.instante>=@d AND li.instante<@h GROUP BY DATEADD(HOUR,5,CAST(CAST(DATEADD(HOUR,-5,li.instante) AS DATE) AS DATETIME2(0)))) g
CROSS APPLY (VALUES (''corr'',g.corr),(''pot'',g.pot)) u(v,x) ORDER BY g.t,u.v OPTION(RECOMPILE)';
WHILE @k<3 BEGIN
 SET @t=SYSUTCDATETIME(); EXEC sp_executesql @q,N'@l VARCHAR(20),@d DATETIME2(3),@h DATETIME2(3)','L2','2026-12-01T05:00:00','2026-12-13T05:00:00'; PRINT CONCAT('## L dic dia variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()));
 SET @t=SYSUTCDATETIME(); EXEC sp_executesql @q,N'@l VARCHAR(20),@d DATETIME2(3),@h DATETIME2(3)','L2','2026-11-01T05:00:00','2026-12-01T05:00:00'; PRINT CONCAT('## L nov dia variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()));
 SET @t=SYSUTCDATETIME(); EXEC sp_executesql @q,N'@l VARCHAR(20),@d DATETIME2(3),@h DATETIME2(3)',NULL,'2026-12-01T05:00:00','2026-12-13T05:00:00'; PRINT CONCAT('## P dic dia variante ',DATEDIFF(MILLISECOND,@t,SYSUTCDATETIME()));
 SET @k+=1 END
