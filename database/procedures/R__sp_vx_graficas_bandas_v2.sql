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
-- R__sp_vx_graficas_bandas_v2.sql  (F07, esquema v2; contrato graficas.ts, interfaz Banda)
-- Version _v2 de sp_vx_graficas_bandas. Mismos parametros (@ambito C|K|L|P|T, @objeto, @desde, @hasta UTC, hasta exclusivo) y mismo resultset (tipo 'lote'|'paro'|'corte', inicio, fin, texto).
-- Errores: 50400 ambito o rango invalido; 50404 objeto inexistente. CAMBIOS: Lineas -> Sistemas, CajasInversores -> Cajas, TramosLinea -> Tramos, Tomas -> Inversores, guid -> numeros
--   (caja_num, sistema_id, equipo_num, tramo_id); Paros.detiene... no se usa; InterrupcionesEnergiaRed + EventosTension -> v2.EventosRed (tipo ENERGIA = corte de energia; TENSION = evento de tension; WIFI se excluye: el viejo no mostraba la red del nodo);
--   ProduccionLotes (V058) por sistema_id (lotes solo en ambitos L y P). Pertenencia como antes: conjunto de cajas del ambito; sin caja pero con sistema, si el sistema es el de alguna caja; sin ninguno, siempre.
-- Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_graficas_bandas_v2
    @ambito CHAR(1),
    @objeto NVARCHAR(60),
    @desde  DATETIME2(0),
    @hasta  DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @ambito IS NULL OR @ambito NOT IN ('C', 'K', 'L', 'P', 'T') THROW 50400, N'Ambito invalido.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde THROW 50400, N'Rango invalido.', 1;

    DECLARE @eq_num SMALLINT, @caja_num SMALLINT, @sistema_id SMALLINT, @tramo_id SMALLINT, @planta_num TINYINT;
    IF @ambito = 'C'
        SELECT @eq_num = e.equipo_num FROM v2.Equipos e WHERE e.codigo = @objeto AND e.codigo LIKE 'CERO-%';
    ELSE IF @ambito = 'K'
        SELECT @caja_num = c.caja_num FROM v2.Cajas c WHERE c.codigo = @objeto;
    ELSE IF @ambito = 'L'
        SELECT @sistema_id = s.sistema_id FROM v2.Sistemas s
        WHERE s.activo = 1 AND (N'L' + NCHAR(237) + N'nea ' + CAST(s.numero AS NVARCHAR(3)) = @objeto OR s.codigo = @objeto);
    ELSE IF @ambito = 'T'
        SELECT @tramo_id = t.tramo_id FROM v2.Tramos t JOIN v2.Sistemas s ON s.sistema_id = t.sistema_id WHERE s.codigo + N'-' + t.codigo = @objeto;
    ELSE
        SELECT @planta_num = p.planta_num FROM v2.Plantas p WHERE p.nombre = @objeto;

    IF (@ambito = 'C' AND @eq_num IS NULL) OR (@ambito = 'K' AND @caja_num IS NULL) OR (@ambito = 'L' AND @sistema_id IS NULL)
       OR (@ambito = 'T' AND @tramo_id IS NULL) OR (@ambito = 'P' AND @planta_num IS NULL)
        THROW 50404, N'El objeto no existe.', 1;

    DECLARE @cajas TABLE (caja_num SMALLINT PRIMARY KEY, sistema_id SMALLINT NULL);
    IF @ambito = 'C'
        INSERT @cajas SELECT DISTINCT cj.caja_num, cj.sistema_id
        FROM v2.LecturasInversor5min li JOIN v2.Inversores iv ON iv.inversor_num = li.inversor_num JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
        WHERE li.equipo_num = @eq_num AND li.instante >= @desde AND li.instante < @hasta;
    ELSE IF @ambito = 'K' INSERT @cajas SELECT c.caja_num, c.sistema_id FROM v2.Cajas c WHERE c.caja_num = @caja_num;
    ELSE IF @ambito = 'L' INSERT @cajas SELECT c.caja_num, c.sistema_id FROM v2.Cajas c WHERE c.sistema_id = @sistema_id;
    ELSE IF @ambito = 'T' INSERT @cajas SELECT c.caja_num, c.sistema_id FROM v2.Cajas c WHERE c.tramo_id = @tramo_id;
    ELSE INSERT @cajas SELECT c.caja_num, c.sistema_id FROM v2.Cajas c JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id WHERE sc.planta_num = @planta_num;
    DECLARE @sist TABLE (sistema_id SMALLINT PRIMARY KEY);
    INSERT @sist SELECT DISTINCT sistema_id FROM @cajas WHERE sistema_id IS NOT NULL;

    SELECT b.tipo, b.inicio, b.fin, b.texto
    FROM (
        SELECT CAST('lote' AS VARCHAR(5)) AS tipo, CAST(pl.inicio_real AS DATETIME2(3)) AS inicio, CAST(pl.fin_real AS DATETIME2(3)) AS fin,
               CAST(pl.codigo + N' ' + NCHAR(183) + N' ' + ISNULL(pr.nombre, N'sin producto') AS NVARCHAR(200)) AS texto
        FROM v2.ProduccionLotes pl
        LEFT JOIN v2.ProduccionProductos pr ON pr.producto_id = pl.producto_id
        LEFT JOIN v2.Sistemas ls ON ls.sistema_id = pl.sistema_id
        LEFT JOIN v2.Secciones lc ON lc.seccion_id = ls.seccion_id
        WHERE @ambito IN ('L', 'P') AND pl.inicio_real IS NOT NULL AND pl.cancelado_en IS NULL
          AND pl.inicio_real < @hasta AND (pl.fin_real IS NULL OR pl.fin_real > @desde)
          AND ((@ambito = 'L' AND pl.sistema_id = @sistema_id) OR (@ambito = 'P' AND lc.planta_num = @planta_num))
        UNION ALL
        SELECT 'paro', p.inicio, p.fin, N'Paro ' + NCHAR(183) + N' ' + ISNULL(cp.nombre, N'sin clasificar')
        FROM v2.Paros p LEFT JOIN v2.CausasParo cp ON cp.causa_id = p.causa_id
        WHERE p.inicio < @hasta AND (p.fin IS NULL OR p.fin > @desde)
          AND (   @ambito = 'P'
               OR (@ambito = 'C' AND p.equipo_num = @eq_num)
               OR (@ambito = 'T' AND p.tramo_id = @tramo_id)
               OR p.caja_num IN (SELECT caja_num FROM @cajas)
               OR (p.caja_num IS NULL AND p.equipo_num IS NULL AND p.tramo_id IS NULL AND p.sistema_id IN (SELECT sistema_id FROM @sist)))
        UNION ALL
        SELECT 'corte', i.inicio, i.fin,
               CASE i.tipo WHEN 'ENERGIA' THEN N'Corte de energ' + NCHAR(237) + N'a ' ELSE N'Evento de tensi' + NCHAR(243) + N'n ' END + NCHAR(183) + N' ' + ISNULL(i.alcance, N'')
        FROM v2.EventosRed i
        WHERE i.tipo IN ('ENERGIA', 'TENSION') AND i.inicio < @hasta AND (i.fin IS NULL OR i.fin > @desde)
          AND (   i.caja_num IN (SELECT caja_num FROM @cajas)
               OR (i.caja_num IS NULL AND i.sistema_id IN (SELECT sistema_id FROM @sist))
               OR (i.caja_num IS NULL AND i.sistema_id IS NULL))
    ) b
    ORDER BY b.inicio, b.tipo;
END
GO
