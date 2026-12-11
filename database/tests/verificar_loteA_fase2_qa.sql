SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- verificar_loteA_fase2_qa.sql   (agente 13 QA, independiente; escrito desde los requisitos y el esquema, sin leer los guiones de minado)
-- Verificador del lote A de la linea 2 (L2-2607-01, 01/07/2026 19:05 - 21/07/2026 13:00 UTC) y de la V039, solo en VERTEX_PRUEBA.
--   Partes 1-6: SOLO SELECT sobre los datos reales (nada se escribe). Horas en UTC.
--   Parte 7 (V039): datos SINTETICOS de enero de 2027 (posterior a todo dato real; ultima lectura real 21/07/2026) en CEROS sin lecturas reales
--     (CERO-002 a CERO-018: equipo_num 154-161, 163-168 y 170); cada grupo corre dentro de BEGIN TRAN ... ROLLBACK (nada queda escrito).
-- Salida: OK / FALLO / INFO por prueba con detalle (esperado vs obtenido). Al final un resumen y error 51000 si alguna prueba falla.
--   INFO = dato informativo o caso ambiguo (no cuenta como FALLO).
-- Supuestos (requisito ambiguo):
--   * Horas por reloj = suma, por instante distinto, del MAX(seg_marcha) de las tomas del CERO / 3600 (un instante cuenta una vez aunque haya dos
--     inversores); se compara con ResultadosIndividuales (tolerancia 0,001 h) y, aparte, con instantes distintos con marcha x 300 s (tolerancia 0,05 h).
--   * Energia: el medidor MED-L2 mide toda la linea, asi que no puede marcar MENOS que la suma de kWh de los inversores de la linea (FALLO);
--     la diferencia en % se informa como INFO.
--   * "9 tramos para 10 CEROS": se interpreta como las filas de EstadoTramos (la cache de estados); se lista que CEROS no tienen y por que.
--   * sp_vx_resumen_estados devuelve varios conjuntos de resultados y no se puede capturar con INSERT ... EXEC: su salida se imprime solo si
--     @mostrar_resumen = 1 (parte 7.4) y se revisa a ojo; la regla se prueba por la cache que escribe sp_vx_estados_recalcular.
--   * sp_vx_cambios_estado_detectar devuelve una fila de resumen por llamada (se imprime; no se captura por su llamada anidada).
-- Requiere V039 aplicada. NO deja nada escrito (partes 1-6 solo leen; parte 7 con ROLLBACK).
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(500), st VARCHAR(5), d NVARCHAR(MAX));
DECLARE @mostrar_resumen BIT = 1;      -- 1 = imprime la salida de sp_vx_resumen_estados del CERO con postura (parte 7.4)
DECLARE @ini DATETIME2(3) = '2026-07-01T19:05:00', @fin DATETIME2(3) = '2026-07-21T13:00:00';
DECLARE @L2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE codigo = 'L2');
DECLARE @lote INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01');
DECLARE @n_inst INT = DATEDIFF(MINUTE, @ini, @fin) / 5 + 1;
DECLARE @s NVARCHAR(MAX), @s2 NVARCHAR(MAX), @x INT, @y INT, @z INT;

-- Los 10 CEROS del lote: 5 en marcha (M) y 5 apagados (A) con la fecha esperada de su ciclo en el banco
DECLARE @cero TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, equipo_num SMALLINT NOT NULL, codigo VARCHAR(30) NOT NULL, grupo CHAR(1) NOT NULL, fecha_esp DATE NULL);
INSERT @cero (equipo_id, equipo_num, codigo, grupo, fecha_esp)
SELECT e.equipo_id, e.equipo_num, e.codigo, v.grupo, CAST(v.f AS DATE)
FROM (VALUES ('CERO-010', 'M', NULL), ('CERO-033', 'M', NULL), ('CERO-053', 'M', NULL), ('CERO-056', 'M', NULL), ('CERO-060', 'M', NULL),
             ('CERO-058', 'A', '2026-07-04'), ('CERO-039', 'A', '2026-07-07'), ('CERO-029', 'A', '2026-07-10'),
             ('CERO-069', 'A', '2026-07-13'), ('CERO-021', 'A', '2026-07-17')) v (codigo, grupo, f)
JOIN dbo.Equipos e ON e.codigo = v.codigo;

-- Lecturas de cada CERO (agrupadas por instante: un instante cuenta una vez aunque haya dos tomas/inversores)
DECLARE @h TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, codigo VARCHAR(30), grupo CHAR(1), filas INT, inst INT, mn DATETIME2(3), mx DATETIME2(3),
                  fuera INT, tomas INT, h_max DECIMAL(18, 6), h_cnt DECIMAL(18, 6), h_ing DECIMAL(18, 6), kwh DECIMAL(18, 6));
INSERT @h
SELECT c.equipo_id, c.codigo, c.grupo, ISNULL(g.filas, 0), ISNULL(g.inst, 0), g.mn, g.mx, ISNULL(g.fuera, 0), ISNULL(t.tomas, 0),
       ISNULL(g.h_max, 0), ISNULL(g.h_cnt, 0), ISNULL(g.h_ing, 0), ISNULL(g.kwh, 0)
FROM @cero c
OUTER APPLY (SELECT SUM(x.n) AS filas, COUNT(*) AS inst, MIN(x.instante) AS mn, MAX(x.instante) AS mx,
                    SUM(CASE WHEN x.instante < @ini OR x.instante > @fin THEN 1 ELSE 0 END) AS fuera,
                    SUM(CAST(x.s AS DECIMAL(18, 6))) / 3600.0 AS h_max,
                    SUM(CASE WHEN x.s > 0 THEN 300 ELSE 0 END) / 3600.0 AS h_cnt,
                    SUM(CAST(x.stot AS DECIMAL(18, 6))) / 3600.0 AS h_ing,
                    SUM(CAST(x.wh AS DECIMAL(18, 6))) / 1000.0 AS kwh
             FROM (SELECT l.instante, COUNT(*) AS n, MAX(CAST(l.seg_marcha AS INT)) AS s, SUM(CAST(l.seg_marcha AS INT)) AS stot,
                          SUM(CAST(ISNULL(l.energia_wh, 0) AS DECIMAL(18, 6))) AS wh
                   FROM dbo.LecturasInversor5min l WHERE l.equipo_num = c.equipo_num GROUP BY l.instante) x) g
OUTER APPLY (SELECT COUNT(DISTINCT l.toma_num) AS tomas FROM dbo.LecturasInversor5min l WHERE l.equipo_num = c.equipo_num) t;

-- ============================================================================================================
-- 0) Base, lote y los 10 CEROS
-- ============================================================================================================
INSERT @r (n, st, d)
SELECT N'0a) Lote L2-2607-01: existe, linea 2, TERMINADO, inicio_real 01/07 19:05 y fin_real 21/07 13:00 (UTC)',
       CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @lote AND linea_id = @L2 AND estado = 'TERMINADO' AND inicio_real = @ini AND fin_real = @fin)
            THEN 'OK' ELSE 'FALLO' END,
       ISNULL((SELECT CONCAT(N'estado=', estado, N' inicio_real=', CONVERT(VARCHAR(19), inicio_real, 120), N' fin_real=', CONVERT(VARCHAR(19), fin_real, 120))
               FROM dbo.ProduccionLotes WHERE lote_id = @lote), N'el lote no existe');
INSERT @r (n, st, d)
SELECT N'0b) Los 10 CEROS existen (5 en marcha: 010, 033, 053, 056, 060; 5 apagados: 058, 039, 029, 069, 021)',
       CASE WHEN (SELECT COUNT(*) FROM @cero) = 10 AND (SELECT COUNT(*) FROM @cero WHERE grupo = 'M') = 5 AND (SELECT COUNT(*) FROM @cero WHERE grupo = 'A') = 5
            THEN 'OK' ELSE 'FALLO' END,
       CONCAT(N'esperado 10 (5+5) obtenido ', (SELECT COUNT(*) FROM @cero), N' (', (SELECT COUNT(*) FROM @cero WHERE grupo = 'M'), N'+', (SELECT COUNT(*) FROM @cero WHERE grupo = 'A'), N')');

-- ============================================================================================================
-- 1) Tablas llenas y coherentes
-- ============================================================================================================
-- 1a ResultadosIndividuales
SET @x = (SELECT COUNT(*) FROM dbo.ResultadosIndividuales WHERE tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND is_current = 1 AND equipo_id IN (SELECT equipo_id FROM @cero WHERE grupo = 'M'));
SET @y = (SELECT COUNT(*) FROM dbo.ResultadosIndividuales WHERE tipo_resultado = 'HORAS_CICLO' AND is_current = 1
          AND motor_id IN (SELECT k.motor_id FROM dbo.ContadoresCicloMotor k WHERE k.activo = 1 AND k.equipo_id IN (SELECT equipo_id FROM @cero WHERE grupo = 'A')));
SET @z = (SELECT COUNT(*) FROM dbo.ResultadosIndividuales);
INSERT @r (n, st, d) VALUES (N'1a) ResultadosIndividuales: 5 HORAS_EQUIPO_AGREGADO (en marcha) + 5 HORAS_CICLO (apagados), todos vigentes',
    CASE WHEN @x = 5 AND @y = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 5 + 5 obtenido ', @x, N' + ', @y, N' (filas totales en la tabla: ', @z, N')'));
-- 1b ContadoresCicloMotor
SELECT @x = COUNT(*) FROM @cero c WHERE c.grupo = 'A'
  AND (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor k
       WHERE k.equipo_id = c.equipo_id AND k.activo = 1 AND k.fin_ciclo IS NULL AND k.ciclo_numero = 1 AND k.horas_acumuladas = 0
         AND k.inicio_ciclo = (SELECT TOP 1 i.fecha_corte_ciclo FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = c.equipo_id AND i.reinicia_ciclo = 1 ORDER BY i.fecha_inicio)) = 1;
SET @y = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor WHERE activo = 1 AND equipo_id IN (SELECT equipo_id FROM @cero WHERE grupo = 'M'));
INSERT @r (n, st, d) VALUES (N'1b) ContadoresCicloMotor: cada apagado tiene 1 contador activo, ciclo 1, 0 h, abierto, iniciado en el corte de su mantenimiento',
    CASE WHEN @x = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'apagados conformes ', @x, N' de 5 (contadores activos de los CEROS en marcha: ', @y, N')'));
-- 1c EquipoRolHistorial
SELECT @x = COUNT(*), @y = SUM(CASE WHEN rh.rol = 'PRINCIPAL' AND c.grupo = 'M' THEN 1 ELSE 0 END), @z = SUM(CASE WHEN rh.rol = 'RESERVA' AND c.grupo = 'A' THEN 1 ELSE 0 END)
FROM dbo.EquipoRolHistorial rh JOIN @cero c ON c.equipo_id = rh.equipo_id;
INSERT @r (n, st, d) VALUES (N'1c) EquipoRolHistorial: 10 filas (5 PRINCIPAL = en marcha, 5 RESERVA = apagados), todas de la linea 2 y vigentes',
    CASE WHEN @x = 10 AND @y = 5 AND @z = 5
          AND NOT EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial rh JOIN @cero c ON c.equipo_id = rh.equipo_id WHERE rh.linea_id <> @L2 OR rh.linea_id IS NULL OR rh.hasta IS NOT NULL)
         THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'filas ', @x, N'/10, PRINCIPAL en marcha ', @y, N'/5, RESERVA apagados ', @z, N'/5; filas totales de la tabla ', (SELECT COUNT(*) FROM dbo.EquipoRolHistorial)));
-- 1d Componentes
SET @x = (SELECT COUNT(*) FROM dbo.Componentes);
INSERT @r (n, st, d) VALUES (N'1d) Componentes: 12, todos ACTIVO, con tipo existente y serie unica',
    CASE WHEN @x = 12 AND NOT EXISTS (SELECT 1 FROM dbo.Componentes WHERE estado <> 'ACTIVO')
          AND NOT EXISTS (SELECT 1 FROM dbo.Componentes cp WHERE NOT EXISTS (SELECT 1 FROM dbo.TiposComponente t WHERE t.tipo_componente_id = cp.tipo_componente_id))
          AND (SELECT COUNT(DISTINCT serie) FROM dbo.Componentes) = 12 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'esperado 12 obtenido ', @x, N'; no ACTIVO ', (SELECT COUNT(*) FROM dbo.Componentes WHERE estado <> 'ACTIVO'), N'; series distintas ', (SELECT COUNT(DISTINCT serie) FROM dbo.Componentes)));
-- 1e Precios y costos
SET @x = (SELECT COUNT(*) FROM dbo.PreciosProducto);
SET @y = (SELECT COUNT(*) FROM dbo.CostosUnitarios);
INSERT @r (n, st, d) VALUES (N'1e) Precios (3) y costos (2): conteos, valores no negativos y desde < hasta',
    CASE WHEN @x = 3 AND @y = 2 AND NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto WHERE cop_m2 < 0 OR (hasta IS NOT NULL AND hasta <= desde))
          AND NOT EXISTS (SELECT 1 FROM dbo.CostosUnitarios WHERE valor_cop < 0 OR (hasta IS NOT NULL AND hasta <= desde)) THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'precios esperado 3 obtenido ', @x, N'; costos esperado 2 obtenido ', @y));
