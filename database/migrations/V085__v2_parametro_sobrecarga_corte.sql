:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V085__v2_parametro_sobrecarga_corte.sql   (esquema v2)
-- APLICADA en VERTEX_V2 local el 15/12/2026. Ejecutar solo en VERTEX_V2 con un login con permisos de administracion (-E):
--   sqlcmd -S localhost -E -C -d VERTEX_V2 -I -f 65001 -i V085__v2_parametro_sobrecarga_corte.sql
-- PROPOSITO: fila del parametro SOBRECARGA_CORTE_MIN (60 min) para que el administrador lo vea y lo cambie en la consola
--   (Tablas > Parametros > «+ Agregar vigencia»). La Bandeja agrupa con el las lecturas SOBRECARGA seguidas del mismo inversor.
--   Sin la fila, el servidor usa 60 por defecto.
-- Re-ejecutable: si la clave ya existe, no hace nada.
-- REVERSA: DELETE FROM v2.Parametros WHERE clave = 'SOBRECARGA_CORTE_MIN';
-- Fecha: 15/12/2026.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V085: solo se ejecuta en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

BEGIN TRANSACTION;

INSERT INTO v2.Parametros (clave, ambito, valor, vigente_desde, motivo, descripcion, solo_lectura)
SELECT 'SOBRECARGA_CORTE_MIN', 'GLOBAL', N'60', SYSUTCDATETIME(), N'Valor inicial decidido por el usuario (15/12/2026).',
       N'Minutos sin lecturas de corriente alta de un inversor para cerrar un caso de sobrecarga y abrir otro en la Bandeja (entero de 5 a 1440).', 0
WHERE NOT EXISTS (SELECT 1 FROM v2.Parametros WITH (UPDLOCK, HOLDLOCK) WHERE clave = 'SOBRECARGA_CORTE_MIN');

IF (SELECT COUNT(*) FROM v2.Parametros WHERE clave = 'SOBRECARGA_CORTE_MIN' AND ambito = 'GLOBAL' AND vigente_hasta IS NULL) <> 1
    THROW 50085, N'V085: se esperaba una sola fila vigente de SOBRECARGA_CORTE_MIN. Nada cambia.', 1;

COMMIT TRANSACTION;

SELECT parametro_num, clave, ambito, valor, vigente_desde, solo_lectura FROM v2.Parametros WHERE clave = 'SOBRECARGA_CORTE_MIN';
GO
SET NOEXEC OFF;
GO
