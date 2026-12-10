SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V037__piezas_por_nodo.sql   (F07 / S3, decision del usuario 10/12/2026)
-- El sensor de piezas es del NODO de la caja de fin de linea (CajasInversores.es_sensor_piezas = 1), no del CERO: el nodo envia PIEZAS y
-- OBS_SUMA_MS aunque su CERO este apagado o la caja no tenga CERO. Hasta V036 las piezas se guardaban en Mediciones con el equipo_id del CERO.
--   1) Tabla dbo.LecturasPiezasNodo (una fila por caja y ventana de 5 min): piezas y obs_suma_ms del sensor de esa caja.
--        PK (caja_id, instante). instante = FIN de la ventana (UTC, minuto multiplo de 5), igual que LecturasNodo5min / LecturasInversor5min.
--        caja_id = la caja que tenia el nodo en ese instante (AsignacionNodoCaja); nodo_num = el nodo que envio (FK a Nodos).
--        paquete_id = lote de captura que la trajo (sin FK: el lote puede purgarse; NULL si fue un reenvio).
--      Elegida sobre «Mediciones por nodo» y sobre «columnas nuevas en LecturasNodo5min» porque el calculo del tramo la une por caja
--      (no por equipo) y V012/V020 ya separan lo del nodo (LecturasNodo5min) de lo del inversor (LecturasInversor5min). Mediciones sigue
--      siendo del piloto (equipo_id obligatorio).
--      Quien la llena: sp_vx_captura_lote_recibir (formato B, claves nodo.piezas y nodo.obs_suma_ms de cada ventana). NO cuentan para
--      arranque ni sesiones (esas salen de lecturas de CERO en marcha).
--   2) ProduccionTramoCajas.equipo_id y cero_codigo pasan a NULL: la fila de la caja con sensor lleva las piezas del tramo aunque no haya
--      CERO (fn_vx_produccion_tramo_ceros agrega una fila «de nodo» con equipo_id y cero_codigo NULL).
-- Los procedimientos (captura, fn_vx_produccion_tramo_ceros/_cajas/_resumen, sp_vx_produccion_corte_mes) se instalan despues con CREATE OR ALTER.
-- Idempotente. Reversa: scripts/37_revertir_V037.sql. Requiere V012, V020, V036.
-- ============================================================

IF OBJECT_ID(N'dbo.LecturasPiezasNodo', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.LecturasPiezasNodo (
        caja_id     UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_LectPiezas_caja REFERENCES dbo.CajasInversores (caja_id),
        instante    DATETIME2(0)     NOT NULL,
        nodo_num    SMALLINT         NOT NULL CONSTRAINT FK_LectPiezas_nodo REFERENCES dbo.Nodos (nodo_num),
        piezas      INT              NOT NULL,
        obs_suma_ms INT              NULL,
        paquete_id  UNIQUEIDENTIFIER NULL,
        origen      TINYINT          NOT NULL,
        CONSTRAINT PK_LectPiezas PRIMARY KEY CLUSTERED (caja_id, instante) WITH (DATA_COMPRESSION = PAGE),
        CONSTRAINT CK_LectPiezas_piezas CHECK (piezas >= 0 AND (obs_suma_ms IS NULL OR obs_suma_ms >= 0)),
        CONSTRAINT CK_LectPiezas_origen CHECK (origen IN (1, 2))
    );
    PRINT '++ dbo.LecturasPiezasNodo creada.';
END
GO

IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.ProduccionTramoCajas') AND name = 'equipo_id' AND is_nullable = 0)
    ALTER TABLE dbo.ProduccionTramoCajas ALTER COLUMN equipo_id UNIQUEIDENTIFIER NULL;
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.ProduccionTramoCajas') AND name = 'cero_codigo' AND is_nullable = 0)
    ALTER TABLE dbo.ProduccionTramoCajas ALTER COLUMN cero_codigo VARCHAR(30) NULL;
GO