INSERT @r (n, st, d)
SELECT N'1e2) Precio pendiente: calidad con cop_m2 = 0 (INFO)', 'INFO',
       ISNULL((SELECT STRING_AGG(CONCAT(N'precio_id=', precio_id, N' cop_m2=', cop_m2, N' (', LEFT(fuente, 40), N')'), N'; ') FROM dbo.PreciosProducto WHERE cop_m2 = 0), N'ninguno');
-- 1f PermisosPestana
SET @x = (SELECT COUNT(*) FROM dbo.PermisosPestana);
SET @y = (SELECT COUNT(DISTINCT usuario_id) FROM dbo.PermisosPestana);
SET @z = (SELECT COUNT(DISTINCT pestana) FROM dbo.PermisosPestana);
INSERT @r (n, st, d) VALUES (N'1f) PermisosPestana: 100 filas = 10 usuarios x 10 pestanas, sin repetidos y con usuario existente',
    CASE WHEN @x = 100 AND @y = 10 AND @z = 10
          AND NOT EXISTS (SELECT 1 FROM dbo.PermisosPestana GROUP BY usuario_id, pestana HAVING COUNT(*) > 1)
          AND NOT EXISTS (SELECT 1 FROM dbo.PermisosPestana p WHERE NOT EXISTS (SELECT 1 FROM dbo.Usuarios u WHERE u.usuario_id = p.usuario_id)) THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'filas ', @x, N'/100, usuarios ', @y, N'/10, pestanas ', @z, N'/10'));
-- 1g Intervenciones
SELECT @x = COUNT(*), @y = SUM(CASE WHEN c.grupo = 'A' THEN 1 ELSE 0 END)
FROM dbo.IntervencionesMantenimiento i LEFT JOIN @cero c ON c.equipo_id = i.equipo_id;
INSERT @r (n, st, d) VALUES (N'1g) IntervencionesMantenimiento: 5 en total, una por apagado, CERRADAS, con fecha_fin y lugar (banco) existente',
    CASE WHEN @x = 5 AND @y = 5 AND (SELECT COUNT(DISTINCT equipo_id) FROM dbo.IntervencionesMantenimiento) = 5
          AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.estado <> 'CERRADA' OR i.fecha_fin IS NULL
                          OR (i.lugar_zona_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Lugares l WHERE l.lugar_id = i.lugar_zona_id))) THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'total ', @x, N'/5, de apagados ', @y, N'/5'));
-- 1h EventosPostura
SELECT @x = COUNT(*), @y = SUM(CASE WHEN p.postura = 'ACOSTADO' AND c.grupo = 'A' THEN 1 ELSE 0 END)
FROM dbo.EventosPostura p LEFT JOIN @cero c ON c.equipo_id = p.equipo_id;
INSERT @r (n, st, d) VALUES (N'1h) EventosPostura: 5 ACOSTADO (uno por apagado), cerrados (inicio < fin) y con angulo valido',
    CASE WHEN @x = 5 AND @y = 5 AND NOT EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE fin IS NULL OR fin <= inicio OR angulo_max_gr > 180) THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'total ', @x, N'/5, ACOSTADO de apagados ', @y, N'/5'));
-- 1i ProduccionLoteEquipo
SELECT @x = COUNT(*), @y = SUM(CASE WHEN c.grupo = 'M' THEN 1 ELSE 0 END)
FROM dbo.ProduccionLoteEquipo p LEFT JOIN @cero c ON c.equipo_id = p.equipo_id WHERE p.lote_id = @lote;
INSERT @r (n, st, d) VALUES (N'1i) ProduccionLoteEquipo: 5 filas del lote (julio 2026, uno por CERO en marcha), linea 2, kWh y segundos > 0, con hash',
    CASE WHEN @x = 5 AND @y = 5 AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo p WHERE p.lote_id = @lote AND (p.mes <> '2026-07-01' OR p.linea_id <> @L2 OR p.kwh <= 0 OR p.seg_marcha <= 0 OR p.hash IS NULL))
         THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'filas del lote ', @x, N'/5, de CEROS en marcha ', @y, N'/5'));
-- 1j UbicacionesActivo, senales de postura y mantenimiento de los apagados: ver seccion 3. Aqui, coherencia general.
SET @s = CONCAT_WS(N'; ',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales r WHERE (r.equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = r.equipo_id))
                    OR (r.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Motores m WHERE m.motor_id = r.motor_id))) THEN N'ResultadosIndividuales' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor k WHERE NOT EXISTS (SELECT 1 FROM dbo.Motores m WHERE m.motor_id = k.motor_id)
                    OR NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'ContadoresCicloMotor' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)
                    OR (k.linea_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Lineas l WHERE l.linea_id = k.linea_id))) THEN N'EquipoRolHistorial' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.UbicacionesActivo u WHERE u.tipo_activo = 'EQUIPO'
                    AND NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE CONVERT(VARCHAR(40), e.equipo_id) = u.activo_id)) THEN N'UbicacionesActivo.activo_id' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE (i.equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = i.equipo_id))
                    OR (i.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Motores m WHERE m.motor_id = i.motor_id))) THEN N'IntervencionesMantenimiento' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoRegistros k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'EstadoRegistros' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoTramos k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'EstadoTramos' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCiclos k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'EstadoCiclos' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCalculo k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'EstadoCalculo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)
                    OR (k.toma_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t WHERE t.toma_id = k.toma_id))) THEN N'CambiosEstado' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)
                    OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.lote_id = k.lote_id)) THEN N'ProduccionLoteEquipo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EventosPostura k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)) THEN N'EventosPostura' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.AsignacionBalizaEquipo k WHERE NOT EXISTS (SELECT 1 FROM dbo.Equipos e WHERE e.equipo_id = k.equipo_id)
                    OR NOT EXISTS (SELECT 1 FROM dbo.Balizas b WHERE b.baliza_id = k.baliza_id)) THEN N'AsignacionBalizaEquipo' END);
INSERT @r (n, st, d) VALUES (N'1j) Claves que apuntan a filas existentes (equipo, motor, linea, lote, toma, baliza) en todas las tablas del lote',
    CASE WHEN ISNULL(@s, N'') = N'' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'tablas con claves huerfanas: ', ISNULL(NULLIF(@s, N''), N'ninguna')));
-- 1k desde < hasta
SET @s = CONCAT_WS(N'; ',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE hasta IS NOT NULL AND hasta <= desde) THEN N'UbicacionesActivo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE fin IS NOT NULL AND fin <= inicio) THEN N'EventosPostura' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE fecha_fin IS NOT NULL AND fecha_fin <= fecha_inicio) THEN N'IntervencionesMantenimiento' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial WHERE hasta IS NOT NULL AND hasta <= desde) THEN N'EquipoRolHistorial' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.PreciosProducto WHERE hasta IS NOT NULL AND hasta <= desde) THEN N'PreciosProducto' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CostosUnitarios WHERE hasta IS NOT NULL AND hasta <= desde) THEN N'CostosUnitarios' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE fin_ciclo IS NOT NULL AND fin_ciclo <= inicio_ciclo) THEN N'ContadoresCicloMotor' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE fin <= inicio) THEN N'EstadoTramos' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.AsignacionBalizaEquipo WHERE hasta IS NOT NULL AND hasta <= desde) THEN N'AsignacionBalizaEquipo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WHERE periodo_hasta <= periodo_desde) THEN N'LecturasMedidorEnergia' END);
INSERT @r (n, st, d) VALUES (N'1k) Vigencias con desde < hasta (estricto) en todas las tablas con rango',
    CASE WHEN ISNULL(@s, N'') = N'' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'tablas con rango invertido o vacio: ', ISNULL(NULLIF(@s, N''), N'ninguna')));
-- 1l sin solapes de vigencias por equipo / activo
SET @s = CONCAT_WS(N'; ',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.UbicacionesActivo a JOIN dbo.UbicacionesActivo b ON a.tipo_activo = b.tipo_activo AND a.activo_id = b.activo_id AND a.ubicacion_id < b.ubicacion_id
                    AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31')) THEN N'UbicacionesActivo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial a JOIN dbo.EquipoRolHistorial b ON a.equipo_id = b.equipo_id AND a.rol_hist_id < b.rol_hist_id
                    AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31')) THEN N'EquipoRolHistorial' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EventosPostura a JOIN dbo.EventosPostura b ON a.equipo_id = b.equipo_id AND a.postura_id < b.postura_id
                    AND a.inicio < ISNULL(b.fin, '9999-12-31') AND b.inicio < ISNULL(a.fin, '9999-12-31')) THEN N'EventosPostura' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor a JOIN dbo.ContadoresCicloMotor b ON a.motor_id = b.motor_id AND a.contador_id < b.contador_id
                    AND a.inicio_ciclo < ISNULL(b.fin_ciclo, '9999-12-31') AND b.inicio_ciclo < ISNULL(a.fin_ciclo, '9999-12-31')) THEN N'ContadoresCicloMotor' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.PreciosProducto a JOIN dbo.PreciosProducto b ON a.precio_id < b.precio_id AND ISNULL(a.producto_id, -1) = ISNULL(b.producto_id, -1)
                    AND ISNULL(a.formato_id, -1) = ISNULL(b.formato_id, -1) AND a.calidad_valor_id = b.calidad_valor_id
                    AND ISNULL(CONVERT(VARCHAR(40), a.planta_id), '') = ISNULL(CONVERT(VARCHAR(40), b.planta_id), '')
                    AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31')) THEN N'PreciosProducto' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.CostosUnitarios a JOIN dbo.CostosUnitarios b ON a.costo_id < b.costo_id AND a.concepto_valor_id = b.concepto_valor_id
                    AND ISNULL(CONVERT(VARCHAR(40), a.planta_id), '') = ISNULL(CONVERT(VARCHAR(40), b.planta_id), '')
                    AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31')) THEN N'CostosUnitarios' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.AsignacionBalizaEquipo a JOIN dbo.AsignacionBalizaEquipo b ON a.equipo_id = b.equipo_id AND a.asig_id < b.asig_id
                    AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31')) THEN N'AsignacionBalizaEquipo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia a JOIN dbo.LecturasMedidorEnergia b ON a.medidor_id = b.medidor_id AND a.periodo_desde < b.periodo_desde
                    AND a.periodo_hasta > b.periodo_desde) THEN N'LecturasMedidorEnergia' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoTramos a JOIN dbo.EstadoTramos b ON a.equipo_id = b.equipo_id AND a.inicio < b.inicio AND a.fin > b.inicio) THEN N'EstadoTramos' END);
INSERT @r (n, st, d) VALUES (N'1l) Sin solapes de vigencias por equipo / activo / motor / medidor (ubicaciones, roles, posturas, contadores, precios, costos, balizas, medidor, tramos)',
    CASE WHEN ISNULL(@s, N'') = N'' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'tablas con solapes: ', ISNULL(NULLIF(@s, N''), N'ninguna')));
-- 1m vigente / is_current unico
SET @s = CONCAT_WS(N'; ',
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales WHERE is_current = 1 GROUP BY COALESCE(equipo_id, motor_id), tipo_resultado HAVING COUNT(*) > 1) THEN N'ResultadosIndividuales.is_current' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE activo = 1 GROUP BY motor_id HAVING COUNT(*) > 1) THEN N'ContadoresCicloMotor.activo por motor' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor WHERE activo = 1 AND equipo_id IN (SELECT equipo_id FROM @cero) GROUP BY equipo_id HAVING COUNT(*) > 1) THEN N'ContadoresCicloMotor.activo por equipo' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE hasta IS NULL GROUP BY tipo_activo, activo_id HAVING COUNT(*) > 1) THEN N'UbicacionesActivo vigente' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial WHERE hasta IS NULL GROUP BY equipo_id HAVING COUNT(*) > 1) THEN N'EquipoRolHistorial vigente' END,
  CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCalculo GROUP BY equipo_id HAVING COUNT(*) > 1) THEN N'EstadoCalculo' END);
INSERT @r (n, st, d) VALUES (N'1m) Un solo vigente / is_current por clave (resultados, contadores, ubicaciones, roles, cache de estados)',
    CASE WHEN ISNULL(@s, N'') = N'' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'claves con mas de un vigente: ', ISNULL(NULLIF(@s, N''), N'ninguna')));

-- ============================================================================================================
-- 2) CEROS en marcha: lecturas completas y SOLO eventos (sin mantenimiento, postura ACOSTADO, traslado ni paro en sus lecturas)
-- ============================================================================================================
SELECT @s = STRING_AGG(CONCAT(codigo, N'=', inst, N' (', CONVERT(VARCHAR(16), mn, 120), N'..', CONVERT(VARCHAR(16), mx, 120), N', fuera ', fuera, N')'), N'; ') FROM @h WHERE grupo = 'M';
INSERT @r (n, st, d) VALUES (N'2a) Cada CERO en marcha tiene todos los instantes de 5 min del lote (sin huecos), de 19:05 a 13:00 y sin lecturas fuera del lote',
    CASE WHEN (SELECT COUNT(*) FROM @h WHERE grupo = 'M' AND inst = @n_inst AND fuera = 0 AND mn = @ini AND mx = @fin) = 5 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'esperado ', @n_inst, N' instantes por CERO; ', @s));
