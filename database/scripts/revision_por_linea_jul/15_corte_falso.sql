-- 15_corte_falso.sql (revision por linea, julio): LIMPIEZA de lo que creo la revision de julio al recorrer el mes completo en todas las lineas: el CORTE DE PLANTA FALSO
-- (interrupcion 61, ENERGIA_PLANTA 16/07 13:00 UTC, fin NULL), sus 96 paros enlazados, el paro 1439 (PLANTA) y las 36 interrupciones NODO SIN_DATOS (ids 51-60 L5, 62-67 L2, 68-77 L3, 78-87 L6).
-- Se corre DESPUES de aplicar los procedimientos con corte de linea. Idempotente (si la 61 ya no existe, no hace nada). Solo VERTEX_PRUEBA.
-- UNICA excepcion a «sin parches» aprobada por el usuario, limitada a lo creado por esa revision:
--   1) Paros reales con intervencion (1440 de CERO-015, 1479 de CERO-026): se desenlazan de la 61 (UPDATE directo: no existe procedimiento normal que ponga Paros.interrupcion_id en NULL) y 1440 se reclasifica con sp_vx_paro_clasificar
--      a la causa del paro 1408 (VIBRACION_OBJETO_ESFUERZO, id 4). 1479 conserva su causa.
--   2) Los otros 93 paros enlazados a la 61 (SISTEMA, EQUIPO, sin intervencion) se borran; antes se sueltan SesionesMarcha.paro_id y CambiosEstado.paro_id (FK) y sus MinadoFila pasan a ELIMINADA.
--   3) Paro 1439, interrupcion 61 y las 36 SIN_DATOS: con sp_vx_minado_accion ELIMINAR sobre su error ABIERTO (cierra todos los errores abiertos de la fila); si una SIN_DATOS no tuviera error abierto, DELETE directo con guarda.
-- Guardas: conteos previos exactos (96 = 2 + 1 + 93; 36 SIN_DATOS, todas las de la tabla, sin paros) y THROW si no coinciden. Una transaccion.
-- MODO = cuenta: si la corre sola, deshace todo; dentro de corre.sh cuenta (transaccion externa) no cierra nada y el ROLLBACK final lo hace corre.sh.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @modo VARCHAR(10) = '$(MODO)';
IF NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = 61) BEGIN PRINT '# 15: la interrupcion 61 ya no existe: nada que hacer'; RETURN; END
IF dbo.fn_vx_modo_demo() <> 1 THROW 50001, N'Modo demo apagado: los disparadores de no borrar protegen Paros e InterrupcionesEnergiaRed.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = 61 AND alcance = 'PLANTA' AND clase = 'ENERGIA_PLANTA' AND origen = 'MINADO' AND fin IS NULL) THROW 50006, N'La 61 no es el corte de planta falso esperado (PLANTA, ENERGIA_PLANTA, MINADO, abierta).', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @c4 SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'VIBRACION_OBJETO_ESFUERZO');
IF @a IS NULL OR @c4 IS NULL OR @c4 <> ISNULL((SELECT causa_id FROM dbo.Paros WHERE paro_id = 1408), -1) THROW 50404, N'La causa de falla de referencia (la del paro 1408) no coincide.', 1;
-- Conteo previo
CREATE TABLE #sd (interrupcion_id BIGINT NOT NULL PRIMARY KEY);
INSERT #sd SELECT interrupcion_id FROM dbo.InterrupcionesEnergiaRed
WHERE clase = 'SIN_DATOS' AND alcance = 'NODO' AND origen = 'MINADO' AND fin IS NULL AND interrupcion_id BETWEEN 51 AND 87 AND interrupcion_id <> 61;
DECLARE @tot INT = (SELECT COUNT(*) FROM dbo.Paros WHERE interrupcion_id = 61),
        @reales INT = (SELECT COUNT(*) FROM dbo.Paros WHERE interrupcion_id = 61 AND paro_id IN (1440, 1479) AND alcance = 'EQUIPO' AND estado = 'CONFIRMADO' AND intervencion_id IS NOT NULL),
        @p39 INT = (SELECT COUNT(*) FROM dbo.Paros WHERE interrupcion_id = 61 AND paro_id = 1439 AND alcance = 'PLANTA' AND estado = 'PROPUESTO' AND intervencion_id IS NULL AND sesion_id IS NULL),
        @falsos INT = (SELECT COUNT(*) FROM dbo.Paros WHERE interrupcion_id = 61 AND paro_id NOT IN (1439, 1440, 1479) AND origen = 'SISTEMA' AND alcance = 'EQUIPO' AND intervencion_id IS NULL),
        @sd INT = (SELECT COUNT(*) FROM #sd),
        @sd_tabla INT = (SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'SIN_DATOS'),
        @sd_paros INT = (SELECT COUNT(*) FROM dbo.Paros WHERE interrupcion_id IN (SELECT interrupcion_id FROM #sd));
PRINT '# 15 conteo previo: enlazados a la 61 = ' + CAST(@tot AS VARCHAR(6)) + ', reales (1440, 1479) = ' + CAST(@reales AS VARCHAR(6)) + ', paro de planta 1439 = ' + CAST(@p39 AS VARCHAR(6)) + ', falsos a borrar = ' + CAST(@falsos AS VARCHAR(6))
    + ', SIN_DATOS a borrar = ' + CAST(@sd AS VARCHAR(6)) + ' (en la tabla ' + CAST(@sd_tabla AS VARCHAR(6)) + '), paros de ellas = ' + CAST(@sd_paros AS VARCHAR(6));
IF @tot <> 96 OR @reales <> 2 OR @p39 <> 1 OR @falsos <> 93 OR @sd <> 36 OR @sd_tabla <> 36 OR @sd_paros <> 0 THROW 50006, N'El conteo previo no coincide con lo esperado (96 = 2 + 1 + 93; 36 SIN_DATOS sin paros). No se toca nada.', 1;
CREATE TABLE #del (paro_id BIGINT NOT NULL PRIMARY KEY);
INSERT #del SELECT paro_id FROM dbo.Paros WHERE interrupcion_id = 61 AND paro_id NOT IN (1439, 1440, 1479);
DECLARE @ok BIT, @m NVARCHAR(400), @e BIGINT, @i BIGINT, @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
BEGIN TRAN;
-- 1) reales
UPDATE dbo.Paros SET interrupcion_id = NULL WHERE paro_id IN (1440, 1479) AND interrupcion_id = 61;
IF @@ROWCOUNT <> 2 THROW 50006, N'No se desenlazaron 1440 y 1479.', 1;
EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = 1440, @accion = 'CONFIRMAR', @causa_id = @c4, @nota = N'Falla de CERO-015 (oC): reclasificado, no fue corte de energia (revision por linea jul).';
IF (SELECT causa_id FROM dbo.Paros WHERE paro_id = 1440) <> @c4 THROW 50006, N'1440 no quedo con la causa de falla.', 1;
-- 2) falsos: soltar dependientes y borrar
UPDATE dbo.SesionesMarcha SET paro_id = NULL WHERE paro_id IN (SELECT paro_id FROM #del) OR paro_id = 1439;
UPDATE dbo.CambiosEstado SET paro_id = NULL WHERE paro_id IN (SELECT paro_id FROM #del) OR paro_id = 1439;
DELETE dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #del);
IF @@ROWCOUNT <> 93 THROW 50006, N'No se borraron los 93 paros falsos.', 1;
UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'Paros' AND TRY_CAST(Clave AS BIGINT) IN (SELECT paro_id FROM #del) AND Estado <> 'ELIMINADA';
-- 3) 1439 y 61 por el camino normal (su error ABIERTO)
SET @e = (SELECT MIN(e.ErrorId) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE f.Tabla = N'Paros' AND f.Clave = N'1439' AND e.Estado = 'ABIERTO');
IF @e IS NULL THROW 50404, N'El paro 1439 no tiene un error ABIERTO en MinadoError.', 1;
EXEC dbo.sp_vx_minado_accion @ErrorId = @e, @Accion = 'ELIMINAR', @Usuario = N'revision por linea jul', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @m OUTPUT;
IF @ok <> 1 THROW 50006, N'ELIMINAR del paro 1439 fallo (ver mensaje en la salida).', 1;
SET @e = (SELECT MIN(e.ErrorId) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = N'61' AND e.Estado = 'ABIERTO');
IF @e IS NULL THROW 50404, N'La interrupcion 61 no tiene un error ABIERTO en MinadoError.', 1;
EXEC dbo.sp_vx_minado_accion @ErrorId = @e, @Accion = 'ELIMINAR', @Usuario = N'revision por linea jul', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @m OUTPUT;
IF @ok <> 1 THROW 50006, N'ELIMINAR de la interrupcion 61 fallo (dependientes o modo demo).', 1;
IF EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = 61) OR EXISTS (SELECT 1 FROM dbo.Paros WHERE interrupcion_id = 61 OR paro_id = 1439) THROW 50006, N'Quedaron restos de la 61 o del paro 1439.', 1;
-- 4) las 36 SIN_DATOS
DECLARE cs CURSOR LOCAL FAST_FORWARD FOR SELECT interrupcion_id FROM #sd ORDER BY interrupcion_id;
OPEN cs; FETCH cs INTO @i;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @e = (SELECT MIN(e.ErrorId) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE f.Tabla = N'InterrupcionesEnergiaRed' AND f.Clave = CAST(@i AS NVARCHAR(100)) AND e.Estado = 'ABIERTO');
    IF @e IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_minado_accion @ErrorId = @e, @Accion = 'ELIMINAR', @Usuario = N'revision por linea jul', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @m OUTPUT;
        IF @ok <> 1 THROW 50006, N'ELIMINAR de una SIN_DATOS fallo.', 1;
    END
    ELSE
    BEGIN
        DELETE dbo.InterrupcionesEnergiaRed WHERE interrupcion_id = @i AND clase = 'SIN_DATOS' AND alcance = 'NODO' AND fin IS NULL;
        IF @@ROWCOUNT <> 1 THROW 50006, N'No se borro una SIN_DATOS sin error abierto.', 1;
        UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'InterrupcionesEnergiaRed' AND Clave = CAST(@i AS NVARCHAR(100)) AND Estado <> 'ELIMINADA';
    END
    FETCH cs INTO @i;
END
CLOSE cs; DEALLOCATE cs;
IF EXISTS (SELECT 1 FROM dbo.InterrupcionesEnergiaRed WHERE interrupcion_id IN (SELECT interrupcion_id FROM #sd)) THROW 50006, N'Quedaron SIN_DATOS sin borrar.', 1;
IF EXISTS (SELECT 1 FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId WHERE e.Estado = 'ABIERTO' AND f.Tabla = N'InterrupcionesEnergiaRed' AND TRY_CAST(f.Clave AS BIGINT) IN (SELECT interrupcion_id FROM #sd)) THROW 50006, N'Quedaron errores abiertos de las SIN_DATOS borradas.', 1;
PRINT '# 15 hecho: 1440 y 1479 desenlazados (1440 con causa ' + CAST(@c4 AS VARCHAR(4)) + '), 93 paros falsos, paro 1439, interrupcion 61 y 36 SIN_DATOS eliminados';
IF @propia = 1 AND @modo = 'cuenta' BEGIN ROLLBACK; PRINT '# modo cuenta (15 sola): todo deshecho'; END ELSE COMMIT;
