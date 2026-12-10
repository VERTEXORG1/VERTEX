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
-- [V034, dec. 113] El corte de ProduccionLoteMes ya no prorratea: lo hace sp_vx_produccion_corte_mes (exacto, 05:00 UTC a 05:00 UTC).
-- [S3] (V030, dec. 106; reemplazado por la V034) Antes de pasar a ARCHIVADO, dentro de la misma transaccion, llena (borra y vuelve a escribir: re-ejecutable)
--   ProduccionLoteMes del mes: por cada lote con tramos que tocan el mes, horas = tiempo de sus tramos dentro del mes calendario
--   (inicio_real a fin_real; tramo abierto, hasta ahora), y kWh, piezas y m2 = lo del tramo prorrateado por tiempo cuando el tramo
--   cruza el mes (la suma de los meses da el total). costo_energia = kWh x COP/kWh de la tarifa UNICA vigente de la planta de la linea
--   en el mes (TarifasEnergia; sin tarifa = NULL, no se estima).
-- [S3] (V031, dec. 111) En la misma transaccion sella ProduccionLoteEquipo del mes (origen CIERRE_MES): por cada lote con
--   tramos que tocan el mes, kWh, marcha y arranques POR EQUIPO de la linea del lote (fn_vx_lote_equipo_mes, corte exacto
--   por mes), antes de que la purga saque las lecturas de 5 min. Solo filas con lecturas y que no existan (inalterable).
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

    -- [V034, dec. 113] Corte exacto del mes (sin prorrateo): sp_vx_produccion_corte_mes borra y rehace ProduccionLoteMes del mes.
    -- Sin @instante: un tramo abierto cuenta hasta el corte del mes (05:00 UTC del dia 1 siguiente), nunca hasta el reloj.
    DECLARE @mes_sig DATE = DATEADD(MONTH, 1, @mes);
    EXEC dbo.sp_vx_produccion_corte_mes @mes = @mes, @instante = NULL, @devolver = 0;

    -- [S3] (V031, dec. 111) Sello lote x mes x equipo del mes que se archiva
    INSERT INTO dbo.ProduccionLoteEquipo (lote_id, mes, equipo_id, equipo_num, linea_id, kwh, seg_marcha, arranques, ventanas,
                                          origen, sellado_en, hash)
    SELECT lt.lote_id, x.mes, x.equipo_id, x.equipo_num, x.linea_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas,
           'CIERRE_MES', @ahora,
           HASHBYTES('SHA2_256', CONCAT_WS('|', lt.lote_id, CONVERT(CHAR(10), x.mes, 23), x.equipo_num, x.kwh, x.seg_marcha,
                                                x.arranques, x.ventanas, CONVERT(VARCHAR(23), @ahora, 126)))
    FROM (SELECT DISTINCT t.lote_id FROM dbo.ProduccionTramos t
          WHERE t.inicio_real IS NOT NULL AND t.inicio_real < DATEADD(HOUR, 5, CAST(@mes_sig AS DATETIME2(3)))
            AND COALESCE(t.fin_real, @ahora) > DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(3)))) lt
    CROSS APPLY dbo.fn_vx_lote_equipo_mes(lt.lote_id, @mes, @mes, @ahora) x
    WHERE x.ventanas > 0
      AND dbo.fn_vx_modo_demo() = 0      -- [V036] MODO_DEMO_SIN_SELLO = 1: no se sella lote x mes x equipo mientras se mina
      AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo pe
                      WHERE pe.lote_id = lt.lote_id AND pe.mes = x.mes AND pe.equipo_id = x.equipo_id);

    UPDATE dbo.CompilacionesMensuales SET estado = 'ARCHIVADO', archivado_en = @ahora WHERE mes = @mes AND estado = 'COMPILADO';
    IF @@ROWCOUNT = 0 THROW 50409, N'El mes cambio de estado mientras se archivaba.', 1;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT 'ARCHIVADO' AS estado, @archivos AS archivos, @filas_arch AS filas FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(N'Mes ', @id_texto, N' archivado: ', @archivos, N' archivos con copias verificadas y restauracion en cero. ', ISNULL(@nota, N'')), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CIERRE_MES_ARCHIVAR', 'CompilacionesMensuales', @id_texto, N'{"estado":"COMPILADO"}', @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @mes AS mes, CAST('ARCHIVADO' AS VARCHAR(10)) AS estado, @ahora AS archivado_en, @archivos AS archivos, @filas_arch AS filas;
END
GO
