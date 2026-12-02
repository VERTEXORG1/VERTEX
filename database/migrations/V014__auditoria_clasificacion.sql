SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V014__auditoria_clasificacion.sql
-- Clasificacion de la auditoria para la pantalla "Registro de cambios" (F04).
--
--   dbo.Auditoria (columnas nuevas, todas NULL):
--       origen     MANUAL | AUTOMATICO   quien lo hizo: una persona o el sistema/scripts
--       motivo     NVARCHAR(500)         el "por que" que escribio la persona
--       area       SEG|PLA|AJU|PRO|MAN   area de la consola (Seguridad, Planta, Ajustes,
--                                        Produccion, Mantenimiento)
--       categoria  VARCHAR(30)           codigo estable para graficas (INGRESO, SONDA...)
--   dbo.AuditoriaAcciones   catalogo accion -> categoria, area, origen.
--   Trigger TR_Auditoria_clasificar (AFTER INSERT): rellena area/categoria/origen
--       desde el catalogo cuando vienen NULL. Asi los procedimientos que ya escriben
--       en Auditoria no se tocan. Admite varias filas por INSERT y una accion que no
--       este en el catalogo (categoria 'OTRO', area NULL, origen MANUAL si hay
--       usuario o username, si no AUTOMATICO).
--   Relleno de las filas existentes con la misma regla; motivo = detalle solo en las
--   acciones que escribe sp_vx_planta_auditar (que guarda el motivo en detalle).
--
-- Notas:
--   * REGISTRAR_INTERVENCION_<tipo> se clasifica con la fila REGISTRAR_INTERVENCION.
--   * AJU y PRO quedan sin acciones por ahora.
--   * Desplegar V014 ANTES que R__sp_vx_planta_auditar.sql (ahora escribe Auditoria.motivo).
--
-- Aditiva y re-ejecutable. No borra ni cambia datos existentes salvo rellenar las
-- columnas nuevas cuando estan NULL.
-- Procedimientos: R__sp_vx_auditoria_listar, R__sp_vx_planta_auditar.
-- Revertir: database/scripts/12_revertir_V014.sql
-- Aplica a: VERTEX_DEMO y VERTEX_REAL
-- ============================================================

SET NOCOUNT ON;
GO

-- 1) Columnas nuevas (cada una en su lote; se comprueba con COL_LENGTH)
IF COL_LENGTH('dbo.Auditoria', 'origen') IS NULL
    ALTER TABLE dbo.Auditoria ADD origen VARCHAR(10) NULL;
GO
IF COL_LENGTH('dbo.Auditoria', 'motivo') IS NULL
    ALTER TABLE dbo.Auditoria ADD motivo NVARCHAR(500) NULL;
GO
IF COL_LENGTH('dbo.Auditoria', 'area') IS NULL
    ALTER TABLE dbo.Auditoria ADD area CHAR(3) NULL;
