SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.corregir_inicio_real_lote.sql  (22/12/2026; ESCRITA, SIN APLICAR)
-- Corrige el inicio real de un lote EN_PROCESO (demo y real). Pestana PRODUCCION con nivel EDITAR; la reautenticacion la hace el backend. Nota >= 10 caracteres.
-- Cambia Lotes.inicio_real y el inicio_real de la primera corrida (fuente 'CLIC': CK_v2_CorridasLote_fuentes no admite 'MANUAL'). Con modo demo apagado las corridas
--   son inalterables (disparador): un inicio ya escrito en la corrida se conserva y la correccion queda en el lote y en la auditoria (valor anterior y nuevo).
-- Errores: 50400 (datos), 50404 (no existe), 50409 (estado). Audita PROD_CORREGIR_INICIO y luego recalcula el fin tentativo de la linea.
-- REVERSA: DROP PROCEDURE produccion.corregir_inicio_real_lote;
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.corregir_inicio_real_lote
    @actor_id    UNIQUEIDENTIFIER,
    @lote_id     INT,
    @inicio_real DATETIME2(3),
    @nota        NVARCHAR(500),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = LTRIM(RTRIM(@nota));

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100));
    EXEC seguridad.verificar_actor @actor_id, NULL, 'PROD_CORREGIR_INICIO', 'ProduccionLotes', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @inicio_real IS NULL
        THROW 50400, N'Falta el inicio real.', 1;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;

    DECLARE @estado VARCHAR(12), @sistema_id SMALLINT, @codigo VARCHAR(20), @anterior DATETIME2(3), @tramo_id INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @estado = l.estado, @sistema_id = l.sistema_id, @codigo = l.codigo, @anterior = l.inicio_real
        FROM produccion.Lotes l WITH (UPDLOCK, HOLDLOCK)
        WHERE l.lote_id = @lote_id;

        IF @estado IS NULL
            THROW 50404, N'El lote no existe.', 1;
        IF @estado <> 'EN_PROCESO'
            THROW 50409, N'Solo se corrige el inicio de un lote en curso.', 1;

        SELECT TOP (1) @tramo_id = tramo_id
        FROM produccion.CorridasLote WITH (UPDLOCK, HOLDLOCK)
        WHERE lote_id = @lote_id
        ORDER BY numero;

        UPDATE produccion.Lotes SET inicio_real = @inicio_real WHERE lote_id = @lote_id;

        UPDATE produccion.CorridasLote SET inicio_real = @inicio_real, inicio_fuente = 'CLIC'
        WHERE tramo_id = @tramo_id AND (inicio_real IS NULL OR sistema.modo_demo_activo() = 1);

        DECLARE @antes NVARCHAR(MAX) = (SELECT @anterior AS inicio_real FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @inicio_real AS inicio_real FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N': ', @nota), 300);
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'PROD_CORREGIR_INICIO', 'ProduccionLotes', @codigo, @antes, @despues, @motivo, @ip_origen;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    BEGIN TRY
        EXEC produccion.recalcular_fin_tentativo @sistema_id = @sistema_id;
    END TRY
    BEGIN CATCH
        -- la correccion ya esta confirmada; la cadena se recalcula en la proxima corrida horaria
    END CATCH;

    SELECT @lote_id AS lote_id, @codigo AS codigo, @anterior AS inicio_real_anterior, @inicio_real AS inicio_real;
END
GO
