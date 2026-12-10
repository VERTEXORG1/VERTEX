-- plan_L2.inc.sql : PLAN FIJO de la linea 2, jul-ago 2026 (horas de Colombia + 5 h = UTC). Lo incluyen 10, 15, 20, 30, 40 y 50: una sola fuente de horas.
-- Requiere DECLARE @seed INT. No hay SIGUE ni adelantos: arranque y cierre de cada lote caen EXACTAMENTE en estas horas.
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00';
DECLARE @A0 DATETIME2(0) = '2026-07-01T19:00:00', @A1 DATETIME2(0) = '2026-07-21T13:00:00',   -- A: 01/07 14:00 -> 21/07 08:00 Col
        @B0 DATETIME2(0) = '2026-07-21T19:00:00', @B1 DATETIME2(0) = '2026-08-05T22:00:00',   -- B: 21/07 14:00 -> 05/08 17:00 Col (cambio de formato A1-B0)
        @C0 DATETIME2(0) = '2026-08-05T23:00:00', @C1 DATETIME2(0) = '2026-08-31T21:00:00';   -- C: 05/08 18:00 -> 31/08 16:00 Col (hueco B1-C0)
CREATE TABLE #plan (letra CHAR(1) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL,
                    m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL, pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL);
INSERT #plan (letra, producto, formato, ini, fin, m2, pz, pct1, pct2) VALUES
 ('A', N'Itria gris',      N'60x60', @A0, @A1, 180000, 500000,  0.90, 0.09),    -- rotura = 1 %
 ('B', N'Cervino blanco',  N'30x60', @B0, @B1, 127500, 708333,  0.92, 0.05),    -- rotura = 3 %
 ('C', N'Solera',          N'30x60', @C0, @C1, 221000, 1227778, 0.89, 0.09);    -- rotura = 2 %
-- CEROS en marcha por periodo: A incluye el cambio de formato; B incluye el hueco (con equipos encendidos). 056 queda parado en B.
-- Los CEROS que entran por falla (021, 039) figuran en C, pero SOLO pertenecen a la linea y al lote desde su relevo (#ingreso; regla de sonda: el CERO de un lote es el que
-- da lecturas por su sonda). Sus filas de siembra en C10 y C05 (desde 01/07) NO cuentan: la etapa 20 no genera lecturas de 021/039 antes de su relevo y la 35 limpia las ya minadas.
CREATE TABLE #set (per CHAR(1) COLLATE DATABASE_DEFAULT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (per, cod));
INSERT #set (per, cod) VALUES ('A', 'CERO-060'), ('A', 'CERO-010'), ('A', 'CERO-053'), ('A', 'CERO-033'), ('A', 'CERO-056'),
 ('B', 'CERO-060'), ('B', 'CERO-010'), ('B', 'CERO-053'), ('B', 'CERO-033'),
 ('C', 'CERO-060'), ('C', 'CERO-010'), ('C', 'CERO-053'), ('C', 'CERO-033'), ('C', 'CERO-056'), ('C', 'CERO-069'), ('C', 'CERO-021'), ('C', 'CERO-039');
-- Relevos: instante (UTC) desde el cual el CERO pertenece a L2 (= entrada en la toma de la falla, etapa 15). Antes de eso no lee en L2 ni cuenta en el lote.
CREATE TABLE #ingreso (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, desde DATETIME2(0) NOT NULL);
INSERT #ingreso (cod, desde) VALUES ('CERO-021', '2026-08-18T16:00:00'), ('CERO-039', '2026-08-22T16:00:00');
