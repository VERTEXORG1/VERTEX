SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__vw_AlarmaLecturasSinIdentificar_v2.sql  (F07, esquema nuevo v2; requiere v2.CambiosEstado, v2.Cajas y v2.Inversores)
-- Version _v2 de dbo.vw_AlarmaLecturasSinIdentificar (V032). Alarma de baliza/sirena de la caja: una fila por caja e inversor con
-- avisos LECT_SIN_IDENT pendientes en v2.CambiosEstado (los avisos AvisosLecturasSinIdentificar viejos son ahora esos avisos).
-- Cambios frente a la vieja:
--   * ya no hay nodo_id: el nodo ES la caja (Cajas.mac); se filtra por caja_num.
--   * la toma es el inversor: toma_en_caja = inversor_en_caja = Inversores.posicion_en_caja (el numero de entrada del ESP32
--     ya no se distingue del "programado por el admin": la posicion del inversor en la caja es la sola fuente).
--   * un CERO doble sin sonda trae el segundo inversor del par (inversor2_num, inversor2_en_caja) y modo_detectado
--     (OPERACION = bomba y agitador, DESOCUPANDO = solo bomba, AUXILIAR = solo agitador).
--   * pendiente = estado PENDIENTE y sin resuelto_en; CLASIFICADO y CERRADO no suenan.
-- Las filas desaparecen solas cuando el aviso se cierra (la sonda volvio y las lecturas huerfanas se re-atribuyeron).
-- Columnas leidas por sp_vx_captura_lote_recibir_v2 (@con_alarma = 1): caja_num, caja_codigo, inversor_num, toma_en_caja, desde,
-- ventanas, inversor_en_caja (mismo orden que antes) y al final las nuevas.
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_AlarmaLecturasSinIdentificar_v2
AS
SELECT c.caja_num,
       cj.codigo                 AS caja_codigo,
       c.inversor_num,
       i.posicion_en_caja        AS toma_en_caja,
       c.desde,
       c.ventanas,
       i.posicion_en_caja        AS inversor_en_caja,
       c.inversor2_num,
       i2.posicion_en_caja       AS inversor2_en_caja,
       c.modo_detectado,
       c.cambio_num
FROM v2.CambiosEstado c
JOIN v2.Cajas cj ON cj.caja_num = c.caja_num
JOIN v2.Inversores i ON i.inversor_num = c.inversor_num
LEFT JOIN v2.Inversores i2 ON i2.inversor_num = c.inversor2_num
WHERE c.tipo = 'LECT_SIN_IDENT' AND c.estado = 'PENDIENTE' AND c.resuelto_en IS NULL;
GO
