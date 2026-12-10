SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @d DATETIME2(0) = DATEADD(HOUR, 5, CAST('$(DIA)' AS DATETIME2(0))), @h DATETIME2(0);
SET @h = DATEADD(DAY, 1, @d);
EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
