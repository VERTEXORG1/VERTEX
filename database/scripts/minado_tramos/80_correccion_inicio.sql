-- 80_correccion_inicio.sql (minado de tramos, 11/12/2026): correccion directa de dato sembrado (norma demo).
-- MT-022 (sobrecarga 19:25-19:40) y MT-029 (temperatura 19:30-19:45) tenian un evento leve en la 1.a hora del ciclo (01/07 19:05 UTC):
-- con pocas ventanas la regla del 30 % disparaba evento_desde. Se normalizan esas 4 lecturas de cada uno copiando las variables
-- del episodio desde la lectura previa normal; energia_wh y contadores NO se tocan (continuidad de kwh_contador y MED-L2).
-- Se borran sus EventosInversor de esa ventana y se recalculan sus estados con el procedimiento normal. Ningun sp_vx_* cambia.
-- Uso: sqlcmd ... -i 80_correccion_inicio.sql -v CONFIRMAR=0 (simula, ROLLBACK) | -v CONFIRMAR=1 (aplica si ambos quedan sin evento_desde)
-- (CONFIRMAR va siempre por -v: un :setvar en el archivo pisaria el -v)
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @t22 SMALLINT, @t29 SMALLINT, @e22 UNIQUEIDENTIFIER, @e29 UNIQUEIDENTIFIER;
SELECT @t22 = t.toma_num, @e22 = e.equipo_id FROM dbo.Equipos e JOIN dbo.TomaInversorHistorial th ON th.equipo_id = e.equipo_id AND th.hasta IS NULL JOIN dbo.Tomas t ON t.toma_id = th.toma_id WHERE e.codigo = 'MT-022';
SELECT @t29 = t.toma_num, @e29 = e.equipo_id FROM dbo.Equipos e JOIN dbo.TomaInversorHistorial th ON th.equipo_id = e.equipo_id AND th.hasta IS NULL JOIN dbo.Tomas t ON t.toma_id = th.toma_id WHERE e.codigo = 'MT-029';
IF @t22 IS NULL OR @t29 IS NULL THROW 50001, N'No se hallaron las tomas de MT-022/MT-029.', 1;

BEGIN TRAN;
-- MT-022: corriente/potencia/par/sobrecarga de 19:25..19:40 = las de 19:20
UPDATE l SET corr_prom_ca = r.corr_prom_ca, corr_min_ca = r.corr_min_ca, corr_max_ca = r.corr_max_ca, corr_desv_ca = r.corr_desv_ca,
             pot_prom_w = r.pot_prom_w, pot_max_w = r.pot_max_w, par_prom_dpct = r.par_prom_dpct, sobrecarga_max_dpct = r.sobrecarga_max_dpct
FROM dbo.LecturasInversor5min l
CROSS JOIN (SELECT * FROM dbo.LecturasInversor5min WHERE toma_num = @t22 AND instante = '2026-07-01 19:20') r
WHERE l.toma_num = @t22 AND l.instante BETWEEN '2026-07-01 19:25' AND '2026-07-01 19:40';
PRINT '# MT-022 lecturas normalizadas: ' + CAST(@@ROWCOUNT AS VARCHAR(5)) + ' (esperadas 4)';
-- MT-029: temperatura de 19:30..19:45 = la de 19:25
UPDATE l SET temp_motor_prom_dc = r.temp_motor_prom_dc, temp_motor_max_dc = r.temp_motor_max_dc
FROM dbo.LecturasInversor5min l
CROSS JOIN (SELECT * FROM dbo.LecturasInversor5min WHERE toma_num = @t29 AND instante = '2026-07-01 19:25') r
WHERE l.toma_num = @t29 AND l.instante BETWEEN '2026-07-01 19:30' AND '2026-07-01 19:45';
PRINT '# MT-029 lecturas normalizadas: ' + CAST(@@ROWCOUNT AS VARCHAR(5)) + ' (esperadas 4)';
DELETE FROM dbo.EventosInversor WHERE (toma_num = @t22 AND instante BETWEEN '2026-07-01 19:20' AND '2026-07-01 19:45')
                                   OR (toma_num = @t29 AND instante BETWEEN '2026-07-01 19:25' AND '2026-07-01 19:50');
PRINT '# EventosInversor borrados: ' + CAST(@@ROWCOUNT AS VARCHAR(5));

EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e22, @desde_cambio = '2026-07-01 19:00';
EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e29, @desde_cambio = '2026-07-01 19:00';

DECLARE @mal INT;
SELECT @mal = COUNT(*) FROM dbo.EstadoCiclos x WHERE x.equipo_id IN (@e22, @e29) AND x.evento_desde IS NOT NULL;
SELECT e.codigo, x.ciclo, x.inicio, x.ultimo_registro, x.evento_desde, x.primera_marca
FROM dbo.EstadoCiclos x JOIN dbo.Equipos e ON e.equipo_id = x.equipo_id WHERE x.equipo_id IN (@e22, @e29) ORDER BY e.codigo, x.ciclo;

IF $(CONFIRMAR) = 1 AND @mal = 0 BEGIN COMMIT; PRINT '# APLICADO: MT-022 y MT-029 sin evento_desde'; END
ELSE BEGIN ROLLBACK; PRINT '# ROLLBACK (CONFIRMAR=$(CONFIRMAR), ciclos con evento_desde=' + CAST(@mal AS VARCHAR(5)) + ')'; END
