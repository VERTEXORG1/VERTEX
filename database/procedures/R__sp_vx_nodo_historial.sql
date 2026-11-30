SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodo_historial.sql
-- Historial de cajas de un nodo, de la mas reciente a la mas antigua (V012).
-- Solo lectura. Nodo inexistente: 50404.
-- Devuelve: mac, caja, desde, hasta (NULL = vigente), motivo, usuario.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_historial
    @mac VARCHAR(17)
AS
BEGIN
    SET NOCOUNT ON;

    SET @mac = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    DECLARE @nodo_id UNIQUEIDENTIFIER = (SELECT nodo_id FROM dbo.Nodos WHERE mac = @mac);
    IF @nodo_id IS NULL
        THROW 50404, N'El nodo no esta registrado.', 1;

    SELECT @mac AS mac, c.codigo AS caja, a.desde, a.hasta, a.motivo, u.username AS usuario
    FROM dbo.AsignacionNodoCaja a
    JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
    LEFT JOIN dbo.Usuarios u ON u.usuario_id = a.usuario_id
    WHERE a.nodo_id = @nodo_id
    ORDER BY a.desde DESC, a.hasta DESC;
END
GO
