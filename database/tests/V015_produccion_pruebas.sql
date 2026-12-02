SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V015_produccion_pruebas.sql
-- Pruebas de V015 (programa de produccion) y sus procedimientos.
-- Ejecutar SOLO en VERTEX_PRUEBA (copia de VERTEX_DEMO), con una cuenta con escritura:
--   bash %USERPROFILE%/.vertex/pruebas/sqlrun.sh database/tests/V015_produccion_pruebas.sql
-- Necesita el usuario dir.produccion (DIRECTOR_PRODUCCION) y uno CONSULTA.
-- Al terminar DESHACE lo que creo (desactiva un momento los triggers de inalterabilidad,
-- solo aqui): no deja lotes de prueba en la base (02/12/2026).
-- En la copia, los CEROS entraron a sus tomas el 30/11 (semilla de V012) y las
-- mediciones demo van del 20/09 al 30/11: para probar el calculo con datos, la
-- prueba adelanta al 20/09 el "desde" de esas estancias (solo en VERTEX_PRUEBA).
-- Sale con error (51000) si alguna prueba falla.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO

-- Foto del estado inicial: al terminar se borra todo lo que la prueba crea (lotes, tramos,
-- m2, productos, formatos, auditoria PROD_* y consecutivo), aunque alguna prueba falle.
-- (No sirve una transaccion con ROLLBACK: los procedimientos usan XACT_ABORT ON y las
-- pruebas de error dejarian la transaccion condenada.)
-- Los lotes que ya estaban (p. ej. un programa cargado para revisar la pantalla) no se tocan:
-- ninguno puede estar EN PROCESO en las lineas 2, 3 o 4 (ahi la prueba pone lotes EN PROCESO).
IF OBJECT_ID('tempdb..#ini') IS NOT NULL DROP TABLE #ini;
SELECT (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo) AS ultimo,
       ISNULL((SELECT MAX(lote_id) FROM dbo.ProduccionLotes), 0) AS lote,
       ISNULL((SELECT MAX(tramo_id) FROM dbo.ProduccionTramos), 0) AS tramo,
       ISNULL((SELECT MAX(producto_id) FROM dbo.ProduccionProductos), 0) AS producto,
       ISNULL((SELECT MAX(formato_id) FROM dbo.ProduccionFormatos), 0) AS formato,
       ISNULL((SELECT MAX(fecha) FROM dbo.Auditoria), '2000-01-01') AS auditoria
INTO #ini;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea IN (2, 3, 4) AND estado = 'EN_PROCESO')
    THROW 51000, N'Hay un lote EN PROCESO en la linea 2, 3 o 4: la prueba necesita esas lineas libres.', 1;
-- Estancias de la semilla desde el 20/09 (inicio de las mediciones demo)
UPDATE dbo.TomaInversorHistorial SET desde = '2026-09-20T00:00:00'
WHERE hasta IS NULL AND desde >= '2026-11-30T00:00:00' AND desde < '2026-12-02T00:00:00';
GO

-- Sensor de piezas simulado (solo VERTEX_PRUEBA; aun no hay firmware): lineas 1 y 2,
-- el primer CERO de cada caja, un paquete por cada hora con alguna lectura de corriente
-- encendida en la linea del 25/11 al 30/11, con la misma hora en todas las cajas. Las piezas nunca suben de caja en caja (02/12/2026): 30 piezas por
-- paquete en la caja 1 y una perdida que solo crece con la posicion,
-- (posicion - 1) * r / 12 con r de 0 a 11 por paquete; obstruido por pieza ~1,2 s
-- (linea 1) y ~2,4 s (linea 2).
DELETE m FROM dbo.Mediciones m
WHERE m.variable_id IN (SELECT variable_id FROM dbo.Variables WHERE codigo IN ('PIEZAS', 'OBS_SUMA_MS'))
  AND m.provenance = 'SIMULADA';
