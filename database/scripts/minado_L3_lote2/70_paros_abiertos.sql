/* 70_paros_abiertos.sql - L3 lote 2 (L3-2607-02)
   Los 24 paros EQUIPO de L3 abiertos desde 16/07 13:00 UTC (SIN_SENAL_WIFI) ya no deben quedar abiertos:
   A) las 24 sesiones enlazadas + 3810/3822 (CERO-059, sin paro): fin_motivo SIN_SENAL -> PARADA (26)
   B) 22 paros (1567, 1568, 1569..1588) se borran (CERO-008, CERO-065, MT-041..060): ahora son equipos que siguen marchando/sin paro
   C) 1589 y 1590 (CERO-070, dos tomas) quedan abiertos, CONFIRMADO, causa STANDBY_PRODUCCION
   Demo: correccion directa, sin historial. No llama sp_vx_*.
   Uso: sqlcmd ... -i 70_paros_abiertos.sql        (simulacion: CONFIRMAR 0)
        sqlcmd ... -v CONFIRMAR=1 -i 70_paros_abiertos.sql   (aplica) */
:setvar CONFIRMAR 0
SET NOCOUNT ON;
SET XACT_ABORT ON;

-- Guardas previas (antes de tocar nada)
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50001, N'#GUARDA: base distinta de VERTEX_PRUEBA', 1;
IF dbo.fn_vx_modo_demo() <> 1 THROW 50002, N'#GUARDA: modo demo apagado (el trigger no deja borrar paros)', 1;

DECLARE @confirmar BIT = $(CONFIRMAR);
DECLARE @l3 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE codigo = 'L3');
DECLARE @causa_standby INT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
DECLARE @t DATETIME2 = '2026-07-16 13:00:00';
DECLARE @n INT;

CREATE TABLE #borrar (paro_id INT PRIMARY KEY);
INSERT #borrar VALUES (1567),(1568),(1569),(1570),(1571),(1572),(1573),(1574),(1575),(1576),(1577),(1578),
  (1579),(1580),(1581),(1582),(1583),(1584),(1585),(1586),(1587),(1588);
CREATE TABLE #quedan (paro_id INT PRIMARY KEY);
INSERT #quedan VALUES (1589),(1590);
CREATE TABLE #antes (codigo VARCHAR(10) COLLATE DATABASE_DEFAULT, n INT);

IF @l3 IS NULL OR @causa_standby IS NULL THROW 50003, N'#GUARDA: no se halla L3 o la causa STANDBY_PRODUCCION', 1;

-- Conjunto exacto: los paros EQUIPO abiertos de L3 con inicio 16/07 13:00 son exactamente estos 24
SELECT @n = COUNT(*) FROM dbo.Paros
 WHERE alcance = 'EQUIPO' AND linea_id = @l3 AND fin IS NULL AND inicio = @t AND causa_sugerida_id = 14;
