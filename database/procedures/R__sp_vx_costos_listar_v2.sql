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
-- R__sp_vx_costos_listar_v2.sql  (F07, esquema v2; requiere V059 y V058)
-- Version _v2 de sp_vx_costos_listar: listados de pesos. Solo lectura. 5 conjuntos (siempre): 1) tarifas (planta_num, franja, desde, hasta, cop_kwh, fuente, es_estimado);
-- 2) precios de producto; 3) costos unitarios (concepto, ...); 4) precios de repuesto (repuesto_id, codigo, ...); 5) costo de oportunidad (vw_CostoOportunidad_v2: mes, linea_codigo, paros, minutos, m2_perdidos, cop).
-- CAMBIOS: @planta_id (guid) -> @planta_num (tinyint); el permiso VER_COSTOS se verifica en v2.Permisos (accion VER_COSTOS, nivel EDITAR; usuario o roles activos); si falta: DENEGADO en v2.Auditoria y 50403.
-- Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_costos_listar_v2
    @usuario_id UNIQUEIDENTIFIER,
    @mes        DATE = NULL,
    @planta_num TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @username NVARCHAR(200), @ok BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SELECT @username = u.username FROM v2.Usuarios u WHERE u.usuario_id = @usuario_id AND u.activo = 1;
    -- Permiso VER_COSTOS (v2.Permisos, tipo accion, EDITAR = otorgado): la fila del usuario manda; si no tiene, vale el otorgamiento por alguno de sus roles activos.
    IF @username IS NOT NULL
        SET @ok = CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos p WHERE p.usuario_id = @usuario_id AND p.accion = 'VER_COSTOS')
                       THEN CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos p WHERE p.usuario_id = @usuario_id AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END
                       WHEN EXISTS (SELECT 1 FROM v2.Permisos p JOIN v2.UsuarioRoles ur ON ur.rol_id = p.rol_id AND ur.usuario_id = @usuario_id
                                    JOIN v2.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1 WHERE p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END;
    IF @ok = 0
    BEGIN
        INSERT INTO v2.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @usuario_id END, @username, 'VER_COSTOS', 'Costos', N'listar', 'DENEGADO', @contexto, N'Falta el permiso VER_COSTOS.');
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);

    SELECT t.planta_num, c.codigo AS franja, t.desde, t.hasta, t.cop_kwh, t.fuente, t.es_estimado
    FROM v2.CostosUnitarios t JOIN v2.Catalogos c ON c.catalogo_id = t.franja_catalogo_id
    WHERE t.franja_catalogo_id IS NOT NULL AND (@planta_num IS NULL OR t.planta_num = @planta_num) ORDER BY t.planta_num, c.codigo, t.desde;

    SELECT x.producto_id, x.formato_id, c.codigo AS calidad, x.desde, x.hasta, x.cop_m2, x.fuente, x.es_estimado
    FROM v2.PreciosProducto x JOIN v2.Catalogos c ON c.catalogo_id = x.calidad_catalogo_id
    WHERE @planta_num IS NULL OR x.planta_num = @planta_num ORDER BY x.producto_id, x.formato_id, c.orden, x.desde;

    SELECT c.codigo AS concepto, x.desde, x.hasta, x.valor_cop, x.valor_min_cop, x.valor_max_cop, x.fuente, x.es_estimado
    FROM v2.CostosUnitarios x JOIN v2.Catalogos c ON c.catalogo_id = x.concepto_catalogo_id
    WHERE x.concepto_catalogo_id IS NOT NULL AND (@planta_num IS NULL OR x.planta_num = @planta_num OR x.planta_num IS NULL) ORDER BY c.codigo, x.desde;

    SELECT x.repuesto_id, r.codigo, x.desde, x.hasta, x.cop_unidad, x.fuente
    FROM v2.PreciosRepuesto x JOIN v2.Repuestos r ON r.repuesto_id = x.repuesto_id
    WHERE @planta_num IS NULL OR x.planta_num = @planta_num ORDER BY r.codigo, x.desde;

    SELECT v.mes, v.linea_codigo, paros = COUNT(*), minutos = SUM(v.minutos), m2_perdidos = SUM(v.m2_perdidos), cop = SUM(v.cop)
    FROM dbo.vw_CostoOportunidad_v2 v
    WHERE (@mes IS NULL OR v.mes = @mes) AND (@planta_num IS NULL OR v.planta_num = @planta_num)
    GROUP BY v.mes, v.linea_codigo ORDER BY v.mes, v.linea_codigo;
END
GO