;WITH cajas AS (
    SELECT c.linea, c.posicion, MIN(e.codigo) AS cero
    FROM dbo.TomaInversorHistorial h
    JOIN dbo.Tomas t ON t.toma_id = h.toma_id
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id AND c.linea IN (1, 2)
    JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id
    WHERE h.hasta IS NULL
    GROUP BY c.linea, c.posicion
),
encendidas AS (
    SELECT k.linea, m.event_time
    FROM cajas k
    JOIN dbo.EquiposCero e ON e.codigo = k.cero
    JOIN dbo.Mediciones m ON m.equipo_id = e.equipo_id
                         AND m.variable_id = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR')
                         AND m.event_time >= '2026-11-25T00:00:00' AND m.event_time < '2026-12-01T00:00:00'
                         AND m.valor > 0.1
),
paquetes AS (
    -- una hora por paquete en la linea (cualquier CERO encendido de la linea)
    SELECT linea, event_time, ABS(CHECKSUM(event_time)) % 12 AS r
    FROM encendidas GROUP BY linea, event_time
),
lect AS (
    SELECT k.linea, k.posicion, e.equipo_id, q.event_time,
           30 - ((k.posicion - 1) * q.r) / 12 AS piezas
    FROM cajas k
    JOIN dbo.EquiposCero e ON e.codigo = k.cero
    JOIN paquetes q ON q.linea = k.linea
)
INSERT INTO dbo.Mediciones (variable_id, equipo_id, valor, unidad, event_time, received_time, provenance, calidad)
SELECT v.variable_id, l.equipo_id,
       CASE v.codigo WHEN 'PIEZAS' THEN l.piezas
                     ELSE l.piezas * (CASE l.linea WHEN 1 THEN 1200 ELSE 2400 END + l.posicion * 6) END,
       v.unidad, l.event_time, l.event_time, 'SIMULADA', 'BUENA'
FROM lect l
CROSS JOIN dbo.Variables v
WHERE v.codigo IN ('PIEZAS', 'OBS_SUMA_MS');
GO

CREATE TABLE #t (nombre NVARCHAR(200), ok BIT, detalle NVARCHAR(500));
GO

CREATE OR ALTER PROCEDURE #esperar_error @nombre NVARCHAR(200), @sql NVARCHAR(MAX), @num INT, @like NVARCHAR(200) = NULL
AS
BEGIN
    BEGIN TRY
        EXEC sp_executesql @sql;
        INSERT INTO #t VALUES (@nombre, 0, N'No fallo');
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT INTO #t VALUES (@nombre,
            CASE WHEN ERROR_NUMBER() = @num AND (@like IS NULL OR ERROR_MESSAGE() COLLATE Latin1_General_CI_AS LIKE @like COLLATE Latin1_General_CI_AS) THEN 1 ELSE 0 END,
            CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE()));
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE #ok @nombre NVARCHAR(200), @cond BIT, @detalle NVARCHAR(500) = NULL
AS INSERT INTO #t VALUES (@nombre, ISNULL(@cond, 0), @detalle);
GO

DECLARE @dir UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'dir.produccion');
DECLARE @consulta UNIQUEIDENTIFIER = (SELECT TOP (1) u.usuario_id FROM dbo.Usuarios u JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
                                      JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = 'CONSULTA');
DECLARE @ultimo0 INT = (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo);
DECLARE @s NVARCHAR(MAX), @c BIT, @x NVARCHAR(500);

