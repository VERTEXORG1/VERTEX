SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.confirmar_carga_ordenes.sql  (F07, esquema v2; version de R__sp_vx_ordenes_confirmar.sql)
-- ESCRITA, SIN APLICAR. Confirma una carga de ordenes de SAP: BORRADOR -> CONFIRMADO con su huella, y cruce de control (dec. 109) contra la ultima orden CERRADA del CERO.
-- Misma logica y errores (50400/50403/50404/50409). Pestana MANTENIMIENTO con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita ORDENES_CONFIRMAR. @carga_id sigue INT (carga_id conservado: no cambia la firma).
-- Cambios internos: Intervenciones/CargasOrdenesMant en v2; la tolerancia sale de sistema.Parametros (clave PREVENTIVO_TOLERANCIA_DIAS, ambito GLOBAL, vigente; ConfiguracionSistema -> Parametros);
--   el aviso es una fila de bandeja.AvisosBandeja (equipo_num, tipo CRUCE_SAP, PENDIENTE); «es un CERO» = planta.TiposEquipo.grupo = 'CERO' (vista dbo.EquiposCero eliminada).
-- Devuelve: carga_id, estado, filas, sin_clasificar, confirmado_en, avisos; y los avisos (equipo, equipo_num, numero_sap, dias_diferencia, detalle).
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.confirmar_carga_ordenes;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.confirmar_carga_ordenes
    @actor_id   UNIQUEIDENTIFIER,
    @carga_id   INT,
    @ip_origen  VARCHAR(45) = NULL,
    @instante   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@carga_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @acc VARCHAR(80) = 'ORDENES_CONFIRMAR';
    EXEC seguridad.verificar_actor @actor_id, NULL, @acc, 'CargasOrdenesMant', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'MANTENIMIENTO';

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @tol INT = ISNULL((SELECT TOP (1) TRY_CAST(valor AS INT) FROM sistema.Parametros
                               WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL ORDER BY vigente_desde DESC), 7);

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(10), @hash VARBINARY(32), @filas INT;
    SELECT @estado = estado, @hash = archivo_hash, @filas = filas
    FROM mantenimiento.CargasOrdenesMantenimiento WITH (UPDLOCK, HOLDLOCK) WHERE carga_id = @carga_id;
    IF @estado IS NULL
        THROW 50404, N'La carga no existe.', 1;
    IF @estado = 'CONFIRMADO'
        THROW 50409, N'La carga ya esta confirmada.', 1;
    DECLARE @sin INT = (SELECT COUNT(*) FROM mantenimiento.Intervenciones WHERE carga_id = @carga_id AND especialidad IS NULL);
    IF @sin > 0
    BEGIN
        DECLARE @msg NVARCHAR(300) = CONCAT(N'Faltan ', @sin, N' ordenes por clasificar (electrica o mecanica) antes de confirmar.');
        THROW 50409, @msg, 1;
    END
    IF @hash IS NULL
        THROW 50400, N'La carga no tiene la huella del archivo (archivo_hash).', 1;

    UPDATE mantenimiento.CargasOrdenesMantenimiento
    SET estado = 'CONFIRMADO', sin_clasificar = 0, confirmado_por = @actor_id, confirmado_en = @ahora
    WHERE carga_id = @carga_id;

    -- ---- cruce de control con la ultima orden cerrada en VERTEX (dec. 109) ----
    DECLARE @av TABLE (
        equipo_num SMALLINT NOT NULL PRIMARY KEY, equipo VARCHAR(30) NOT NULL,
        numero_sap VARCHAR(20) NOT NULL, dias INT NOT NULL, detalle NVARCHAR(300) NOT NULL, creado BIT NOT NULL DEFAULT 0);
    INSERT INTO @av (equipo_num, equipo, numero_sap, dias, detalle)
    SELECT z.equipo_num, z.codigo, z.numero_sap, z.dias,
           CONCAT(N'Orden SAP ', z.numero_sap, N': la ultima orden segun SAP es del ', CONVERT(CHAR(10), z.fecha_ultima_sap, 103),
                  N' y la ultima cerrada en VERTEX es del ', CONVERT(CHAR(10), z.ult_cerrada, 103), N' (', z.dias,
                  N' dias de diferencia; tolerancia ', @tol, N').')
    FROM (SELECT i.equipo_num, e.codigo, i.numero_sap, i.fecha_ultima_sap, u.ult_cerrada,
                 ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) AS dias,
                 ROW_NUMBER() OVER (PARTITION BY i.equipo_num ORDER BY ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) DESC, i.numero_sap) AS rn
          FROM mantenimiento.Intervenciones i
          JOIN planta.Equipos e ON e.equipo_num = i.equipo_num
          JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
          CROSS APPLY (SELECT CAST(MAX(c.fecha_fin) AS DATE) AS ult_cerrada FROM mantenimiento.Intervenciones c
                       WHERE c.equipo_num = i.equipo_num AND c.estado = 'CERRADA' AND c.fecha_fin IS NOT NULL) u
          WHERE i.carga_id = @carga_id AND i.fecha_ultima_sap IS NOT NULL AND u.ult_cerrada IS NOT NULL
            AND ABS(DATEDIFF(DAY, u.ult_cerrada, i.fecha_ultima_sap)) > @tol) z
    WHERE z.rn = 1;

    INSERT INTO bandeja.AvisosBandeja (equipo_num, tipo, detectado_en, prioridad, estado, detalle)
    SELECT a.equipo_num, 'CRUCE_SAP', @ahora, 'NORMAL', 'PENDIENTE', a.detalle
    FROM @av a
    WHERE NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.equipo_num = a.equipo_num AND c.tipo = 'CRUCE_SAP' AND c.estado <> 'CERRADO');
    DECLARE @avisos INT = @@ROWCOUNT;
    UPDATE a SET creado = 1
    FROM @av a JOIN bandeja.AvisosBandeja c ON c.equipo_num = a.equipo_num AND c.tipo = 'CRUCE_SAP' AND c.estado <> 'CERRADO'
                                      AND c.detectado_en = @ahora AND c.detalle = a.detalle;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @carga_id AS carga_id, @filas AS filas, @avisos AS avisos_cruce FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(N'Carga de ', @filas, N' ordenes confirmada; ', @avisos, N' avisos de cruce SAP en la Bandeja.');
    EXEC seguridad.auditar @actor_id, @username, @contexto, @acc, 'CargasOrdenesMant', @id_texto, N'{"estado":"BORRADOR"}', @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.carga_id, c.estado, c.filas, c.sin_clasificar, c.confirmado_en, @avisos AS avisos
    FROM mantenimiento.CargasOrdenesMantenimiento c WHERE c.carga_id = @carga_id;
    SELECT a.equipo, a.equipo_num, a.numero_sap, a.dias AS dias_diferencia, a.detalle
    FROM @av a WHERE a.creado = 1 ORDER BY a.equipo;
END
GO
