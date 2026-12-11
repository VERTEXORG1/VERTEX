SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DROP TABLE IF EXISTS #pa, #pk;   -- cuenta corre julio y agosto en la misma sesion
DECLARE @seed INT = 20260701, @mes DATETIME2(0) = DATEADD(HOUR, 5, CAST('$(MES)' AS DATETIME2(0))), @mfin DATETIME2(0);
SET @mfin = DATEADD(MONTH, 1, @mes);
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @c_corte SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CORTE_ENERGIA'),
        @c_sincon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_CONEXION'),
        @c_wifi SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_SENAL_WIFI'),
        @c_bajon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'BAJON_TENSION'),
        @c_sedim SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SEDIMENTACION'),
        @c_mec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_MECANICA'),
        @c_elec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA'),
        @c_defecto SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO');
IF @a IS NULL OR @c_corte IS NULL OR @c_sincon IS NULL OR @c_wifi IS NULL OR @c_bajon IS NULL OR @c_sedim IS NULL OR @c_mec IS NULL OR @c_elec IS NULL OR @c_defecto IS NULL
    THROW 50001, N'Falta el admin o una causa del catalogo.', 1;
DECLARE @id BIGINT, @n INT, @k INT, @cz SMALLINT, @cs VARCHAR(16), @ins DATETIME2(3), @des CHAR(1), @nota NVARCHAR(500);
-- B) Interrupciones de agosto (la ultima ENERGIA_CAJA y las SIN_DATOS quedan pendientes)
DECLARE @ult_caja BIGINT = (SELECT TOP (1) interrupcion_id FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_CAJA' AND inicio >= @mes AND inicio < @mfin ORDER BY inicio DESC);
DECLARE ci CURSOR LOCAL FAST_FORWARD FOR
    SELECT interrupcion_id,
           CASE clase WHEN 'ENERGIA_PLANTA' THEN @c_corte WHEN 'ENERGIA_CAJA' THEN @c_corte WHEN 'FALLA_NODO' THEN @c_sincon WHEN 'RED_LOCAL' THEN @c_wifi END,
           CASE WHEN clase = 'ENERGIA_PLANTA' THEN 'RED_EXTERNA' WHEN clase = 'ENERGIA_CAJA' AND causa_reinicio = 9 THEN 'INTERNA'
                WHEN clase = 'ENERGIA_CAJA' THEN 'GUARDAMOTOR_CAJA' WHEN clase = 'FALLA_NODO' THEN 'INTERNA' WHEN clase = 'RED_LOCAL' THEN 'WIFI_PLANTA' END
    FROM dbo.InterrupcionesEnergiaRed
    WHERE resuelto_en IS NULL AND inicio >= @mes AND inicio < @mfin AND clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA', 'FALLA_NODO', 'RED_LOCAL') AND interrupcion_id <> ISNULL(@ult_caja, -1)
    ORDER BY inicio;
OPEN ci; FETCH ci INTO @id, @cz, @cs; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'INTERRUPCION', @id = @id, @causa_id = @cz, @usuario_id = @a, @causa = @cs,
         @nota = N'Generador jul-ago: causa anotada en la Bandeja (supuesto de demo).';
    SET @n += 1; FETCH ci INTO @id, @cz, @cs;
END
CLOSE ci; DEALLOCATE ci;
PRINT 'interrupciones resueltas ahora=' + CAST(@n AS VARCHAR(5));
-- C) Bajones de agosto (todos menos el ultimo)
DECLARE @ult_baj BIGINT = (SELECT TOP (1) evento_id FROM dbo.EventosTension WHERE inicio >= @mes AND inicio < @mfin ORDER BY inicio DESC);
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR SELECT evento_id FROM dbo.EventosTension WHERE resuelto_en IS NULL AND inicio >= @mes AND inicio < @mfin AND evento_id <> ISNULL(@ult_baj, -1) ORDER BY inicio;
OPEN cb; FETCH cb INTO @id; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'TENSION', @id = @id, @causa_id = @c_bajon, @usuario_id = @a,
         @nota = N'Generador jul-ago: bajon de la red de la planta (supuesto de demo).';
    SET @n += 1; FETCH cb INTO @id;
END
CLOSE cb; DEALLOCATE cb;
PRINT 'bajones resueltos ahora=' + CAST(@n AS VARCHAR(5));
-- D) Paros de agosto
DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
SELECT p.paro_id, p.estado, p.causa_sugerida_id, p.inicio, p.fin,
       CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND (c.paro_id = p.paro_id OR c.cambio_id = p.cambio_id)) THEN 'SED'
            WHEN p.causa_sugerida_id = @c_elec THEN 'ELE' ELSE 'OTR' END AS grupo,
       CAST(HASHBYTES('SHA2_256', CONCAT(@seed, '|', CONVERT(VARCHAR(19), p.inicio, 126), '|', COALESCE(CAST(p.toma_id AS VARCHAR(36)), CAST(p.caja_id AS VARCHAR(36)), ''), '|', p.alcance)) AS INT) & 0x7FFFFFFF AS hh
INTO #pa FROM dbo.Paros p WHERE p.inicio >= @mes AND inicio < @mfin;
SELECT paro_id, estado, causa_sugerida_id, inicio, fin, grupo, hh, ROW_NUMBER() OVER (PARTITION BY grupo ORDER BY inicio, hh) AS k INTO #pk FROM #pa;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT paro_id, grupo, k, causa_sugerida_id, hh, DATEADD(HOUR, 2 + hh % 20, COALESCE(fin, inicio)) FROM #pk WHERE estado = 'PROPUESTO' ORDER BY inicio, paro_id;
DECLARE @g CHAR(3), @sug SMALLINT, @hh INT, @acc VARCHAR(10);
OPEN cp; FETCH cp INTO @id, @g, @k, @sug, @hh, @ins; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @acc = NULL, @cz = NULL, @des = NULL, @nota = NULL;
    IF @g = 'SED'
        SELECT @acc = CASE WHEN @k <= 3 THEN 'CONFIRMAR' END, @cz = CASE WHEN @k <= 2 THEN @c_sedim WHEN @k = 3 THEN @c_mec END,
               @nota = CASE WHEN @k <= 2 THEN N'Se encontro sedimento en el tanque al revisar (supuesto de demo).' ELSE N'Rodamiento de la bomba duro; no era sedimento (supuesto de demo).' END;
    ELSE IF @g = 'ELE'
        SELECT @acc = 'CONFIRMAR', @cz = CASE WHEN @k <= 3 THEN @c_defecto ELSE @c_elec END, @des = CASE @k WHEN 1 THEN 'A' WHEN 2 THEN 'B' WHEN 3 THEN 'C' END,
               @nota = CASE WHEN @k <= 3 THEN N'Sospecha de defecto tras la falla del inversor (supuesto de demo).' END;
    ELSE IF @sug IS NOT NULL AND @hh % 100 < 60
        SELECT @acc = 'CONFIRMAR', @cz = @sug;
    ELSE IF @hh % 100 >= 97
        SELECT @acc = 'DESCARTAR', @nota = N'Generador jul-ago: paro de prueba del operario, no corresponde a la produccion.';
    IF @acc IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @id, @accion = @acc, @causa_id = @cz, @nota = @nota, @desenlace_defecto = @des, @instante = @ins;
        SET @n += 1;
    END
    FETCH cp INTO @id, @g, @k, @sug, @hh, @ins;
END
CLOSE cp; DEALLOCATE cp;
PRINT 'paros clasificados ahora=' + CAST(@n AS VARCHAR(6));