-- 1) Permisos
SET @s = N'EXEC dbo.sp_vx_produccion_programa_cargar ''' + CAST(@consulta AS NVARCHAR(36)) + N''', N''[{"fila":1}]'', 0';
EXEC #esperar_error N'CONSULTA no carga el programa', @s, 50403;

-- 2) Carga: vista previa y confirmacion (6 lotes)
DECLARE @j NVARCHAR(MAX) = N'[
{"fila":1,"producto":"Diamante","formato":"60x60","linea":"1","inicio":"25/11/2026 06:00","fin":"26/11/2026 18:00","m2":"3.200"},
{"fila":2,"producto":"Piedra Gris","formato":"60 X 120","linea":"2","inicio":"27/11/2026 06:00","fin":"29/11/2026 06:00","m2":"4.300,5"},
{"fila":3,"producto":"Mármol Crema","formato":"45*45","linea":"3","inicio":"10/12/2026 06:00","fin":"12/12/2026 06:00","m2":"6000"},
{"fila":4,"producto":"Madera Roble","formato":"20x120","linea":"4","inicio":"11/12/2026 06:00","fin":"12/12/2026 18:00","m2":"1800"},
{"fila":5,"producto":"Cemento Humo","formato":"80x80","linea":"4","inicio":"14/12/2026 06:00","fin":"15/12/2026 18:00","m2":"3800"},
{"fila":6,"producto":"Beige Lino","formato":"30x60","linea":"6","inicio":"15/12/2026 06:00","fin":"16/12/2026 18:00","m2":"2200"},
{"fila":7,"producto":"Malo","formato":"abc","linea":"9","inicio":"32/12/2026 06:00","fin":"","m2":"-3"}
]';
-- (devuelve dos conjuntos de forma distinta: se comprueba en las tablas, no con INSERT EXEC)
DECLARE @lotes0 INT = (SELECT COUNT(*) FROM dbo.ProduccionLotes);
EXEC dbo.sp_vx_produccion_programa_cargar @dir, @j, 0, NULL;
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ProduccionLotes) = @lotes0 AND (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo) = @ultimo0 THEN 1 ELSE 0 END;
EXEC #ok N'Vista previa: no graba ni consume el consecutivo', @c;

EXEC dbo.sp_vx_produccion_programa_cargar @dir, @j, 1, '127.0.0.1';
SET @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE numero > @ultimo0 AND estado = 'PROGRAMADO') = 6 THEN 1 ELSE 0 END;
EXEC #ok N'Confirmar carga 6 lotes PROGRAMADO (la fila rechazada no entra)', @c;
SET @c = CASE WHEN (SELECT ultimo FROM dbo.ProduccionLoteConsecutivo) = @ultimo0 + 6 THEN 1 ELSE 0 END;
EXEC #ok N'Consecutivo sin huecos', @c;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE ancho_cm = 60 AND largo_cm = 60 AND area_m2 = 0.36) THEN 1 ELSE 0 END;
EXEC #ok N'Formato 60x60 = 0,36 m2', @c;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 2 AND m2_programados = 4300.50
                                                         AND inicio_prog = '2026-11-27T11:00:00') THEN 1 ELSE 0 END;
EXEC #ok N'm2 con coma decimal y hora de Colombia a UTC', @c;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.Auditoria WHERE accion = 'PROD_PROGRAMA_CARGAR' AND area = 'PRO' AND resultado = 'EXITO') THEN 1 ELSE 0 END;
EXEC #ok N'Auditoria PROD_PROGRAMA_CARGAR (area PRO)', @c;

DECLARE @l1 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 1);
DECLARE @l2 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 2);
DECLARE @l3 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 3);
DECLARE @l4 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 4);
DECLARE @l5 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 5);
DECLARE @l6 INT = (SELECT lote_id FROM dbo.ProduccionLotes WHERE numero = @ultimo0 + 6);

-- 3) Tramos del pasado (como si se hubieran registrado en noviembre): insercion directa,
--    que es lo unico que permiten los triggers, para probar el calculo con mediciones reales.
INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                  cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
SELECT l.lote_id, 1, l.linea, l.formato_id, f.area_m2, '2026-11-25T11:24:00', @dir, N'Arranque de turno, molde nuevo.', '2026-11-25T11:25:00', 'PAQUETE',
       'FINALIZAR', '2026-11-26T19:09:00', @dir, N'Lote completo, pasa a esmaltado.', '2026-11-26T19:10:00', 'PAQUETE'
FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @l1;
UPDATE dbo.ProduccionLotes SET estado = 'TERMINADO' WHERE lote_id = @l1;

INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente,
                                  cierre_tipo, cierre_clic, cierre_por, cierre_nota, fin_real, fin_fuente)
SELECT l.lote_id, 1, l.linea, l.formato_id, f.area_m2, '2026-11-27T11:47:00', @dir, N'Arranque normal del lote.', '2026-11-27T11:48:00', 'PAQUETE',
       'DETENER', '2026-11-28T08:19:00', @dir, N'Detenido: producto no conforme, espesor fuera de rango.', '2026-11-28T08:20:00', 'PAQUETE'
FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @l2;
INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
SELECT l.lote_id, 2, l.linea, l.formato_id, f.area_m2, '2026-11-29T12:09:00', @dir, N'Se reanuda con la prensa ajustada.', '2026-11-29T12:10:00', 'PAQUETE'
FROM dbo.ProduccionLotes l JOIN dbo.ProduccionFormatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @l2;
UPDATE dbo.ProduccionLotes SET estado = 'EN_PROCESO' WHERE lote_id = @l2;

DECLARE @r TABLE (confirmadas INT, sellados INT, ocupado BIT);
INSERT INTO @r EXEC dbo.sp_vx_produccion_horas_confirmar;
SELECT @c = CASE WHEN sellados >= 2 THEN 1 ELSE 0 END, @x = CONCAT(confirmadas, ' confirmadas, ', sellados, ' sellados') FROM @r;
EXEC #ok N'Confirmar horas sella los 2 tramos cerrados', @c, @x;

DECLARE @t1 INT = (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @l1 AND numero = 1);
DECLARE @t2a INT = (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @l2 AND numero = 1);
DECLARE @t2b INT = (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @l2 AND numero = 2);
SELECT @c = CASE WHEN t.sellado_en IS NOT NULL AND t.hash IS NOT NULL AND t.horas > 0 AND t.ah > 0
                       AND (SELECT COUNT(*) FROM dbo.ProduccionTramoCajas WHERE tramo_id = t.tramo_id) >= 10 THEN 1 ELSE 0 END,
       @x = CONCAT('horas ', t.horas, ', A·h ', t.ah, ', filas ', (SELECT COUNT(*) FROM dbo.ProduccionTramoCajas WHERE tramo_id = t.tramo_id))
FROM dbo.ProduccionTramos t WHERE t.tramo_id = @t1;
EXEC #ok N'Tramo sellado con horas, A·h y foto de los CEROS de la linea', @c, @x;
SELECT @c = CASE WHEN piezas_prom > 0 AND m2_prom = piezas_prom * 0.36 AND perdida >= 0 AND obstruido_s BETWEEN 1.2 AND 1.3 THEN 1 ELSE 0 END,
       @x = CONCAT('piezas ', piezas_prom, ', m2 ', m2_prom, ', perdida ', perdida, ', obstruido ', obstruido_s)
FROM dbo.ProduccionTramos WHERE tramo_id = @t1;
EXEC #ok N'Sensor: piezas y m2 = promedio de cajas, perdida, obstruido', @c, @x;
-- Horas del tramo: cada CERO <= duracion del tramo
SELECT @c = CASE WHEN MAX(horas) <= DATEDIFF(MINUTE, '2026-11-25T11:25:00', '2026-11-26T19:10:00') / 60.0 + 0.01 THEN 1 ELSE 0 END,
       @x = CONCAT('max horas por CERO ', MAX(horas))
FROM dbo.ProduccionTramoCajas WHERE tramo_id = @t1;
EXEC #ok N'Horas por CERO no superan la duracion del tramo', @c, @x;
SELECT @c = CASE WHEN r.horas > 0 AND (SELECT sellado_en FROM dbo.ProduccionTramos WHERE tramo_id = @t2b) IS NULL THEN 1 ELSE 0 END,
       @x = CONCAT('horas en vivo ', r.horas)
FROM dbo.fn_vx_produccion_tramo_resumen(@t2b) r;
EXEC #ok N'Tramo abierto: calculo en vivo', @c, @x;

-- 4) Inalterabilidad
SET @s = N'UPDATE dbo.ProduccionTramos SET inicio_nota = N''cambio de nota posterior'' WHERE tramo_id = ' + CAST(@t2b AS NVARCHAR(10));
EXEC #esperar_error N'No se cambia una columna ya escrita', @s, 50400;
SET @s = N'UPDATE dbo.ProduccionTramos SET fin_fuente = fin_fuente WHERE tramo_id = ' + CAST(@t1 AS NVARCHAR(10));
EXEC #esperar_error N'Un tramo sellado no se toca', @s, 50400;
SET @s = N'DELETE FROM dbo.ProduccionTramos WHERE tramo_id = ' + CAST(@t1 AS NVARCHAR(10));
EXEC #esperar_error N'Un tramo no se borra', @s, 50400;
SET @s = N'DELETE FROM dbo.ProduccionTramoCajas WHERE tramo_id = ' + CAST(@t1 AS NVARCHAR(10));
EXEC #esperar_error N'La foto de cajas no se borra', @s, 50400;
SET @s = N'DELETE FROM dbo.ProduccionLotes WHERE lote_id = ' + CAST(@l1 AS NVARCHAR(10));
EXEC #esperar_error N'Un lote no se borra', @s, 50400;

-- 5) m2 de primera, segunda y rotura: una sola vez
EXEC dbo.sp_vx_produccion_m2_guardar @dir, @t1, 3050, 60, 42, N'Datos del informe de calidad.', NULL;
EXEC #ok N'm2 guardados', 1;
SET @s = N'EXEC dbo.sp_vx_produccion_m2_guardar ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@t1 AS NVARCHAR(10)) + N', 1, 1, 1, N''Segundo intento de guardar.''';
EXEC #esperar_error N'm2 no se guardan dos veces', @s, 50409;
SET @s = N'UPDATE dbo.ProduccionTramoM2 SET m2_primera = 1 WHERE tramo_id = ' + CAST(@t1 AS NVARCHAR(10));
EXEC #esperar_error N'm2 no se editan', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_produccion_m2_guardar ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@t2b AS NVARCHAR(10)) + N', 1, 1, 1, N''corta''';
EXEC #esperar_error N'm2: nota minima de 10', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_produccion_m2_guardar ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@t2b AS NVARCHAR(10)) + N', 1, 1, 1, N''Tramo todavia abierto.''';
EXEC #esperar_error N'm2: un tramo abierto se rechaza', @s, 50409, N'%abierto%';
-- Piezas que no suben de caja en caja (caja 1 = la mas cercana a la prensa)
SELECT @c = CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END, @x = CONCAT(COUNT(*), ' cajas con aumento')
FROM (SELECT piezas, LAG(piezas) OVER (PARTITION BY tramo_id ORDER BY posicion) AS antes
      FROM (SELECT tc.tramo_id, tc.posicion, MAX(tc.piezas) AS piezas
            FROM dbo.ProduccionTramoCajas tc
            WHERE tc.tramo_id IN (@t1, @t2a) AND tc.piezas IS NOT NULL GROUP BY tc.tramo_id, tc.posicion) a) b
