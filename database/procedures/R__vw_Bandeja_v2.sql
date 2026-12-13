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
-- R__vw_Bandeja_v2.sql  (F07, esquema v2; version de dbo.vw_Bandeja de V032)
-- ESCRITA, SIN APLICAR. Una fila por caso de la Bandeja. Mismas columnas y tipos de caso que la vista vieja; las columnas de llave cambian de guid a numero:
--   planta_id -> planta_num (tinyint), linea_id -> sistema_id (smallint), caja_id -> caja_num (smallint), equipo_id -> equipo_num (smallint). caso_id sigue siendo texto
--   (cambio_num, paro_id, evento_red_id, sesion_id y equipo_num en texto; antes guid).
-- Fuentes: v2.CambiosEstado (CAMBIO_ESTADO / ADVERTENCIA y, nuevos, LECTURAS_SIN_IDENTIFICAR = tipo LECT_SIN_IDENT y CONTROL_RESUMEN; REEMPLAZADO no se muestra),
--   v2.Paros, v2.EventosRed (ENERGIA -> CORTE_ENERGIA o NODO_SIN_SENAL segun la clase; TENSION -> BAJON_TENSION; WIFI -> NODO_SIN_SENAL), v2.SesionesMarcha
--   (SESION_HUERFANA), v2.Equipos con revisar_antes_uso (REVISAR_ANTES_USO). AvisosLecturasSinIdentificar ya no existe: vive en CambiosEstado (LECT_SIN_IDENT: caja,
--   inversor e inversor2 del par del CERO doble, desde/hasta, ventanas, modo_detectado AUXILIAR / DESOCUPANDO / OPERACION; CERRADO = RESUELTO con resuelto_en).
--   Solo sonda (CERO parado) no genera aviso, por eso no hay fila.
-- Filtro por area: la vista vieja no filtraba por UsuarioAreas; el filtro por v2.Permisos.seccion (sin area no ve nada, ADMINISTRADOR ve todo) lo aplica el backend con
--   dbo.sp_vx_permiso_seccion_verificar_v2 sobre sistema_id -> Sistemas.seccion_id.
-- REVERSA: DROP VIEW dbo.vw_Bandeja_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_Bandeja_v2
AS
-- Avisos de v2.CambiosEstado (advertencias, avisos de V013, lecturas sin identificar y control del resumen)
SELECT CAST(CASE WHEN c.tipo = 'LECT_SIN_IDENT' THEN 'LECTURAS_SIN_IDENTIFICAR'
                 WHEN c.tipo = 'CONTROL_RESUMEN' THEN 'CONTROL_RESUMEN'
                 WHEN c.advertencia_valor_id IS NOT NULL THEN 'ADVERTENCIA'
                 ELSE 'CAMBIO_ESTADO' END AS VARCHAR(30)) AS tipo,
       CAST(c.cambio_num AS VARCHAR(40))                  AS caso_id,
       CAST(sc.planta_num AS TINYINT)                     AS planta_num,
       CAST(ss.sistema_id AS SMALLINT)                    AS sistema_id,
       CAST(cj.caja_num AS SMALLINT)                      AS caja_num,
       CAST(c.equipo_num AS SMALLINT)                     AS equipo_num,
       CAST(CASE WHEN c.tipo = 'LECT_SIN_IDENT' THEN c.desde ELSE c.detectado_en END AS DATETIME2(3)) AS instante,
       CAST(CASE WHEN c.tipo = 'LECT_SIN_IDENT' AND c.estado = 'CERRADO' THEN c.hasta END AS DATETIME2(3)) AS fin,
       c.causa_id,
       CAST(NULL AS SMALLINT)                             AS causa_sugerida_id,
       CAST(CASE WHEN c.estado = 'PENDIENTE' THEN 'PENDIENTE' ELSE 'RESUELTO' END AS VARCHAR(10)) AS estado,
       c.clasificado_usuario_id                           AS resuelto_por,
       CAST(CASE WHEN c.tipo = 'LECT_SIN_IDENT' THEN c.resuelto_en ELSE c.clasificado_en END AS DATETIME2(3)) AS resuelto_en,
       CAST(CASE WHEN c.tipo = 'LECT_SIN_IDENT'
                 THEN CONCAT(N'Inversor ', c.inversor_num, ISNULL(CONCAT(N' y ', c.inversor2_num), N''), N' de la caja ', cj.codigo, N': ', c.ventanas,
                             N' ventanas sin sonda', ISNULL(CONCAT(N' (', c.modo_detectado, N')'), N''))
                 ELSE ISNULL(c.detalle, c.tipo) END AS NVARCHAR(300)) AS detalle
