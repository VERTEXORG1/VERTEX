SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V031__inversor_nodo_energia_linea_conexion_vigente.sql   (F07 / S3, papel aprobado 09/12/2026; reescrita por equipo, dec. 111)
-- Cada equipo es independiente: tramo <-> nodo <-> CERO por la caja, motor vigente, energia POR EQUIPO y conexion vigente.
-- Requiere V011, V012, V017, V018, V020, V026, V027 y V030. Sin volumen nuevo en la demo (dec. 82: tramos sin lecturas).
--   1. TomaInversorHistorial.equipo_id apunta a dbo.Equipos (todo tipo de equipo, no solo CEROS). El inversor de un tramo
--      ocupa un punto (toma) de la caja mas cercana con motor_id + equipo_id del motor de tramo. Sin tabla nueva.
--      El enlace sonda <-> equipo ya existe (AsignacionSondaCero.equipo_id -> Equipos, con funcion_motor_id desde V018):
--      aqui solo se verifica su FK.
--   2. ProduccionLoteEquipo (NUEVA): sello lote x mes x equipo (kWh, seg_marcha, arranques, ventanas) de TODO equipo con
--      inversor en un punto de una caja de la linea del lote mientras corren sus tramos. Inalterable (cada fila se escribe
--      una sola vez, con su huella SHA-256). La llenan sp_vx_cierre_mes_archivar (el mes que se archiva, antes de la purga
--      de las lecturas de 5 min) y sp_vx_produccion_lote_cerrar (los meses del lote aun no archivados), por mes calendario
--      exacto (no se prorratea: cada lectura cae en su mes). En Energia y costos la pantalla suma los equipos marcados
--      (la seleccion no se guarda). kWh de CEROS por m2 (dec. 48) sigue saliendo de ProduccionTramos.kwh / kwh_ceros.
--   Sin kwh_otros (descartado por la dec. 111): TR_ProdTramos_inalterable y vw_EnergiaProductoLinea no cambian.
-- Funciones y vista (etapa R__, re-ejecutables): fn_vx_motor_vigente, fn_vx_energia_linea, fn_vx_conexion_en,
--   vw_NodoEquiposVigente, fn_vx_lecturas_equipo_conexion, fn_vx_lote_equipo_mes. R__ que cambian: sp_vx_inversor_asignar_toma
--   (cualquier equipo), sp_vx_estados_recalcular (todo equipo), fn_vx_produccion_tramo_ceros y sp_vx_produccion_horas_confirmar
--   (solo CEROS en el sello de cajas), sp_vx_produccion_lote_cerrar y sp_vx_cierre_mes_archivar (llenan ProduccionLoteEquipo),
--   sp_vx_compilacion_mensual (ResumenMensualLinea solo CEROS; el total por equipo esta en ResumenMensualEquipo).
-- Sin reversa (dec. 112: datos minados; si falla, se recrea VERTEX_PRUEBA). Idempotente.
-- ============================================================
SET NOCOUNT ON;
GO

-- ------------------------------------------------------------
-- 1) FK de TomaInversorHistorial.equipo_id y AsignacionSondaCero.equipo_id -> dbo.Equipos
--    (V011/V012 las crearon contra EquiposCero; V018 renombro la tabla: la FK ya apunta a Equipos)
-- ------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_TomaInv_equipo'
             AND referenced_object_id <> OBJECT_ID('dbo.Equipos', 'U'))
    ALTER TABLE dbo.TomaInversorHistorial DROP CONSTRAINT FK_TomaInv_equipo;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_TomaInv_equipo')
    ALTER TABLE dbo.TomaInversorHistorial WITH CHECK
        ADD CONSTRAINT FK_TomaInv_equipo FOREIGN KEY (equipo_id) REFERENCES dbo.Equipos (equipo_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_AsigSC_equipo'
                 AND referenced_object_id = OBJECT_ID('dbo.Equipos', 'U'))
    THROW 50500, N'V031: AsignacionSondaCero.equipo_id no apunta a dbo.Equipos (enlace sonda <-> equipo).', 1;
GO
-- El indice unico de TomaInversorHistorial (equipo_id, motor_id) abierto vale para todo equipo (V018). No se toca.

-- ------------------------------------------------------------
-- 2) ProduccionLoteEquipo: sello lote x mes x equipo (dec. 111)
-- ------------------------------------------------------------
IF OBJECT_ID('dbo.ProduccionLoteEquipo', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ProduccionLoteEquipo (
        lote_id     INT              NOT NULL CONSTRAINT FK_ProdLoteEq_lote   REFERENCES dbo.ProduccionLotes (lote_id),
        mes         DATE             NOT NULL CONSTRAINT CK_ProdLoteEq_dia1   CHECK (DAY(mes) = 1),
        equipo_id   UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_ProdLoteEq_equipo REFERENCES dbo.Equipos (equipo_id),
        equipo_num  SMALLINT         NOT NULL,
        linea_id    UNIQUEIDENTIFIER NULL     CONSTRAINT FK_ProdLoteEq_linea  REFERENCES dbo.Lineas (linea_id),
        kwh         DECIMAL(12, 3)   NOT NULL CONSTRAINT CK_ProdLoteEq_kwh    CHECK (kwh >= 0),
        seg_marcha  INT              NOT NULL CONSTRAINT CK_ProdLoteEq_seg    CHECK (seg_marcha >= 0),
        arranques   INT              NOT NULL CONSTRAINT CK_ProdLoteEq_arr    CHECK (arranques >= 0),
        ventanas    INT              NOT NULL CONSTRAINT CK_ProdLoteEq_vent   CHECK (ventanas > 0),
        origen      VARCHAR(11)      NOT NULL CONSTRAINT CK_ProdLoteEq_origen CHECK (origen IN ('CIERRE_LOTE', 'CIERRE_MES')),
        sellado_en  DATETIME2(3)     NOT NULL,
        hash        VARBINARY(32)    NOT NULL,
        CONSTRAINT PK_ProdLoteEq PRIMARY KEY (lote_id, mes, equipo_id)
    );
    CREATE INDEX IX_ProdLoteEq_equipo_mes ON dbo.ProduccionLoteEquipo (equipo_id, mes) INCLUDE (kwh, seg_marcha);
    PRINT '++ Tabla ProduccionLoteEquipo creada.';
END
GO

-- Cada fila se escribe una sola vez (como TR_LoteCierre_inmutable)
CREATE OR ALTER TRIGGER dbo.TR_ProdLoteEq_inalterable ON dbo.ProduccionLoteEquipo INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50400, N'El sello lote x equipo es inalterable: cada fila se escribe una sola vez.', 1;
END;
GO

PRINT '++ V031 aplicada (falta la etapa R__: funciones nuevas y procedimientos que cambian).';
GO