SELECT @s = STRING_AGG(CONCAT(codigo, N': filas ', filas, N', instantes ', inst, N', tomas ', tomas), N'; ') FROM @h WHERE grupo = 'M';
INSERT @r (n, st, d) VALUES (N'2b) CERO-053 es doble (2 tomas, 2 filas por instante); los otros 4 tienen 1 toma y 1 fila por instante',
    CASE WHEN (SELECT COUNT(*) FROM @h WHERE grupo = 'M' AND codigo = 'CERO-053' AND tomas = 2 AND filas = 2 * inst) = 1
          AND (SELECT COUNT(*) FROM @h WHERE grupo = 'M' AND codigo <> 'CERO-053' AND tomas = 1 AND filas = inst) = 4 THEN 'OK' ELSE 'FALLO' END, @s);
SET @x = (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= @ini AND instante <= @fin
          AND (equipo_num IS NULL OR equipo_num NOT IN (SELECT equipo_num FROM @cero WHERE grupo = 'M')));
SET @y = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN @cero c ON c.equipo_num = l.equipo_num
          LEFT JOIN dbo.Tomas t ON t.toma_num = l.toma_num LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id WHERE cj.linea_id IS NULL OR cj.linea_id <> @L2);
INSERT @r (n, st, d) VALUES (N'2c) En el lote solo hay lecturas de los 5 CEROS en marcha (ninguna sin equipo ni de otros) y todas en tomas de la linea 2',
    CASE WHEN @x = 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'lecturas ajenas al grupo en marcha: ', @x, N'; lecturas en tomas de otra linea: ', @y));
-- interferencias (por criterio, para ver cual falla)
SELECT @s = STRING_AGG(CAST(c.codigo AS NVARCHAR(50)), N', ') FROM @cero c WHERE c.grupo = 'M'
  AND EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i
              WHERE (i.equipo_id = c.equipo_id OR i.motor_id IN (SELECT h2.motor_id FROM dbo.EquipoMotorHistorial h2 WHERE h2.equipo_id = c.equipo_id))
                AND CASE WHEN i.retirado_en IS NOT NULL AND i.retirado_en < i.fecha_inicio THEN i.retirado_en ELSE i.fecha_inicio END <= @fin
                AND COALESCE(i.regreso_en, i.fecha_fin, '9999-12-31') >= @ini);
INSERT @r (n, st, d) VALUES (N'2d) CEROS en marcha: ningun mantenimiento (intervencion, retiro o regreso) se solapa con sus lecturas del lote',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS en marcha con mantenimiento solapado: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(c.codigo AS NVARCHAR(50)), N', ') FROM @cero c WHERE c.grupo = 'M'
  AND EXISTS (SELECT 1 FROM dbo.EventosPostura p WHERE p.equipo_id = c.equipo_id AND p.postura = 'ACOSTADO' AND p.inicio <= @fin AND ISNULL(p.fin, '9999-12-31') >= @ini);
INSERT @r (n, st, d) VALUES (N'2e) CEROS en marcha: ninguna postura ACOSTADO se solapa con sus lecturas del lote',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS en marcha con postura ACOSTADO solapada: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(c.codigo AS NVARCHAR(50)), N', ') FROM @cero c WHERE c.grupo = 'M'
  AND EXISTS (SELECT 1 FROM dbo.UbicacionesActivo u WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CONVERT(VARCHAR(40), c.equipo_id)
              AND ((u.desde > @ini AND u.desde <= @fin) OR (u.hasta >= @ini AND u.hasta <= @fin)));
INSERT @r (n, st, d) VALUES (N'2f) CEROS en marcha: ningun traslado ni cambio de ubicacion (UbicacionesActivo) durante sus lecturas del lote',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS en marcha con cambio de ubicacion en el lote: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(c.codigo AS NVARCHAR(50)), N', ') FROM @cero c WHERE c.grupo = 'M'
  AND (EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.equipo_id = c.equipo_id AND p.inicio <= @fin AND ISNULL(p.fin, '9999-12-31') >= @ini)
       OR EXISTS (SELECT 1 FROM dbo.CambiosEstado k WHERE k.equipo_id = c.equipo_id AND k.tipo = 'REEMPLAZADO' AND k.detectado_en >= @ini AND k.detectado_en <= @fin));
INSERT @r (n, st, d) VALUES (N'2g) CEROS en marcha: ningun paro ni relevo (REEMPLAZADO) en el lote',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS en marcha con paro o relevo: ', ISNULL(@s, N'ninguno'), N' (paros totales en la tabla: ', (SELECT COUNT(*) FROM dbo.Paros), N')'));
SELECT @s = STRING_AGG(x.t, N'; ') FROM (
    SELECT CONCAT(c.codigo, N': ', STRING_AGG(CONCAT(e.tipo, N' x', e.n), N', ')) AS t
    FROM @cero c JOIN (SELECT ei.equipo_num, ei.tipo, COUNT(*) AS n FROM dbo.EventosInversor ei GROUP BY ei.equipo_num, ei.tipo) e ON e.equipo_num = c.equipo_num
    WHERE c.grupo = 'M' GROUP BY c.codigo) x;
INSERT @r (n, st, d) VALUES (N'2h) Eventos de inversor de los CEROS en marcha (INFO)', 'INFO', ISNULL(@s, N'sin eventos'));
SELECT @s = STRING_AGG(CONCAT(c.codigo, N'=', ISNULL(ec.primera_marca_txt, N'sin marca')), N'; ')
FROM @cero c OUTER APPLY (SELECT CONVERT(VARCHAR(16), MIN(k.primera_marca), 120) AS primera_marca_txt FROM dbo.EstadoCiclos k WHERE k.equipo_id = c.equipo_id) ec WHERE c.grupo = 'M';
SET @x = (SELECT SUM(CAST(r.marca AS INT)) FROM dbo.EstadoRegistros r WHERE r.equipo_id IN (SELECT equipo_id FROM @cero WHERE grupo = 'M'));
INSERT @r (n, st, d) VALUES (N'2i) Marcas de evento (temperatura / variables del inversor) en los CEROS en marcha: registros marcados y primera marca (INFO)', 'INFO',
    CONCAT(N'registros con marca ', ISNULL(@x, 0), N'; primera marca por CERO: ', @s));

-- ============================================================================================================
-- 3) CEROS apagados: ciclo completo dentro del lote (postura/baliza -> banco -> mantenimiento -> regreso)
-- ============================================================================================================
DECLARE @ap TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, codigo VARCHAR(30), fecha_esp DATE, p_ini DATETIME2(3), p_fin DATETIME2(3), ub_desde DATETIME2(3), ub_hasta DATETIME2(3),
                   ub_lugar VARCHAR(30), ub_fuente VARCHAR(7), i_ini DATETIME2(3), i_fin DATETIME2(3), i_ret DATETIME2(3), i_reg DATETIME2(3), i_estado VARCHAR(20), i_reinicia BIT,
                   ur_desde DATETIME2(3), ur_hasta DATETIME2(3), ur_lugar VARCHAR(30), ur_linea UNIQUEIDENTIFIER, n_ubic INT, n_post INT, n_int INT);
INSERT @ap
SELECT c.equipo_id, c.codigo, c.fecha_esp, p.inicio, p.fin, ub.desde, ub.hasta, ub.lugar, ub.fuente, it.fecha_inicio, it.fecha_fin, it.retirado_en, it.regreso_en, it.estado, it.reinicia_ciclo,
       ur.desde, ur.hasta, ur.lugar, ur.linea_id,
       (SELECT COUNT(*) FROM dbo.UbicacionesActivo u WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CONVERT(VARCHAR(40), c.equipo_id) AND u.desde >= @ini AND u.desde <= @fin),
       (SELECT COUNT(*) FROM dbo.EventosPostura q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento q WHERE q.equipo_id = c.equipo_id)
FROM @cero c
OUTER APPLY (SELECT TOP (1) q.inicio, q.fin FROM dbo.EventosPostura q WHERE q.equipo_id = c.equipo_id AND q.postura = 'ACOSTADO' ORDER BY q.inicio) p
OUTER APPLY (SELECT TOP (1) u.desde, u.hasta, l.codigo AS lugar, u.fuente FROM dbo.UbicacionesActivo u JOIN dbo.Lugares l ON l.lugar_id = u.lugar_id
             WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CONVERT(VARCHAR(40), c.equipo_id) AND l.codigo LIKE 'BANCO%' ORDER BY u.desde) ub
OUTER APPLY (SELECT TOP (1) q.fecha_inicio, q.fecha_fin, q.retirado_en, q.regreso_en, q.estado, q.reinicia_ciclo FROM dbo.IntervencionesMantenimiento q
             WHERE q.equipo_id = c.equipo_id ORDER BY q.fecha_inicio) it
OUTER APPLY (SELECT TOP (1) u.desde, u.hasta, l.codigo AS lugar, l.linea_id FROM dbo.UbicacionesActivo u JOIN dbo.Lugares l ON l.lugar_id = u.lugar_id
             WHERE u.tipo_activo = 'EQUIPO' AND u.activo_id = CONVERT(VARCHAR(40), c.equipo_id) AND l.codigo NOT LIKE 'BANCO%' AND u.desde >= ub.desde ORDER BY u.desde) ur
WHERE c.grupo = 'A';

SET @x = (SELECT COUNT(*) FROM @ap WHERE p_ini IS NOT NULL AND p_fin IS NOT NULL AND ub_desde IS NOT NULL AND i_ini IS NOT NULL AND i_fin IS NOT NULL AND ur_desde IS NOT NULL);
INSERT @r (n, st, d) VALUES (N'3a) Cada apagado tiene las 4 piezas del ciclo: postura ACOSTADO, ubicacion en el banco, intervencion y regreso a la linea',
    CASE WHEN @x = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'apagados completos ', @x, N' de 5'));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap WHERE NOT (p_ini < ub_desde AND ub_desde < i_ini AND i_ini < i_fin AND i_fin < ur_desde);
INSERT @r (n, st, d) VALUES (N'3b) Orden cronologico estricto por CERO: postura acostado < ubicacion banco < inicio mantenimiento < fin mantenimiento < regreso',
    CASE WHEN @s IS NULL AND (SELECT COUNT(*) FROM @ap) = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS fuera de orden: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap
 WHERE NOT (p_ini >= @ini AND p_fin <= @fin AND ub_desde >= @ini AND ur_desde <= @fin AND i_ini >= @ini AND i_fin <= @fin AND ISNULL(i_ret, i_ini) >= @ini AND ISNULL(i_reg, i_fin) <= @fin);
INSERT @r (n, st, d) VALUES (N'3c) Todo el ciclo de cada apagado cae DENTRO del lote (01/07 19:05 - 21/07 13:00)',
    CASE WHEN @s IS NULL AND (SELECT COUNT(*) FROM @ap) = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS con piezas fuera del lote: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CONCAT(codigo, N' esperado ', CONVERT(VARCHAR(10), fecha_esp, 120), N' postura ', CONVERT(VARCHAR(10), p_ini, 120), N' banco ', CONVERT(VARCHAR(10), ub_desde, 120),
                              N' mant ', CONVERT(VARCHAR(10), i_ini, 120)), N'; ') FROM @ap;
INSERT @r (n, st, d) VALUES (N'3d) Fecha del ciclo: 058 el 04/07, 039 el 07/07, 029 el 10/07, 069 el 13/07, 021 el 17/07 (postura, banco y mantenimiento ese dia)',
    CASE WHEN (SELECT COUNT(*) FROM @ap WHERE CAST(p_ini AS DATE) = fecha_esp AND CAST(ub_desde AS DATE) = fecha_esp AND CAST(i_ini AS DATE) = fecha_esp) = 5 THEN 'OK' ELSE 'FALLO' END, @s);
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N' > ') WITHIN GROUP (ORDER BY i_ini) FROM @ap;
INSERT @r (n, st, d) VALUES (N'3e) Los 5 ciclos van en secuencia 058 > 039 > 029 > 069 > 021 (uno despues del otro)',
    CASE WHEN @s = N'CERO-058 > CERO-039 > CERO-029 > CERO-069 > CERO-021' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'orden obtenido: ', @s));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap WHERE NOT (ub_lugar LIKE 'BANCO%' AND ub_fuente = 'BALIZA' AND ur_lugar = 'LINEA_2' AND ur_linea = @L2 AND ur_hasta IS NULL AND ub_hasta = ur_desde);