GO
IF COL_LENGTH('dbo.Auditoria', 'categoria') IS NULL
    ALTER TABLE dbo.Auditoria ADD categoria VARCHAR(30) NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Audit_origen' AND parent_object_id = OBJECT_ID('dbo.Auditoria'))
    ALTER TABLE dbo.Auditoria ADD CONSTRAINT CK_Audit_origen CHECK (origen IS NULL OR origen IN ('MANUAL', 'AUTOMATICO'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Audit_area' AND parent_object_id = OBJECT_ID('dbo.Auditoria'))
    ALTER TABLE dbo.Auditoria ADD CONSTRAINT CK_Audit_area CHECK (area IS NULL OR area IN ('SEG', 'PLA', 'AJU', 'PRO', 'MAN'));
GO

-- 2) Catalogo de acciones
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AuditoriaAcciones (
        accion    VARCHAR(80) NOT NULL CONSTRAINT PK_AuditoriaAcciones PRIMARY KEY,
        categoria VARCHAR(30) NOT NULL,
        area      CHAR(3)     NULL,
        origen    VARCHAR(10) NOT NULL CONSTRAINT DF_AudAcc_origen DEFAULT 'MANUAL',
        CONSTRAINT CK_AudAcc_area   CHECK (area IS NULL OR area IN ('SEG', 'PLA', 'AJU', 'PRO', 'MAN')),
        CONSTRAINT CK_AudAcc_origen CHECK (origen IN ('MANUAL', 'AUTOMATICO'))
    );
    PRINT '++ Tabla AuditoriaAcciones creada.';
END
GO

-- Solo se inserta lo que falta: si alguien ajusto una fila, se conserva
INSERT INTO dbo.AuditoriaAcciones (accion, categoria, area, origen)
SELECT v.accion, v.categoria, v.area, v.origen
FROM (VALUES
    -- Seguridad
    ('LOGIN',                      'INGRESO',       'SEG', 'MANUAL'),
    ('REAUTENTICAR',               'VERIFICACION',  'SEG', 'MANUAL'),
    ('CAMBIAR_PASSWORD',           'CLAVE',         'SEG', 'MANUAL'),
    ('RESTABLECER_PASSWORD',       'CLAVE',         'SEG', 'MANUAL'),
    ('CREAR_USUARIO',              'USUARIO',       'SEG', 'MANUAL'),
    -- Planta
    ('SONDA_REGISTRAR',            'SONDA',         'PLA', 'MANUAL'),
    ('SONDA_ASIGNAR',              'SONDA',         'PLA', 'MANUAL'),
    ('SONDA_DESASIGNAR',           'SONDA',         'PLA', 'MANUAL'),
    ('SONDA_BAJA',                 'SONDA',         'PLA', 'MANUAL'),
    ('CAJA_ACTIVAR',               'CAJA',          'PLA', 'MANUAL'),
    ('CAJA_DESACTIVAR',            'CAJA',          'PLA', 'MANUAL'),
    ('CAJA_EDITAR',                'CAJA',          'PLA', 'MANUAL'),
    ('NODO_REGISTRAR',             'NODO',          'PLA', 'MANUAL'),
    ('NODO_EDITAR',                'NODO',          'PLA', 'MANUAL'),
    ('NODO_ASIGNAR_CAJA',          'NODO',          'PLA', 'MANUAL'),
    ('NODO_RETIRAR_CAJA',          'NODO',          'PLA', 'MANUAL'),
    ('INVERSOR_REGISTRAR',         'INVERSOR',      'PLA', 'MANUAL'),
    ('INVERSOR_EDITAR',            'INVERSOR',      'PLA', 'MANUAL'),
    ('INVERSOR_ASIGNAR_TOMA',      'TOMA',          'PLA', 'MANUAL'),
    ('TOMA_CONFIGURAR',            'TOMA',          'PLA', 'MANUAL'),
    ('TOMA_AGREGAR',               'TOMA',          'PLA', 'MANUAL'),   -- nombre real que audita sp_vx_toma_configurar
    ('TOMA_QUITAR',                'TOMA',          'PLA', 'MANUAL'),   -- idem
    ('OPCION_CAPTURA_CAMBIAR',     'CAPTURA',       'PLA', 'MANUAL'),
    ('MODIFICAR_MEDICION_DEMO',    'DATOS_DEMO',    'PLA', 'MANUAL'),   -- nombre real (sp_vx_modificar_medicion_demo)
    ('RESTABLECER_DEMO',           'DATOS_DEMO',    'PLA', 'MANUAL'),   -- nombre real (sp_vx_restablecer_demo)
    ('DEMO_MODIFICAR_MEDICION',    'DATOS_DEMO',    'PLA', 'MANUAL'),   -- alias del contrato
    ('DEMO_RESTABLECER',           'DATOS_DEMO',    'PLA', 'MANUAL'),   -- alias del contrato
    ('SEED_MEDICIONES',            'DATOS_DEMO',    'PLA', 'AUTOMATICO'),
    ('PREPARAR_SEED_MEDICIONES',   'DATOS_DEMO',    'PLA', 'AUTOMATICO'),
    ('SEEDS_DEMO_CARGADOS',        'DATOS_DEMO',    'PLA', 'AUTOMATICO'),
    ('CORRECCION_DATOS_VARIABLES', 'DATOS_DEMO',    'PLA', 'AUTOMATICO'),
    -- Mantenimiento
    ('CAMBIO_ESTADO_CLASIFICAR',   'ESTADO',        'MAN', 'MANUAL'),
    ('CAMBIO_ESTADO_SISTEMA',      'ESTADO',        'MAN', 'AUTOMATICO'), -- solo lo usa el listado (fuente CambiosEstado)
    ('REGISTRAR_INTERVENCION',     'MANTENIMIENTO', 'MAN', 'MANUAL')      -- cubre REGISTRAR_INTERVENCION_<tipo>
) AS v (accion, categoria, area, origen)
WHERE NOT EXISTS (SELECT 1 FROM dbo.AuditoriaAcciones c WHERE c.accion = v.accion);
GO

-- 3) Trigger: rellena area/categoria/origen cuando vienen NULL (varias filas, accion desconocida)
CREATE OR ALTER TRIGGER dbo.TR_Auditoria_clasificar ON dbo.Auditoria
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE a
       SET categoria = COALESCE(a.categoria, c.categoria, 'OTRO'),
           area      = COALESCE(a.area, c.area),
           origen    = COALESCE(a.origen, c.origen,
                                CASE WHEN a.usuario_id IS NOT NULL OR a.username IS NOT NULL THEN 'MANUAL' ELSE 'AUTOMATICO' END)
    FROM dbo.Auditoria a
    JOIN inserted i ON i.auditoria_id = a.auditoria_id
    LEFT JOIN dbo.AuditoriaAcciones c
           ON c.accion = CASE WHEN a.accion LIKE 'REGISTRAR[_]INTERVENCION[_]%' THEN 'REGISTRAR_INTERVENCION' ELSE a.accion END
    WHERE a.categoria IS NULL OR a.origen IS NULL OR a.area IS NULL;
