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
-- R__sp_vx_sesion_resolver_v2.sql  (F07, esquema v2; version de R__sp_vx_sesion_resolver.sql)
-- ESCRITA, SIN APLICAR. Resuelve una sesion de marcha (Bandeja). Solo ADMINISTRADOR (50403). @accion ASOCIAR | DESCARTAR | CAUSA. Misma logica y errores.
-- Cambios v2: SesionesMarcha.toma_num -> inversor_num; EquiposCero/Equipos -> v2.Equipos (tipo_equipo_num 1 CERO_DOBLE o 2 CERO_SIMPLE, por codigo);
--   sonda del CERO -> v2.AsignacionesEquipo (objeto = 'sonda'); las ventanas de v2.LecturasInversor5min del inversor dentro de la sesion reciben el equipo_num.
--   Mes purgado: dbo.CompilacionesMensuales (purgado_utc) -> v2.ArchivosDetalle (tabla del dia 3). SUPUESTO A CONFIRMAR: columnas `mes` (date, dia 1) y
--   `purgado_utc` (no nulo = detalle purgado). Si el esquema final usa otros nombres, cambiar solo el EXISTS marcado.
-- FIRMA: igual (@usuario_id sigue siendo guid de usuario). La salida cambia: toma_num -> inversor_num.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sesion_resolver_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sesion_resolver_v2
    @sesion_id     BIGINT,
    @accion        VARCHAR(10),
    @usuario_id    UNIQUEIDENTIFIER,
    @equipo_codigo VARCHAR(30)   = NULL,
    @causa_id      SMALLINT      = NULL,
    @nota          NVARCHAR(300) = NULL,
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @accion = UPPER(LTRIM(RTRIM(ISNULL(@accion, ''))));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@sesion_id AS NVARCHAR(30));
    EXEC dbo.sp_vx_actor_verificar_v2 @usuario_id, 'ADMINISTRADOR', 'SESION_RESOLVER', 'SesionesMarcha', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @accion NOT IN ('ASOCIAR', 'DESCARTAR', 'CAUSA') THROW 50400, N'Accion invalida: ASOCIAR, DESCARTAR o CAUSA.', 1;

    BEGIN TRANSACTION;
    DECLARE @inv SMALLINT, @inicio DATETIME2(0), @fin DATETIME2(0), @ult DATETIME2(0), @estado VARCHAR(16), @eq_ant SMALLINT;
    SELECT @inv = inversor_num, @inicio = inicio, @fin = fin, @ult = ultima_lectura, @estado = estado, @eq_ant = equipo_num
    FROM v2.SesionesMarcha WITH (UPDLOCK) WHERE sesion_id = @sesion_id;
    IF @inv IS NULL THROW 50404, N'La sesion no existe.', 1;

    DECLARE @ahora DATETIME2(0) = SYSUTCDATETIME();
    IF @accion = 'ASOCIAR'
    BEGIN
        IF @fin IS NULL THROW 50409, N'La sesion sigue abierta.', 1;
        -- SUPUESTO (dia 3): v2.ArchivosDetalle(mes, purgado_utc) reemplaza a CompilacionesMensuales(mes, purgado_utc)
        IF EXISTS (SELECT 1 FROM v2.ArchivosDetalle a WHERE a.purgado_utc IS NOT NULL AND a.mes = DATEFROMPARTS(YEAR(@inicio), MONTH(@inicio), 1))
            THROW 50409, N'El mes de la sesion ya fue purgado: no se puede asociar a mano.', 1;
        DECLARE @eq_num SMALLINT = (SELECT e.equipo_num FROM v2.Equipos e WHERE e.codigo = @equipo_codigo AND e.tipo_equipo_num IN (1, 2));
        IF @eq_num IS NULL THROW 50404, N'El CERO no existe.', 1;
        UPDATE v2.SesionesMarcha
        SET equipo_num = @eq_num, estado = 'ASOCIADA_A_MANO', asociada_por = @usuario_id, asociada_nota = @nota,
            -- regla del usuario: motor del movimiento vigente del inversor -> funcion -> sonda del mismo equipo y funcion (CERO doble: no se toma «la vigente del equipo»)
            sonda_id = (SELECT TOP (1) a.sonda_id FROM v2.AsignacionesEquipo a
                        WHERE a.objeto = 'sonda' AND a.equipo_num = @eq_num AND a.desde <= @inicio AND (a.hasta IS NULL OR a.hasta > @inicio)
                          AND a.funcion_motor_id = (SELECT TOP (1) mo.funcion_motor_id FROM v2.MovimientosEquipo m JOIN v2.Motores mo ON mo.motor_id = m.motor_id
                                                    WHERE m.inversor_num = @inv AND m.equipo_num = @eq_num AND m.motor_id IS NOT NULL
                                                      AND m.desde <= @inicio AND (m.hasta IS NULL OR m.hasta > @inicio) ORDER BY m.desde DESC)
                        ORDER BY a.desde DESC)
        WHERE sesion_id = @sesion_id;
        UPDATE v2.LecturasInversor5min SET equipo_num = @eq_num
        WHERE inversor_num = @inv AND instante >= @inicio AND instante <= @ult AND seg_marcha > 0;
    END
    ELSE IF @accion = 'DESCARTAR'
    BEGIN
        IF @estado <> 'HUERFANA' THROW 50409, N'Solo se descarta una sesion huerfana.', 1;
        IF @nota IS NULL THROW 50400, N'La nota es obligatoria.', 1;
        UPDATE v2.SesionesMarcha SET estado = 'DESCARTADA', asociada_por = @usuario_id, asociada_nota = @nota WHERE sesion_id = @sesion_id;
    END
    ELSE
    BEGIN
        IF @causa_id IS NULL OR NOT EXISTS (SELECT 1 FROM v2.CausasParo WHERE causa_id = @causa_id)
            THROW 50404, N'La causa no existe.', 1;
        UPDATE v2.SesionesMarcha SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora WHERE sesion_id = @sesion_id;
    END

    DECLARE @d NVARCHAR(MAX) = (SELECT @accion AS accion, @equipo_codigo AS equipo, @causa_id AS causa_id, @estado AS estado_anterior FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @usuario_id, @username, @contexto, 'SESION_RESOLVER', 'SesionesMarcha', @id_texto, NULL, @d, @nota, @ip_origen;
    COMMIT TRANSACTION;

    SELECT sesion_id, inversor_num, inicio, fin, estado, equipo_num, causa_id, resuelto_en FROM v2.SesionesMarcha WHERE sesion_id = @sesion_id;
END
GO