INSERT @r (n, st, d) VALUES (N'3f) Ubicaciones: banco por BALIZA y regreso a LINEA_2 (linea 2) vigente, sin hueco entre ambas (hasta del banco = desde del regreso)',
    CASE WHEN @s IS NULL AND (SELECT COUNT(*) FROM @ap) = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS con ubicaciones incoherentes: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap
 WHERE NOT (i_estado = 'CERRADA' AND i_reinicia = 1 AND i_ret IS NOT NULL AND i_ret >= p_ini AND i_ret <= i_ini AND i_reg IS NOT NULL AND i_reg >= i_fin);
INSERT @r (n, st, d) VALUES (N'3g) Intervencion: CERRADA, reinicia ciclo, retirada del equipo entre la postura y el inicio, regreso despues del fin',
    CASE WHEN @s IS NULL AND (SELECT COUNT(*) FROM @ap) = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS con intervencion incoherente: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap WHERE n_ubic <> 2 OR n_post <> 1 OR n_int <> 1;
INSERT @r (n, st, d) VALUES (N'3h) Un solo ciclo por apagado en el lote: 2 ubicaciones (banco + regreso), 1 postura y 1 intervencion',
    CASE WHEN @s IS NULL AND (SELECT COUNT(*) FROM @ap) = 5 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'CEROS con mas o menos piezas: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(c.codigo AS NVARCHAR(50)), N', ') FROM @h c WHERE c.grupo = 'A' AND (c.filas <> 0 OR EXISTS (SELECT 1 FROM dbo.EstadoRegistros r WHERE r.equipo_id = c.equipo_id));
INSERT @r (n, st, d) VALUES (N'3i) Los apagados no tienen lecturas ni registros de estado (estan apagados / en banco durante todo el lote)',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'apagados con lecturas o registros: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @ap WHERE NOT (p_ini <= i_ini AND p_fin >= i_fin AND p_fin <= ur_desde);
INSERT @r (n, st, d) VALUES (N'3j) La postura acostado cubre todo el mantenimiento y termina antes (o al) regreso (si no, INFO)',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'INFO' END, CONCAT(N'CEROS cuya postura no cubre el mantenimiento: ', ISNULL(@s, N'ninguno')));
SELECT @s = STRING_AGG(CONCAT(a.codigo, N': ', CONVERT(VARCHAR(16), a.p_ini, 120), N' postura, ', CONVERT(VARCHAR(16), a.ub_desde, 120), N' banco, ', CONVERT(VARCHAR(16), a.i_ini, 120), N'-',
                              CONVERT(VARCHAR(16), a.i_fin, 120), N' mant, ', CONVERT(VARCHAR(16), a.ur_desde, 120), N' regreso'), N' | ') WITHIN GROUP (ORDER BY a.i_ini) FROM @ap a;
INSERT @r (n, st, d) VALUES (N'3k) Linea de tiempo de los 5 ciclos (INFO)', 'INFO', @s);

-- ============================================================================================================
-- 4) Horas por reloj
-- ============================================================================================================
DECLARE @ri TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, n INT, valor DECIMAL(18, 6), ps DATETIME2(3), pe DATETIME2(3), unidad VARCHAR(10), conf VARCHAR(20));
INSERT @ri
SELECT c.equipo_id, COUNT(r.resultado_id), MAX(r.valor), MIN(r.period_start), MAX(r.period_end), MAX(r.unidad), MAX(r.estado_confianza)
FROM @cero c LEFT JOIN dbo.ResultadosIndividuales r ON r.equipo_id = c.equipo_id AND r.tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND r.is_current = 1
WHERE c.grupo = 'M' GROUP BY c.equipo_id;
DECLARE @rc TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, motor_id UNIQUEIDENTIFIER, inicio_ciclo DATETIME2(3), n INT, valor DECIMAL(18, 6), ps DATETIME2(3), pe DATETIME2(3), unidad VARCHAR(10));
INSERT @rc
SELECT c.equipo_id, k.motor_id, k.inicio_ciclo, COUNT(r.resultado_id), MAX(r.valor), MIN(r.period_start), MAX(r.period_end), MAX(r.unidad)
FROM @cero c LEFT JOIN dbo.ContadoresCicloMotor k ON k.equipo_id = c.equipo_id AND k.activo = 1
LEFT JOIN dbo.ResultadosIndividuales r ON r.motor_id = k.motor_id AND r.tipo_resultado = 'HORAS_CICLO' AND r.is_current = 1
WHERE c.grupo = 'A' GROUP BY c.equipo_id, k.motor_id, k.inicio_ciclo;

SELECT @s = STRING_AGG(CONCAT(h.codigo, N'=', ri.valor, N' (recalculado ', h.h_max, N'; por instantes con marcha ', h.h_cnt, N')'), N'; ') FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id;
INSERT @r (n, st, d) VALUES (N'4a) HORAS_EQUIPO_AGREGADO: exactamente 1 vigente por CERO en marcha',
    CASE WHEN (SELECT COUNT(*) FROM @ri WHERE n = 1) = 5 THEN 'OK' ELSE 'FALLO' END, @s);
INSERT @r (n, st, d) VALUES (N'4b) HORAS_EQUIPO_AGREGADO dentro de 473,7 - 474,0 h para los 5 CEROS en marcha',
    CASE WHEN (SELECT COUNT(*) FROM @ri WHERE valor BETWEEN 473.7 AND 474.0) = 5 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'valores: ', (SELECT STRING_AGG(CONCAT(h.codigo, N'=', ri.valor), N'; ') FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id)));
SELECT @s = STRING_AGG(CONCAT(h.codigo, N' guardado ', ri.valor, N' vs recalculado ', h.h_max), N'; ') FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id WHERE ABS(ri.valor - h.h_max) > 0.001;
INSERT @r (n, st, d) VALUES (N'4c) Recalculo independiente (suma por instante distinto del MAX de seg_marcha / 3600) = valor guardado (tolerancia 0,001 h)',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'diferencias: ', ISNULL(@s, N'ninguna')));
SELECT @s = STRING_AGG(CONCAT(h.codigo, N' guardado ', ri.valor, N' vs instantes con marcha x 300 s ', h.h_cnt), N'; ') FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id WHERE ABS(ri.valor - h.h_cnt) > 0.05;
INSERT @r (n, st, d) VALUES (N'4d) Recalculo por conteo de instantes distintos con marcha (x 5 min) = valor guardado (tolerancia 0,05 h)',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'diferencias: ', ISNULL(@s, N'ninguna')));
INSERT @r (n, st, d)
SELECT N'4e) CERO-053 (doble) cuenta una vez: horas = instantes distintos (no el doble de la suma de tomas)',
       CASE WHEN ri.valor BETWEEN 473.7 AND 474.0 AND h.h_ing > 900 AND ABS(ri.valor - h.h_max) <= 0.001 THEN 'OK' ELSE 'FALLO' END,
       CONCAT(N'guardado ', ri.valor, N' h; suma ingenua de las dos tomas ', h.h_ing, N' h (esperado: guardado ~473,9 y suma ingenua ~947)')
FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id WHERE h.codigo = 'CERO-053';
INSERT @r (n, st, d) VALUES (N'4f) El periodo del resultado cubre el lote (period_start <= 19:05 y period_end >= 13:00) y la unidad es HORAS',
    CASE WHEN (SELECT COUNT(*) FROM @ri WHERE ps <= @ini AND pe >= @fin AND unidad = 'HORAS') = 5 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'periodos: ', (SELECT STRING_AGG(CONCAT(h.codigo, N' ', CONVERT(VARCHAR(16), ri.ps, 120), N'..', CONVERT(VARCHAR(16), ri.pe, 120)), N'; ') FROM @ri ri JOIN @h h ON h.equipo_id = ri.equipo_id)));
SELECT @s = STRING_AGG(CONCAT(c.codigo, N'=', ISNULL(CONVERT(VARCHAR(30), rc.valor), N'sin fila'), N' (n=', rc.n, N')'), N'; ') FROM @rc rc JOIN @cero c ON c.equipo_id = rc.equipo_id;
INSERT @r (n, st, d) VALUES (N'4g) HORAS_CICLO = 0 para los 5 apagados (1 vigente cada uno, unidad HORAS)',
    CASE WHEN (SELECT COUNT(*) FROM @rc WHERE n = 1 AND valor = 0 AND unidad = 'HORAS') = 5 THEN 'OK' ELSE 'FALLO' END, @s);
INSERT @r (n, st, d) VALUES (N'4h) Los apagados no tienen HORAS_EQUIPO_AGREGADO y los CEROS en marcha no tienen HORAS_CICLO',
    CASE WHEN NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales r JOIN @cero c ON c.equipo_id = r.equipo_id WHERE c.grupo = 'A' AND r.tipo_resultado = 'HORAS_EQUIPO_AGREGADO')
          AND NOT EXISTS (SELECT 1 FROM dbo.ResultadosIndividuales r JOIN dbo.ContadoresCicloMotor k ON k.motor_id = r.motor_id JOIN @cero c ON c.equipo_id = k.equipo_id
                          WHERE c.grupo = 'M' AND r.tipo_resultado = 'HORAS_CICLO') THEN 'OK' ELSE 'FALLO' END, NULL);
SELECT @s = STRING_AGG(CONCAT(c.codigo, N' periodo ', CONVERT(VARCHAR(16), rc.ps, 120), N'..', CONVERT(VARCHAR(16), rc.pe, 120), N' contador desde ', CONVERT(VARCHAR(16), rc.inicio_ciclo, 120)), N'; ')
FROM @rc rc JOIN @cero c ON c.equipo_id = rc.equipo_id;
INSERT @r (n, st, d) VALUES (N'4i) Periodo de HORAS_CICLO de los apagados frente al inicio de su contador (INFO)',
    CASE WHEN (SELECT COUNT(*) FROM @rc WHERE ps = inicio_ciclo AND pe >= @fin) = 5 THEN 'OK' ELSE 'INFO' END, @s);

-- ============================================================================================================
-- 5) Energia: medidor MED-L2 frente a los inversores de la linea 2; ningun otro medidor en el lote
-- ============================================================================================================
DECLARE @med INT = (SELECT medidor_id FROM dbo.MedidoresEnergia WHERE codigo = 'MED-L2');
DECLARE @kmed DECIMAL(18, 3), @kin DECIMAL(18, 3), @kple DECIMAL(18, 3), @pct DECIMAL(18, 2), @d1 DATE, @d2 DATE;
SELECT @x = COUNT(*), @kmed = SUM(kwh), @d1 = MIN(periodo_desde), @d2 = MAX(periodo_hasta) FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @med;
INSERT @r (n, st, d) VALUES (N'5a) MED-L2 (alcance LINEA, linea 2): 3 lecturas semanales contiguas que cubren 01/07 - 21/07, kWh > 0',
    CASE WHEN @x = 3 AND @d1 = CAST(@ini AS DATE) AND @d2 = CAST(@fin AS DATE)
          AND EXISTS (SELECT 1 FROM dbo.MedidoresEnergia WHERE medidor_id = @med AND alcance = 'LINEA' AND linea_id = @L2)
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia a WHERE a.medidor_id = @med AND a.kwh <= 0)
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia a WHERE a.medidor_id = @med AND a.periodo_desde > @d1
                          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia b WHERE b.medidor_id = @med AND b.periodo_hasta = a.periodo_desde)) THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'lecturas ', @x, N'/3, cobertura ', CONVERT(VARCHAR(10), @d1, 120), N' a ', CONVERT(VARCHAR(10), @d2, 120), N', total medidor ', @kmed, N' kWh; semanas: ',
           (SELECT STRING_AGG(CONCAT(CONVERT(VARCHAR(5), periodo_desde, 110), N'-', CONVERT(VARCHAR(5), periodo_hasta, 110), N'=', kwh), N', ') WITHIN GROUP (ORDER BY periodo_desde)
            FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @med)));
SET @kin = (SELECT SUM(CAST(ISNULL(l.energia_wh, 0) AS DECIMAL(18, 6))) / 1000.0 FROM dbo.LecturasInversor5min l
            JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = t.caja_id
            WHERE cj.linea_id = @L2 AND l.instante >= CAST(@d1 AS DATETIME2(3)) AND l.instante < DATEADD(DAY, 1, CAST(@d2 AS DATETIME2(3))));
SET @pct = CASE WHEN @kin > 0 THEN (@kmed - @kin) * 100.0 / @kin END;
INSERT @r (n, st, d) VALUES (N'5b) Energia: MED-L2 contra la suma de kWh de inversores de la linea 2 en el mismo periodo (FALLO solo si el medidor marca menos que los inversores)',
    CASE WHEN @kmed IS NULL OR @kin IS NULL OR @kmed < @kin THEN 'FALLO' ELSE 'INFO' END,
    CONCAT(N'medidor ', @kmed, N' kWh; inversores ', @kin, N' kWh; diferencia ', @kmed - @kin, N' kWh = ', @pct, N' % sobre los inversores (el medidor ve toda la linea, no solo los CEROS)'));
SET @kple = (SELECT SUM(kwh) FROM dbo.ProduccionLoteEquipo WHERE lote_id = @lote);
SELECT @s = STRING_AGG(CONCAT(h.codigo, N' sello ', p.kwh, N' vs lecturas ', h.kwh), N'; ') FROM dbo.ProduccionLoteEquipo p JOIN @h h ON h.equipo_id = p.equipo_id
 WHERE p.lote_id = @lote AND ABS(p.kwh - h.kwh) > 0.005 * h.kwh;
INSERT @r (n, st, d) VALUES (N'5c) kWh sellados del lote (ProduccionLoteEquipo) ~ 2.435,8 kWh (+-0,5 %) y cada CERO coincide con sus lecturas (+-0,5 %)',
    CASE WHEN @kple BETWEEN 2435.8 * 0.995 AND 2435.8 * 1.005 AND @s IS NULL THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'total sellado ', @kple, N' kWh (esperado ~2435,8); lecturas de los 5 CEROS ', (SELECT SUM(kwh) FROM @h WHERE grupo = 'M'), N' kWh; CEROS con diferencia > 0,5 %: ', ISNULL(@s, N'ninguno')));