END
GO

-- 4) Relleno de las filas existentes (misma regla que el trigger)
UPDATE a
   SET categoria = COALESCE(a.categoria, c.categoria, 'OTRO'),
       area      = COALESCE(a.area, c.area),
       origen    = COALESCE(a.origen, c.origen,
                            CASE WHEN a.usuario_id IS NOT NULL OR a.username IS NOT NULL THEN 'MANUAL' ELSE 'AUTOMATICO' END)
FROM dbo.Auditoria a
LEFT JOIN dbo.AuditoriaAcciones c
       ON c.accion = CASE WHEN a.accion LIKE 'REGISTRAR[_]INTERVENCION[_]%' THEN 'REGISTRAR_INTERVENCION' ELSE a.accion END
WHERE a.categoria IS NULL OR a.origen IS NULL OR a.area IS NULL;
PRINT '++ Auditoria clasificada: ' + CAST(@@ROWCOUNT AS VARCHAR(12)) + ' filas.';
GO

-- motivo = detalle solo donde lo escribe sp_vx_planta_auditar (el motivo de la persona)
UPDATE dbo.Auditoria
   SET motivo = LEFT(detalle, 500)
WHERE motivo IS NULL
  AND detalle IS NOT NULL
  AND resultado = 'EXITO'
  AND (accion LIKE 'CAJA[_]%' OR accion LIKE 'NODO[_]%' OR accion LIKE 'INVERSOR[_]%'
       OR accion IN ('TOMA_CONFIGURAR', 'TOMA_AGREGAR', 'TOMA_QUITAR', 'CAMBIO_ESTADO_CLASIFICAR'));
PRINT '++ Auditoria.motivo rellenado: ' + CAST(@@ROWCOUNT AS VARCHAR(12)) + ' filas.';
GO
