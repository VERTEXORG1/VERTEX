SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_cierre_mes_archivar_v2.sql  (F07, esquema v2; requiere V059 y, para el sello, V058)
-- Version _v2 de sp_vx_cierre_mes_archivar: pasa un mes de COMPILADO a ARCHIVADO (archivos con copias verificadas y restauracion en cero). Solo ADMINISTRADOR (50403). 50409 si falla alguna condicion.
-- CAMBIOS: @planta_num (NULL = unica planta) nuevo; el estado vive en la fila COMPILACION de v2.ArchivosDetalle; filas de detalle = dbo.fn_vx_detalle_filas_mes_v2 (sin extra ni mediciones); las copias son columnas
--   de cada archivo DATOS_5MIN. SELLO: dentro del cierre, igual que el viejo, se sella v2.ProduccionLoteEquipo del mes con dbo.fn_vx_lote_equipo_mes_v2 (V058); el corte ProduccionLoteMes ya es vista.
-- Audita CIERRE_MES_ARCHIVAR. Devuelve 1 fila: mes, estado, archivado_en, archivos, filas. Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_cierre_mes_archivar_v2
    @actor_id         UNIQUEIDENTIFIER,
    @mes              DATE,
    @restauracion_ok  BIT,
    @nota             NVARCHAR(300) = NULL,
    @ip_origen        VARCHAR(45) = NULL,
    @planta_num       TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONVERT(CHAR(7), @mes, 126);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CIERRE_MES_ARCHIVAR', 'ArchivosDetalle', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @planta_num IS NULL SELECT @planta_num = MIN(planta_num) FROM v2.Plantas;
    DECLARE @estado VARCHAR(10) = (SELECT estado FROM v2.ArchivosDetalle WHERE planta_num = @planta_num AND mes = @mes AND tipo = 'COMPILACION');
    IF @estado IS NULL THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado <> 'COMPILADO' THROW 50409, N'El mes ya esta archivado o purgado.', 1;
    IF ISNULL(@restauracion_ok, 0) <> 1 THROW 50400, N'La prueba de restauracion debe dar diferencia 0 antes de archivar el mes.', 1;
    DECLARE @archivos INT, @filas_arch BIGINT, @filas_base BIGINT;
    SELECT @archivos = COUNT(*), @filas_arch = ISNULL(SUM(filas), 0) FROM v2.ArchivosDetalle WHERE planta_num = @planta_num AND mes = @mes AND tipo = 'DATOS_5MIN';
    IF @archivos = 0 THROW 50409, N'El mes no tiene archivos DATOS_5MIN registrados.', 1;
    SELECT @filas_base = total FROM dbo.fn_vx_detalle_filas_mes_v2(@mes);
    IF @filas_arch <> @filas_base
        THROW 50409, N'Las filas de los archivos no coinciden con el detalle que hay en la base: exporta el mes de nuevo.', 1;
    DECLARE @req TABLE (destino VARCHAR(8) PRIMARY KEY);
    INSERT INTO @req SELECT DISTINCT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro_v2('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',') WHERE LTRIM(RTRIM(value)) <> '';
    DECLARE @faltan NVARCHAR(400) = (
        SELECT STRING_AGG(CONCAT(a.archivo_id, N':', d.destino), N', ')
        FROM v2.ArchivosDetalle a CROSS JOIN @req d
        WHERE a.planta_num = @planta_num AND a.mes = @mes AND a.tipo = 'DATOS_5MIN'
          AND NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle x
                          CROSS APPLY (VALUES ('USB', x.copia_usb_huella_ok), ('CORREO_1', x.copia_correo1_huella_ok), ('CORREO_2', x.copia_correo2_huella_ok), ('DRIVE', x.copia_drive_huella_ok)) k (dest, ok)
                          WHERE x.archivo_id = a.archivo_id AND k.dest = d.destino AND k.ok = 1));
    IF @faltan IS NOT NULL
        THROW 50409, N'Faltan copias con la huella verificada (archivo:destino) y el cierre no avanza hasta tenerlas.', 1;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    BEGIN TRANSACTION;
    -- Sello lote x mes x equipo del mes que se archiva (origen CIERRE_MES; antes de que la purga saque las lecturas de 5 min). Solo filas con lecturas y que no existan (inalterable).
    -- En modo demo (fn_vx_modo_demo_v2() = 1) no se sella mientras se mina. ProduccionLoteMes ya es vista: no hay corte que rehacer.
    DECLARE @mes_sig DATE = DATEADD(MONTH, 1, @mes);
    INSERT INTO v2.ProduccionLoteEquipo (lote_id, mes, equipo_num, sistema_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
    SELECT lt.lote_id, x.mes, x.equipo_num, x.sistema_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas, 'CIERRE_MES', @ahora,
           HASHBYTES('SHA2_256', CONCAT_WS('|', lt.lote_id, CONVERT(CHAR(10), x.mes, 23), x.equipo_num, x.kwh, x.seg_marcha, x.arranques, x.ventanas, CONVERT(VARCHAR(23), @ahora, 126)))
    FROM (SELECT DISTINCT t.lote_id FROM v2.CorridasLote t
          WHERE t.inicio_real IS NOT NULL AND t.inicio_real < DATEADD(HOUR, 5, CAST(@mes_sig AS DATETIME2(3)))
            AND COALESCE(t.fin_real, @ahora) > DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(3)))) lt
    CROSS APPLY dbo.fn_vx_lote_equipo_mes_v2(lt.lote_id, @mes, @mes, @ahora) x
    WHERE x.ventanas > 0 AND dbo.fn_vx_modo_demo_v2() = 0
      AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteEquipo pe WHERE pe.lote_id = lt.lote_id AND pe.mes = x.mes AND pe.equipo_num = x.equipo_num);
    UPDATE v2.ArchivosDetalle SET estado = 'ARCHIVADO', archivado_en = @ahora WHERE planta_num = @planta_num AND mes = @mes AND tipo = 'COMPILACION' AND estado = 'COMPILADO';
    IF @@ROWCOUNT = 0 THROW 50409, N'El mes cambio de estado mientras se archivaba.', 1;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT 'ARCHIVADO' AS estado, @archivos AS archivos, @filas_arch AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Mes ', @id_texto, N' archivado: ', @archivos, N' archivos con copias verificadas y restauracion en cero. ', ISNULL(@nota, N'')), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CIERRE_MES_ARCHIVAR', 'ArchivosDetalle', @id_texto, N'{"estado":"COMPILADO"}', @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @mes AS mes, CAST('ARCHIVADO' AS VARCHAR(10)) AS estado, @ahora AS archivado_en, @archivos AS archivos, @filas_arch AS filas;
END
GO