SELECT @x = COUNT(*) FROM dbo.LecturasMedidorEnergia l JOIN dbo.MedidoresEnergia m ON m.medidor_id = l.medidor_id
 WHERE m.codigo = 'MED-PLANTA' AND l.periodo_desde <= CAST(@fin AS DATE) AND l.periodo_hasta >= CAST(@ini AS DATE);
INSERT @r (n, st, d) VALUES (N'5d) NO hay ninguna lectura de MED-PLANTA en el periodo del lote',
    CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'lecturas de MED-PLANTA en el periodo: ', @x, N' (en toda la tabla: ',
        (SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia l JOIN dbo.MedidoresEnergia m ON m.medidor_id = l.medidor_id WHERE m.codigo = 'MED-PLANTA'), N')'));
SELECT @s = STRING_AGG(CONCAT(m.codigo, N' x', q.n), N', ') FROM dbo.MedidoresEnergia m
 CROSS APPLY (SELECT COUNT(*) AS n FROM dbo.LecturasMedidorEnergia l WHERE l.medidor_id = m.medidor_id AND l.periodo_desde <= CAST(@fin AS DATE) AND l.periodo_hasta >= CAST(@ini AS DATE)) q
 WHERE m.codigo IN ('MED-L1', 'MED-L3', 'MED-L4', 'MED-L5', 'MED-L6') AND q.n > 0;
INSERT @r (n, st, d) VALUES (N'5e) NO hay lecturas de los medidores de las lineas 1, 3, 4, 5 y 6 en el periodo del lote',
    CASE WHEN @s IS NULL THEN 'OK' ELSE 'FALLO' END, CONCAT(N'medidores con lecturas en el periodo: ', ISNULL(@s, N'ninguno')));

-- ============================================================================================================
-- 6) Estados de los 10 CEROS (cache EstadoRegistros / EstadoTramos / EstadoCiclos / EstadoCalculo) y visibilidad del mantenimiento
-- ============================================================================================================
DECLARE @e TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, codigo VARCHAR(30), grupo CHAR(1), reg INT, tramos INT, ciclos INT, calc INT, mant INT, pend DATETIME2(3),
                  c_pri DATETIME2(3), c_ult DATETIME2(3), param_ok BIT, r_min DATETIME2(3), r_max DATETIME2(3), t_seg BIGINT, t_min DATETIME2(3), t_max DATETIME2(3), solapes INT);
INSERT @e
SELECT c.equipo_id, c.codigo, c.grupo,
       (SELECT COUNT(*) FROM dbo.EstadoRegistros q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.EstadoTramos q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.EstadoCiclos q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.EstadoCalculo q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.EstadoTramos q WHERE q.equipo_id = c.equipo_id AND q.segmento = 'MANTENIMIENTO'),
       k.pendiente_desde, k.primer_registro, k.ultimo_registro,
       CASE WHEN k.parametros = dbo.fn_vx_estados_parametros() THEN 1 ELSE 0 END,
       (SELECT MIN(q.event_time) FROM dbo.EstadoRegistros q WHERE q.equipo_id = c.equipo_id),
       (SELECT MAX(q.event_time) FROM dbo.EstadoRegistros q WHERE q.equipo_id = c.equipo_id),
       (SELECT SUM(DATEDIFF_BIG(SECOND, q.inicio, q.fin)) FROM dbo.EstadoTramos q WHERE q.equipo_id = c.equipo_id),
       (SELECT MIN(q.inicio) FROM dbo.EstadoTramos q WHERE q.equipo_id = c.equipo_id),
       (SELECT MAX(q.fin) FROM dbo.EstadoTramos q WHERE q.equipo_id = c.equipo_id),
       (SELECT COUNT(*) FROM dbo.EstadoTramos a JOIN dbo.EstadoTramos b ON a.equipo_id = b.equipo_id AND a.inicio < b.inicio AND a.fin > b.inicio WHERE a.equipo_id = c.equipo_id)
FROM @cero c LEFT JOIN dbo.EstadoCalculo k ON k.equipo_id = c.equipo_id;

INSERT @r (n, st, d) VALUES (N'6a) EstadoCalculo: una fila por cada uno de los 10 CEROS',
    CASE WHEN (SELECT COUNT(*) FROM @e WHERE calc = 1) = 10 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'CEROS con fila: ', (SELECT COUNT(*) FROM @e WHERE calc = 1), N'/10; sin fila: ', ISNULL((SELECT STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @e WHERE calc = 0), N'ninguno')));
SELECT @s = STRING_AGG(CONCAT(e.codigo, N': registros ', e.reg, N'/', h.inst), N'; ') FROM @e e JOIN @h h ON h.equipo_id = e.equipo_id WHERE e.grupo = 'M';
INSERT @r (n, st, d) VALUES (N'6b) CEROS en marcha: EstadoRegistros = un registro por instante de lectura (5.688), de 19:05 a 13:00, igual a EstadoCalculo.primer/ultimo_registro',
    CASE WHEN (SELECT COUNT(*) FROM @e e JOIN @h h ON h.equipo_id = e.equipo_id WHERE e.grupo = 'M' AND e.reg = h.inst AND e.r_min = h.mn AND e.r_max = h.mx AND e.c_pri = e.r_min AND e.c_ult = e.r_max) = 5
         THEN 'OK' ELSE 'FALLO' END, @s);
INSERT @r (n, st, d) VALUES (N'6c) CEROS en marcha: cache al dia (sin pendiente_desde) y calculada con los parametros vigentes (huella de fn_vx_estados_parametros)',
    CASE WHEN (SELECT COUNT(*) FROM @e WHERE grupo = 'M' AND pend IS NULL AND param_ok = 1) = 5 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'al dia ', (SELECT COUNT(*) FROM @e WHERE grupo = 'M' AND pend IS NULL AND param_ok = 1), N'/5; con pendiente o huella vieja: ',
           ISNULL((SELECT STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @e WHERE grupo = 'M' AND (pend IS NOT NULL OR param_ok = 0)), N'ninguno')));
SELECT @s = STRING_AGG(CONCAT(codigo, N': ', tramos, N' tramos, ', ciclos, N' ciclo(s), ', t_seg, N' s'), N'; ') FROM @e WHERE grupo = 'M';
INSERT @r (n, st, d) VALUES (N'6d) CEROS en marcha: tramos contiguos sin solapes, cubren de la primera a la ultima lectura; 1 ciclo; ciclo desde la primera lectura',
    CASE WHEN (SELECT COUNT(*) FROM @e e WHERE e.grupo = 'M' AND e.tramos >= 1 AND e.solapes = 0 AND e.t_min = e.r_min AND e.t_max = e.r_max
                AND e.t_seg = DATEDIFF_BIG(SECOND, e.t_min, e.t_max) AND e.ciclos = 1
                AND EXISTS (SELECT 1 FROM dbo.EstadoCiclos k WHERE k.equipo_id = e.equipo_id AND k.inicio = e.r_min AND k.ultimo_registro = e.r_max)) = 5 THEN 'OK' ELSE 'FALLO' END, @s);
INSERT @r (n, st, d) VALUES (N'6e) Apagados: sin registros, tramos ni ciclos en la cache (no tienen lecturas; solo fila de EstadoCalculo)',
    CASE WHEN (SELECT COUNT(*) FROM @e WHERE grupo = 'A' AND reg = 0 AND tramos = 0 AND ciclos = 0 AND calc = 1) = 5 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'apagados con filas en la cache: ', ISNULL((SELECT STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @e WHERE grupo = 'A' AND (reg > 0 OR tramos > 0 OR ciclos > 0)), N'ninguno')));
-- 6f: los 9 tramos para 10 CEROS
INSERT @r (n, st, d) VALUES (N'6f) "9 tramos para 10 CEROS": EstadoTramos tiene filas solo de los CEROS con lecturas (INFO)', 'INFO',
    CONCAT(N'tramos totales ', (SELECT SUM(tramos) FROM @e), N' repartidos en ', (SELECT COUNT(*) FROM @e WHERE tramos > 0), N' CEROS (', (SELECT STRING_AGG(CONCAT(codigo, N'=', tramos), N', ') FROM @e WHERE tramos > 0),
           N'). Sin ningun tramo: ', ISNULL((SELECT STRING_AGG(CAST(codigo AS NVARCHAR(50)), N', ') FROM @e WHERE tramos = 0), N'ninguno'),
           N'. Motivo: la cache se arma desde las lecturas (un tramo va de un registro al siguiente); los 5 apagados no tienen lecturas en el lote, asi que no tienen registros ni tramos. No falta ningun tramo de un CERO con lecturas.'));
-- 6g: mantenimiento visible para la dona?
DECLARE @res TABLE (a VARCHAR(30), d1 DATETIME2(3), h1 DATETIME2(3), hd DATETIME2(3), pr DATETIME2(3), ur DATETIME2(3), me DECIMAL(18, 3), ma DECIMAL(18, 3), mv DECIMAL(18, 3), mm DECIMAL(18, 3),
                    ea VARCHAR(30), rs INT, ms DECIMAL(18, 3));
DECLARE @cod VARCHAR(30), @err NVARCHAR(400) = N'';
DECLARE cur_res CURSOR LOCAL FAST_FORWARD FOR SELECT codigo FROM @cero WHERE grupo = 'A' ORDER BY codigo;
OPEN cur_res;
FETCH NEXT FROM cur_res INTO @cod;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        INSERT @res EXEC dbo.sp_vx_resumen_estados @equipo_codigo = @cod, @desde = @ini, @hasta = @fin;
    END TRY
    BEGIN CATCH
        SET @err = CONCAT(@err, @cod, N': ', LEFT(ERROR_MESSAGE(), 80), N' ');
    END CATCH
    FETCH NEXT FROM cur_res INTO @cod;
END
CLOSE cur_res;
DEALLOCATE cur_res;
SELECT @s = STRING_AGG(CONCAT(a, N' min_mantenimiento=', CONVERT(VARCHAR(20), mm), N' min_encendido=', CONVERT(VARCHAR(20), me)), N'; ') FROM @res;
SELECT @s2 = STRING_AGG(CONCAT(c.codigo, N' ', DATEDIFF(MINUTE, a.i_ini, a.i_fin), N' min'), N', ') FROM @ap a JOIN @cero c ON c.equipo_id = a.equipo_id;
INSERT @r (n, st, d) VALUES (N'6g) Mantenimiento de los apagados sin lecturas: no aparece en EstadoRegistros/Tramos/Ciclos ni en sp_vx_resumen_estados (la dona lee lecturas) (INFO, dato ambiguo)', 'INFO',
    CONCAT(N'tramos MANTENIMIENTO en la cache de los 5 apagados: ', (SELECT SUM(mant) FROM @e WHERE grupo = 'A'), N'; intervenciones en IntervencionesMantenimiento: ', @s2,
           N'; sp_vx_resumen_estados (min_encendido/min_mantenimiento por CERO, periodo del lote): ', ISNULL(@s, N'sin salida'), CASE WHEN @err <> N'' THEN CONCAT(N' | errores: ', @err) ELSE N'' END,
           N'. Lectura: el mantenimiento solo se rotula MANTENIMIENTO donde hay registros de lectura; sin lecturas el mantenimiento vive solo en IntervencionesMantenimiento / UbicacionesActivo / EventosPostura y no entra en la dona.'));
SELECT @s = STRING_AGG(CONCAT(c.codigo, N': ', ISNULL(k.t, N'sin aviso')), N'; ')
FROM @cero c OUTER APPLY (SELECT STRING_AGG(CONCAT(q.tipo, N'/', q.estado), N',') AS t FROM dbo.CambiosEstado q WHERE q.equipo_id = c.equipo_id) k WHERE c.grupo = 'A';
INSERT @r (n, st, d) VALUES (N'6h) CambiosEstado de los apagados (avisos SIN_DATOS arrastrados del detector previo; el nuevo detector por sonda no avisa de CEROS sin lecturas) (INFO)', 'INFO', @s);

-- ============================================================================================================
-- 7) V039: eventos por sonda y postura (datos SINTETICOS de enero de 2027, todo dentro de BEGIN TRAN ... ROLLBACK)
-- ============================================================================================================
-- CEROS sin lecturas reales usados: 154 (A), 155 (B), 156 (C), 157 (D), 159 (E), 160 (F), 161 (G), 163-168 (estados), 170 (mover)
DECLARE @sint TABLE (equipo_num SMALLINT PRIMARY KEY, equipo_id UNIQUEIDENTIFIER, sid VARCHAR(40), codigo VARCHAR(30));
INSERT @sint (equipo_num, equipo_id, sid, codigo)
SELECT e.equipo_num, e.equipo_id, CONVERT(VARCHAR(40), e.equipo_id), e.codigo FROM dbo.Equipos e
WHERE e.equipo_num IN (154, 155, 156, 157, 159, 160, 161, 163, 164, 165, 166, 167, 168, 170) AND e.activo = 1;
DECLARE @eA UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 154), @sidA VARCHAR(40) = (SELECT sid FROM @sint WHERE equipo_num = 154);
DECLARE @eB UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 155), @sidB VARCHAR(40) = (SELECT sid FROM @sint WHERE equipo_num = 155);
DECLARE @eC UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 156);
DECLARE @eD UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 157);
DECLARE @eE UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 159);
DECLARE @eF UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 160);
DECLARE @eG UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 161);
DECLARE @e1 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 163), @e2 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 164);
DECLARE @e3 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 165), @e4 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 166);
DECLARE @e5 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 167), @e6 UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 168);
DECLARE @eM UNIQUEIDENTIFIER = (SELECT equipo_id FROM @sint WHERE equipo_num = 170), @sidM VARCHAR(40) = (SELECT sid FROM @sint WHERE equipo_num = 170), @cM VARCHAR(30) = (SELECT codigo FROM @sint WHERE equipo_num = 170);
DECLARE @cod4 VARCHAR(30) = (SELECT codigo FROM @sint WHERE equipo_num = 166);
DECLARE @admin UNIQUEIDENTIFIER = (SELECT TOP (1) u.usuario_id FROM dbo.Usuarios u JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN dbo.Roles ro ON ro.rol_id = ur.rol_id
                                   WHERE ro.codigo = 'ADMINISTRADOR' AND ro.activo = 1 AND u.activo = 1 ORDER BY u.username);
