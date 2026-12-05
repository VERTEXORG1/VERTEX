SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cierre_mes_archivar.sql  (F07 / S2 etapa 3, V027)
-- Pasa un mes de COMPILADO a ARCHIVADO: el detalle ya esta en archivos con copias verificadas y la restauracion dio diferencia 0.
-- Solo ADMINISTRADOR (50403). Condiciones (50409 si alguna falla; el mensaje dice cual):
--   * el mes esta COMPILADO (50404 si no existe);
--   * @restauracion_ok = 1 (el guion de restauracion y sp_vx_restauracion_comparar dieron diferencia 0; 50400 si no);
--   * hay al menos un archivo DATOS_5MIN del mes y la suma de sus filas coincide con las filas de detalle que hay en la base;
--   * cada archivo DATOS_5MIN tiene, en cada destino de CIERRE_DESTINOS_REQUERIDOS, una copia con huella_ok = 1.
-- Audita CIERRE_MES_ARCHIVAR. Devuelve 1 fila: mes, estado, archivado_en, archivos, filas.
-- Re-ejecutable. Requiere V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cierre_mes_archivar
    @actor_id         UNIQUEIDENTIFIER,
    @mes              DATE,
    @restauracion_ok  BIT,
    @nota             NVARCHAR(300) = NULL,
    @ip_origen        VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONVERT(CHAR(7), @mes, 126);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CIERRE_MES_ARCHIVAR', 'CompilacionesMensuales', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    DECLARE @estado VARCHAR(10) = (SELECT estado FROM dbo.CompilacionesMensuales WHERE mes = @mes);
    IF @estado IS NULL THROW 50404, N'El mes no esta compilado.', 1;
    IF @estado <> 'COMPILADO' THROW 50409, N'El mes ya esta archivado o purgado.', 1;
    IF ISNULL(@restauracion_ok, 0) <> 1
        THROW 50400, N'La prueba de restauracion debe dar diferencia 0 antes de archivar el mes.', 1;

    DECLARE @archivos INT, @filas_arch BIGINT, @filas_base BIGINT;
    SELECT @archivos = COUNT(*), @filas_arch = ISNULL(SUM(filas), 0) FROM dbo.ArchivosMensuales WHERE mes = @mes AND tipo = 'DATOS_5MIN';
    IF @archivos = 0 THROW 50409, N'El mes no tiene archivos DATOS_5MIN registrados.', 1;
    SELECT @filas_base = total FROM dbo.fn_vx_detalle_filas_mes(@mes);
    IF @filas_arch <> @filas_base
        THROW 50409, N'Las filas de los archivos no coinciden con el detalle que hay en la base: exporta el mes de nuevo.', 1;

    DECLARE @faltan NVARCHAR(400) = (
        SELECT STRING_AGG(CONCAT(a.archivo_id, N':', d.destino), N', ')
        FROM dbo.ArchivosMensuales a
        CROSS JOIN (SELECT DISTINCT LTRIM(RTRIM(value)) AS destino FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',')
                    WHERE LTRIM(RTRIM(value)) <> '') d
        WHERE a.mes = @mes AND a.tipo = 'DATOS_5MIN'
          AND NOT EXISTS (SELECT 1 FROM dbo.CopiasArchivoMensual k WHERE k.archivo_id = a.archivo_id AND k.destino = d.destino AND k.huella_ok = 1));
    IF @faltan IS NOT NULL
        THROW 50409, N'Faltan copias con la huella verificada (archivo:destino) y el cierre no avanza hasta tenerlas.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    BEGIN TRANSACTION;
    UPDATE dbo.CompilacionesMensuales SET estado = 'ARCHIVADO', archivado_en = @ahora WHERE mes = @mes AND estado = 'COMPILADO';
    IF @@ROWCOUNT = 0 THROW 50409, N'El mes cambio de estado mientras se archivaba.', 1;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT 'ARCHIVADO' AS estado, @archivos AS archivos, @filas_arch AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Mes ', @id_texto, N' archivado: ', @archivos, N' archivos con copias verificadas y restauracion en cero. ', ISNULL(@nota, N'')), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CIERRE_MES_ARCHIVAR', 'CompilacionesMensuales', @id_texto, N'{"estado":"COMPILADO"}', @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @mes AS mes, CAST('ARCHIVADO' AS VARCHAR(10)) AS estado, @ahora AS archivado_en, @archivos AS archivos, @filas_arch AS filas;
END
GO
