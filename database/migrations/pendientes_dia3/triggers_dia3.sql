SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- triggers_dia3.sql   (F07, DIA 3: NO SE APLICA HOY)
-- Triggers cuya tabla v2 es del dia 3 (Produccion, Mantenimiento, Energia, Retencion, historiales). Estan escritos con la
-- logica del trigger viejo y el interruptor v2 (dbo.fn_vx_modo_demo_v2, creada en V056). Los nombres de tabla y columnas son
-- los VIEJOS: al crear cada tabla del dia 3 hay que renombrarlos al DDL final antes de aplicar. Ejecutar despues de V056.
--
-- MAPEO:
--   TR_ArchMes_no_borrar + TR_CopiaArch_no_borrar      -> ArchivosDetalle (una sola; fusion)
--   TR_CalLin_no_borrar                                -> CalendarioSistemas
--   TR_ProdLoteFechas_inmutable + TR_ProgMesHist_inmutable -> HistorialPlanes (una sola; fusion)
--   TR_ProdLotes_no_borrar / TR_ProdLotes_plan_inmutable / TR_ProdLoteEq_inalterable / TR_LoteCierre_inmutable -> lotes (nombres por confirmar)
--   TR_ProdTramos_no_borrar / TR_ProdTramos_inalterable / TR_ProdTrM2_solo_insertar -> CorridasLote (tramos + m2 absorbidos)
--   TR_ProdTrCajas_solo_insertar                       -> PENDIENTE DE DECISION (la tabla no tenia destino claro en el inventario)
-- ============================================================

-- 1) ArchivosDetalle (antes ArchivosMensuales + CopiasArchivoMensual)
CREATE OR ALTER TRIGGER v2.TR_v2_ArchivosDetalle_no_borrar ON v2.ArchivosDetalle INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.ArchivosDetalle x JOIN deleted d ON x.[archivo_id] = d.[archivo_id];
        RETURN;
    END;
    THROW 50400, N'Los archivos mensuales y su registro de copias no se borran: son la fuente fiel del detalle de 5 minutos.', 1;
END;
GO

-- 2) CalendarioSistemas (antes CalendarioLineas)
CREATE OR ALTER TRIGGER v2.TR_v2_CalendarioSistemas_no_borrar ON v2.CalendarioSistemas INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.CalendarioSistemas x JOIN deleted d ON x.[cal_id] = d.[cal_id];
        RETURN;
    END;
    THROW 50400, N'El calendario de lineas no se borra.', 1;
END;
GO

-- 3) HistorialPlanes (antes ProduccionLoteFechas + ProgramaMensualHistorial): bitacora inmutable
--    Con el interruptor en 1 deja pasar UPDATE y DELETE; el viejo reescribia las columnas una a una: aqui basta dejar pasar.
CREATE OR ALTER TRIGGER v2.TR_v2_HistorialPlanes_inmutable ON v2.HistorialPlanes INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        -- AJUSTAR AL DDL FINAL: UPDATE x SET <todas las columnas no llave> = i.<col> FROM v2.HistorialPlanes x JOIN inserted i ON x.[hist_id] = i.[hist_id];
        IF EXISTS (SELECT 1 FROM inserted)
            THROW 50402, N'Dia 3: completar el UPDATE de HistorialPlanes con las columnas del DDL final.', 1;
        ELSE
            DELETE x FROM v2.HistorialPlanes x JOIN deleted d ON x.[hist_id] = d.[hist_id];
        RETURN;
    END;
    THROW 50400, N'La bitacora de fechas y ediciones del plan no se cambia ni se borra.', 1;
END;
GO

-- 4) Lotes (nombres viejos; renombrar)
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLotes_no_borrar ON v2.ProduccionLotes INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.ProduccionLotes x JOIN deleted d ON x.[lote_id] = d.[lote_id];
        RETURN;
    END;
    THROW 50400, N'Los lotes de produccion no se borran: se cancelan.', 1;
