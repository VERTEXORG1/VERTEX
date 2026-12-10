-- plan_A.inc.sql : PLAN del lote A de la linea 2 (julio 2026; horas de Colombia + 5 h = UTC). Lo incluyen 10, 20 y 40: una sola fuente de horas.
-- Requiere DECLARE @seed INT. Nada despues del cierre de A (21/07 13:00 UTC): el cambio de formato y el lote B van despues.
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-08-01T05:00:00';   -- julio de Colombia
DECLARE @A0 DATETIME2(0) = '2026-07-01T19:00:00', @A1 DATETIME2(0) = '2026-07-21T13:00:00';   -- A: 01/07 14:00 -> 21/07 08:00 Col
CREATE TABLE #plan (letra CHAR(1) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL,
                    m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL, pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL);
INSERT #plan (letra, producto, formato, ini, fin, m2, pz, pct1, pct2) VALUES
 ('A', N'Itria gris', N'60x60', @A0, @A1, 180000, 500000, 0.90, 0.09);    -- rotura = 1 %
-- CEROS EN MARCHA en A (los demas de L2 -058 C02, 039 C05, 029 C08, 069 C09, 021 C10- estan conectados pero apagados: NO envian lecturas ni paquetes)
CREATE TABLE #set (per CHAR(1) COLLATE DATABASE_DEFAULT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (per, cod));
INSERT #set (per, cod) VALUES ('A', 'CERO-060'), ('A', 'CERO-010'), ('A', 'CERO-053'), ('A', 'CERO-033'), ('A', 'CERO-056');
