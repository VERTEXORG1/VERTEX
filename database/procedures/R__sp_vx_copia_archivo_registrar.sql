SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_copia_archivo_registrar.sql  (F07 / S2 etapa 3, V027)
-- Registra (o actualiza) la copia de un archivo mensual en un destino y su verificacion de huella. Solo ADMINISTRADOR (50403).
--   @archivo_id, @destino ('DRIVE' | 'CORREO_1' | 'CORREO_2' | 'USB': solo el tipo, nunca la direccion ni la cuenta),
--   @copiado_en (NULL = ahora UTC), @huella_ok (1 = la huella del archivo copiado coincide; 0 = no coincide; NULL = aun sin verificar),
--   @verificado_en (NULL = ahora si @huella_ok no es NULL), @referencia (p. ej. id del archivo en Drive; sin direcciones), @nota,
--   @simulada: 1 = copia simulada (solo en VERTEX_PRUEBA, 50400 en otra base): referencia y nota llevan la marca 'SIMULADA'.
-- Hay una sola fila por (archivo, destino): registrar otra vez la actualiza (la verificacion posterior a la copia).
-- El cierre no avanza hasta que todas las copias requeridas esten verificadas: sp_vx_cierre_mes_archivar lo exige.
-- Audita COPIA_ARCHIVO_REGISTRAR. Devuelve 1 fila: archivo_id, destino, copiado_en, verificado_en, huella_ok,
--   copias_verificadas y copias_requeridas del archivo.
-- Re-ejecutable. Requiere V027.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_copia_archivo_registrar
    @actor_id      UNIQUEIDENTIFIER,
    @archivo_id    INT,
    @destino       VARCHAR(8),
    @copiado_en    DATETIME2(3) = NULL,
    @huella_ok     BIT = NULL,
    @verificado_en DATETIME2(3) = NULL,
    @referencia    NVARCHAR(200) = NULL,
    @nota          NVARCHAR(300) = NULL,
    @simulada      BIT = 0,
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(@archivo_id, N' ', @destino);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'COPIA_ARCHIVO_REGISTRAR', 'CopiasArchivoMensual', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @destino IS NULL OR @destino NOT IN ('DRIVE', 'CORREO_1', 'CORREO_2', 'USB')
        THROW 50400, N'El destino debe ser DRIVE, CORREO_1, CORREO_2 o USB.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.ArchivosMensuales WHERE archivo_id = @archivo_id)
        THROW 50404, N'El archivo mensual no existe.', 1;
    IF ISNULL(@simulada, 0) = 1 AND DB_NAME() <> 'VERTEX_PRUEBA'
        THROW 50400, N'Las copias simuladas solo se permiten en VERTEX_PRUEBA.', 1;
    SET @copiado_en = ISNULL(@copiado_en, SYSUTCDATETIME());
    IF @huella_ok IS NOT NULL SET @verificado_en = ISNULL(@verificado_en, SYSUTCDATETIME());
    ELSE SET @verificado_en = NULL;
    IF @referencia LIKE N'%@%' OR @nota LIKE N'%@%'
        THROW 50400, N'No se guardan direcciones de correo ni cuentas: solo el tipo de destino.', 1;
    IF @simulada = 1
    BEGIN
        SET @referencia = N'SIMULADA';
        SET @nota = LEFT(CONCAT(N'SIMULADA. ', ISNULL(@nota, N'')), 300);
    END

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = (SELECT k.copiado_en, k.verificado_en, k.huella_ok FROM dbo.CopiasArchivoMensual k WITH (UPDLOCK, HOLDLOCK)
                                    WHERE k.archivo_id = @archivo_id AND k.destino = @destino FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    IF @antes IS NULL
        INSERT INTO dbo.CopiasArchivoMensual (archivo_id, destino, copiado_en, verificado_en, huella_ok, referencia, registrado_por, nota)
        VALUES (@archivo_id, @destino, @copiado_en, @verificado_en, @huella_ok, @referencia, @actor_id, @nota);
    ELSE
        UPDATE dbo.CopiasArchivoMensual
        SET copiado_en = @copiado_en, verificado_en = @verificado_en, huella_ok = @huella_ok,
            referencia = ISNULL(@referencia, referencia), nota = ISNULL(@nota, nota), registrado_por = @actor_id
        WHERE archivo_id = @archivo_id AND destino = @destino;

    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @copiado_en AS copiado_en, @verificado_en AS verificado_en, @huella_ok AS huella_ok FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Copia ', @destino, N' del archivo ', @archivo_id, CASE WHEN @simulada = 1 THEN N' (simulada)' ELSE N'' END,
                                                CASE WHEN @huella_ok = 1 THEN N', huella verificada' WHEN @huella_ok = 0 THEN N', la huella NO coincide' ELSE N', sin verificar' END), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'COPIA_ARCHIVO_REGISTRAR', 'CopiasArchivoMensual', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @archivo_id AS archivo_id, @destino AS destino, @copiado_en AS copiado_en, @verificado_en AS verificado_en, @huella_ok AS huella_ok,
           (SELECT COUNT(*) FROM dbo.CopiasArchivoMensual k
            WHERE k.archivo_id = @archivo_id AND k.huella_ok = 1
              AND k.destino IN (SELECT LTRIM(RTRIM(value)) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ','))) AS copias_verificadas,
           (SELECT COUNT(DISTINCT LTRIM(RTRIM(value))) FROM STRING_SPLIT(ISNULL(dbo.fn_vx_parametro('CIERRE_DESTINOS_REQUERIDOS', 'GLOBAL', NULL, NULL), N''), ',')
            WHERE LTRIM(RTRIM(value)) <> '') AS copias_requeridas;
END
GO
