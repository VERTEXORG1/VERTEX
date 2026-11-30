SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_caja_detalle_obtener.sql
-- Detalle de una caja (V012). Solo lectura. Caja inexistente: 50404.
-- Devuelve CUATRO resultados:
--   1) caja (1 fila): linea, posicion, caja, estado, activa, ubicacion, observaciones,
--      creada_en, activada_en, actualizada_en
--   2) nodo vigente (0 o 1 fila): mac, nombre, fecha_instalacion, intervalo_envio_min,
--      firmware_version, dispositivo, desde
--   3) tomas activas: toma, conectada, inversor_serie, inversor_modelo, perfil, cero,
--      sonda_rom, sonda_alias, inversor_desde
--   4) historial de nodos de la caja, del mas reciente al mas antiguo:
--      mac, nombre, desde, hasta (NULL = vigente), motivo, usuario
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_detalle_obtener
    @caja_codigo VARCHAR(8)
AS
BEGIN
    SET NOCOUNT ON;

    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    DECLARE @caja_id UNIQUEIDENTIFIER = (SELECT caja_id FROM dbo.CajasInversores WHERE codigo = @caja_codigo);
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;

    SELECT c.linea, c.posicion, c.codigo AS caja,
           CAST(CASE WHEN c.activa = 0 THEN 'APAGADA'
                     WHEN a.asignacion_id IS NOT NULL THEN 'ACTIVA_CON_NODO'
                     ELSE 'ACTIVA_SIN_NODO' END AS VARCHAR(20)) AS estado,
           c.activa, c.ubicacion, c.observaciones, c.creada_en, c.activada_en, c.actualizada_en
    FROM dbo.CajasInversores c
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
    WHERE c.caja_id = @caja_id;

    SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, n.firmware_version,
           d.codigo AS dispositivo, a.desde
    FROM dbo.AsignacionNodoCaja a
    JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
    LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id
    WHERE a.caja_id = @caja_id AND a.hasta IS NULL;

    SELECT t.numero AS toma, tp.conectada,
           i.serie AS inversor_serie, i.modelo AS inversor_modelo, p.codigo AS perfil,
           e.codigo AS cero, s.rom AS sonda_rom, s.alias AS sonda_alias, h.desde AS inversor_desde
    FROM dbo.Tomas t
    LEFT JOIN dbo.TomaPresencia tp         ON tp.toma_id = t.toma_id
    LEFT JOIN dbo.TomaInversorHistorial h  ON h.toma_id = t.toma_id AND h.hasta IS NULL
    LEFT JOIN dbo.Inversores i             ON i.inversor_id = h.inversor_id
    LEFT JOIN dbo.PerfilesRegistros p      ON p.perfil_id = i.perfil_id
    LEFT JOIN dbo.EquiposCero e            ON e.equipo_id = h.equipo_id
    LEFT JOIN dbo.AsignacionSondaCero asg  ON asg.equipo_id = h.equipo_id AND asg.hasta IS NULL
    LEFT JOIN dbo.Sondas s                 ON s.sonda_id = asg.sonda_id
    WHERE t.caja_id = @caja_id AND t.activa = 1
    ORDER BY t.numero;

    SELECT n.mac, n.nombre, a.desde, a.hasta, a.motivo, u.username AS usuario
    FROM dbo.AsignacionNodoCaja a
    JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
    LEFT JOIN dbo.Usuarios u ON u.usuario_id = a.usuario_id
    WHERE a.caja_id = @caja_id
    ORDER BY a.desde DESC, a.hasta DESC;
END
GO
