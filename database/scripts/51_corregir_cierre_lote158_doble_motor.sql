-- 51_corregir_cierre_lote158_doble_motor.sql  (PROPUESTO, NO CORRIDO; revisa Opus antes del «sí»; correr con sqlcmd -b)
-- Paso 2 de 49/50: el cierre v1 del lote 158 guardo horas_marcha_ceros = 2842,67 (CEROS de doble motor duplicados). Se rehace como
-- CORRECCION DE VERSION (v2) con el procedimiento normal dbo.sp_vx_produccion_lote_cerrar, sin @fin_real (el lote ya esta TERMINADO).
-- Entradas: TODAS las de la v1 leidas de la tabla (m2 censados y digitados, nota) y el mismo usuario que cerro la v1 (cerrado_por;
--   director.produccion1, rol DIRECTOR_PRODUCCION; el procedimiento exige ADMINISTRADOR o DIRECTOR_PRODUCCION). Solo cambia lo derivado
--   de las horas: horas_marcha_ceros (esperado ~2369,02). kwh_ceros (2435,803) y ceros_usados no cambian; la v2 se vuelve la vigente.
-- Solo VERTEX_PRUEBA. Requiere 49 y 50 aplicados.
-- REVERSA: el modelo es por versiones, inmutable: la v1 queda intacta y NO hay forma soportada de anular o borrar la v2 (no se escribe
--   DELETE). La vigente es la version mas alta; basta documentar la v2 como la correcta. Si hubiera que volver a valores de v1, se
--   revierten 50 y 49 (50_revertir..., 49_revertir...) y se cierra de nuevo como v3 con su motivo.
:on error exit
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF (SELECT COUNT(*) FROM dbo.ProduccionLoteCierre WHERE lote_id = 158) <> 1
   OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre WHERE lote_id = 158 AND version = 1 AND horas_marcha_ceros = 2842.67)
    THROW 50001, N'El lote 158 no tiene exactamente la version 1 con horas_marcha_ceros = 2842,67: no se corrige.', 1;
GO
DECLARE @actor UNIQUEIDENTIFIER, @cp DECIMAL(12, 2), @cs DECIMAL(12, 2), @cr DECIMAL(12, 2), @ct DECIMAL(12, 2),
        @dp DECIMAL(12, 2), @ds DECIMAL(12, 2), @dr DECIMAL(12, 2), @dt DECIMAL(12, 2), @nota NVARCHAR(500);
SELECT @actor = c.cerrado_por, @cp = c.m2_censado_primera, @cs = c.m2_censado_segunda, @cr = c.m2_censado_rotura, @ct = c.m2_censado_tercera,
       @dp = c.m2_digitado_primera, @ds = c.m2_digitado_segunda, @dr = c.m2_digitado_rotura, @dt = c.m2_digitado_tercera, @nota = c.nota
FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = 158 AND c.version = 1;
IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE usuario_id = @actor AND activo = 1)
    SELECT @actor = usuario_id FROM dbo.Usuarios WHERE username = N'admin' AND activo = 1;   -- respaldo si el usuario de la v1 ya no sirve
IF @actor IS NULL THROW 50001, N'No hay un usuario activo para firmar la correccion.', 1;

EXEC dbo.sp_vx_produccion_lote_cerrar
     @actor_id = @actor, @lote_id = 158,
     @m2_censado_primera = @cp, @m2_censado_segunda = @cs, @m2_censado_rotura = @cr, @m2_censado_tercera = @ct,
     @m2_digitado_primera = @dp, @m2_digitado_segunda = @ds, @m2_digitado_rotura = @dr, @m2_digitado_tercera = @dt,
     @nota = @nota,
     @corrige_motivo = N'Horas de CEROS de doble motor sin duplicar (guiones 49 y 50)';
GO
-- Verificacion (solo lectura): v1 y v2 lado a lado; esperado v2 horas ~2369,02 y lo demas igual
SELECT c.version, c.corrige_motivo, c.m2_censado_primera, c.m2_censado_segunda, c.m2_censado_tercera, c.m2_censado_rotura,
       c.m2_digitado_primera, c.m2_digitado_segunda, c.m2_digitado_tercera, c.m2_digitado_rotura,
       c.kwh_ceros, c.horas_marcha_ceros, c.ceros_usados, c.nota, c.cerrado_por, c.cerrado_en
FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = 158 ORDER BY c.version;
SELECT CASE WHEN COUNT(*) = 2 AND MAX(CASE WHEN version = 2 THEN horas_marcha_ceros END) BETWEEN 2368.5 AND 2369.5
             AND MAX(CASE WHEN version = 2 THEN kwh_ceros END) = MAX(CASE WHEN version = 1 THEN kwh_ceros END)
             AND MAX(CASE WHEN version = 2 THEN m2_censado_primera + m2_censado_segunda + m2_censado_rotura END)
               = MAX(CASE WHEN version = 1 THEN m2_censado_primera + m2_censado_segunda + m2_censado_rotura END)
            THEN N'OK: v2 con horas corregidas; kWh y m2 iguales' ELSE N'REVISAR' END AS resultado
FROM dbo.ProduccionLoteCierre WHERE lote_id = 158;
GO
