-- plan.inc.sql : PLAN FIJO de julio 2026 para L3, L5 y L6 (horas de Colombia + 5 h = UTC). Lo incluyen todas las etapas: una sola fuente de datos.
-- Todos los lotes arrancan 01/07 08:00 Col (13:00 UTC), 24/7 sin paros; lecturas solo desde el arranque hasta el fin de cada lote. L1 y L4 apagadas; L2 no se toca.
-- piezas = m2 / area de pieza (como L2: el m2 total incluye 1.ª, 2.ª y rotura); m2 = m2/dia x dias. Precios en COP/m2 (estimados, editables en Administracion).
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-08-01T05:00:00';
CREATE TABLE #plan (linea INT NOT NULL PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ancho INT NOT NULL, largo INT NOT NULL,
                    area DECIMAL(6, 4) NOT NULL, dias INT NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL,
                    pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL, precio1 DECIMAL(12, 2) NOT NULL, precio2 DECIMAL(12, 2) NOT NULL);
INSERT #plan (linea, producto, formato, ancho, largo, area, dias, ini, fin, m2, pz, pct1, pct2, precio1, precio2) VALUES
 (3, N'Cervino blanco', N'30x60', 30, 60, 0.18,  15, '2026-07-01T13:00:00', '2026-07-16T13:00:00', 127500,  708333, 0.92, 0.06, 48000, 45600),   -- 8.500 x 15 ; rotura 2 %
 (5, N'Solera',         N'30x60', 30, 60, 0.18,  26, '2026-07-01T13:00:00', '2026-07-27T13:00:00', 221000, 1227778, 0.89, 0.09, 48000, 45600),   -- 8.500 x 26 ; rotura 2 %
 (6, N'Crosella plata', N'90x45', 90, 45, 0.405, 17, '2026-07-01T13:00:00', '2026-07-18T13:00:00', 127500,  314815, 0.93, 0.05, 52000, 49400);   -- 7.500 x 17 ; rotura 2 %
-- CEROS en marcha por linea (los de las cajas de la linea; 021/039 etc. de L2 no se usan). Los entrantes (001, 006, 034) solo leen desde su relevo (#ingreso).
--  L3: 4 CEROS, 2 dobles (070 C02, 059 C05).  L5: 6 CEROS, 1 doble (016 C10) + 2 entrantes.  L6: 7 CEROS, 4 dobles (009, 054, 003, 052) + 1 entrante.
CREATE TABLE #set (per INT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (per, cod));
INSERT #set (per, cod) VALUES (3, 'CERO-008'), (3, 'CERO-065'), (3, 'CERO-070'), (3, 'CERO-059'),
 (5, 'CERO-015'), (5, 'CERO-026'), (5, 'CERO-002'), (5, 'CERO-041'), (5, 'CERO-016'), (5, 'CERO-028'), (5, 'CERO-001'), (5, 'CERO-006'),
 (6, 'CERO-044'), (6, 'CERO-064'), (6, 'CERO-036'), (6, 'CERO-009'), (6, 'CERO-054'), (6, 'CERO-003'), (6, 'CERO-052'), (6, 'CERO-034');
-- Cambios por falla: CERO que falla (primera ventana de falla, UTC), codigo del GA500 (oC = 7, bit 1; oH1 = 10, bit 8), fraccion maxima de ventanas con evento en su ultimo dia (pmax) y % de episodios de sobrecorriente (el resto temperatura)
CREATE TABLE #falla (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tf DATETIME2(0) NOT NULL, codigo INT NOT NULL, bits INT NOT NULL, pmax FLOAT NOT NULL, pc INT NOT NULL);
INSERT #falla (cod, tf, codigo, bits, pmax, pc) VALUES ('CERO-015', '2026-07-17T14:55:00', 7, 1, 0.92, 50), ('CERO-026', '2026-07-23T14:55:00', 10, 8, 0.92, 30), ('CERO-044', '2026-07-13T14:55:00', 7, 1, 0.92, 50);
-- Fallas leves para meses futuros (2 por linea): anomalias aisladas y recurrentes que nunca llegan al 30 % ni al cambio. T = temperatura alta, C = sobrecorriente.
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tipo CHAR(1) NOT NULL);
INSERT #lv (cod, tipo) VALUES ('CERO-008', 'T'), ('CERO-065', 'C'), ('CERO-002', 'T'), ('CERO-041', 'C'), ('CERO-064', 'T'), ('CERO-036', 'C');
-- Relevos: el CERO que sale va al banco con orden CORRECTIVA y el que entra viene de Disponibles (misma toma 1). Salida +15 min de la falla; llegada al banco +30 min; entrada a las 16:00 UTC.
CREATE TABLE #rel (linea INT NOT NULL, sale VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, entra VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, caja VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL, toma TINYINT NOT NULL,
                   serie VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, falla VARCHAR(4) NOT NULL, t_sale DATETIME2(0) NOT NULL, t_entra DATETIME2(0) NOT NULL, t_llega DATETIME2(0) NOT NULL, t_fin DATETIME2(0) NOT NULL,
                   banco VARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL, trab INT NOT NULL, esp INT NOT NULL);
INSERT #rel VALUES (5, 'CERO-015', 'CERO-001', 'L5-C01', 1, 'GA500-L5C01T1', 'oC',  '2026-07-17T15:10:00', '2026-07-17T16:00:00', '2026-07-17T15:40:00', '2026-07-20T19:00:00', 'BANCO_1', 480, 2880),
 (5, 'CERO-026', 'CERO-006', 'L5-C02', 1, 'GA500-L5C02T1', 'oH1', '2026-07-23T15:10:00', '2026-07-23T16:00:00', '2026-07-23T15:40:00', '2026-07-26T19:00:00', 'BANCO_2', 420, 2880),
 (6, 'CERO-044', 'CERO-034', 'L6-C02', 1, 'GA500-L6C02T1', 'oC',  '2026-07-13T15:10:00', '2026-07-13T16:00:00', '2026-07-13T15:40:00', '2026-07-16T19:00:00', 'BANCO_1', 450, 2880);
CREATE TABLE #ingreso (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, desde DATETIME2(0) NOT NULL);
INSERT #ingreso (cod, desde) SELECT entra, t_entra FROM #rel;