DECLARE @lBanco INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1'), @lL2 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'LINEA_2');
DECLARE @ub VARCHAR(20), @con BIT, @cj NVARCHAR(50), @lg NVARCHAR(50), @ln UNIQUEIDENTIFIER, @sb DATETIME2(3), @sm DATETIME2(3);
DECLARE @tn INT, @iv INT, @cd DATETIME2(3), @es_cero BIT, @eq UNIQUEIDENTIFIER;
DECLARE @v039 BIT, @listo BIT;
DECLARE @mv TABLE (tipo_activo VARCHAR(10), activo_id VARCHAR(40), lugar_id INT, lugar VARCHAR(30), fuente VARCHAR(7), desde DATETIME2(0), cambio BIT);

SET @s = CONCAT_WS(N', ',
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.fn_vx_ubicacion_cero_en')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.fn_vx_ubicacion_cero_en')) IS NULL THEN N'fn_vx_ubicacion_cero_en' END,
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.fn_vx_conexion_en')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.fn_vx_conexion_en')) IS NULL THEN N'fn_vx_conexion_en' END,
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_cambios_estado_detectar')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_cambios_estado_detectar')) IS NULL THEN N'sp_vx_cambios_estado_detectar' END,
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_estados_recalcular')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_estados_recalcular')) IS NULL THEN N'sp_vx_estados_recalcular' END,
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_resumen_estados')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_resumen_estados')) IS NULL THEN N'sp_vx_resumen_estados' END,
   CASE WHEN OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_equipo_mover')) NOT LIKE N'%V039%' OR OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_equipo_mover')) IS NULL THEN N'sp_vx_equipo_mover' END);
SET @v039 = CASE WHEN ISNULL(@s, N'') = N'' THEN 1 ELSE 0 END;
INSERT @r (n, st, d) VALUES (N'7.0a) V039 aplicada: los 6 objetos reescritos llevan la marca V039', CASE WHEN @v039 = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'objetos sin la marca: ', ISNULL(NULLIF(@s, N''), N'ninguno')));
SET @listo = CASE WHEN @v039 = 1 AND @admin IS NOT NULL AND @lBanco IS NOT NULL AND @lL2 IS NOT NULL AND (SELECT COUNT(*) FROM @sint) = 14
                   AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
                   AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE equipo_num IN (SELECT equipo_num FROM @sint))
                   AND NOT EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE equipo_id IN (SELECT equipo_id FROM @sint))
                   AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE equipo_id IN (SELECT equipo_id FROM @sint))
                   AND NOT EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id IN (SELECT sid FROM @sint))
                   AND NOT EXISTS (SELECT 1 FROM dbo.Mediciones WHERE equipo_id IN (SELECT equipo_id FROM @sint))
                  THEN 1 ELSE 0 END;
INSERT @r (n, st, d) VALUES (N'7.0b) Datos limpios para la prueba: 14 CEROS sinteticos existen, sin lecturas/posturas/mantenimientos/ubicaciones reales, sin lecturas en 2027; hay administrador y lugares BANCO_1 / LINEA_2',
    CASE WHEN @listo = 1 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'CEROS ', (SELECT COUNT(*) FROM @sint), N'/14; admin ', CASE WHEN @admin IS NULL THEN N'NO' ELSE N'si' END, N'; BANCO_1 ', ISNULL(CONVERT(VARCHAR(10), @lBanco), N'NO'), N'; LINEA_2 ', ISNULL(CONVERT(VARCHAR(10), @lL2), N'NO'),
           N'; lecturas >= 2027: ', (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01'), N'. Si FALLO se omiten los grupos 7.1 a 7.5'));
INSERT @r (n, st, d) VALUES (N'7.0c) Parametros: TEMPERATURA_MOT UMBRAL_MAX = 65 y HABILITADO = 1; PORCENTAJE_EVENTO = 30',
    CASE WHEN (SELECT valor FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id WHERE v.codigo = 'TEMPERATURA_MOT' AND cv.clave = 'UMBRAL_MAX') = N'65'
          AND (SELECT valor FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id WHERE v.codigo = 'TEMPERATURA_MOT' AND cv.clave = 'HABILITADO') = N'1'
          AND TRY_CAST(dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'GLOBAL', NULL, NULL) AS DECIMAL(9, 4)) = 30 THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'UMBRAL_MAX=', (SELECT valor FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id WHERE v.codigo = 'TEMPERATURA_MOT' AND cv.clave = 'UMBRAL_MAX'),
           N' HABILITADO=', (SELECT valor FROM dbo.ConfiguracionVariables cv JOIN dbo.Variables v ON v.variable_id = cv.variable_id WHERE v.codigo = 'TEMPERATURA_MOT' AND cv.clave = 'HABILITADO'),
           N' PORCENTAJE_EVENTO=', CONVERT(NVARCHAR(40), dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'GLOBAL', NULL, NULL))));

