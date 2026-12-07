SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_ordenes_confirmar.sql  (F07 / S3, V030, decisiones 107, 108 y 109)
-- Confirma una carga de ordenes de SAP: BORRADOR -> CONFIRMADO con su huella. Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403).
--   Exige que no quede ninguna orden sin clasificar (sin_clasificar = 0; 50409 con la cantidad que falta) y que la carga
--   tenga archivo_hash (50400). Una carga ya confirmada da 50409; una inexistente, 50404.
-- Cruce de control (dec. 109): para cada orden con equipo y fecha_ultima_sap se compara con la fecha de fin de la ultima
--   orden CERRADA en VERTEX de ese equipo. Si la diferencia en dias, en valor absoluto, supera el parametro
--   PREVENTIVO_TOLERANCIA_DIAS (ConfiguracionSistema, 7 por defecto), se deja un aviso en la Bandeja: una fila de
--   dbo.CambiosEstado de tipo CRUCE_SAP, PENDIENTE, sobre el CERO (la vista dbo.vw_Bandeja la muestra como CAMBIO_ESTADO con
--   el texto en detalle). Un solo aviso abierto por CERO (el de mayor diferencia; si ya hay uno abierto no se duplica).
--   Sin orden cerrada que comparar, o equipo que no es un CERO, no hay aviso. fecha_ultima_sap NUNCA cambia el ciclo.
-- Audita ORDENES_CONFIRMAR. Devuelve: carga_id, estado, filas, sin_clasificar, confirmado_en, avisos (cantidad creada)
--   y un segundo resultado con los avisos (equipo, numero_sap, dias_diferencia, detalle).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_ordenes_confirmar
    @actor_id   UNIQUEIDENTIFIER,
    @carga_id   INT,
    @ip_origen  VARCHAR(45) = NULL,
    @instante   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@carga_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @acc VARCHAR(80) = 'ORDENES_CONFIRMAR';
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, @acc, 'CargasOrdenesMant', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                   WHERE ur.usuario_id = @actor_id AND r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO'))
    BEGIN
        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @username, @acc, 'CargasOrdenesMant', @id_texto, 'DENEGADO', @contexto,
                N'Solo el director de mantenimiento o el administrador confirman cargas de ordenes.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @tol INT = ISNULL((SELECT TRY_CAST(valor AS INT) FROM dbo.ConfiguracionSistema WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS'), 7);

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(10), @hash VARBINARY(32), @filas INT;
    SELECT @estado = estado, @hash = archivo_hash, @filas = filas
    FROM dbo.CargasOrdenesMant WITH (UPDLOCK, HOLDLOCK) WHERE carga_id = @carga_id;
    IF @estado IS NULL
        THROW 50404, N'La carga no existe.', 1;
    IF @estado = 'CONFIRMADO'
        THROW 50409, N'La carga ya esta confirmada.', 1;

    DECLARE @sin INT = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga_id AND especialidad IS NULL);
    IF @sin > 0
    BEGIN
        DECLARE @msg NVARCHAR(300) = CONCAT(N'Faltan ', @sin, N' ordenes por clasificar (electrica o mecanica) antes de confirmar.');
        THROW 50409, @msg, 1;
    END
    IF @hash IS NULL
        THROW 50400, N'La carga no tiene la huella del archivo (archivo_hash).', 1;

    UPDATE dbo.CargasOrdenesMant
    SET estado = 'CONFIRMADO', sin_clasificar = 0, confirmado_por = @actor_id, confirmado_en = @ahora
    WHERE carga_id = @carga_id;

    -- ---- cruce de control con la ultima orden cerrada en VERTEX (dec. 109) ----
    CREATE TABLE #av (
        equipo_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, equipo VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL,
        numero_sap VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL, dias INT NOT NULL, detalle NVARCHAR(300) COLLATE DATABASE_DEFAULT NOT NULL,
        creado BIT NOT NULL DEFAULT 0);
    INSERT INTO #av (equipo_id, equipo, numero_sap, dias, detalle)
    SELECT z.equipo_id, z.codigo, z.numero_sap, z.dias,
           CONCAT(N'Orden SAP ', z.numero_sap, N': la ultima orden segun SAP es del ', CONVERT(CHAR(10), z.fecha_ultima_sap, 103),
                  N' y la ultima cerrada en VERTEX es del ', CONVERT(CHAR(10), z.ult_cerrada, 103), N' (', z.dias,
                  N' dias de diferencia; tolerancia ', @tol, N').')
    FROM (SELECT i.equipo_id, e.codigo, i.numero_sap, i.fecha_ultima_sap, u.ult_cerrada,
                 ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) AS dias,
                 ROW_NUMBER() OVER (PARTITION BY i.equipo_id ORDER BY ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) DESC, i.numero_sap) AS rn
          FROM dbo.IntervencionesMantenimiento i
          JOIN dbo.EquiposCero e ON e.equipo_id = i.equipo_id
          CROSS APPLY (SELECT CAST(MAX(c.fecha_fin) AS DATE) AS ult_cerrada FROM dbo.IntervencionesMantenimiento c
                       WHERE c.equipo_id = i.equipo_id AND c.estado = 'CERRADA' AND c.fecha_fin IS NOT NULL) u
          WHERE i.carga_id = @carga_id AND i.fecha_ultima_sap IS NOT NULL AND u.ult_cerrada IS NOT NULL
            AND ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) > @tol) z
    WHERE z.rn = 1;

    INSERT INTO dbo.CambiosEstado (equipo_id, tipo, detectado_en, prioridad, estado, detalle)
    SELECT a.equipo_id, 'CRUCE_SAP', @ahora, 'NORMAL', 'PENDIENTE', a.detalle
    FROM #av a
    WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = a.equipo_id AND c.tipo = 'CRUCE_SAP' AND c.estado <> 'CERRADO');
    DECLARE @avisos INT = @@ROWCOUNT;
    UPDATE a SET creado = 1
    FROM #av a JOIN dbo.CambiosEstado c ON c.equipo_id = a.equipo_id AND c.tipo = 'CRUCE_SAP' AND c.estado <> 'CERRADO'
                                       AND c.detectado_en = @ahora AND c.detalle = a.detalle;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @carga_id AS carga_id, @filas AS filas, @avisos AS avisos_cruce FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(N'Carga de ', @filas, N' ordenes confirmada; ', @avisos, N' avisos de cruce SAP en la Bandeja.');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @acc, 'CargasOrdenesMant', @id_texto, N'{"estado":"BORRADOR"}', @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.carga_id, c.estado, c.filas, c.sin_clasificar, c.confirmado_en, @avisos AS avisos
    FROM dbo.CargasOrdenesMant c WHERE c.carga_id = @carga_id;

    SELECT a.equipo, a.equipo_id, a.numero_sap, a.dias AS dias_diferencia, a.detalle
    FROM #av a WHERE a.creado = 1 ORDER BY a.equipo;
END
GO
