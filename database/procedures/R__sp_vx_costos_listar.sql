SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_costos_listar.sql  (F07 / S2 etapa 3, V028)
-- Listados de pesos protegidos con VER_COSTOS (solo ADMINISTRADOR y CONTABILIDAD). Solo lectura.
--   @usuario_id: quien consulta; sin VER_COSTOS -> DENEGADO en Auditoria y 50403.
--   @mes (opcional): filtra el costo de oportunidad a ese mes. @planta_id (opcional): filtra tarifas y valores de esa planta (y los generales).
-- Conjuntos de resultados (siempre los 5):
--   1) tarifas: planta_id, franja, desde, hasta, cop_kwh, fuente, es_estimado
--   2) precios de producto: producto_id, formato_id, calidad, desde, hasta, cop_m2, fuente, es_estimado
--   3) costos unitarios: concepto, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado (vacio hasta que el usuario los escriba)
--   4) precios de repuesto: repuesto_id, codigo, desde, hasta, cop_unidad, fuente
--   5) costo de oportunidad (vw_CostoOportunidad): mes, linea_codigo, paros, minutos, m2_perdidos, cop (NULL = sin precio o sin capacidad)
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_costos_listar
    @usuario_id UNIQUEIDENTIFIER,
    @mes        DATE = NULL,
    @planta_id  UNIQUEIDENTIFIER = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @username NVARCHAR(50), @ok BIT = 0;
    SELECT @username = u.username,
           @ok = MAX(CASE WHEN p.codigo = 'VER_COSTOS' THEN 1 ELSE 0 END)
    FROM dbo.Usuarios u
    LEFT JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    LEFT JOIN dbo.RolPermisos rp ON rp.rol_id = r.rol_id
    LEFT JOIN dbo.Permisos p ON p.permiso_id = rp.permiso_id AND p.activo = 1
    WHERE u.usuario_id = @usuario_id AND u.activo = 1
    GROUP BY u.username;
    IF ISNULL(@ok, 0) = 0
    BEGIN
        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @usuario_id END, @username, 'VER_COSTOS', 'Costos', N'listar', 'DENEGADO',
                CASE WHEN DB_NAME() LIKE '%[_]DEMO' THEN 'DEMO' ELSE 'REAL' END, N'Falta el permiso VER_COSTOS.');
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @mes IS NOT NULL SET @mes = DATEFROMPARTS(YEAR(@mes), MONTH(@mes), 1);

    SELECT t.planta_id, c.codigo AS franja, t.desde, t.hasta, t.cop_kwh, t.fuente, t.es_estimado
    FROM dbo.TarifasEnergia t JOIN dbo.CatalogosValores c ON c.valor_id = t.franja_valor_id
    WHERE @planta_id IS NULL OR t.planta_id = @planta_id ORDER BY t.planta_id, c.codigo, t.desde;

    SELECT x.producto_id, x.formato_id, c.codigo AS calidad, x.desde, x.hasta, x.cop_m2, x.fuente, x.es_estimado
    FROM dbo.PreciosProducto x JOIN dbo.CatalogosValores c ON c.valor_id = x.calidad_valor_id
    WHERE @planta_id IS NULL OR x.planta_id = @planta_id OR x.planta_id IS NULL ORDER BY x.producto_id, x.formato_id, c.orden, x.desde;

    SELECT c.codigo AS concepto, x.desde, x.hasta, x.valor_cop, x.valor_min_cop, x.valor_max_cop, x.fuente, x.es_estimado
    FROM dbo.CostosUnitarios x JOIN dbo.CatalogosValores c ON c.valor_id = x.concepto_valor_id
    WHERE @planta_id IS NULL OR x.planta_id = @planta_id OR x.planta_id IS NULL ORDER BY c.codigo, x.desde;

    SELECT x.repuesto_id, r.codigo, x.desde, x.hasta, x.cop_unidad, x.fuente
    FROM dbo.PreciosRepuesto x JOIN dbo.Repuestos r ON r.repuesto_id = x.repuesto_id
    WHERE @planta_id IS NULL OR x.planta_id = @planta_id OR x.planta_id IS NULL ORDER BY r.codigo, x.desde;

    SELECT v.mes, v.linea_codigo, paros = COUNT(*), minutos = SUM(v.minutos), m2_perdidos = SUM(v.m2_perdidos), cop = SUM(v.cop)
    FROM dbo.vw_CostoOportunidad v
    WHERE (@mes IS NULL OR v.mes = @mes) AND (@planta_id IS NULL OR v.planta_id = @planta_id)
    GROUP BY v.mes, v.linea_codigo ORDER BY v.mes, v.linea_codigo;
END
GO