-- ---------- 7.1 fn_vx_ubicacion_cero_en: la senal mas reciente entre lectura (sonda), baliza y movimiento MANUAL decide ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        -- CERO A (154) lee en la toma 23 (inversor 167, caja L2-C02) a las 08:00
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-05T08:00:00', 23, 167, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);

        SELECT @ub = NULL, @con = NULL, @cj = NULL, @lg = NULL, @ln = NULL;
        SELECT @ub = ubicado_por, @con = conectado FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T07:59:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1a fn_vx_ubicacion_cero_en: antes de toda senal = SIN_UBICACION y desconectado',
            CASE WHEN @ub = 'SIN_UBICACION' AND @con = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado SIN_UBICACION/0 obtenido ', @ub, N'/', @con));
        SELECT @ub = NULL, @con = NULL, @cj = NULL, @lg = NULL, @ln = NULL;
        SELECT @ub = ubicado_por, @con = conectado, @cj = caja_codigo, @ln = linea_id FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T08:00:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1b Con una lectura de la sonda (toma 23): CONECTADO en la caja L2-C02 y linea 2',
            CASE WHEN @ub = 'CONECTADO' AND @con = 1 AND @cj = N'L2-C02' AND @ln = @L2 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado CONECTADO/1/L2-C02/linea 2 obtenido ', @ub, N'/', @con, N'/', @cj, N'/', CASE WHEN @ln = @L2 THEN N'linea 2' ELSE N'otra' END));

        -- baliza ve al CERO en el banco a las 09:00
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidA, @lBanco, N'QA V039 baliza', '2027-01-05T09:00:00', 85, 'BALIZA', NULL);
        SELECT @ub = NULL, @con = NULL;
        SELECT @ub = ubicado_por, @con = conectado FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T08:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1c Una baliza FUTURA (09:00) no cuenta a las 08:30: sigue CONECTADO',
            CASE WHEN @ub = 'CONECTADO' AND @con = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado CONECTADO/1 obtenido ', @ub, N'/', @con));
        SELECT @ub = NULL, @con = NULL, @cj = NULL, @lg = NULL, @sb = NULL;
        SELECT @ub = ubicado_por, @con = conectado, @cj = caja_codigo, @lg = lugar_codigo, @sb = ultima_senal_baliza FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T09:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1d La baliza (09:00) es mas reciente que la ultima lectura (08:00): BALIZA en BANCO_1, desconectado, sin caja',
            CASE WHEN @ub = 'BALIZA' AND @con = 0 AND @lg = N'BANCO_1' AND @cj IS NULL AND @sb = '2027-01-05T09:00:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado BALIZA/0/BANCO_1/sin caja/09:00 obtenido ', @ub, N'/', @con, N'/', @lg, N'/', ISNULL(@cj, N'sin caja'), N'/', CONVERT(VARCHAR(16), @sb, 120)));

        -- el CERO vuelve a leerse a las 10:00 (lectura mas reciente que la baliza)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-05T10:00:00', 23, 167, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        SELECT @ub = NULL, @con = NULL, @cj = NULL;
        SELECT @ub = ubicado_por, @con = conectado, @cj = caja_codigo FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T10:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1e Una lectura (10:00) mas reciente que la baliza (09:00) devuelve al CERO a CONECTADO en su caja',
            CASE WHEN @ub = 'CONECTADO' AND @con = 1 AND @cj = N'L2-C02' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado CONECTADO/1/L2-C02 obtenido ', @ub, N'/', @con, N'/', @cj));

        -- movimiento MANUAL a LINEA_2 a las 11:00 (cierra la baliza vigente: una sola ubicacion vigente por activo)
        UPDATE dbo.UbicacionesActivo SET hasta = '2027-01-05T10:00:00' WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidA AND hasta IS NULL;
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidA, @lL2, N'QA V039 manual', '2027-01-05T11:00:00', 100, 'MANUAL', NULL);
        SELECT @ub = NULL, @con = NULL, @cj = NULL, @lg = NULL, @ln = NULL, @sm = NULL;
        SELECT @ub = ubicado_por, @con = conectado, @cj = caja_codigo, @lg = lugar_codigo, @ln = linea_id, @sm = ultima_senal_manual FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T11:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1f El movimiento MANUAL (11:00) es la senal mas reciente: MANUAL en LINEA_2 (linea 2), desconectado',
            CASE WHEN @ub = 'MANUAL' AND @con = 0 AND @lg = N'LINEA_2' AND @ln = @L2 AND @cj IS NULL AND @sm = '2027-01-05T11:00:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado MANUAL/0/LINEA_2/linea 2/11:00 obtenido ', @ub, N'/', @con, N'/', @lg, N'/', CASE WHEN @ln = @L2 THEN N'linea 2' ELSE N'otra' END, N'/', CONVERT(VARCHAR(16), @sm, 120)));

        -- empate baliza/manual a las 12:00: gana el MANUAL
        UPDATE dbo.UbicacionesActivo SET hasta = '2027-01-05T12:00:00' WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidA AND hasta IS NULL;
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, hasta, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidA, @lBanco, N'QA V039 baliza empate', '2027-01-05T12:00:00', '2027-01-05T12:00:00', 85, 'BALIZA', NULL);
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidA, @lL2, N'QA V039 manual empate', '2027-01-05T12:00:00', 100, 'MANUAL', NULL);
        SELECT @ub = NULL, @lg = NULL;
        SELECT @ub = ubicado_por, @lg = lugar_codigo FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T12:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1g Empate baliza / movimiento manual (ambos 12:00): gana el MANUAL',
            CASE WHEN @ub = 'MANUAL' AND @lg = N'LINEA_2' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado MANUAL/LINEA_2 obtenido ', @ub, N'/', @lg));

        -- baliza posterior al manual: gana la BALIZA
        UPDATE dbo.UbicacionesActivo SET hasta = '2027-01-05T13:00:00' WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidA AND hasta IS NULL;
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidA, @lBanco, N'QA V039 baliza final', '2027-01-05T13:00:00', 90, 'BALIZA', NULL);
        SELECT @ub = NULL, @lg = NULL;
        SELECT @ub = ubicado_por, @lg = lugar_codigo FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T13:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1h Una baliza (13:00) posterior al manual (12:00) vuelve a decidir: BALIZA en BANCO_1',
            CASE WHEN @ub = 'BALIZA' AND @lg = N'BANCO_1' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado BALIZA/BANCO_1 obtenido ', @ub, N'/', @lg));

        -- empate lectura/baliza a las 13:00: gana la sonda
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-05T13:00:00', 23, 167, 154, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        SELECT @ub = NULL, @con = NULL;
        SELECT @ub = ubicado_por, @con = conectado FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T13:30:00') WHERE equipo_id = @eA;
        INSERT @r (n, st, d) VALUES (N'7.1i Empate lectura / baliza (ambos 13:00): gana la sonda (CONECTADO)',
            CASE WHEN @ub = 'CONECTADO' AND @con = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado CONECTADO/1 obtenido ', @ub, N'/', @con));

        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'7.1 fn_vx_ubicacion_cero_en: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 7.2 fn_vx_conexion_en por sonda (el listado TomaInversorHistorial no decide; un CERO con baliza mas reciente no sale) ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        -- CERO B (155): lee en la toma 25 (inv 169, caja L2-C03) a las 08:00 y 08:05; pasa a la toma 29 (inv 173, caja L2-C05) a las 09:00
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-05T08:00:00', 25, 169, 155, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-05T08:05:00', 25, 169, 155, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-05T09:00:00', 29, 173, 155, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        SELECT @tn = NULL, @iv = NULL, @cj = NULL, @cd = NULL, @es_cero = NULL;
        SELECT @tn = toma_num, @iv = inversor_num, @cj = caja_codigo, @cd = conectado_desde, @es_cero = es_cero FROM dbo.fn_vx_conexion_en('2027-01-05T08:05:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2a fn_vx_conexion_en a las 08:05: el CERO esta en la toma 25 (L2-C03, inversor 169), conectado desde 08:00, es CERO',
            CASE WHEN @tn = 25 AND @iv = 169 AND @cj = N'L2-C03' AND @cd = '2027-01-05T08:00:00' AND @es_cero = 1 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 25/169/L2-C03/08:00/1 obtenido ', @tn, N'/', @iv, N'/', @cj, N'/', CONVERT(VARCHAR(16), @cd, 120), N'/', @es_cero));
        SELECT @tn = NULL, @cj = NULL, @cd = NULL;
        SELECT @tn = toma_num, @cj = caja_codigo, @cd = conectado_desde FROM dbo.fn_vx_conexion_en('2027-01-05T09:00:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2b A las 09:00 la sonda lo lee en la toma 29 (L2-C05): la conexion sigue a la sonda y la racha se reinicia (conectado desde 09:00)',
            CASE WHEN @tn = 29 AND @cj = N'L2-C05' AND @cd = '2027-01-05T09:00:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 29/L2-C05/09:00 obtenido ', @tn, N'/', @cj, N'/', CONVERT(VARCHAR(16), @cd, 120)));
        SELECT @tn = NULL;
        SELECT @tn = toma_num FROM dbo.fn_vx_conexion_en('2027-01-05T08:30:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2c Foto en el pasado (08:30): el CERO sigue en la toma 25 (la foto depende del instante, no del listado)',
            CASE WHEN @tn = 25 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 25 obtenido ', @tn));
        SELECT @x = COUNT(*) FROM dbo.fn_vx_conexion_en('2027-01-05T07:59:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2d Antes de la primera lectura el CERO no sale en la conexion',
            CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 filas obtenido ', @x));
        -- una baliza mas reciente (10:00) lo desconecta
        INSERT dbo.UbicacionesActivo (tipo_activo, activo_id, lugar_id, nota, desde, confianza_pct, fuente, registrado_por)
        VALUES ('EQUIPO', @sidB, @lBanco, N'QA V039 baliza', '2027-01-05T10:00:00', 85, 'BALIZA', NULL);
        SELECT @x = COUNT(*) FROM dbo.fn_vx_conexion_en('2027-01-05T10:30:00') WHERE equipo_id = @eB;
        SELECT @ub = NULL;
        SELECT @ub = ubicado_por FROM dbo.fn_vx_ubicacion_cero_en('2027-01-05T10:30:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2e Con una baliza mas reciente que la ultima lectura el CERO sale de la conexion (desconectado) y la ubicacion pasa a BALIZA',
            CASE WHEN @x = 0 AND @ub = 'BALIZA' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 filas y BALIZA obtenido ', @x, N' filas y ', @ub));
        SELECT @x = COUNT(*) FROM dbo.fn_vx_conexion_en('2027-01-05T08:30:00') WHERE equipo_id = @eB;
        INSERT @r (n, st, d) VALUES (N'7.2f La misma baliza no afecta a un instante anterior (08:30): sigue conectado',
            CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 fila obtenido ', @x));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'7.2 fn_vx_conexion_en: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 7.3 sp_vx_cambios_estado_detectar por sonda ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        -- "ahora" = 12:00 del 10/01/2027 (ultima lectura de la planta), limite = 11:30 (CAMBIO_ESTADO_SIN_DATOS_MIN = 30)
        -- C (156) toma 30: inversor SI (11:00-12:00), sonda NO (sin temperatura)          -> aviso SONDA, cierra su SIN_DATOS previo
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T11:00:00'), 30, 174, 156, 300, 0, 1, 0, 0, 0, 0, 1, 100, NULL FROM n;
        -- D (157) toma 32: inversor SI y sonda SI (11:00-12:00)                           -> nada abierto
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T11:00:00'), 32, 176, 157, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- E (159) toma 33: todo calla desde las 10:00 (< 11:30)                           -> aviso SIN_DATOS nuevo
        ;WITH n AS (SELECT TOP (13) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 33, 177, 159, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- F (160) toma 35: lee 08:00-08:10 y calla; G (161) entra en la misma toma 35 a las 09:00 (hasta 12:00) -> F REEMPLAZADO por G
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-10T08:00:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:05:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400),
               ('2027-01-10T08:10:00', 35, 179, 160, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        ;WITH n AS (SELECT TOP (37) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-10T09:00:00'), 35, 179, 161, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        -- E: se cierra a mano su aviso previo (SIN_DATOS de julio) para que el detector pueda crear el nuevo
        UPDATE dbo.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = '2027-01-10T00:00:00' WHERE equipo_id = @eE AND estado <> 'CERRADO';

        EXEC dbo.sp_vx_cambios_estado_detectar;

        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eC AND tipo = 'SONDA' AND estado = 'PENDIENTE' AND prioridad = 'ALTA';
        INSERT @r (n, st, d) VALUES (N'7.3a Detector por sonda: CERO que envia (inversor) pero sin temperatura (sonda) -> 1 aviso SONDA, PENDIENTE, prioridad ALTA',
            CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 aviso SONDA obtenido ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eC AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND cerrado_por = 'SISTEMA';
        INSERT @r (n, st, d) VALUES (N'7.3b Si el CERO vuelve a enviar, su aviso SIN_DATOS previo (de julio) se cierra por SISTEMA',
            CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 SIN_DATOS cerrado por SISTEMA obtenido ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eD AND estado <> 'CERRADO';
        INSERT @r (n, st, d) VALUES (N'7.3c CERO con inversor y sonda al dia: ningun aviso abierto',
            CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 avisos abiertos obtenido ', @x));
        SELECT @x = COUNT(*), @sb = MAX(detectado_en), @sm = MAX(ultima_lectura) FROM dbo.CambiosEstado WHERE equipo_id = @eE AND tipo = 'SIN_DATOS' AND estado = 'PENDIENTE' AND prioridad = 'ALTA';
        INSERT @r (n, st, d) VALUES (N'7.3d CERO que calla > 30 min (ultima lectura 10:00, ahora 12:00): 1 aviso SIN_DATOS ALTA con detectado_en = ahora y ultima_lectura = 10:00',
            CASE WHEN @x = 1 AND @sb = '2027-01-10T12:00:00' AND @sm = '2027-01-10T10:00:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'esperado 1/12:00/10:00 obtenido ', @x, N'/', CONVERT(VARCHAR(16), @sb, 120), N'/', CONVERT(VARCHAR(16), @sm, 120)));
        SELECT @x = COUNT(*), @sb = MAX(detectado_en) FROM dbo.CambiosEstado
         WHERE equipo_id = @eF AND tipo = 'REEMPLAZADO' AND estado = 'CERRADO' AND motivo = 'RETIRADO' AND clasificado_por = 'SISTEMA' AND cerrado_por = 'SISTEMA';
        INSERT @r (n, st, d) VALUES (N'7.3e Relevo por sonda: otro CERO lee en la misma toma despues -> el anterior queda REEMPLAZADO / RETIRADO por SISTEMA en el instante de la primera lectura del nuevo (09:00)',
            CASE WHEN @x = 1 AND @sb = '2027-01-10T09:00:00' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 REEMPLAZADO a las 09:00 obtenido ', @x, N' a las ', CONVERT(VARCHAR(16), @sb, 120)));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eF AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND motivo = 'RETIRADO' AND cerrado_por = 'SISTEMA';
        INSERT @r (n, st, d) VALUES (N'7.3f El aviso abierto del CERO reemplazado se cierra como RETIRADO por SISTEMA',
            CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 1 obtenido ', @x));
        SELECT @x = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @eG AND estado <> 'CERRADO';
        INSERT @r (n, st, d) VALUES (N'7.3g El CERO que releva (G) no queda con avisos abiertos',
            CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado 0 avisos abiertos obtenido ', @x));
        -- idempotencia: una segunda corrida no duplica nada
        SELECT @y = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eC, @eD, @eE, @eF, @eG);
        EXEC dbo.sp_vx_cambios_estado_detectar;
        SELECT @z = COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id IN (@eC, @eD, @eE, @eF, @eG);
        INSERT @r (n, st, d) VALUES (N'7.3h Re-ejecutar el detector no duplica avisos ni relevos (idempotente)',
            CASE WHEN @y = @z THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas de los 5 CEROS despues de la 1.a corrida ', @y, N' y de la 2.a ', @z));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'7.3 sp_vx_cambios_estado_detectar: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 7.4 sp_vx_estados_recalcular: temperatura > 65, PORCENTAJE_EVENTO con >=, postura ACOSTADO = marca de evento ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        -- S1 (163, toma 37): temperatura 65.0 no marca, 65.1 y 70 si, 64 no
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        VALUES ('2027-01-12T08:00:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 650), ('2027-01-12T08:05:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 651),
               ('2027-01-12T08:10:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 700), ('2027-01-12T08:15:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 640),
               ('2027-01-12T08:20:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400), ('2027-01-12T08:25:00', 37, 181, 163, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400);
        -- S2 (164, toma 38): 11 registros encendidos, marcas en el 8., 9. y 10. => al 10.: 3/10 = 30 % exacto
        ;WITH n AS (SELECT TOP (11) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-13T08:00:00'), 38, 182, 164, 300, 0, 1, 0, 0, 0, 0, 1, 100, CASE WHEN n.i IN (7, 8, 9) THEN 700 ELSE 400 END FROM n;
        -- S3 (165, toma 39): 11 registros, marcas en el 9., 10. y 11. => al 11.: 3/11 = 27,3 % (< 30)
        ;WITH n AS (SELECT TOP (11) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-14T08:00:00'), 39, 183, 165, 300, 0, 1, 0, 0, 0, 0, 1, 100, CASE WHEN n.i IN (8, 9, 10) THEN 700 ELSE 400 END FROM n;
        -- S4 (166, toma 40), S5 (167, toma 24), S6 (168, toma 21): 8 registros sin temperatura alta; la marca la dan solo las posturas
        ;WITH n AS (SELECT TOP (8) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS i FROM sys.all_objects)
        INSERT dbo.LecturasInversor5min (instante, toma_num, inversor_num, equipo_num, seg_marcha, arranques, muestras, estado_bits, frec_cambios, atraso_min, calidad, origen, corr_prom_ca, temp_motor_prom_dc)
        SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-15T08:00:00'), 40, 184, 166, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n
        UNION ALL SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-16T08:00:00'), 24, 168, 167, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n
        UNION ALL SELECT DATEADD(MINUTE, 5 * n.i, '2027-01-17T08:00:00'), 21, 165, 168, 300, 0, 1, 0, 0, 0, 0, 1, 100, 400 FROM n;
        INSERT dbo.EventosPostura (equipo_id, inicio, fin, postura, angulo_max_gr) VALUES
            (@e4, '2027-01-15T08:10:00', '2027-01-15T08:25:00', 'ACOSTADO', 85),    -- marca 08:10, 08:15, 08:20 (el fin no cuenta)
            (@e5, '2027-01-16T08:10:00', '2027-01-16T08:25:00', 'INCLINADO', 45),   -- INCLINADO no marca
            (@e6, '2027-01-17T08:20:00', NULL, 'ACOSTADO', 80);                     -- sin fin: marca desde 08:20 hasta el final

        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e1, @completo = 1;
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e2, @completo = 1;
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e3, @completo = 1;
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e4, @completo = 1;
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e5, @completo = 1;
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e6, @completo = 1;

        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e1;
        INSERT @r (n, st, d) VALUES (N'7.4a TEMPERATURA_MOT UMBRAL_MAX 65: marca solo si la temperatura SUPERA 65 (65,0 no; 65,1 si; 70 si; 64 no; 40 no)',
            CASE WHEN @s = N'011000' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'marcas por registro (65,0/65,1/70/64/40/40) esperado 011000 obtenido ', @s));
        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e2;
        SELECT @sb = NULL, @sm = NULL; SELECT @sb = evento_desde, @sm = primera_marca FROM dbo.EstadoCiclos WHERE equipo_id = @e2;
        INSERT @r (n, st, d) VALUES (N'7.4b PORCENTAJE_EVENTO con >=: 3 registros marcados de 10 encendidos (30 % exacto) dispara el estado de evento del ciclo desde el 10. registro (08:45)',
            CASE WHEN @s = N'00000001110' AND @sb = '2027-01-13T08:45:00' AND @sm = '2027-01-13T08:35:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'marcas esperado 00000001110 obtenido ', @s, N'; evento_desde esperado 08:45 obtenido ', CONVERT(VARCHAR(16), @sb, 120), N'; primera_marca esperado 08:35 obtenido ', CONVERT(VARCHAR(16), @sm, 120)));
        SELECT @x = COUNT(*) FROM dbo.EstadoTramos WHERE equipo_id = @e2 AND segmento = 'EVENTO' AND inicio = '2027-01-13T08:45:00' AND regla LIKE '3%';
        INSERT @r (n, st, d) VALUES (N'7.4c ... y el tramo que sigue queda en segmento EVENTO por la regla 3 (ciclo en estado de evento)',
            CASE WHEN @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'tramos EVENTO regla 3 desde 08:45: esperado 1 obtenido ', @x));
        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e3;
        SELECT @sb = NULL; SELECT @sb = evento_desde FROM dbo.EstadoCiclos WHERE equipo_id = @e3;
        SELECT @x = COUNT(*) FROM dbo.EstadoTramos WHERE equipo_id = @e3 AND segmento = 'EVENTO';
        INSERT @r (n, st, d) VALUES (N'7.4d Control: 3 marcados de 11 (27,3 % < 30) NO dispara el estado de evento (sin evento_desde ni tramos EVENTO)',
            CASE WHEN @s = N'00000000111' AND @sb IS NULL AND @x = 0 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'marcas esperado 00000000111 obtenido ', @s, N'; evento_desde esperado NULL obtenido ', ISNULL(CONVERT(VARCHAR(16), @sb, 120), N'NULL'), N'; tramos EVENTO ', @x));
        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e4;
        SELECT @sb = NULL, @sm = NULL; SELECT @sb = evento_desde, @sm = primera_marca FROM dbo.EstadoCiclos WHERE equipo_id = @e4;
        INSERT @r (n, st, d) VALUES (N'7.4e Postura ACOSTADO (08:10-08:25) = marca de evento en los registros dentro del intervalo (inicio incluido, fin excluido), sin temperatura alta',
            CASE WHEN @s = N'00111000' AND @sm = '2027-01-15T08:10:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'marcas esperado 00111000 obtenido ', @s, N'; primera_marca esperado 08:10 obtenido ', CONVERT(VARCHAR(16), @sm, 120)));
        INSERT @r (n, st, d) VALUES (N'7.4f ... y 1 marca de cada 3 encendidos (33 % >= 30) pone el ciclo en EVENTO desde 08:10 (tramo EVENTO regla 3)',
            CASE WHEN @sb = '2027-01-15T08:10:00' AND EXISTS (SELECT 1 FROM dbo.EstadoTramos WHERE equipo_id = @e4 AND segmento = 'EVENTO' AND inicio = '2027-01-15T08:10:00') THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'evento_desde esperado 08:10 obtenido ', CONVERT(VARCHAR(16), @sb, 120)));
        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e5;
        SELECT @x = COUNT(*) FROM dbo.EstadoTramos WHERE equipo_id = @e5 AND segmento = 'EVENTO';
        INSERT @r (n, st, d) VALUES (N'7.4g Postura INCLINADO NO marca evento (solo ACOSTADO)',
            CASE WHEN @s = N'00000000' AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'marcas esperado 00000000 obtenido ', @s, N'; tramos EVENTO ', @x));
        SELECT @s = STRING_AGG(CAST(marca AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @e6;
        SELECT @sb = NULL; SELECT @sb = evento_desde FROM dbo.EstadoCiclos WHERE equipo_id = @e6;
        INSERT @r (n, st, d) VALUES (N'7.4h Postura ACOSTADO sin fin (abierta) marca todos los registros desde su inicio (08:20) y el ciclo entra en EVENTO al superar 30 % (08:25)',
            CASE WHEN @s = N'00001111' AND @sb = '2027-01-17T08:25:00' THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'marcas esperado 00001111 obtenido ', @s, N'; evento_desde esperado 08:25 obtenido ', CONVERT(VARCHAR(16), @sb, 120)));
        INSERT @r (n, st, d) VALUES (N'7.4i La huella de parametros cambia con la postura ACOSTADO (algoritmo v3): la cache de los 6 CEROS queda con la huella vigente',
            CASE WHEN (SELECT COUNT(*) FROM dbo.EstadoCalculo WHERE equipo_id IN (@e1, @e2, @e3, @e4, @e5, @e6) AND parametros = dbo.fn_vx_estados_parametros()) = 6 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'caches con huella vigente: ', (SELECT COUNT(*) FROM dbo.EstadoCalculo WHERE equipo_id IN (@e1, @e2, @e3, @e4, @e5, @e6) AND parametros = dbo.fn_vx_estados_parametros()), N'/6'));
        IF @mostrar_resumen = 1
        BEGIN
            PRINT N'-- 7.4j sp_vx_resumen_estados del CERO con postura ACOSTADO (' + @cod4 + N', 15/01/2027): revisar a ojo: min_evento > 0 desde 08:10 y bloques EVENTO con marcas';
            EXEC dbo.sp_vx_resumen_estados @equipo_codigo = @cod4, @desde = '2027-01-15T08:00:00', @hasta = '2027-01-15T09:00:00', @detalle = 1;
        END
        INSERT @r (n, st, d) VALUES (N'7.4j sp_vx_resumen_estados con postura ACOSTADO: su salida (varios conjuntos) se imprime con @mostrar_resumen = 1 y se revisa a ojo (no es automatizable)',
            'INFO', CONCAT(N'CERO ', @cod4, N' el 15/01/2027; mostrar_resumen = ', @mostrar_resumen, N'. La regla es la misma que la de la cache (comparar con npm run comparar:estados)'));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'7.4 sp_vx_estados_recalcular / resumen: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
END

-- ---------- 7.5 sp_vx_equipo_mover deja fila en UbicacionesActivo (senal MANUAL) ----------
IF @listo = 1
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT @mv EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lBanco, @nota = N'QA V039 mover', @desde = '2027-01-15T08:00:00';
        SELECT @x = COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidM AND lugar_id = @lBanco AND fuente = 'MANUAL' AND desde = '2027-01-15T08:00:00' AND hasta IS NULL AND confianza_pct = 100;
        INSERT @r (n, st, d) VALUES (N'7.5a sp_vx_equipo_mover (EQUIPO -> BANCO_1) deja 1 fila vigente en UbicacionesActivo: fuente MANUAL, confianza 100, desde lo pedido; devuelve cambio = 1',
            CASE WHEN @x = 1 AND (SELECT COUNT(*) FROM @mv WHERE cambio = 1 AND lugar = 'BANCO_1' AND fuente = 'MANUAL') = 1 THEN 'OK' ELSE 'FALLO' END,
            CONCAT(N'filas vigentes esperado 1 obtenido ', @x, N'; filas devueltas con cambio=1: ', (SELECT COUNT(*) FROM @mv WHERE cambio = 1)));
        SELECT @ub = NULL, @lg = NULL, @con = NULL;
        SELECT @ub = ubicado_por, @lg = lugar_codigo, @con = conectado FROM dbo.fn_vx_ubicacion_cero_en('2027-01-15T08:30:00') WHERE equipo_id = @eM;
        INSERT @r (n, st, d) VALUES (N'7.5b ... y fn_vx_ubicacion_cero_en lo ubica por MANUAL en BANCO_1, desconectado',
            CASE WHEN @ub = 'MANUAL' AND @lg = N'BANCO_1' AND @con = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado MANUAL/BANCO_1/0 obtenido ', @ub, N'/', @lg, N'/', @con));
        DELETE FROM @mv;
        INSERT @mv EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lL2, @nota = N'QA V039 mover 2', @desde = '2027-01-15T09:00:00';
        SELECT @x = COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidM;
        SELECT @y = COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidM AND lugar_id = @lBanco AND hasta = '2027-01-15T09:00:00';
        SELECT @z = COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidM AND lugar_id = @lL2 AND hasta IS NULL AND desde = '2027-01-15T09:00:00';
        INSERT @r (n, st, d) VALUES (N'7.5c Un segundo movimiento (-> LINEA_2) cierra la fila del banco (hasta = 09:00) y abre otra vigente: 2 filas, una sola vigente',
            CASE WHEN @x = 2 AND @y = 1 AND @z = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas ', @x, N'/2; banco cerrado a las 09:00 ', @y, N'/1; vigente en LINEA_2 ', @z, N'/1'));
        DELETE FROM @mv;
        INSERT @mv EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lL2, @nota = N'QA V039 mover repetido', @desde = '2027-01-15T10:00:00';
        SELECT @x = COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id = @sidM;
        INSERT @r (n, st, d) VALUES (N'7.5d Mover al mismo lugar con la misma fuente no escribe nada (cambio = 0, siguen 2 filas)',
            CASE WHEN @x = 2 AND (SELECT COUNT(*) FROM @mv WHERE cambio = 0) = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'filas ', @x, N'/2; cambio=0 devuelto ', (SELECT COUNT(*) FROM @mv WHERE cambio = 0), N'/1'));
        SELECT @ub = NULL, @lg = NULL;
        SELECT @ub = ubicado_por, @lg = lugar_codigo FROM dbo.fn_vx_ubicacion_cero_en('2027-01-15T09:30:00') WHERE equipo_id = @eM;
        INSERT @r (n, st, d) VALUES (N'7.5e Despues del segundo movimiento la ubicacion es MANUAL en LINEA_2 (la senal manual mas reciente decide)',
            CASE WHEN @ub = 'MANUAL' AND @lg = N'LINEA_2' THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado MANUAL/LINEA_2 obtenido ', @ub, N'/', @lg));
        ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT @r (n, st, d) VALUES (N'7.5 sp_vx_equipo_mover: el grupo corre sin error', 'FALLO', CONCAT(N'ERROR ', ERROR_NUMBER(), N' en linea ', ERROR_LINE(), N': ', ERROR_MESSAGE()));
    END CATCH
    -- Errores esperados (cada uno en su transaccion: el procedimiento usa XACT_ABORT y revierte todo)
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT @mv EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lBanco, @nota = N'QA V039 base', @desde = '2027-01-15T08:00:00';
        EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lL2, @nota = N'QA V039 fecha anterior', @desde = '2027-01-15T07:00:00';
        INSERT @r (n, st, d) VALUES (N'7.5f Mover con fecha anterior o igual al inicio de la ubicacion vigente falla con 50400', 'FALLO', N'no hubo error');
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        INSERT @r (n, st, d) VALUES (N'7.5f Mover con fecha anterior o igual al inicio de la ubicacion vigente falla con 50400',
            CASE WHEN ERROR_NUMBER() = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado error 50400 obtenido ', ERROR_NUMBER(), N': ', LEFT(ERROR_MESSAGE(), 100)));
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END CATCH
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.sp_vx_equipo_mover @actor_id = @admin, @tipo_activo = 'EQUIPO', @activo_id = @cM, @lugar_id = @lBanco, @nota = N'QA V039 sin confianza', @fuente = 'BALIZA', @desde = '2027-01-15T08:00:00';
        INSERT @r (n, st, d) VALUES (N'7.5g Mover con fuente BALIZA sin confianza_pct falla con 50400', 'FALLO', N'no hubo error');
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END TRY
    BEGIN CATCH
        INSERT @r (n, st, d) VALUES (N'7.5g Mover con fuente BALIZA sin confianza_pct falla con 50400',
            CASE WHEN ERROR_NUMBER() = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT(N'esperado error 50400 obtenido ', ERROR_NUMBER(), N': ', LEFT(ERROR_MESSAGE(), 100)));
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END CATCH
END

-- ---------- Nada debe quedar escrito ----------
INSERT @r (n, st, d) VALUES (N'7.9) Nada quedo escrito: sin lecturas >= 2027, sin posturas / ubicaciones / avisos de los CEROS sinteticos y sin transaccion abierta',
    CASE WHEN @@TRANCOUNT = 0
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01')
          AND NOT EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE equipo_id IN (SELECT equipo_id FROM @sint))
          AND NOT EXISTS (SELECT 1 FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND activo_id IN (SELECT sid FROM @sint))
          AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE equipo_id IN (SELECT equipo_id FROM @sint) AND detectado_en >= '2027-01-01')
          AND NOT EXISTS (SELECT 1 FROM dbo.EstadoRegistros WHERE event_time >= '2027-01-01') THEN 'OK' ELSE 'FALLO' END,
    CONCAT(N'transacciones abiertas ', @@TRANCOUNT, N'; lecturas >= 2027: ', (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante >= '2027-01-01'),
           N'; EstadoRegistros >= 2027: ', (SELECT COUNT(*) FROM dbo.EstadoRegistros WHERE event_time >= '2027-01-01')));

-- ============================================================================================================
-- Resultado
-- ============================================================================================================
SELECT CASE st WHEN 'OK' THEN 'OK   ' WHEN 'FALLO' THEN 'FALLO' ELSE 'INFO ' END AS resultado, n AS prueba, d AS detalle FROM @r ORDER BY id;
DECLARE @n_ok INT = (SELECT COUNT(*) FROM @r WHERE st = 'OK'), @n_fallo INT = (SELECT COUNT(*) FROM @r WHERE st = 'FALLO'), @n_info INT = (SELECT COUNT(*) FROM @r WHERE st = 'INFO');
SELECT N'RESUMEN lote A fase 2 + V039' AS titulo, @n_ok AS ok, @n_fallo AS fallo, @n_info AS info, @n_ok + @n_fallo + @n_info AS total;
IF @n_fallo > 0
BEGIN
    SET @s = (SELECT STRING_AGG(LEFT(n, 4), N' ') FROM @r WHERE st = 'FALLO');
    DECLARE @m NVARCHAR(400) = CONCAT(N'Lote A QA: ', @n_fallo, N' prueba(s) en FALLO: ', LEFT(@s, 300));
    THROW 51000, @m, 1;
END
PRINT 'Lote A QA: sin FALLO.';
GO
