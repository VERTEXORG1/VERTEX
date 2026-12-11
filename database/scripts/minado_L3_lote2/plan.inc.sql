-- plan.inc.sql : PARAMETROS DEL MINADO L3 LOTE 2 (UNICO lugar; lo incluyen todas las etapas). Horas en UTC (Colombia + 5 h). Las etapas no tienen datos escritos a mano. Una linea por corrida (#plan tiene 1 fila).
-- L3 lote 2: Solera 30x60 (producto_id 56), lote L3-2607-02. Lecturas desde el fin del lote anterior (@l0 = ultima lectura minada de L3, 16/07 13:00); cambio de REFERENCIA (mismo formato, otro producto) de @l0 a @ini; lote @ini -> @fin.
DROP TABLE IF EXISTS #plan, #set, #off, #lv, #lvfijo, #falla, #cj, #sch, #tm, #k, #fa, #ep, #res, #ses, #err_minado, #w30, #p30, #r30, #dia, #sem, #zc, #PZ, #zR, #zV, #NV, #bef, #zE;
DECLARE @seed INT = 20260701;   -- la misma semilla de las lecturas de julio de L3 (minado_L3L5L6_jul): da continuidad a los contadores de cada toma. NO cambiar.
DECLARE @lin INT = 3, @nceros INT = 6, @napag INT = 4, @ntomas INT = 12, @ncajas INT = 10, @dn_base DATE = '2026-07-01';   -- linea; CEROS en marcha; CEROS conectados y apagados (solo sonda); tomas con CERO (7 en marcha + 5 apagadas); cajas con nodo (las 10 de la linea)
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00', @l0 DATETIME2(0) = '2026-07-16T13:00:00', @dia0 DATE = '2026-07-16', @dia_fin DATE = '2026-08-12',
        @dia1 DATE = CASE WHEN '$(MODO)' = 'cuenta' THEN '2026-07-18' ELSE '2026-08-12' END;   -- dias de Colombia a minar: [dia0, dia1); en «cuenta» solo 2 dias (16 y 17/07); @dia_fin = fin real del rango (para el ritmo de las leves)
DECLARE @rev_desde DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia0 AS DATETIME2(0))), @rev_hasta DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia1 AS DATETIME2(0)));   -- rango de la revision (30): @desde explicito
CREATE TABLE #plan (linea INT NOT NULL PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ancho INT NOT NULL, largo INT NOT NULL,
                    area DECIMAL(6, 4) NOT NULL, l0 DATETIME2(0) NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL,
                    pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL, precio1 DECIMAL(12, 2) NOT NULL, precio2 DECIMAL(12, 2) NOT NULL);
-- m2 = 8.500/dia x 26 dias = 221.000; piezas = m2 / 0,18 = 1.227.778; 1.a/2.a/rotura = 92/6/2 %. Precios de Solera 30x60 ya existen (producto 56, 48.000 / 45.600): no se tocan. Inicio 13:45 = fin del cambio de referencia.
INSERT #plan (linea, producto, formato, ancho, largo, area, l0, ini, fin, m2, pz, pct1, pct2, precio1, precio2) VALUES
 (3, N'Solera', N'30x60', 30, 60, 0.18, @l0, '2026-07-16T13:45:00', '2026-08-11T13:45:00', 221000, 1227778, 0.92, 0.06, 48000, 45600);
-- CEROS en marcha: 059 (doble, C05, tomas 49/50), 008 (C01), 065 (C03), 004 (C09), 023 (C06), 025 (C04) = 6 puestos / 7 motores. 008, 065 y 059 siguen leyendo (de julio); 004, 023 y 025 arrancan a las 13:05 (en julio estaban conectados y apagados).
CREATE TABLE #set (per INT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (per, cod));
INSERT #set (per, cod) VALUES (3, 'CERO-059'), (3, 'CERO-008'), (3, 'CERO-065'), (3, 'CERO-004'), (3, 'CERO-023'), (3, 'CERO-025');
-- CEROS conectados y APAGADOS (decision del usuario): 070 (doble, C02), 040 (C07), 046 (C10), 055 (C08). NO envian lecturas del inversor/motor: su UNICA senal es la sonda (temperatura del motor), que identifica al CERO en esa toma.
CREATE TABLE #off (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY);
INSERT #off (cod) VALUES ('CERO-070'), ('CERO-040'), ('CERO-046'), ('CERO-055');
-- Fallas mayores (cambio de CERO): ninguna en este lote (la regla del 30 % decide sola). Tabla vacia con las mismas columnas que L3/L5/L6.
CREATE TABLE #falla (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tf DATETIME2(0) NOT NULL, codigo INT NOT NULL, bits INT NOT NULL, pmax FLOAT NOT NULL, pc INT NOT NULL);
-- Leves con ritmo: episodios de 4 ventanas por casilla de 1 h con probabilidad p = p0 + (p1 - p0) x (dia - dia0) / (dia_fin - dia0) (sube ~50 % durante el lote, como 053/060 en L2, y queda muy lejos del 30 %).
-- tipo T = temperatura, C = sobrecorriente, M = mezcla. Calibrado con julio en L3: 008 (temperatura) 124 ventanas marcadas en 15 dias = ~2,1 episodios/dia -> p0 = 0,085; 065 (corriente) 140 ventanas = ~2,3 episodios/dia -> p0 = 0,095. Acumulado esperado al final del lote: ~4-5 %.
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tipo CHAR(1) NOT NULL, p0 FLOAT NOT NULL, p1 FLOAT NOT NULL, dn0 INT NOT NULL);
INSERT #lv (cod, tipo, p0, p1, dn0) VALUES ('CERO-008', 'T', 0.085, 0.130, DATEDIFF(DAY, @dn_base, @dia0)), ('CERO-065', 'C', 0.095, 0.145, DATEDIFF(DAY, @dn_base, @dia0));
-- Episodios fijos (leve sembrada a mano): ninguno en este lote (no hace falta; los dos leves con ritmo bastan). Tabla vacia.
CREATE TABLE #lvfijo (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, PRIMARY KEY (cod, ini));