WHERE piezas > antes;
EXEC #ok N'Simulacion: las piezas no suben de caja en caja', @c, @x;

-- 6) Maquina de estados
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l3 AS NVARCHAR(10)) + N', ''INICIAR'', N''corta''';
EXEC #esperar_error N'Nota minima de 10 caracteres', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l1 AS NVARCHAR(10)) + N', ''DETENER'', N''Detener un lote terminado''';
EXEC #esperar_error N'No se detiene un lote TERMINADO', @s, 50409;

CREATE TABLE #a (lote_id INT, codigo VARCHAR(13), estado VARCHAR(12), tramo_id INT, tramo_numero SMALLINT, m2_tramo_id INT);
INSERT INTO #a EXEC dbo.sp_vx_produccion_lote_accion @dir, @l3, 'INICIAR', N'Arranque del lote en la linea 3.', NULL;
SELECT @c = CASE WHEN estado = 'EN_PROCESO' AND tramo_numero = 1 THEN 1 ELSE 0 END FROM #a;
EXEC #ok N'Iniciar: EN PROCESO y tramo 1', @c;
DELETE FROM @r;
INSERT INTO @r EXEC dbo.sp_vx_produccion_horas_confirmar;
SELECT @c = CASE WHEN inicio_real = inicio_clic AND inicio_fuente = 'CLIC' THEN 1 ELSE 0 END, @x = CONCAT(inicio_fuente, ' ', inicio_real)
FROM dbo.ProduccionTramos WHERE lote_id = @l3;
EXEC #ok N'Sin datos recientes de la linea: hora del clic', @c, @x;