IF @n <> 24 THROW 50004, N'#GUARDA: no hay exactamente 24 paros EQUIPO abiertos de L3 a 16/07 13:00', 1;
SELECT @n = COUNT(*) FROM dbo.Paros p
 WHERE p.alcance = 'EQUIPO' AND p.linea_id = @l3 AND p.fin IS NULL AND p.inicio = @t
   AND (p.paro_id IN (SELECT paro_id FROM #borrar) OR p.paro_id IN (SELECT paro_id FROM #quedan));
IF @n <> 24 THROW 50005, N'#GUARDA: los 24 paro_id no coinciden con los esperados', 1;
SELECT @n = COUNT(*) FROM dbo.SesionesMarcha s JOIN dbo.Paros p ON p.paro_id = s.paro_id
 WHERE s.fin = @t AND s.fin_motivo = 'SIN_SENAL'
   AND (p.paro_id IN (SELECT paro_id FROM #borrar) OR p.paro_id IN (SELECT paro_id FROM #quedan));
IF @n <> 24 THROW 50006, N'#GUARDA: no hay exactamente 24 sesiones SIN_SENAL a 16/07 13:00 enlazadas', 1;
-- Ninguna otra tabla referencia estos paros (FK: IntervencionesMantenimiento, CambiosEstado, SesionesMarcha)
SELECT @n = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE paro_id IN (SELECT paro_id FROM #borrar))
          + (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE paro_id IN (SELECT paro_id FROM #borrar));
IF @n <> 0 THROW 50007, N'#GUARDA: hay IntervencionesMantenimiento/CambiosEstado enlazados a paros a borrar', 1;

INSERT #antes SELECT l.codigo, COUNT(*) FROM dbo.Paros p JOIN dbo.Lineas l ON l.linea_id = p.linea_id
 WHERE l.codigo IN ('L2','L5','L6') GROUP BY l.codigo;
CREATE TABLE #ses (sesion_id INT PRIMARY KEY);
INSERT #ses SELECT s.sesion_id FROM dbo.SesionesMarcha s
 WHERE s.paro_id IN (SELECT paro_id FROM #borrar UNION SELECT paro_id FROM #quedan);
-- + las 2 sesiones de CERO-059 (3810, 3822) cortadas igual a las 13:00 con SIN_SENAL, sin paro (siguen marchando a las 13:00:00)
INSERT #ses SELECT s.sesion_id FROM dbo.SesionesMarcha s
 WHERE s.sesion_id IN (3810, 3822) AND s.fin = @t AND s.fin_motivo = 'SIN_SENAL' AND s.paro_id IS NULL;
IF (SELECT COUNT(*) FROM #ses) <> 26 THROW 50008, N'#GUARDA: no son 26 sesiones (24 enlazadas + 3810/3822 de CERO-059)', 1;
DECLARE @txt NVARCHAR(200) = (SELECT STRING_AGG(codigo + '=' + CAST(n AS VARCHAR(10)), ' ') FROM #antes);
PRINT '#ANTES L2/L5/L6: ' + ISNULL(@txt, 'sin paros');

BEGIN TRAN;

-- Paso A: 26 sesiones SIN_SENAL -> PARADA (la linea paro por cambio de referencia; no perdio senal)
UPDATE s SET fin_motivo = 'PARADA'
  FROM dbo.SesionesMarcha s
 WHERE s.fin = @t AND s.fin_motivo = 'SIN_SENAL'
   AND s.sesion_id IN (SELECT sesion_id FROM #ses);
IF @@ROWCOUNT <> 26 THROW 50011, N'#PASO A: se esperaban 26 sesiones', 1;

-- Paso B: soltar referencias y borrar 22 paros
UPDATE dbo.SesionesMarcha SET paro_id = NULL WHERE paro_id IN (SELECT paro_id FROM #borrar);
IF @@ROWCOUNT <> 22 THROW 50012, N'#PASO B: se esperaban 22 sesiones enlazadas a soltar', 1;
-- (sin FK desde IntervencionesMantenimiento/CambiosEstado: verificado arriba = 0)
DELETE FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #borrar);   -- INSTEAD OF trigger: @@ROWCOUNT no fiable
SELECT @n = COUNT(*) FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #borrar);
IF @n <> 0 THROW 50013, N'#PASO B: quedaron paros sin borrar', 1;
SELECT @n = COUNT(*) FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #quedan);
IF @n <> 2 THROW 50014, N'#PASO B: el borrado toco los paros 1589/1590', 1;

-- Paso C: CERO-070 (1589, 1590) apagado en el lote: STANDBY_PRODUCCION confirmado, sigue abierto
UPDATE dbo.Paros
   SET causa_id = @causa_standby, estado = 'CONFIRMADO',
       nota = N'Apagado en el lote L3-2607-02 (Solera): no lo usa el producto',
       clasificado_por = NULL, clasificado_en = SYSUTCDATETIME()
 WHERE paro_id IN (SELECT paro_id FROM #quedan) AND fin IS NULL;
IF @@ROWCOUNT <> 2 THROW 50015, N'#PASO C: se esperaban 2 paros', 1;

-- Comprobacion final
SELECT @n = COUNT(*) FROM dbo.Paros WHERE alcance = 'EQUIPO' AND linea_id = @l3 AND fin IS NULL;
PRINT '#PAROS EQUIPO ABIERTOS L3 (esperado 2): ' + CAST(@n AS VARCHAR(10));
IF @n <> 2 THROW 50021, N'#FALLA: paros EQUIPO abiertos de L3 <> 2', 1;
SELECT @n = COUNT(*) FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #quedan)
   AND fin IS NULL AND estado = 'CONFIRMADO' AND causa_id = @causa_standby;
IF @n <> 2 THROW 50022, N'#FALLA: 1589/1590 no quedaron CONFIRMADO/STANDBY/abiertos', 1;
SELECT @n = COUNT(*) FROM dbo.SesionesMarcha s
 WHERE s.sesion_id IN (SELECT sesion_id FROM #ses) AND s.fin = @t AND s.fin_motivo = 'SIN_SENAL';
PRINT '#SESIONES SIN_SENAL 16/07 13:00 de L3 (esperado 0): ' + CAST(@n AS VARCHAR(10));
IF @n <> 0 THROW 50023, N'#FALLA: quedan sesiones SIN_SENAL a las 13:00', 1;
DECLARE @dif INT = (SELECT COUNT(*) FROM (
    SELECT l.codigo, COUNT(*) n FROM dbo.Paros p JOIN dbo.Lineas l ON l.linea_id = p.linea_id
     WHERE l.codigo IN ('L2','L5','L6') GROUP BY l.codigo) d
  FULL JOIN #antes a ON a.codigo = d.codigo WHERE ISNULL(d.n,-1) <> ISNULL(a.n,-1));
SET @txt = (SELECT STRING_AGG(l.codigo + '=' + CAST(c.n AS VARCHAR(10)), ' ')
  FROM (SELECT linea_id, COUNT(*) n FROM dbo.Paros GROUP BY linea_id) c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
  WHERE l.codigo IN ('L2','L5','L6'));
PRINT '#DESPUES L2/L5/L6: ' + ISNULL(@txt, 'sin paros') + '  (lineas distintas: ' + CAST(@dif AS VARCHAR(10)) + ')';
IF @dif <> 0 THROW 50024, N'#FALLA: cambio el conteo de paros de L2/L5/L6', 1;

IF @confirmar = 1 BEGIN COMMIT TRAN; PRINT '#COMMIT: aplicado'; END
ELSE BEGIN ROLLBACK TRAN; PRINT '#SIMULACION: revertido (CONFIRMAR=0)'; END
