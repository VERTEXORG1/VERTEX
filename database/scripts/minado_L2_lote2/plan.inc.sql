-- plan.inc.sql : PARAMETROS DEL MINADO (UNICO lugar; lo incluyen todas las etapas). Horas en UTC (Colombia + 5 h). Para reutilizarlo con L3, L5 o L6 se cambian SOLO este archivo y los
-- CEROS/cajas del #set; las etapas no tienen datos escritos a mano. Una linea por corrida (#plan tiene 1 fila).
-- L2 lote 2: Cervino blanco 30x60, lote L2-2607-02. Lecturas desde el fin del lote anterior (@l0, ultima lectura minada de L2); cambio de formato 60x60 -> 30x60 de @l0 a @ini; lote @ini -> @fin.
DROP TABLE IF EXISTS #plan, #set, #lv, #lvfijo, #falla, #cj, #sch, #tm, #k, #fa, #ep, #res, #ses, #err_minado, #w30, #p30, #r30, #dia, #sem, #zc, #PZ, #zR, #zV, #NV, #bef, #zE;
DECLARE @seed INT = 20260701;   -- la misma semilla de las lecturas de julio de L2: da continuidad a los contadores de cada toma. NO cambiar para L2.
DECLARE @lin INT = 2, @nceros INT = 4, @ncajas INT = 5, @lin_cap_ref INT = 3, @dn_base DATE = '2026-07-01';   -- linea; CEROS en marcha; cajas con nodo (4 con CERO + la del sensor de piezas); linea de la que se copia la capacidad
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00', @l0 DATETIME2(0) = '2026-07-21T13:00:00', @dia0 DATE = '2026-07-21',
        @dia1 DATE = CASE WHEN '$(MODO)' = 'cuenta' THEN '2026-07-23' ELSE '2026-08-06' END;   -- dias de Colombia a minar: [dia0, dia1); en «cuenta» solo 2 dias
DECLARE @rev_desde DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia0 AS DATETIME2(0))), @rev_hasta DATETIME2(0) = DATEADD(HOUR, 5, CAST(@dia1 AS DATETIME2(0)));   -- rango de la revision (30): @desde explicito
CREATE TABLE #plan (linea INT NOT NULL PRIMARY KEY, producto NVARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL, formato NVARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, ancho INT NOT NULL, largo INT NOT NULL,
                    area DECIMAL(6, 4) NOT NULL, l0 DATETIME2(0) NOT NULL, ini DATETIME2(0) NOT NULL, fin DATETIME2(0) NOT NULL, m2 DECIMAL(14, 2) NOT NULL, pz INT NOT NULL,
                    pct1 DECIMAL(5, 4) NOT NULL, pct2 DECIMAL(5, 4) NOT NULL, precio1 DECIMAL(12, 2) NOT NULL, precio2 DECIMAL(12, 2) NOT NULL);
-- m2 = 8.500/dia x 15 dias; piezas = m2 / 0,18; 1.a/2.a/rotura = 92/6/2 % (igual que L3-2607-01). Precios de Cervino 30x60 ya existen (L3): no se tocan.
INSERT #plan (linea, producto, formato, ancho, largo, area, l0, ini, fin, m2, pz, pct1, pct2, precio1, precio2) VALUES
 (2, N'Cervino blanco', N'30x60', 30, 60, 0.18, @l0, '2026-07-21T19:00:00', '2026-08-05T19:00:00', 127500, 708333, 0.92, 0.06, 48000, 45600);
-- CEROS en marcha: 053 (doble, C04), 058 (doble, C02), 060 (sencillo, C01), 010 (sencillo, C03) = 6 motores / 6 puntos de caja. 033, 056, 069, 029, 039 y 021 quedan conectados y APAGADOS (sin lecturas, como en el lote A).
CREATE TABLE #set (per INT NOT NULL, cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, PRIMARY KEY (per, cod));
INSERT #set (per, cod) VALUES (2, 'CERO-053'), (2, 'CERO-058'), (2, 'CERO-060'), (2, 'CERO-010');
-- Fallas mayores (cambio de CERO): ninguna en este lote (la regla del 30 % decide sola). Tabla vacia con las mismas columnas que L3/L5/L6.
CREATE TABLE #falla (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tf DATETIME2(0) NOT NULL, codigo INT NOT NULL, bits INT NOT NULL, pmax FLOAT NOT NULL, pc INT NOT NULL);
-- Leves con ritmo: episodios de 4 ventanas por casilla de 1 h con probabilidad p = p0 + (p1 - p0) x (dia - dia0) / 15 (sube sin llegar al 30 %). tipo T = temperatura, C = sobrecorriente, M = mezcla (85 % T / 15 % C, como julio).
--  053: 0,03 -> 0,045 (julio: ~0,6 episodios/dia, 48 de 56 marcas de temperatura); 060: 0,003 -> 0,008 (julio: 1 episodio en 20 dias).
CREATE TABLE #lv (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY, tipo CHAR(1) NOT NULL, p0 FLOAT NOT NULL, p1 FLOAT NOT NULL, dn0 INT NOT NULL);
INSERT #lv (cod, tipo, p0, p1, dn0) VALUES ('CERO-053', 'M', 0.030, 0.045, DATEDIFF(DAY, @dn_base, @dia0)), ('CERO-060', 'T', 0.003, 0.008, DATEDIFF(DAY, @dn_base, @dia0));
-- Leve NUEVA sembrada a mano: 3 episodios de sobrecorriente (3 ventanas = 15 min) en CERO-058 (doble: los dos motores). Fechas UTC.
CREATE TABLE #lvfijo (cod VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL, ini DATETIME2(0) NOT NULL, len INT NOT NULL, tipo CHAR(1) NOT NULL, PRIMARY KEY (cod, ini));
INSERT #lvfijo (cod, ini, len, tipo) VALUES ('CERO-058', '2026-07-25T15:00:00', 3, 'C'), ('CERO-058', '2026-07-30T20:00:00', 3, 'C'), ('CERO-058', '2026-08-03T14:00:00', 3, 'C');
