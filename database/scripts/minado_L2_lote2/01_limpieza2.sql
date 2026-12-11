-- 01_limpieza2.sql (minado L2 lote 2): segunda limpieza, aprobada por el usuario el 11/12/2026 tras el verificador 13 y el diagnostico del agente 09.
-- Excepcion a «sin parches» (igual que 00). Guardas por conteo exacto; una transaccion; solo VERTEX_PRUEBA y modo demo = 1.
--  1) 6 avisos SIN_DATOS falsos o duplicados:
--     010/053/060 (detectado 27/07 05:00 UTC, cerrados 05/08 19:00): creados con lecturas parciales (revision intermedia); esos CEROS leen todo el lote 2.
--     058 (detectado 21/07 13:00, ultima_lectura NULL): lo creo la corrida de julio; 058 lee desde el 21/07 13:05.
--     033/056 CERRADOS (detectado 27/07 13:00, cerrados 21/07 13:00, antes de detectarse): duplicados de los PENDIENTE verdaderos, que se quedan.
--  2) Restos del agosto viejo: Nodos.ultimo_contacto 01/09 (60 nodos) -> ultima lectura real del nodo; TomaPresencia de tomas 26/27/28/30 (18-22/08)
--     -> 01/07 (siguen conectadas); CajasInversores L2-C03/C04/C05 actualizada_en (18-22/08) -> su activada_en.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF dbo.fn_vx_modo_demo() <> 1 THROW 50001, N'Modo demo apagado.', 1;
DECLARE @lim DATETIME2(0) = '2026-07-28T00:00:00', @dic DATETIME2(0) = '2026-12-01T00:00:00';
DROP TABLE IF EXISTS #sd;
SELECT c.cambio_id INTO #sd FROM dbo.CambiosEstado c JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id
WHERE c.tipo = 'SIN_DATOS' AND c.estado = 'CERRADO' AND (
      (e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060') AND c.detectado_en = '2026-07-27T05:00:00' AND c.cerrado_en = '2026-08-05T19:00:00')
   OR (e.codigo = 'CERO-058' AND c.detectado_en = '2026-07-21T13:00:00' AND c.ultima_lectura IS NULL)
   OR (e.codigo IN ('CERO-033', 'CERO-056') AND c.detectado_en = '2026-07-27T13:00:00' AND c.cerrado_en = '2026-07-21T13:00:00'));
DECLARE @sd INT = (SELECT COUNT(*) FROM #sd),
        @nd INT = (SELECT COUNT(*) FROM dbo.Nodos WHERE ultimo_contacto >= @lim AND ultimo_contacto < @dic),
        @tp INT = (SELECT COUNT(*) FROM dbo.TomaPresencia WHERE actualizada_en >= @lim AND actualizada_en < @dic),
        @cj INT = (SELECT COUNT(*) FROM dbo.CajasInversores WHERE actualizada_en >= @lim AND actualizada_en < @dic);
PRINT '# 01 conteo previo: SIN_DATOS falsos=' + CAST(@sd AS VARCHAR(4)) + ' nodos=' + CAST(@nd AS VARCHAR(4)) + ' presencia=' + CAST(@tp AS VARCHAR(4)) + ' cajas=' + CAST(@cj AS VARCHAR(4));
IF @sd = 0 AND @nd = 0 AND @tp = 0 AND @cj = 0 PRINT '# 01 nada que limpiar (ya hecho)';
ELSE
BEGIN
    IF @sd <> 6 OR @nd <> 60 OR @tp <> 4 OR @cj <> 3
        THROW 50006, N'El conteo previo no coincide (esperado: 6 SIN_DATOS, 60 nodos, 4 presencias, 3 cajas). No se toca nada.', 1;
    BEGIN TRAN;
    UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'CambiosEstado' AND Estado <> 'ELIMINADA' AND Clave IN (SELECT CONVERT(NVARCHAR(100), cambio_id) FROM #sd);
    DELETE c FROM dbo.CambiosEstado c JOIN #sd s ON s.cambio_id = c.cambio_id;
    IF @@ROWCOUNT <> 6 THROW 50006, N'No se borraron los 6 SIN_DATOS.', 1;
    UPDATE n SET ultimo_contacto = (SELECT MAX(l.instante) FROM dbo.LecturasNodo5min l WHERE l.nodo_num = n.nodo_num)
    FROM dbo.Nodos n WHERE n.ultimo_contacto >= @lim AND n.ultimo_contacto < @dic;
    IF @@ROWCOUNT <> 60 THROW 50006, N'No se corrigieron los 60 nodos.', 1;
    UPDATE dbo.TomaPresencia SET actualizada_en = '2026-07-01T00:00:00' WHERE actualizada_en >= @lim AND actualizada_en < @dic;
    IF @@ROWCOUNT <> 4 THROW 50006, N'No se corrigieron las 4 presencias.', 1;
    UPDATE dbo.CajasInversores SET actualizada_en = activada_en WHERE actualizada_en >= @lim AND actualizada_en < @dic;
    IF @@ROWCOUNT <> 3 THROW 50006, N'No se corrigieron las 3 cajas.', 1;
    -- L2 puede tener contacto legitimo hasta su ultima lectura (05/08 o 06/08); fuera de eso no debe quedar nada de agosto viejo
    IF EXISTS (SELECT 1 FROM dbo.Nodos WHERE ultimo_contacto >= '2026-08-07T00:00:00' AND ultimo_contacto < @dic)
        THROW 50006, N'Quedan nodos con contacto despues del 06/08.', 1;
    COMMIT;
    PRINT '# 01 hecho: 6 SIN_DATOS borrados (010/053/058/060 falsos; 033/056 duplicados), 60 nodos con su ultima lectura real, 4 presencias y 3 cajas a julio';
END
