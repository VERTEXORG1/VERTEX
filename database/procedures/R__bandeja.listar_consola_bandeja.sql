SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.listar_consola_bandeja.sql   (F07, esquema nuevo v2; requiere V053, sistema.Parametros)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_cambios_estado_listar: lista de la consola "Cambios de estado" (la Bandeja). Solo lectura.
-- Misma firma (@limite). Devuelve cinco resultados, en el mismo orden:
--   1) resumen: pendientes, referencia (CORTES_REVISADO_HASTA), clave_min (CAMBIO_ESTADO_SIN_DATOS_MIN, 30 si falta)
--   2) pendientes (prioridad ALTA primero, lo mas reciente arriba)
--   3) historial: clasificados y cerrados (los @limite mas recientes)
--   4) cortes de energia de planta (energia.CortesEnergiaPlanta, los @limite mas recientes)
--   5) interrupciones de energia y red: red.EventosRed tipo ENERGIA (los @limite mas recientes)
-- CAMBIOS EN LAS COLUMNAS DE RESULTADO (no de parametros): cambio_id -> cambio_num; punto -> inversor_num (+ inversor2_num, desde, hasta, ventanas,
--   resuelto_en, modo_detectado, que son de LECT_SIN_IDENT); interrupcion_id -> evento_red_id; linea -> sistema; nodo_num -> caja_num;
--   nodos_afectados -> cajas_afectadas; puntos_en_marcha -> inversores_en_marcha. cero = planta.Equipos.codigo (NULL si el aviso no tiene equipo).
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.listar_consola_bandeja
    @limite INT = 200
AS
BEGIN
    SET NOCOUNT ON;
    IF @limite IS NULL OR @limite < 1 OR @limite > 1000 SET @limite = 200;
    DECLARE @t DATETIME2(3) = SYSUTCDATETIME();

    SELECT (SELECT COUNT(*) FROM bandeja.AvisosBandeja WHERE estado = 'PENDIENTE') AS pendientes,
           TRY_CAST((SELECT TOP (1) p.valor FROM sistema.Parametros p WHERE p.clave = 'CORTES_REVISADO_HASTA' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                     AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t) ORDER BY p.vigente_desde DESC) AS DATETIME2(3)) AS referencia,
           ISNULL(TRY_CAST((SELECT TOP (1) p.valor FROM sistema.Parametros p WHERE p.clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                            AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t) ORDER BY p.vigente_desde DESC) AS INT), 30) AS clave_min;

    SELECT c.cambio_num, e.codigo AS cero, cj.codigo AS caja, c.inversor_num, c.inversor2_num, c.tipo, c.prioridad, c.estado,
           c.detectado_en, c.ultima_lectura, c.motivo, c.nota, c.detalle, c.desde, c.hasta, c.ventanas, c.resuelto_en, c.modo_detectado,
           c.clasificado_por, u.username AS clasificado_usuario, c.clasificado_en, c.cerrado_por, c.cerrado_en
    FROM bandeja.AvisosBandeja c
    LEFT JOIN planta.Equipos e     ON e.equipo_num = c.equipo_num
    LEFT JOIN red.Inversores iv ON iv.inversor_num = c.inversor_num
    LEFT JOIN red.Cajas cj      ON cj.caja_num = ISNULL(c.caja_num, iv.caja_num)
    LEFT JOIN seguridad.Usuarios u    ON u.usuario_id = c.clasificado_usuario_id
    WHERE c.estado = 'PENDIENTE'
    ORDER BY CASE c.prioridad WHEN 'ALTA' THEN 0 ELSE 1 END, c.detectado_en DESC, e.codigo;

    SELECT TOP (@limite)
           c.cambio_num, e.codigo AS cero, cj.codigo AS caja, c.inversor_num, c.inversor2_num, c.tipo, c.prioridad, c.estado,
           c.detectado_en, c.ultima_lectura, c.motivo, c.nota, c.detalle, c.desde, c.hasta, c.ventanas, c.resuelto_en, c.modo_detectado,
           c.clasificado_por, u.username AS clasificado_usuario, c.clasificado_en, c.cerrado_por, c.cerrado_en
    FROM bandeja.AvisosBandeja c
    LEFT JOIN planta.Equipos e     ON e.equipo_num = c.equipo_num
    LEFT JOIN red.Inversores iv ON iv.inversor_num = c.inversor_num
    LEFT JOIN red.Cajas cj      ON cj.caja_num = ISNULL(c.caja_num, iv.caja_num)
    LEFT JOIN seguridad.Usuarios u    ON u.usuario_id = c.clasificado_usuario_id
    WHERE c.estado <> 'PENDIENTE'
    ORDER BY ISNULL(c.cerrado_en, ISNULL(c.clasificado_en, c.detectado_en)) DESC, e.codigo;

    SELECT TOP (@limite) corte_id, inicio, fin, duracion_min, ceros_afectados, ceros
    FROM energia.CortesEnergiaPlanta
    ORDER BY inicio DESC;

    SELECT TOP (@limite) i.evento_red_id, i.alcance, i.clase, s.codigo AS sistema, cj.codigo AS caja, i.caja_num,
           i.inicio, i.fin, i.duracion_min, i.cajas_afectadas, i.inversores_en_marcha, i.lecturas_recuperadas,
           i.causa, i.causa_id, i.resuelto_en, i.nota, i.origen
    FROM red.EventosRed i
    LEFT JOIN planta.Sistemas s ON s.sistema_id = i.sistema_id
    LEFT JOIN red.Cajas cj   ON cj.caja_num = i.caja_num
    WHERE i.tipo = 'ENERGIA'
    ORDER BY i.inicio DESC, i.evento_red_id DESC;
END
GO