END;
GO
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLotes_plan_inmutable ON v2.ProduccionLotes AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF NOT (UPDATE(producto_id) OR UPDATE(formato_id) OR UPDATE(inicio_prog) OR UPDATE(m2_necesidad) OR UPDATE(m2_stock) OR UPDATE(umbral_pct) OR UPDATE(linea) OR UPDATE(linea_id)) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.lote_id = i.lote_id
        JOIN v2.ProgramasMensuales p ON p.programa_id = d.programa_id AND p.estado = 'CONFIRMADO'
        WHERE EXISTS (SELECT i.producto_id, i.formato_id, i.inicio_prog, i.m2_necesidad, i.m2_stock, i.umbral_pct, i.linea, i.linea_id EXCEPT SELECT d.producto_id, d.formato_id, d.inicio_prog, d.m2_necesidad, d.m2_stock, d.umbral_pct, d.linea, d.linea_id)
          AND NOT (CAST(ISNULL(SESSION_CONTEXT(N'vx_programa_modificar'), 0) AS INT) = 1
                   AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteCierre c WHERE c.lote_id = d.lote_id))
    )
        THROW 50400, N'El programa del mes esta confirmado: producto, formato, linea, inicio, necesidad, stock y umbral solo se cambian con la edicion reautenticada.', 1;
END;
GO
-- Sello lote x equipo: el viejo, en modo demo, reescribia columnas; aqui se deja pasar (completar UPDATE con el DDL final).
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLoteEquipo_inalterable ON v2.ProduccionLoteEquipo INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [equipo_num] = i.[equipo_num], [linea_id] = i.[linea_id], [kwh] = i.[kwh], [seg_marcha] = i.[seg_marcha],
                [arranques] = i.[arranques], [ventanas] = i.[ventanas], [origen] = i.[origen], [sellado_en] = i.[sellado_en], [hash] = i.[hash]
            FROM v2.ProduccionLoteEquipo x JOIN inserted i ON x.[lote_id] = i.[lote_id] AND x.[mes] = i.[mes] AND x.[equipo_id] = i.[equipo_id];
        ELSE
            DELETE x FROM v2.ProduccionLoteEquipo x JOIN deleted d ON x.[lote_id] = d.[lote_id] AND x.[mes] = d.[mes] AND x.[equipo_id] = d.[equipo_id];
        RETURN;
    END;
    IF EXISTS (SELECT 1 FROM deleted)
        THROW 50400, N'El sello lote x equipo es inalterable: cada fila se escribe una sola vez.', 1;
END;
GO
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionLoteCierre_inmutable ON v2.ProduccionLoteCierre INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [corrige_motivo] = i.[corrige_motivo],
                [m2_censado_primera] = i.[m2_censado_primera], [m2_censado_segunda] = i.[m2_censado_segunda],
                [m2_censado_tercera] = i.[m2_censado_tercera], [m2_censado_rotura] = i.[m2_censado_rotura],
                [m2_digitado_primera] = i.[m2_digitado_primera], [m2_digitado_segunda] = i.[m2_digitado_segunda],
                [m2_digitado_tercera] = i.[m2_digitado_tercera], [m2_digitado_rotura] = i.[m2_digitado_rotura],
                [kwh_ceros] = i.[kwh_ceros], [horas_marcha_ceros] = i.[horas_marcha_ceros], [ceros_usados] = i.[ceros_usados],
                [nota] = i.[nota], [cerrado_por] = i.[cerrado_por], [cerrado_en] = i.[cerrado_en]
            FROM v2.ProduccionLoteCierre x JOIN inserted i ON x.[lote_id] = i.[lote_id] AND x.[version] = i.[version];
        ELSE
            DELETE x FROM v2.ProduccionLoteCierre x JOIN deleted d ON x.[lote_id] = d.[lote_id] AND x.[version] = d.[version];
        RETURN;
    END;
    THROW 50400, N'El cierre del lote es inmutable: una correccion es una version nueva con su motivo.', 1;
END;
GO

-- 5) CorridasLote (antes ProduccionTramos + ProduccionTramoM2)
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionTramos_no_borrar ON v2.ProduccionTramos INSTEAD OF DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        DELETE x FROM v2.ProduccionTramos x JOIN deleted d ON x.[tramo_id] = d.[tramo_id];
        RETURN;
    END;
    THROW 50400, N'Los tramos de produccion son inalterables: no se borran.', 1;