-- Linea 4: adelantar el lote 5 (el 4 era antes) y bloquear un segundo EN PROCESO
DELETE FROM #a;
INSERT INTO #a EXEC dbo.sp_vx_produccion_lote_accion @dir, @l5, 'INICIAR', N'Se adelanta: falta el engobe del lote anterior.', NULL;
SET @c = (SELECT adelantado FROM dbo.ProduccionLotes WHERE lote_id = @l5);
EXEC #ok N'Iniciar antes que otro programado: adelantado', @c;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l4 AS NVARCHAR(10)) + N', ''INICIAR'', N''Intento de segundo lote en la linea''';
EXEC #esperar_error N'Un solo lote EN PROCESO por linea', @s, 50409, N'%EN PROCESO en la linea 4%';

-- Detener, reanudar (tramo nuevo), finalizar
DELETE FROM #a;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l5 AS NVARCHAR(10)) + N', ''DETENER'', N''Pausa con m2 incompletos'', NULL, 10, NULL, 1';
EXEC #esperar_error N'Accion con m2: los tres o ninguno', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l4 AS NVARCHAR(10)) + N', ''INICIAR'', N''Iniciar con m2 no se permite'', NULL, 1, 1, 1';
EXEC #esperar_error N'm2 solo con detener, finalizar o cancelar', @s, 50400;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_accion ''' + CAST(@dir AS NVARCHAR(36)) + N''', ' + CAST(@l4 AS NVARCHAR(10)) + N', ''CANCELAR'', N''Cancelar programado con m2'', NULL, 1, 1, 1';
EXEC #esperar_error N'Cancelar un PROGRAMADO con m2: sin tramo', @s, 50409, N'%no tiene tramos%';
SET @c = CASE WHEN (SELECT estado FROM dbo.ProduccionLotes WHERE lote_id = @l4) = 'PROGRAMADO' THEN 1 ELSE 0 END;
EXEC #ok N'El rechazo no cambia el estado', @c;
CREATE TABLE #am (lote_id INT, codigo VARCHAR(13), estado VARCHAR(12), tramo_id INT, tramo_numero SMALLINT, m2_tramo_id INT);
INSERT INTO #am EXEC dbo.sp_vx_produccion_lote_accion @dir, @l5, 'DETENER', N'Falta insumo: esmalte blanco en reposicion.', NULL, 900, 40, 12.5;
SELECT @c = CASE WHEN a.estado = 'DETENIDO' AND m.tramo_id = a.tramo_id AND m.m2_primera = 900 AND m.m2_rotura = 12.5 THEN 1 ELSE 0 END
FROM #am a LEFT JOIN dbo.ProduccionTramoM2 m ON m.tramo_id = a.m2_tramo_id;
EXEC #ok N'Pausar con m2: estado y m2 en una transaccion', @c;
INSERT INTO #a EXEC dbo.sp_vx_produccion_lote_accion @dir, @l5, 'REANUDAR', N'Llego el esmalte, se reanuda el lote.', NULL;
SELECT @c = CASE WHEN COUNT(*) = 2 AND SUM(CASE WHEN cierre_tipo = 'DETENER' THEN 1 ELSE 0 END) = 1 THEN 1 ELSE 0 END
FROM dbo.ProduccionTramos WHERE lote_id = @l5;
EXEC #ok N'Reanudar crea un tramo nuevo', @c;
DELETE FROM #am;
INSERT INTO #am EXEC dbo.sp_vx_produccion_lote_accion @dir, @l5, 'FINALIZAR', N'Lote completo y revisado por calidad.', NULL, 1200, 30, 8;
SELECT @c = CASE WHEN (SELECT COUNT(*) FROM dbo.ProduccionTramoM2 m JOIN dbo.ProduccionTramos t ON t.tramo_id = m.tramo_id WHERE t.lote_id = @l5) = 2 THEN 1 ELSE 0 END;
EXEC #ok N'Cerrar con m2: m2 del tramo 2', @c;
DELETE FROM @r;
INSERT INTO @r EXEC dbo.sp_vx_produccion_horas_confirmar;
SELECT @c = CASE WHEN COUNT(*) = 2 AND COUNT(sellado_en) = 2 THEN 1 ELSE 0 END FROM dbo.ProduccionTramos WHERE lote_id = @l5;
EXEC #ok N'Finalizar: los 2 tramos quedan sellados', @c;
SELECT @c = CASE WHEN COUNT(*) = 2 AND COUNT(piezas_prom) = 0 THEN 1 ELSE 0 END FROM dbo.ProduccionTramos WHERE lote_id = @l5;
EXEC #ok N'Linea sin sensor de piezas: piezas en NULL', @c;
SET @c = CASE WHEN (SELECT estado FROM dbo.ProduccionLotes WHERE lote_id = @l5) = 'TERMINADO' THEN 1 ELSE 0 END;
EXEC #ok N'Lote TERMINADO', @c;

