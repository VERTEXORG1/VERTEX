SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_caso_gestionar_v2.sql  (esquema v2; requiere V087 v2.CasosGestion)
-- Aplicada en VERTEX_V2 local el 16/12/2026. Gestion de cualquier caso de la Bandeja: cerrar con causa (y corregirlo), descartar, asignar CERO a un caso sin equipo, pasar a revision.
-- Caso = origen + clave: EV = v2.Eventos.evento_id, PA = v2.Paros.paro_id, CE y AV = v2.CambiosEstado.cambio_num. Nunca modifica v2.Eventos.
-- @accion: ANOTAR (exige causa activa; cierra; sobre un caso ya cerrado es CORRECCION: cambia causa y nota, y la auditoria guarda antes y despues),
--   DESCARTAR (nota de 10+ caracteres; un paro DESCARTADO no se reabre), REVISION (crea una orden INSPECCION/ABIERTA del CERO del caso con
--   dbo.sp_vx_registrar_intervencion_v2; el caso queda REVISION = sigue pendiente), ASIGNAR (@equipo_destino = codigo del CERO; solo si el caso NO tiene equipo medido; se puede corregir;
--   no cierra el caso; la auditoria deja el CERO de origen y el de destino).
-- Roles: los de sp_vx_paro_clasificar_v2. Errores: 50400 datos, 50403 rol, 50404 no existe, 50409 estado no permite.
-- Para PA se delega en dbo.sp_vx_paro_clasificar_v2 (CONFIRMAR / DESCARTAR); para CE/AV, ANOTAR delega en dbo.sp_vx_cambio_estado_clasificar_v2.
--   Un caso cerrado solo admite ANOTAR (correccion) y uno descartado no se reabre (50409). DESCARTAR/ASIGNAR/REVISION
--   de EV, CE y AV solo escriben v2.CasosGestion (v2.CambiosEstado no se toca; la Bandeja debe excluir/etiquetar por CasosGestion).
-- GRUPOS: (a) SOBRECARGA: la clave es el primer evento y @hasta la ultima lectura; se aplica a todos los eventos SOBRECARGA del mismo equipo e inversor
--   con instante entre la clave y @hasta (+1 s de tolerancia por precision datetime2(0)/(3) frente a (1)). (b) Paros de doble motor: mismo equipo_num, inicio y fin;
--   se gestionan juntos (los descartados no se tocan). Cada miembro recibe su fila en CasosGestion.
-- RESULTADO: los procedimientos internos emiten result sets; aqui se capturan con INSERT-EXEC (no llegan al cliente), asi que el resultado del cliente es UNA fila:
--   origen, clave, estado, causa_id, nota, equipo_asignado (codigo), usuario (username), gestionado_en, intervencion_num, casos_afectados.
--   AVISO: al usar INSERT-EXEC por dentro, este procedimiento NO puede llamarse a su vez desde un INSERT-EXEC. Si cambian las columnas de los internos hay que ajustar #rp/#rc/#ri.
-- Requiere R__sp_vx_actor_auditar_v2.sql, R__sp_vx_paro_clasificar_v2.sql, R__sp_vx_cambio_estado_clasificar_v2.sql, R__sp_vx_registrar_intervencion_v2.sql.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_caso_gestionar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_caso_gestionar_v2
    @actor_id        UNIQUEIDENTIFIER,
    @origen          CHAR(2),
    @clave           BIGINT,
    @accion          VARCHAR(10),
    @causa_id        SMALLINT = NULL,
    @nota            NVARCHAR(500) = NULL,
    @equipo_destino  VARCHAR(30) = NULL,
    @hasta           DATETIME2(3) = NULL,
    @ip_origen       VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @origen = UPPER(LTRIM(RTRIM(@origen)));
    SET @accion = UPPER(LTRIM(RTRIM(@accion)));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    SET @equipo_destino = NULLIF(LTRIM(RTRIM(@equipo_destino)), '');
    DECLARE @id_texto NVARCHAR(100) = CONCAT(@origen, N':', @clave), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'CASO_GESTIONAR', 'CasosGestion', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @origen IS NULL OR @origen NOT IN ('EV', 'PA', 'CE', 'AV') OR @clave IS NULL OR @clave <= 0
        THROW 50400, N'Caso no valido: origen EV, PA, CE o AV y clave mayor que cero.', 1;
    IF @accion IS NULL OR @accion NOT IN ('ANOTAR', 'DESCARTAR', 'REVISION', 'ASIGNAR')
        THROW 50400, N'Accion no valida: anotar, descartar, revision o asignar.', 1;
    IF @accion = 'DESCARTAR' AND (@nota IS NULL OR LEN(@nota) < 10)
        THROW 50400, N'Para descartar un caso escribe el motivo (minimo 10 caracteres).', 1;
    IF @accion = 'ANOTAR' AND @causa_id IS NULL
        THROW 50400, N'Elige la causa del caso.', 1;
    IF @accion = 'ASIGNAR' AND @equipo_destino IS NULL
        THROW 50400, N'Indica el CERO de destino.', 1;

    DECLARE @cod_causa VARCHAR(30);
    IF @accion = 'ANOTAR'
    BEGIN
        SELECT @cod_causa = codigo FROM v2.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
    END

    -- Result sets de los procedimientos internos (se descartan; el cliente recibe solo la fila final)
    CREATE TABLE #rp (paro_id BIGINT, estado VARCHAR(10), causa_id SMALLINT, causa VARCHAR(30), causa_sugerida VARCHAR(30), coincide_sugerida BIT,
                      desenlace_defecto CHAR(1), nota NVARCHAR(500), nota_descarte NVARCHAR(300), clasificado_en DATETIME2(3), marca_revisar_apagada BIT);
    CREATE TABLE #rc (cambio_num INT, cero VARCHAR(30), estado VARCHAR(12), motivo VARCHAR(15), nota NVARCHAR(500), clasificado_por VARCHAR(8),
                      clasificado_en DATETIME2(3), causa_id SMALLINT, causa VARCHAR(30), paro_confirmado BIT, marca_revisar_apagada BIT);
    CREATE TABLE #ri (intervencion_num INT, equipo_num SMALLINT, motor_id SMALLINT, tipo_mantenimiento VARCHAR(20), fecha_inicio DATETIME2(3), fecha_fin DATETIME2(3),
                      reinicia_ciclo BIT, creado_en DATETIME2(3), clase VARCHAR(12), estado VARCHAR(16), prioridad VARCHAR(6), es_retroactivo BIT, causa_id SMALLINT,
                      paro_id BIGINT, marca_revisar_apagada BIT);
    CREATE TABLE #m (origen CHAR(2) COLLATE DATABASE_DEFAULT NOT NULL, clave BIGINT NOT NULL, PRIMARY KEY (origen, clave));

    BEGIN TRANSACTION;

    -- ---- el caso (fila de origen, con candado) ----
    DECLARE @existe BIT = 0, @tipo VARCHAR(17), @equipo_orig SMALLINT, @inversor SMALLINT, @inst DATETIME2(3), @fin DATETIME2(3),
            @f_estado VARCHAR(12), @f_causa SMALLINT, @f_nota NVARCHAR(500), @f_interv INT;
    IF @origen = 'EV'
        SELECT @existe = 1, @tipo = e.tipo, @equipo_orig = e.equipo_num, @inversor = e.inversor_num, @inst = e.instante
        FROM v2.Eventos e WHERE e.evento_id = @clave;
    ELSE IF @origen = 'PA'
        SELECT @existe = 1, @f_estado = p.estado, @f_causa = p.causa_id, @f_nota = p.nota, @f_interv = p.intervencion_num,
               @equipo_orig = p.equipo_num, @inversor = p.inversor_num, @inst = p.inicio, @fin = p.fin
        FROM v2.Paros p WITH (UPDLOCK, HOLDLOCK) WHERE p.paro_id = @clave;
    ELSE IF @clave <= 2147483647
        SELECT @existe = 1, @tipo = c.tipo, @f_estado = c.estado, @f_causa = c.causa_id, @f_nota = c.nota,
               @equipo_orig = c.equipo_num, @inversor = c.inversor_num, @inst = c.detectado_en
        FROM v2.CambiosEstado c WITH (UPDLOCK, HOLDLOCK) WHERE c.cambio_num = CAST(@clave AS INT);
    IF @existe = 0
        THROW 50404, N'El caso no existe.', 1;
    IF @origen = 'PA' AND @f_estado = 'DESCARTADO'
        THROW 50409, N'El paro ya fue descartado y no se reabre.', 1;

    -- ---- miembros del caso (grupos) ----
    INSERT #m (origen, clave) VALUES (@origen, @clave);
    IF @origen = 'EV' AND @tipo = 'SOBRECARGA' AND @hasta IS NOT NULL
    BEGIN
        IF DATEADD(SECOND, 1, @hasta) < @inst
            THROW 50400, N'El fin del grupo no puede ser anterior a su primer evento.', 1;
        INSERT #m (origen, clave)
        SELECT 'EV', e.evento_id FROM v2.Eventos e
        WHERE e.tipo = 'SOBRECARGA' AND e.inversor_num = @inversor AND ISNULL(e.equipo_num, -1) = ISNULL(@equipo_orig, -1)
          AND e.instante >= @inst AND e.instante <= DATEADD(SECOND, 1, @hasta) AND e.evento_id <> @clave;
    END
    ELSE IF @origen = 'PA' AND @equipo_orig IS NOT NULL
    BEGIN
        INSERT #m (origen, clave)
        SELECT 'PA', p.paro_id FROM v2.Paros p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.equipo_num = @equipo_orig AND p.inicio = @inst AND ISNULL(p.fin, '9999-12-31') = ISNULL(@fin, '9999-12-31')
          AND p.estado <> 'DESCARTADO' AND p.paro_id <> @clave;
    END
    DECLARE @n_miembros INT = (SELECT COUNT(*) FROM #m);

    -- ---- fila actual de gestion (candado) ----
    DECLARE @g_estado VARCHAR(10), @g_causa SMALLINT, @g_nota NVARCHAR(500), @g_asignado SMALLINT, @g_interv INT;
    SELECT @g_estado = g.estado, @g_causa = g.causa_id, @g_nota = g.nota, @g_asignado = g.equipo_num_asignado, @g_interv = g.intervencion_num
    FROM v2.CasosGestion g WITH (UPDLOCK, HOLDLOCK) WHERE g.origen = @origen AND g.clave = @clave;

    -- Caso ya cerrado: solo admite ANOTAR (correccion). Descartado: no se reabre. Asi no se pierde quien lo cerro.
    DECLARE @cerrado BIT = CASE WHEN @g_estado = 'CERRADO' OR (@origen = 'PA' AND @f_estado = 'CONFIRMADO')
                                  OR (@origen = 'CE' AND @f_estado <> 'PENDIENTE') OR (@origen = 'AV' AND @f_estado = 'CERRADO') THEN 1 ELSE 0 END;
    IF @g_estado = 'DESCARTADO'
        THROW 50409, N'El caso ya fue descartado y no se reabre.', 1;
    IF @cerrado = 1 AND @accion <> 'ANOTAR'
        THROW 50409, N'El caso ya esta cerrado: solo se puede corregir su causa.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @g_estado AS estado, @g_causa AS causa_id, @g_nota AS nota, @g_asignado AS equipo_num_asignado, @g_interv AS intervencion_num,
                                           @f_estado AS fuente_estado, @f_causa AS fuente_causa_id, @f_nota AS fuente_nota
                                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @equipo_ef SMALLINT = ISNULL(@equipo_orig, @g_asignado);   -- CERO actual del caso (el medido; si no hay, el asignado)
    DECLARE @corrige BIT = CASE WHEN @accion = 'ANOTAR' AND @cerrado = 1 THEN 1 ELSE 0 END;
    DECLARE @dest SMALLINT, @interv_nueva INT, @p BIGINT, @pe VARCHAR(10), @cod_orig VARCHAR(30), @cod_dest VARCHAR(30);

    -- ============ ANOTAR ============
    IF @accion = 'ANOTAR'
    BEGIN
        IF @origen = 'PA'
        BEGIN
            SET @p = 0;
            WHILE 1 = 1
            BEGIN
                SELECT TOP (1) @p = clave FROM #m WHERE clave > @p ORDER BY clave;
                IF @@ROWCOUNT = 0 BREAK;
                DELETE #rp;
                INSERT #rp EXEC dbo.sp_vx_paro_clasificar_v2 @actor_id = @actor_id, @paro_id = @p, @accion = 'CONFIRMAR', @causa_id = @causa_id,
                                                              @nota = @nota, @desenlace_defecto = NULL, @ip_origen = @ip_origen, @instante = @ahora;
            END
        END
        ELSE IF @origen IN ('CE', 'AV') AND @f_estado <> 'CERRADO'   -- el aviso que cerro el sistema no se toca: la causa queda solo en CasosGestion
            INSERT #rc EXEC dbo.sp_vx_cambio_estado_clasificar_v2 @actor_id = @actor_id, @cambio_num = @clave, @motivo = NULL, @nota = @nota,
                                                                  @ip_origen = @ip_origen, @causa_id = @causa_id, @instante = @ahora;
    END

    -- ============ DESCARTAR ============
    IF @accion = 'DESCARTAR' AND @origen = 'PA'
    BEGIN
        SET @p = 0;
        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @p = clave FROM #m WHERE clave > @p ORDER BY clave;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @pe = estado FROM v2.Paros WHERE paro_id = @p;
            IF @pe = 'PROPUESTO'
            BEGIN
                DELETE #rp;
                INSERT #rp EXEC dbo.sp_vx_paro_clasificar_v2 @actor_id = @actor_id, @paro_id = @p, @accion = 'DESCARTAR', @causa_id = NULL,
                                                              @nota = @nota, @desenlace_defecto = NULL, @ip_origen = @ip_origen, @instante = @ahora;
            END
        END
    END

    -- ============ ASIGNAR ============
    IF @accion = 'ASIGNAR'
    BEGIN
        IF @equipo_orig IS NOT NULL
            THROW 50409, N'El caso ya tiene CERO: se midio alli y no se cambia.', 1;
        SELECT @dest = equipo_num, @cod_dest = codigo FROM v2.Equipos WHERE codigo = @equipo_destino;
        IF @dest IS NULL
            THROW 50404, N'El CERO de destino no existe.', 1;
        IF @dest = @equipo_ef
            THROW 50400, N'Ese CERO ya esta asignado al caso.', 1;
    END

    -- ============ REVISION ============
    IF @accion = 'REVISION'
    BEGIN
        IF @equipo_ef IS NULL AND @inversor IS NOT NULL   -- sin CERO propio: el que operaba ese inversor en el instante del caso
            SELECT TOP (1) @equipo_ef = s.equipo_num FROM v2.SesionesMarcha s
            WHERE s.inversor_num = @inversor AND s.equipo_num IS NOT NULL AND s.inicio <= @inst AND (s.fin IS NULL OR s.fin >= @inst)
            ORDER BY s.inicio DESC;
        IF @equipo_ef IS NULL
            THROW 50400, N'El caso no tiene CERO: asignale uno antes de pasarlo a revision.', 1;
        IF EXISTS (SELECT 1 FROM v2.Intervenciones WHERE intervencion_num IN (@g_interv, @f_interv) AND estado IN ('ABIERTA', 'EN_CURSO', 'ESPERA_REPUESTO'))
            THROW 50409, N'El caso ya tiene una revision abierta.', 1;

        DECLARE @motivo_orden NVARCHAR(500) = LEFT(CONCAT(N'Revision pedida desde la Bandeja (', @origen, N':', @clave, N')', ISNULL(N': ' + @nota, N'')), 500);
        DECLARE @tipo_mant VARCHAR(20) = CASE WHEN @origen = 'EV' THEN 'ELECTRICO' ELSE 'MECANICO' END,
                @paro_orden BIGINT = CASE WHEN @origen = 'PA' THEN @clave END;
        INSERT #ri EXEC dbo.sp_vx_registrar_intervencion_v2
            @equipo_num = @equipo_ef, @tipo_mantenimiento = @tipo_mant, @fecha_inicio = @ahora, @registrado_por = @actor_id,
            @motivo = @motivo_orden, @clase = 'INSPECCION', @estado = 'ABIERTA', @prioridad = 'NORMAL', @paro_id = @paro_orden,
            @origen = 'MANUAL', @ip_origen = @ip_origen, @instante = @ahora;
        SELECT @interv_nueva = intervencion_num FROM #ri;
        IF @interv_nueva IS NULL
            THROW 50400, N'No se pudo crear la orden de revision.', 1;
        IF @origen = 'PA'   -- paros de doble motor: la misma orden
            UPDATE p SET intervencion_num = @interv_nueva FROM v2.Paros p JOIN #m m ON m.origen = 'PA' AND m.clave = p.paro_id WHERE p.intervencion_num IS NULL;
    END

    -- ============ CasosGestion de cada miembro ============
    UPDATE g
    SET estado = CASE @accion WHEN 'ANOTAR' THEN 'CERRADO' WHEN 'DESCARTAR' THEN 'DESCARTADO' WHEN 'REVISION' THEN 'REVISION' ELSE g.estado END,
        causa_id = CASE WHEN @accion = 'ANOTAR' THEN @causa_id ELSE g.causa_id END,
        nota = CASE WHEN @accion = 'ANOTAR' THEN @nota ELSE ISNULL(@nota, g.nota) END,
        equipo_num_asignado = CASE WHEN @accion = 'ASIGNAR' THEN @dest ELSE g.equipo_num_asignado END,
        intervencion_num = CASE WHEN @accion = 'REVISION' THEN @interv_nueva ELSE g.intervencion_num END,
        usuario_id = @actor_id, gestionado_en = @ahora
    FROM v2.CasosGestion g WITH (UPDLOCK, HOLDLOCK)
    JOIN #m m ON m.origen = g.origen AND m.clave = g.clave;

    INSERT v2.CasosGestion (origen, clave, estado, causa_id, nota, equipo_num_asignado, intervencion_num, usuario_id, gestionado_en)
    SELECT m.origen, m.clave,
           CASE @accion WHEN 'ANOTAR' THEN 'CERRADO' WHEN 'DESCARTAR' THEN 'DESCARTADO' WHEN 'REVISION' THEN 'REVISION' ELSE 'PENDIENTE' END,
           CASE WHEN @accion = 'ANOTAR' THEN @causa_id END, @nota, CASE WHEN @accion = 'ASIGNAR' THEN @dest END,
           CASE WHEN @accion = 'REVISION' THEN @interv_nueva END, @actor_id, @ahora
    FROM #m m
    WHERE NOT EXISTS (SELECT 1 FROM v2.CasosGestion g WITH (UPDLOCK, HOLDLOCK) WHERE g.origen = m.origen AND g.clave = m.clave);

    -- ---- auditoria (una fila por llamada; los paros ya auditan PARO_CLASIFICAR cada uno) ----
    SELECT @cod_orig = codigo FROM v2.Equipos WHERE equipo_num = @equipo_ef;
    DECLARE @despues NVARCHAR(MAX) = (SELECT g.estado, g.causa_id, g.nota, g.equipo_num_asignado, g.intervencion_num, @n_miembros AS casos_afectados
                                      FROM v2.CasosGestion g WHERE g.origen = @origen AND g.clave = @clave
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(CASE WHEN @corrige = 1 THEN N'CORREGIR' ELSE @accion END, N' ', @id_texto,
                                                CASE WHEN @n_miembros > 1 THEN CONCAT(N' (grupo de ', @n_miembros, N')') ELSE N'' END,
                                                ISNULL(N' (' + @cod_causa + N')', N''),
                                                CASE WHEN @accion = 'ASIGNAR' THEN CONCAT(N' de ', ISNULL(@cod_orig, N'sin CERO'), N' a ', @cod_dest) ELSE N'' END,
                                                CASE WHEN @accion = 'REVISION' THEN CONCAT(N' orden ', @interv_nueva) ELSE N'' END,
                                                ISNULL(N': ' + @nota, N'')), 300);
    DECLARE @acc_aud VARCHAR(80) = CASE WHEN @corrige = 1 THEN 'CASO_CORREGIR' ELSE CONCAT('CASO_', @accion) END;
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, @acc_aud, 'CasosGestion', @id_texto, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    -- UNICA fila para el cliente (los result sets internos quedaron en #rp/#rc/#ri)
    SELECT g.origen, g.clave, g.estado, g.causa_id, g.nota, e.codigo AS equipo_asignado, u.username AS usuario, g.gestionado_en,
           g.intervencion_num, @n_miembros AS casos_afectados
    FROM v2.CasosGestion g
    JOIN v2.Usuarios u ON u.usuario_id = g.usuario_id
    LEFT JOIN v2.Equipos e ON e.equipo_num = g.equipo_num_asignado
    WHERE g.origen = @origen AND g.clave = @clave;
END
GO
SET NOEXEC OFF;
GO