END;
GO
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionTramos_inalterable ON v2.ProduccionTramos AFTER UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1 RETURN;   -- modo demo sin sellos (dec. 115)
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.tramo_id = d.tramo_id
        WHERE d.sellado_en IS NOT NULL
           OR i.lote_id <> d.lote_id OR i.numero <> d.numero OR i.linea <> d.linea
           OR i.formato_id <> d.formato_id OR i.area_m2 <> d.area_m2
           OR i.inicio_clic <> d.inicio_clic OR i.inicio_por <> d.inicio_por OR i.inicio_nota <> d.inicio_nota
           OR (d.inicio_real   IS NOT NULL AND (i.inicio_real   IS NULL OR i.inicio_real   <> d.inicio_real))
           OR (d.inicio_fuente IS NOT NULL AND (i.inicio_fuente IS NULL OR i.inicio_fuente <> d.inicio_fuente))
           OR (d.cierre_tipo   IS NOT NULL AND (i.cierre_tipo   IS NULL OR i.cierre_tipo   <> d.cierre_tipo))
           OR (d.cierre_clic   IS NOT NULL AND (i.cierre_clic   IS NULL OR i.cierre_clic   <> d.cierre_clic))
           OR (d.cierre_por    IS NOT NULL AND (i.cierre_por    IS NULL OR i.cierre_por    <> d.cierre_por))
           OR (d.cierre_nota   IS NOT NULL AND (i.cierre_nota   IS NULL OR i.cierre_nota   <> d.cierre_nota))
           OR (d.fin_real      IS NOT NULL AND (i.fin_real      IS NULL OR i.fin_real      <> d.fin_real))
           OR (d.fin_fuente    IS NOT NULL AND (i.fin_fuente    IS NULL OR i.fin_fuente    <> d.fin_fuente))
           OR (d.piezas_prom   IS NOT NULL AND (i.piezas_prom   IS NULL OR i.piezas_prom   <> d.piezas_prom))
           OR (d.m2_prom       IS NOT NULL AND (i.m2_prom       IS NULL OR i.m2_prom       <> d.m2_prom))
           OR (d.perdida       IS NOT NULL AND (i.perdida       IS NULL OR i.perdida       <> d.perdida))
           OR (d.obstruido_s   IS NOT NULL AND (i.obstruido_s   IS NULL OR i.obstruido_s   <> d.obstruido_s))
           OR (d.horas         IS NOT NULL AND (i.horas         IS NULL OR i.horas         <> d.horas))
           OR (d.ah            IS NOT NULL AND (i.ah            IS NULL OR i.ah            <> d.ah))
           OR (d.kwh           IS NOT NULL AND (i.kwh           IS NULL OR i.kwh           <> d.kwh))
           OR (d.hash          IS NOT NULL AND (i.hash          IS NULL OR i.hash          <> d.hash))
    )
        THROW 50400, N'Los tramos de produccion son inalterables: cada dato se escribe una sola vez.', 1;
END;
GO
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionTramoM2_solo_insertar ON v2.ProduccionTramoM2 INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [m2_primera] = i.[m2_primera], [m2_segunda] = i.[m2_segunda], [m2_rotura] = i.[m2_rotura], [nota] = i.[nota],
                [guardado_por] = i.[guardado_por], [guardado_en] = i.[guardado_en], [m2_tercera] = i.[m2_tercera]
            FROM v2.ProduccionTramoM2 x JOIN inserted i ON x.[tramo_id] = i.[tramo_id];
        ELSE
            DELETE x FROM v2.ProduccionTramoM2 x JOIN deleted d ON x.[tramo_id] = d.[tramo_id];
        RETURN;
    END;
    THROW 50400, N'Los m2 del tramo ya se guardaron: solo el administrador los corrige.', 1;
END;
GO

-- 6) ProduccionTramoCajas: SIN DESTINO CLARO en el inventario. Se deja el viejo con interruptor v2; decidir si la tabla sobrevive.
CREATE OR ALTER TRIGGER v2.TR_v2_ProduccionTramoCajas_solo_insertar ON v2.ProduccionTramoCajas INSTEAD OF UPDATE, DELETE AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_vx_modo_demo_v2() = 1
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted)
            UPDATE x SET [tramo_id] = i.[tramo_id], [caja_id] = i.[caja_id], [caja_codigo] = i.[caja_codigo], [posicion] = i.[posicion],
                [equipo_id] = i.[equipo_id], [cero_codigo] = i.[cero_codigo], [piezas] = i.[piezas], [m2] = i.[m2], [perdida] = i.[perdida],
                [obstruido_s] = i.[obstruido_s], [horas] = i.[horas], [ah] = i.[ah], [kwh] = i.[kwh], [seg_marcha] = i.[seg_marcha],
                [arranques] = i.[arranques], [rol_cero] = i.[rol_cero]
            FROM v2.ProduccionTramoCajas x JOIN inserted i ON x.[id] = i.[id];
        ELSE
            DELETE x FROM v2.ProduccionTramoCajas x JOIN deleted d ON x.[id] = d.[id];
        RETURN;
    END;
    THROW 50400, N'La foto de cajas del tramo es inalterable.', 1;
END;
GO