-- Cancelar un programado
INSERT INTO #a EXEC dbo.sp_vx_produccion_lote_accion @dir, @l6, 'CANCELAR', N'Se cancela: el cliente retiro el pedido.', NULL;
SET @c = CASE WHEN EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @l6 AND estado = 'CANCELADO' AND cancelado_nota IS NOT NULL) THEN 1 ELSE 0 END;
EXEC #ok N'Cancelar un PROGRAMADO', @c;

-- Cancelar un EN PROCESO con m2 (02/12/2026): cierra el tramo y graba los m2 en una transaccion
DELETE FROM #am;
INSERT INTO #am EXEC dbo.sp_vx_produccion_lote_accion @dir, @l3, 'CANCELAR', N'Se cancela: rotura del molde de la prensa.', NULL, 300, 15, 4.5;
SELECT @c = CASE WHEN a.estado = 'CANCELADO' AND m.tramo_id = a.tramo_id AND m.m2_primera = 300 AND m.m2_rotura = 4.5
                       AND t.cierre_tipo = 'CANCELAR' THEN 1 ELSE 0 END
FROM #am a LEFT JOIN dbo.ProduccionTramoM2 m ON m.tramo_id = a.m2_tramo_id LEFT JOIN dbo.ProduccionTramos t ON t.tramo_id = a.tramo_id;
EXEC #ok N'Cancelar con m2: CANCELADO, tramo cerrado y m2 grabados', @c;

