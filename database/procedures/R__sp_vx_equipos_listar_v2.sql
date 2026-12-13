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
-- R__sp_vx_equipos_listar_v2.sql  (F07, esquema v2; version de R__sp_vx_equipos_listar.sql)
-- ESCRITA, SIN APLICAR. CEROS activos (grupo CERO) con al menos una lectura y el sistema, caja y toma donde estan conectados hoy (v2.MovimientosEquipo vigente con inversor ->
-- v2.Inversores -> v2.Cajas). Alimenta el arbol del dashboard (GET /api/equipos). Solo lectura. Los disponibles (sin toma vigente) se incluyen aunque no tengan lecturas.
-- Una fila por CERO: un CERO DOBLE ocupa dos inversores y muestra la de menor sistema/caja/posicion.
-- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id UNIQUEIDENTIFIER (regla 12/12: solo los equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos;
--   sin area ninguno; por sp_vx_permiso_seccion_verificar_v2).
-- Resultado: columna linea -> sistema (codigo del sistema); toma = posicion del inversor en su caja; columnas al final: equipo_num, perfil (v2.TiposEquipo.codigo), rol
--   (vigente), lugar (codigo de ubicacion, vw_EquipoLugarVigente_v2), tiene_postdata, y NUEVAS inversor_num, sistema_id. El EXISTS de lecturas usa v2.LecturasInversor5min (la tabla Mediciones ya no existe).
-- Requiere R__vw_EquipoLugarVigente_v2.sql y R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_equipos_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_equipos_listar_v2
    @actor_id UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ver TABLE (seccion_id TINYINT PRIMARY KEY, codigo VARCHAR(60) NULL, nombre NVARCHAR(400) NULL, puede_ver BIT NOT NULL, motivo VARCHAR(20) NOT NULL);
    INSERT INTO @ver (seccion_id, codigo, nombre, puede_ver, motivo) EXEC dbo.sp_vx_permiso_seccion_verificar_v2 @actor_id;
    DECLARE @admin BIT = CASE WHEN EXISTS (SELECT 1 FROM @ver WHERE motivo = 'ADMIN') THEN 1 ELSE 0 END;
    -- Equipos que el usuario puede ver: por la seccion del sistema del equipo, de su caja (inversor) o de su ubicacion; ADMINISTRADOR todos; sin area ninguno
    DECLARE @eq TABLE (equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @eq (equipo_num)
    SELECT e.equipo_num
    FROM v2.Equipos e
    OUTER APPLY (SELECT TOP (1) COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) AS seccion_id
                 FROM (SELECT 1 AS x) d
                 LEFT JOIN v2.Sistemas sy ON sy.sistema_id = e.sistema_id
                 LEFT JOIN v2.MovimientosEquipo mv ON mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
                 LEFT JOIN v2.Ubicaciones ub ON ub.ubicacion_id = mv.ubicacion_id
                 LEFT JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
                 LEFT JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
                 LEFT JOIN v2.Sistemas sc2 ON sc2.sistema_id = cj.sistema_id
                 ORDER BY CASE WHEN COALESCE(sy.seccion_id, ub.seccion_id, sc2.seccion_id) IS NULL THEN 1 ELSE 0 END) sec
    WHERE @admin = 1 OR EXISTS (SELECT 1 FROM @ver v WHERE v.puede_ver = 1 AND v.seccion_id = sec.seccion_id);

    SELECT e.codigo, e.nombre, t.sistema_codigo AS sistema, t.caja_codigo AS caja, t.posicion_en_caja AS toma,
           CAST(CASE WHEN t.inversor_num IS NULL THEN 1 ELSE 0 END AS bit) AS disponible,
           e.equipo_num, p.codigo AS perfil, rl.rol, lv.ubicacion_codigo AS lugar, e.tiene_postdata,
           t.inversor_num, t.sistema_id
    FROM v2.Equipos e
    JOIN v2.TiposEquipo p ON p.tipo_equipo_num = e.tipo_equipo_num AND p.grupo = 'CERO'
    JOIN @eq q ON q.equipo_num = e.equipo_num
    OUTER APPLY (SELECT TOP (1) iv.inversor_num, iv.posicion_en_caja, cj.codigo AS caja_codigo, cj.sistema_id, sy1.codigo AS sistema_codigo
                 FROM v2.MovimientosEquipo mv
                 JOIN v2.Inversores iv ON iv.inversor_num = mv.inversor_num
                 JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num
                 JOIN v2.Sistemas sy1 ON sy1.sistema_id = cj.sistema_id
                 WHERE mv.equipo_num = e.equipo_num AND mv.hasta IS NULL
                 ORDER BY sy1.codigo, cj.posicion, iv.posicion_en_caja) t
    LEFT JOIN v2.AsignacionesEquipo rl ON rl.equipo_num = e.equipo_num AND rl.hasta IS NULL AND rl.sistema_id IS NOT NULL
    LEFT JOIN dbo.vw_EquipoLugarVigente_v2 lv ON lv.equipo_num = e.equipo_num
    WHERE e.activo = 1
      AND (t.inversor_num IS NULL
           OR EXISTS (SELECT 1 FROM v2.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num))
    ORDER BY e.codigo, t.caja_codigo, t.posicion_en_caja;
END
GO