FROM v2.CambiosEstado c
LEFT JOIN v2.Equipos eq ON eq.equipo_num = c.equipo_num
LEFT JOIN v2.Inversores iv ON iv.inversor_num = c.inversor_num
LEFT JOIN v2.Cajas cj ON cj.caja_num = COALESCE(c.caja_num, iv.caja_num)
LEFT JOIN v2.Sistemas ss ON ss.sistema_id = COALESCE(cj.sistema_id, eq.sistema_id)
LEFT JOIN v2.Secciones sc ON sc.seccion_id = ss.seccion_id
WHERE c.tipo <> 'REEMPLAZADO'
UNION ALL
-- Paros
SELECT 'PARO', CAST(p.paro_id AS VARCHAR(40)),
       p.planta_num, p.sistema_id, p.caja_num, p.equipo_num,
       CAST(p.inicio AS DATETIME2(3)), CAST(p.fin AS DATETIME2(3)),
       p.causa_id, p.causa_sugerida_id,
       CASE WHEN p.estado = 'PROPUESTO' THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       p.clasificado_por, CAST(p.clasificado_en AS DATETIME2(3)),
       CAST(ISNULL(p.nota, p.alcance) AS NVARCHAR(300))
FROM v2.Paros p
UNION ALL
-- Eventos de red: interrupciones de energia, bajones de tension y Wi-Fi
SELECT CASE WHEN r.tipo = 'TENSION' THEN 'BAJON_TENSION'
            WHEN r.tipo = 'WIFI' OR r.clase IN ('RED_LOCAL', 'FALLA_NODO', 'SIN_DATOS') THEN 'NODO_SIN_SENAL'
            ELSE 'CORTE_ENERGIA' END,
       CAST(r.evento_red_id AS VARCHAR(40)),
       r.planta_num, r.sistema_id, r.caja_num, CAST(NULL AS SMALLINT),
       CAST(r.inicio AS DATETIME2(3)), CAST(r.fin AS DATETIME2(3)),
       r.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN r.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       r.resuelto_por, CAST(r.resuelto_en AS DATETIME2(3)),
       CAST(CASE WHEN r.tipo = 'ENERGIA' THEN CONCAT(r.clase, N' / ', r.alcance)
                 WHEN r.tipo = 'TENSION' THEN CONCAT(ISNULL(r.origen_deteccion, N'TENSION'), N' / ', r.alcance)
                 ELSE CONCAT(N'WIFI / ', r.alcance) END AS NVARCHAR(300))
FROM v2.EventosRed r
UNION ALL
-- Sesiones de marcha sin dueno (y las ya resueltas a mano)
SELECT 'SESION_HUERFANA', CAST(s.sesion_id AS VARCHAR(40)),
       sc2.planta_num, ss2.sistema_id, cj2.caja_num, s.equipo_num,
       CAST(s.inicio AS DATETIME2(3)), CAST(s.fin AS DATETIME2(3)),
       s.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN s.estado = 'HUERFANA' AND s.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       ISNULL(s.resuelto_por, s.asociada_por), CAST(s.resuelto_en AS DATETIME2(3)),
       CAST(ISNULL(s.asociada_nota, s.estado) AS NVARCHAR(300))
FROM v2.SesionesMarcha s
LEFT JOIN v2.Equipos eq2 ON eq2.equipo_num = s.equipo_num
LEFT JOIN v2.Inversores iv2 ON iv2.inversor_num = s.inversor_num
LEFT JOIN v2.Cajas cj2 ON cj2.caja_num = iv2.caja_num
LEFT JOIN v2.Sistemas ss2 ON ss2.sistema_id = COALESCE(cj2.sistema_id, eq2.sistema_id)
LEFT JOIN v2.Secciones sc2 ON sc2.seccion_id = ss2.seccion_id
WHERE s.estado IN ('HUERFANA', 'ASOCIADA_A_MANO', 'DESCARTADA')
UNION ALL
-- CEROS marcados "revisar antes de usar"
SELECT 'REVISAR_ANTES_USO', CAST(q.equipo_num AS VARCHAR(40)),
       sc3.planta_num, q.sistema_id, CAST(NULL AS SMALLINT), q.equipo_num,
       CAST(q.revisar_desde AS DATETIME2(3)), CAST(NULL AS DATETIME2(3)),
       CAST(NULL AS SMALLINT), CAST(NULL AS SMALLINT),
       'PENDIENTE', CAST(NULL AS UNIQUEIDENTIFIER), CAST(NULL AS DATETIME2(3)),
       CAST(N'Revisar antes de usar' AS NVARCHAR(300))
FROM v2.Equipos q
LEFT JOIN v2.Sistemas ss3 ON ss3.sistema_id = q.sistema_id
LEFT JOIN v2.Secciones sc3 ON sc3.seccion_id = ss3.seccion_id
WHERE q.revisar_antes_uso = 1;
GO