-- 7) Listado y detalle
CREATE TABLE #lotes (lote_id INT, codigo VARCHAR(13), producto NVARCHAR(100), formato NVARCHAR(12), area_m2 DECIMAL(9, 4), linea TINYINT, estado VARCHAR(12),
                     inicio_prog DATETIME2(0), fin_prog DATETIME2(0), m2_programados DECIMAL(12, 2), adelantado BIT, pendiente BIT);
CREATE TABLE #rec (m2_programados DECIMAL(14, 2), piezas DECIMAL(14, 2), m2_sensor DECIMAL(14, 4), m2_primera DECIMAL(14, 2), m2_segunda DECIMAL(14, 2),
                   m2_rotura DECIMAL(14, 2), horas DECIMAL(14, 4), ah DECIMAL(16, 4));
-- (INSERT EXEC solo toma el primer conjunto si tienen la misma forma; se prueba el listado con la linea 1)
EXEC dbo.sp_vx_produccion_lotes_listar 1, NULL;
EXEC dbo.sp_vx_produccion_lote_detalle @l2;
SET @s = N'EXEC dbo.sp_vx_produccion_lote_detalle -1';
EXEC #esperar_error N'Detalle de un lote inexistente', @s, 50404;

-- 8) Umbrales
SET @s = N'EXEC dbo.sp_vx_produccion_config_cambiar ''' + CAST(@dir AS NVARCHAR(36)) + N''', ''PROD_HUECO_MAX_MIN'', ''20''';
EXEC #esperar_error N'Solo el administrador cambia umbrales', @s, 50403;
DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo');
SET @s = N'EXEC dbo.sp_vx_produccion_config_cambiar ''' + CAST(@admin AS NVARCHAR(36)) + N''', ''PROD_HUECO_MAX_MIN'', ''500''';
EXEC #esperar_error N'Umbral fuera de rango', @s, 50400;

SELECT nombre, CASE ok WHEN 1 THEN 'OK' ELSE 'FALLA' END AS resultado, detalle FROM #t;

-- Deshacer lo creado por la prueba (solo VERTEX_PRUEBA)
DECLARE @iL INT, @iT INT, @iP INT, @iF INT, @iA DATETIME2, @iU INT;
SELECT @iL = lote, @iT = tramo, @iP = producto, @iF = formato, @iA = auditoria, @iU = ultimo FROM #ini;
DISABLE TRIGGER dbo.TR_ProdLotes_no_borrar ON dbo.ProduccionLotes;
DISABLE TRIGGER dbo.TR_ProdTramos_no_borrar ON dbo.ProduccionTramos;
DISABLE TRIGGER dbo.TR_ProdTrCajas_solo_insertar ON dbo.ProduccionTramoCajas;
DISABLE TRIGGER dbo.TR_ProdTrM2_solo_insertar ON dbo.ProduccionTramoM2;
DELETE FROM dbo.ProduccionTramoM2 WHERE tramo_id IN (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id > @iL);
DELETE FROM dbo.ProduccionTramoCajas WHERE tramo_id IN (SELECT tramo_id FROM dbo.ProduccionTramos WHERE lote_id > @iL);
DELETE FROM dbo.ProduccionTramos WHERE lote_id > @iL;
DELETE FROM dbo.ProduccionLotes WHERE lote_id > @iL;
DELETE FROM dbo.ProduccionProductos WHERE producto_id > @iP AND producto_id NOT IN (SELECT producto_id FROM dbo.ProduccionLotes);
DELETE FROM dbo.ProduccionFormatos WHERE formato_id > @iF AND formato_id NOT IN (SELECT formato_id FROM dbo.ProduccionLotes)
                                     AND formato_id NOT IN (SELECT formato_id FROM dbo.ProduccionTramos);
ENABLE TRIGGER dbo.TR_ProdLotes_no_borrar ON dbo.ProduccionLotes;
ENABLE TRIGGER dbo.TR_ProdTramos_no_borrar ON dbo.ProduccionTramos;
ENABLE TRIGGER dbo.TR_ProdTrCajas_solo_insertar ON dbo.ProduccionTramoCajas;
ENABLE TRIGGER dbo.TR_ProdTrM2_solo_insertar ON dbo.ProduccionTramoM2;
UPDATE dbo.ProduccionLoteConsecutivo SET ultimo = @iU;
DELETE FROM dbo.Auditoria WHERE fecha > @iA AND accion LIKE 'PROD[_]%';
DBCC CHECKIDENT ('dbo.ProduccionLotes', RESEED, @iL) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.ProduccionTramos', RESEED, @iT) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.ProduccionProductos', RESEED, @iP) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.ProduccionFormatos', RESEED, @iF) WITH NO_INFOMSGS;
SELECT CONCAT(N'Lotes que quedan: ', COUNT(*), N' (antes de la prueba: ', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE lote_id <= @iL), N')') AS limpieza
FROM dbo.ProduccionLotes;

IF EXISTS (SELECT 1 FROM #t WHERE ok = 0)
    THROW 51000, N'Alguna prueba de V015 fallo.', 1;
PRINT 'V015: todas las pruebas OK.';
GO
