#!/bin/bash
# minado_S3_bloque5.sh  (F07 / S3 / bloque 5: MANTENIMIENTO de julio y agosto 2026: ordenes con horas-hombre y repuestos, prioridad de revision,
#                        «llega al banco», «Confirmar revision» y una carga de ordenes de SAP)
# Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA, despues de los bloques 1-4 y de agosto (V032). Solo procedimientos sp_vx_*
# (sin parches en la base), solo CEROS (dec. 111), sin compilar meses, sin reversa ni compresion:
#   sp_vx_registrar_intervencion (la orden, con retiro, llegada al banco y regreso), sp_vx_intervencion_personal_guardar (horas-hombre),
#   sp_vx_intervencion_repuestos_guardar (repuestos y «sin existencia»), sp_vx_revision_confirmar, sp_vx_ordenes_cargar,
#   sp_vx_orden_clasificar y sp_vx_ordenes_confirmar (cruce con la ultima fecha de SAP -> avisos CRUCE_SAP en la Bandeja).
# Actor: el admin. Origen de las ordenes: MINADO. Las fechas son pasadas (@instante = cuando se hizo la orden): quedan marcadas retroactivas.
# MODELO (semilla 20260701; SHA2-256 como los bloques 3 y 4):
#  A) CORRECTIVAS de los paros confirmados con causa SEDIMENTACION, FALLA_MECANICA, FALLA_ELECTRICA o SOSPECHA_DEFECTO: una orden por paro
#     (paro_id enlazado), 3-11 h despues del fin del paro; retiro, llegada al banco 20-60 min despues, 90-390 min de trabajo; las de falla
#     mecanica a veces esperan repuesto 1-2 dias (sin existencia); las de paros desde 24/08 quedan EN_CURSO o ESPERA_REPUESTO.
#     Repuestos: SELLO (sedimentacion), RODAMIENTO_6205_2RS_C3 x2 (mecanica). Horas-hombre: TEC-01 y TEC-02 (mecanico), TEC-03 (+TEC-01 en defecto).
#  C) INSPECCIONES de las advertencias POSIBLE_SEDIMENTACION y RECALENTAMIENTO que siguen PENDIENTES: una orden por advertencia, al dia siguiente.
#  B) PREVENTIVOS TRIMESTRALES (cada ~3 meses, dec. 40): 22 CEROS en julio y otros 22 en agosto (44 de los 70); el dia se elige entre los dias de
#     descanso de la linea del CERO (los mismos de las lecturas: (dia+linea) mod 9 = 0, sin domingos) para que el CERO este fuera de marcha;
#     salida 07:00-13:00 hora Colombia, llega al banco 15-45 min despues (banco 2 para las lineas 3 y 4, banco 1 para las demas), 180-420 min de
#     trabajo, cierra y reinicia el ciclo del motor principal; 1 de cada 4 es electrico (sin repuesto); 1 de cada 5 espera repuesto 1-3 dias
#     (sin existencia). Los dos ultimos de agosto quedan ESPERA_REPUESTO y EN_CURSO. La mitad lleva numero SAP (40011nnn).
#  PRIORIDAD DE REVISION: 6 CEROS llegaron marcados «revisar antes de usar» (los bloques 4 y agosto). Se dejan 3 sin tocar (CERO-012, 054, 068:
#     siguen en la lista); en CERO-019 y CERO-028 se hace «Confirmar revision» (sin orden, con nota); CERO-022 se apaga con su orden correctiva.
#     Ninguna otra orden cae sobre esos 5 CEROS (cerrar una orden apaga la marca).
#  E) CARGA DE SAP (dec. 107-110): 12 ordenes preventivas del Excel de SAP (n.os 4009001-4009012, ubicacion banco, fecha 90 dias despues del
#     ultimo preventivo de julio); 2 sin clasificar (ambas palabras / ninguna) que se clasifican a mano; 3 con ultima fecha de SAP a mas de 7 dias
#     de la de VERTEX (avisos CRUCE_SAP); la carga se confirma. No hay carga de ordenes sin confirmar.
#  VACIOS A PROPOSITO: CostosUnitarios y PreciosRepuesto (dec. 29). Los planes (2, de 90 dias por perfil) ya existian y no se tocan.
# Idempotente: cada orden lleva su clave al inicio del motivo («S3b5/P/CERO-001|...»); si ya existe no se vuelve a registrar (personal y
#   repuestos se reponen sin cambio); la revision solo actua sobre equipos aun marcados; la carga de SAP se salta si ya existe 4009001.
# Uso:  mkdir -p /root/s3b5 ; copiar ; sed -i 's/\r$//' minado_S3_bloque5.sh ; nohup bash minado_S3_bloque5.sh > nohup_b5.log 2>&1 &
#       IDEMP=1 bash minado_S3_bloque5.sh  (corre dos veces y compara los conteos)
# El verificador lo escribe y corre otro agente, no el minero.
source "$(dirname "")/lib.sh"
echo "== $(date -u +%FT%TZ) inicio minado S3 bloque 5 (mantenimiento) sobre $DB"

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username = 'admin') AS VARCHAR(2)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'CONFIRMADO') AS VARCHAR(9)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Personal WHERE activo = 1) AS VARCHAR(4)) + '|' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-08-31T05:00:00') AS VARCHAR(12))" | tr -d '[:space:]')
ADM=${R%%|*}; REST=${R#*|}; PAR=${REST%%|*}; REST=${REST#*|}; PER=${REST%%|*}; AGO=${R##*|}
{ [ "$ADM" = "1" ] && [ "$PAR" -gt 0 ] && [ "$PER" -ge 3 ] && [ "$AGO" -gt 0 ]; } || { echo "ABORTA: faltan el admin ($ADM), los paros confirmados ($PAR), el personal ($PER) o agosto ($AGO)."; exit 2; }

# Expansor de sorteos H(a, b, c) (igual al de los bloques 3 y 4)

cat > cuenta.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'ordenes S3b5 por clase/estado: ' + ISNULL(STRING_AGG(clase + '/' + estado + '=' + CAST(n AS VARCHAR(5)), ' '), '-')
FROM (SELECT clase, estado, COUNT(*) n FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 GROUP BY clase, estado) q;
SELECT 'ordenes S3b5 total=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1) AS VARCHAR(5))
     + ' correctivas=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/A/', motivo) = 1) AS VARCHAR(5))
     + ' inspecciones=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/I/', motivo) = 1) AS VARCHAR(5))
     + ' preventivos=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/P/', motivo) = 1) AS VARCHAR(5))
     + ' con_paro=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND paro_id IS NOT NULL) AS VARCHAR(5))
     + ' con_sap=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND numero_sap IS NOT NULL) AS VARCHAR(5))
     + ' prioridad_ALTA=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND prioridad = 'ALTA') AS VARCHAR(5))
     + ' llegada_banco=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND llegada_lugar_en IS NOT NULL) AS VARCHAR(5))
     + ' con_regreso=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND regreso_en IS NOT NULL) AS VARCHAR(5))
     + ' con_espera=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX('S3b5/', motivo) = 1 AND espera_repuesto_min > 0) AS VARCHAR(5));
SELECT 'horas-hombre: ordenes=' + CAST(COUNT(DISTINCT p.intervencion_id) AS VARCHAR(5)) + ' filas=' + CAST(COUNT(*) AS VARCHAR(6)) + ' horas=' + CAST(ISNULL(SUM(p.horas), 0) AS VARCHAR(12))
FROM dbo.IntervencionPersonal p JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = p.intervencion_id WHERE CHARINDEX('S3b5/', i.motivo) = 1;
SELECT 'repuestos: ordenes=' + CAST(COUNT(DISTINCT r.intervencion_id) AS VARCHAR(5)) + ' filas=' + CAST(COUNT(*) AS VARCHAR(6)) + ' sin_existencia=' + CAST(ISNULL(SUM(CAST(r.sin_existencia AS INT)), 0) AS VARCHAR(6))
FROM dbo.IntervencionRepuestos r JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = r.intervencion_id WHERE CHARINDEX('S3b5/', i.motivo) = 1;
SELECT 'ciclos motor: filas=' + CAST(COUNT(*) AS VARCHAR(6)) + ' activos=' + CAST(ISNULL(SUM(CAST(activo AS INT)), 0) AS VARCHAR(6)) FROM dbo.ContadoresCicloMotor;
SELECT 'marcados revisar_antes_uso=' + ISNULL(STRING_AGG(codigo, ','), '-') FROM dbo.Equipos WHERE revisar_antes_uso = 1;
SELECT 'carga SAP: ' + ISNULL(STRING_AGG(estado + '=' + CAST(n AS VARCHAR(4)) + ' filas', ' '), '-') FROM (SELECT estado, SUM(filas) n FROM dbo.CargasOrdenesMant GROUP BY estado) q;
SELECT 'ordenes SAP=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE numero_sap LIKE '40090%') AS VARCHAR(5))
     + ' sin_clasificar=' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE numero_sap LIKE '40090%' AND especialidad IS NULL) AS VARCHAR(5))
     + ' avisos_CRUCE_SAP=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'CRUCE_SAP') AS VARCHAR(5));
SQL

cat > mant.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701, @cut DATETIME2(0) = '2026-09-01T05:00:00';
--#INCLUDE estancias_banco.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @b1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1'), @b2 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_2');
DECLARE @k_sello SMALLINT = (SELECT tipo_componente_id FROM dbo.TiposComponente WHERE codigo = 'SELLO'),
        @k_rod SMALLINT = (SELECT tipo_componente_id FROM dbo.TiposComponente WHERE codigo = 'RODAMIENTO'),
        @k_acople SMALLINT = (SELECT tipo_componente_id FROM dbo.TiposComponente WHERE codigo = 'ACOPLE_ARANA');
IF @a IS NULL OR @b1 IS NULL OR @b2 IS NULL OR @k_sello IS NULL OR @k_rod IS NULL OR @k_acople IS NULL THROW 50001, N'Falta el admin, un banco o un tipo de componente.', 1;
IF (SELECT COUNT(*) FROM dbo.Personal WHERE codigo IN ('TEC-01', 'TEC-02', 'TEC-03') AND activo = 1) <> 3 THROW 50002, N'Falta personal TEC-01..03.', 1;

-- CEROS activos: motor principal vigente, linea y banco (banco 2 entre L3 y L4; los demas, banco 1)
CREATE TABLE #ce (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, codigo VARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL, motor_id UNIQUEIDENTIFIER NULL, lnum TINYINT NULL, lugar INT NOT NULL, reservado BIT NOT NULL);
INSERT #ce (equipo_id, codigo, motor_id, lnum, lugar, reservado)
SELECT e.equipo_id, e.codigo, mo.motor_id, ln.lnum, CASE WHEN ln.lnum IN (3, 4) THEN @b2 ELSE @b1 END,
       CASE WHEN e.codigo IN ('CERO-012', 'CERO-019', 'CERO-028', 'CERO-054', 'CERO-068') THEN 1 ELSE 0 END
FROM dbo.EquiposCero ec JOIN dbo.Equipos e ON e.equipo_id = ec.equipo_id
OUTER APPLY (SELECT TOP (1) m.motor_id FROM dbo.EquipoMotorHistorial m WHERE m.equipo_id = e.equipo_id AND m.fecha_fin IS NULL ORDER BY m.funcion_motor_id, m.motor_id) mo
OUTER APPLY (SELECT TOP (1) c.linea AS lnum FROM dbo.TomaInversorHistorial h JOIN dbo.Tomas t ON t.toma_id = h.toma_id JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
             WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL) ln
WHERE ec.activo = 1;

CREATE TABLE #ord (clave VARCHAR(80) COLLATE DATABASE_DEFAULT PRIMARY KEY, equipo_id UNIQUEIDENTIFIER NOT NULL, motor_id UNIQUEIDENTIFIER NULL, tipo VARCHAR(20) NOT NULL, subtipo VARCHAR(50) NOT NULL,
    clase VARCHAR(12) NOT NULL, prioridad VARCHAR(6) NOT NULL, numero_sap VARCHAR(20) NULL, estado VARCHAR(16) NOT NULL, lugar INT NOT NULL, comp SMALLINT NULL, causa SMALLINT NULL,
    paro BIGINT NULL, t_ini DATETIME2(3) NOT NULL, t_ret DATETIME2(0) NULL, t_lle DATETIME2(0) NULL, t_reg DATETIME2(0) NULL, t_fin DATETIME2(3) NULL, trabajo INT NULL, espera INT NULL,
    reinicia BIT NOT NULL, motivo NVARCHAR(500) NOT NULL, hallazgos NVARCHAR(2000) NULL, acciones NVARCHAR(2000) NULL, rep NVARCHAR(MAX) NULL, per NVARCHAR(MAX) NULL);

-- ---------- A) correctivas de los paros confirmados con causa de falla ----------
SELECT pk.paro_id, pk.cod, pk.causa_id, pk.fin_paro, pk.equipo_id, pk.motor_id, pk.lugar,
       CASE WHEN pk.fin_paro >= '2026-08-24T05:00:00' THEN CASE WHEN H(pk.paro_id, 'est') % 2 = 0 THEN 'EN_CURSO' ELSE 'ESPERA_REPUESTO' END ELSE 'CERRADA' END AS estado
INTO #A0
FROM (SELECT p.paro_id, cp.codigo AS cod, p.causa_id, CAST(COALESCE(p.fin, p.inicio) AS DATETIME2(3)) AS fin_paro, c.equipo_id, c.motor_id, c.lugar
      FROM dbo.Paros p JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_id AND cp.codigo IN ('SEDIMENTACION', 'FALLA_MECANICA', 'FALLA_ELECTRICA', 'SOSPECHA_DEFECTO')
      JOIN #ce c ON c.equipo_id = COALESCE(p.equipo_id, (SELECT TOP (1) h.equipo_id FROM dbo.TomaInversorHistorial h WHERE h.toma_id = p.toma_id AND h.hasta IS NULL)) AND c.reservado = 0
      WHERE p.estado = 'CONFIRMADO') pk;
SELECT a.*, x.t_ini, x.lle_min, x.trabajo_n, x.espera_n INTO #A1
FROM #A0 a
CROSS APPLY (SELECT CASE WHEN DATEADD(MINUTE, 180 + H(a.paro_id, 'ini') % 480, a.fin_paro) > DATEADD(HOUR, -3, @cut) THEN DATEADD(HOUR, -3, CAST(@cut AS DATETIME2(3)))
                         ELSE DATEADD(MINUTE, 180 + H(a.paro_id, 'ini') % 480, a.fin_paro) END AS t_ini,
                    20 + H(a.paro_id, 'lle') % 41 AS lle_min, 90 + H(a.paro_id, 'trab') % 301 AS trabajo_n,
                    CASE WHEN a.cod = 'FALLA_MECANICA' AND a.estado = 'CERRADA' AND H(a.paro_id, 'esp') % 2 = 0 THEN 1440 + H(a.paro_id, 'esp2') % 1441 ELSE 0 END AS espera_n) x;
INSERT #ord (clave, equipo_id, motor_id, tipo, subtipo, clase, prioridad, estado, lugar, comp, causa, paro, t_ini, t_ret, t_lle, t_reg, t_fin, trabajo, espera, reinicia, motivo, hallazgos, acciones, rep, per)
SELECT CONCAT('S3b5/A/', a.paro_id), a.equipo_id, a.motor_id,
       CASE WHEN a.cod IN ('SEDIMENTACION', 'FALLA_MECANICA') THEN 'MECANICO' ELSE 'ELECTRICO' END, 'CORRECTIVO_PARO', 'CORRECTIVO',
       CASE WHEN a.cod = 'SEDIMENTACION' THEN 'NORMAL' ELSE 'ALTA' END, a.estado, a.lugar,
       CASE a.cod WHEN 'SEDIMENTACION' THEN @k_sello WHEN 'FALLA_MECANICA' THEN @k_rod END, a.causa_id, a.paro_id, a.t_ini, CAST(a.t_ini AS DATETIME2(0)),
       DATEADD(MINUTE, a.lle_min, CAST(a.t_ini AS DATETIME2(0))),
       CASE WHEN a.estado = 'CERRADA' THEN DATEADD(MINUTE, a.lle_min + a.trabajo_n + a.espera_n, CAST(a.t_ini AS DATETIME2(0))) END,
       CASE WHEN a.estado = 'CERRADA' THEN DATEADD(MINUTE, a.lle_min + a.trabajo_n + a.espera_n, a.t_ini) END,
       CASE WHEN a.estado = 'CERRADA' THEN a.trabajo_n END, CASE WHEN a.estado = 'CERRADA' THEN a.espera_n END, 0,
       CONCAT('S3b5/A/', a.paro_id, N'| Correctivo tras el paro ', a.paro_id, N' (', a.cod, N')'),
       CASE WHEN a.estado <> 'CERRADA' THEN NULL ELSE CASE a.cod
            WHEN 'SEDIMENTACION' THEN N'Sedimento en el tanque y en el cuerpo de la bomba; deposito en el impeller.'
            WHEN 'FALLA_MECANICA' THEN N'Rodamiento del motor con juego y ruido; eje con desgaste leve.'
            WHEN 'FALLA_ELECTRICA' THEN N'Inversor con falla; bornes con calentamiento.'
            ELSE N'Revision por sospecha de defecto tras la falla del inversor.' END END,
       CASE WHEN a.estado <> 'CERRADA' THEN NULL ELSE CASE a.cod
            WHEN 'SEDIMENTACION' THEN N'Limpieza del tanque, lavado de la bomba y cambio del sello.'
            WHEN 'FALLA_MECANICA' THEN N'Cambio de rodamientos y alineacion del acople.'
            WHEN 'FALLA_ELECTRICA' THEN N'Revision de conexiones, reinicio de parametros y prueba en banco.'
            ELSE N'Prueba de aislamiento y de arranque en banco.' END END,
       CASE a.cod WHEN 'SEDIMENTACION' THEN N'[{"codigo":"SELLO","cantidad":1}]'
                  WHEN 'FALLA_MECANICA' THEN CONCAT(N'[{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2,"sin_existencia":', CASE WHEN a.espera_n > 0 OR a.estado = 'ESPERA_REPUESTO' THEN 1 ELSE 0 END, N'}]') END,
       CASE WHEN a.estado <> 'CERRADA' THEN NULL ELSE
            CONCAT(CASE WHEN a.cod IN ('SEDIMENTACION', 'FALLA_MECANICA') THEN N'[{"codigo":"TEC-01","horas":' + CAST(CAST(a.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'},{"codigo":"TEC-02","horas":' + CAST(CAST(a.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'}]'
                        WHEN a.cod = 'FALLA_ELECTRICA' THEN N'[{"codigo":"TEC-03","horas":' + CAST(CAST(a.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'}]'
                        ELSE N'[{"codigo":"TEC-03","horas":' + CAST(CAST(a.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'},{"codigo":"TEC-01","horas":' + CAST(CAST(a.trabajo_n / 120.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'}]' END, N'') END
FROM #A1 a;

-- ---------- C) inspecciones de las advertencias pendientes (posible sedimentacion, recalentamiento) ----------
INSERT #ord (clave, equipo_id, motor_id, tipo, subtipo, clase, prioridad, estado, lugar, comp, causa, paro, t_ini, t_ret, t_lle, t_reg, t_fin, trabajo, espera, reinicia, motivo, hallazgos, acciones, rep, per)
SELECT CONCAT('S3b5/I/', q.cambio_id), q.equipo_id, q.motor_id, CASE WHEN q.adv = 'RECALENTAMIENTO' THEN 'ELECTRICO' ELSE 'MECANICO' END, 'INSPECCION_ADVERTENCIA', 'INSPECCION',
       CASE WHEN q.adv = 'RECALENTAMIENTO' THEN 'ALTA' ELSE 'NORMAL' END, 'CERRADA', q.lugar, NULL, NULL, q.paro_id, q.t_ini, CAST(q.t_ini AS DATETIME2(0)),
       DATEADD(MINUTE, q.lle_min, CAST(q.t_ini AS DATETIME2(0))), DATEADD(MINUTE, q.lle_min + q.trabajo_n, CAST(q.t_ini AS DATETIME2(0))), DATEADD(MINUTE, q.lle_min + q.trabajo_n, q.t_ini),
       q.trabajo_n, 0, 0,
       CONCAT('S3b5/I/', q.cambio_id, N'| Inspeccion por la advertencia ', q.adv),
       CASE WHEN q.adv = 'RECALENTAMIENTO' THEN N'Motor caliente al tacto; ventilacion despejada; sin olor a quemado.' ELSE N'Tanque con poco sedimento; bomba sin ruido anormal.' END,
       CASE WHEN q.adv = 'RECALENTAMIENTO' THEN N'Limpieza del ventilador y de las aletas; se deja en observacion.' ELSE N'Se agita el tanque y se revisa el sello; se deja en observacion.' END,
       NULL, CONCAT(CASE WHEN q.adv = 'RECALENTAMIENTO' THEN N'[{"codigo":"TEC-03","horas":' ELSE N'[{"codigo":"TEC-01","horas":' END, CAST(CAST(q.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)), N'}]')
FROM (SELECT c.cambio_id, c.paro_id, v.codigo AS adv, ce.equipo_id, ce.motor_id, ce.lugar,
             CASE WHEN DATEADD(HOUR, 24 + H(c.cambio_id, 'i') % 6, CAST(c.detectado_en AS DATETIME2(3))) > DATEADD(HOUR, -3, @cut) THEN DATEADD(HOUR, -3, CAST(@cut AS DATETIME2(3)))
                  ELSE DATEADD(HOUR, 24 + H(c.cambio_id, 'i') % 6, CAST(c.detectado_en AS DATETIME2(3))) END AS t_ini,
             15 + H(c.cambio_id, 'l') % 30 AS lle_min, 45 + H(c.cambio_id, 't') % 61 AS trabajo_n
      FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo IN ('POSIBLE_SEDIMENTACION', 'RECALENTAMIENTO')
      JOIN #ce ce ON ce.equipo_id = c.equipo_id AND ce.reservado = 0
      WHERE c.estado = 'PENDIENTE') q;

-- ---------- B) preventivos trimestrales: 22 CEROS en julio y 22 en agosto, en un dia de descanso de su linea ----------
SELECT c.equipo_id, c.codigo, c.motor_id, c.lnum, c.lugar, e.rk, e.dia, e.ret, e.lle, e.trabajo_n AS trab_e, e.espera_n AS esp_e, e.reg
INTO #B1 FROM #ce c JOIN #est e ON e.equipo_id = c.equipo_id;   -- generador: dia, horas y espera salen de #est (las mismas que usa 20_lecturas para quitar las lecturas de la toma)
SELECT b.*, CASE WHEN b.rk = 44 THEN 'EN_CURSO' WHEN b.rk = 43 THEN 'ESPERA_REPUESTO' ELSE 'CERRADA' END AS estado,
       CASE WHEN b.rk % 5 <> 0 AND b.rk <> 43 AND H(b.codigo, 'tipo') % 4 = 0 THEN 'ELECTRICO' ELSE 'MECANICO' END AS tipo,
       CAST(b.ret AS DATETIME2(3)) AS t_ini, DATEDIFF(MINUTE, b.ret, b.lle) AS lle_min, b.trab_e AS trabajo_n, b.esp_e AS espera_n
INTO #B2 FROM #B1 b;
SELECT b.*, CASE WHEN b.tipo = 'ELECTRICO' THEN 3 WHEN b.rk % 5 = 0 OR b.rk = 43 THEN 0 ELSE H(b.codigo, 'cls') % 4 END AS cls INTO #B3 FROM #B2 b;
INSERT #ord (clave, equipo_id, motor_id, tipo, subtipo, clase, prioridad, numero_sap, estado, lugar, comp, causa, paro, t_ini, t_ret, t_lle, t_reg, t_fin, trabajo, espera, reinicia, motivo, hallazgos, acciones, rep, per)
SELECT CONCAT('S3b5/P/', b.codigo), b.equipo_id, b.motor_id, b.tipo, 'PREVENTIVO_TRIMESTRAL', 'PREVENTIVO', 'NORMAL',
       CASE WHEN b.rk % 2 = 0 THEN CONCAT('40011', RIGHT(CONCAT('000', b.rk), 3)) END, b.estado, b.lugar,
       CASE b.cls WHEN 0 THEN @k_rod WHEN 1 THEN @k_rod WHEN 2 THEN @k_acople END, NULL, NULL, b.t_ini, CAST(b.t_ini AS DATETIME2(0)),
       DATEADD(MINUTE, b.lle_min, CAST(b.t_ini AS DATETIME2(0))),
       CASE WHEN b.estado = 'CERRADA' THEN DATEADD(MINUTE, b.lle_min + b.trabajo_n + b.espera_n, CAST(b.t_ini AS DATETIME2(0))) END,
       CASE WHEN b.estado = 'CERRADA' THEN DATEADD(MINUTE, b.lle_min + b.trabajo_n + b.espera_n, b.t_ini) END,
       CASE WHEN b.estado = 'CERRADA' THEN b.trabajo_n END, CASE WHEN b.estado = 'CERRADA' THEN b.espera_n END, 1,
       CONCAT('S3b5/P/', b.codigo, N'| Mantenimiento preventivo trimestral (cada 3 meses)'),
       CASE WHEN b.estado <> 'CERRADA' THEN NULL ELSE CASE b.cls
            WHEN 0 THEN N'Rodamientos con juego de fin de ciclo; sello con humedad leve.'
            WHEN 1 THEN N'Rodamiento trasero con ruido leve; resto del motor en buen estado.'
            WHEN 2 THEN N'Acople con desgaste en la arana; alineacion fuera de tolerancia.'
            ELSE N'Conexiones del inversor apretadas; sin calentamiento ni fugas a tierra.' END END,
       CASE WHEN b.estado <> 'CERRADA' THEN NULL ELSE CASE b.cls
            WHEN 0 THEN N'Lubricacion, cambio de rodamientos y sello, prueba de arranque.'
            WHEN 1 THEN N'Cambio de rodamientos, lubricacion y prueba de arranque.'
            WHEN 2 THEN N'Cambio de la arana del acople y alineacion.'
            ELSE N'Limpieza, ajuste de bornes y prueba de arranque.' END END,
       CASE b.cls WHEN 0 THEN CONCAT(N'[{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2,"sin_existencia":', CASE WHEN b.espera_n > 0 OR b.estado = 'ESPERA_REPUESTO' THEN 1 ELSE 0 END, N'},{"codigo":"SELLO","cantidad":1}]')
                  WHEN 1 THEN N'[{"codigo":"RODAMIENTO_6202_2RZ_C3","cantidad":2}]' WHEN 2 THEN N'[{"codigo":"ACOPLE_ARANA","cantidad":1}]' END,
       CASE WHEN b.estado <> 'CERRADA' THEN NULL WHEN b.tipo = 'ELECTRICO' THEN N'[{"codigo":"TEC-03","horas":' + CAST(CAST(b.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'}]'
            ELSE N'[{"codigo":"TEC-01","horas":' + CAST(CAST(b.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'},{"codigo":"TEC-02","horas":' + CAST(CAST(b.trabajo_n / 60.0 AS DECIMAL(6, 2)) AS NVARCHAR(10)) + N'}]' END
FROM #B3 b;
IF EXISTS (SELECT 1 FROM #ord WHERE t_ini >= @cut OR t_fin >= @cut) THROW 50003, N'Una orden cae despues del corte de agosto.', 1;

-- ---------- ejecutar las ordenes (por fecha) con los procedimientos normales ----------
DECLARE @clave VARCHAR(80), @eq UNIQUEIDENTIFIER, @mo UNIQUEIDENTIFIER, @tipo VARCHAR(20), @sub VARCHAR(50), @clase VARCHAR(12), @pri VARCHAR(6), @sap VARCHAR(20), @est VARCHAR(16),
        @lug INT, @comp SMALLINT, @causa SMALLINT, @paro BIGINT, @ti DATETIME2(3), @tr DATETIME2(0), @tl DATETIME2(0), @tg DATETIME2(0), @tf DATETIME2(3), @tra INT, @esp INT, @rei BIT,
        @mot NVARCHAR(500), @hal NVARCHAR(2000), @acc NVARCHAR(2000), @rep NVARCHAR(MAX), @per NVARCHAR(MAX), @id UNIQUEIDENTIFIER;
DECLARE @nA INT = 0, @nI INT = 0, @nP INT = 0, @ya INT = 0;
DECLARE co CURSOR LOCAL FAST_FORWARD FOR SELECT clave, equipo_id, motor_id, tipo, subtipo, clase, prioridad, numero_sap, estado, lugar, comp, causa, paro, t_ini, t_ret, t_lle, t_reg, t_fin, trabajo, espera, reinicia, motivo, hallazgos, acciones, rep, per FROM #ord ORDER BY t_ini, clave;
OPEN co; FETCH co INTO @clave, @eq, @mo, @tipo, @sub, @clase, @pri, @sap, @est, @lug, @comp, @causa, @paro, @ti, @tr, @tl, @tg, @tf, @tra, @esp, @rei, @mot, @hal, @acc, @rep, @per;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @id = (SELECT TOP (1) intervencion_id FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX(@clave + '|', motivo) = 1);
    IF @id IS NULL
    BEGIN
        EXEC dbo.sp_vx_registrar_intervencion @equipo_id = @eq, @motor_id = @mo, @tipo_mantenimiento = @tipo, @subtipo = @sub, @fecha_inicio = @ti, @fecha_fin = @tf,
             @registrado_por = @a, @motivo = @mot, @hallazgos = @hal, @acciones = @acc, @reinicia_ciclo = @rei, @clase = @clase, @prioridad = @pri, @numero_sap = @sap,
             @estado = @est, @lugar_id = @lug, @tipo_componente_id = @comp, @causa_id = @causa, @paro_id = @paro, @retirado_en = @tr, @llegada_lugar_en = @tl, @regreso_en = @tg,
             @trabajo_min = @tra, @espera_repuesto_min = @esp, @origen = 'MINADO', @instante = @ti;
        SET @id = (SELECT TOP (1) intervencion_id FROM dbo.IntervencionesMantenimiento WHERE CHARINDEX(@clave + '|', motivo) = 1);
        IF @clave LIKE 'S3b5/A/%' SET @nA += 1; ELSE IF @clave LIKE 'S3b5/I/%' SET @nI += 1; ELSE SET @nP += 1;
    END
    ELSE SET @ya += 1;
    IF @rep IS NOT NULL EXEC dbo.sp_vx_intervencion_repuestos_guardar @actor_id = @a, @intervencion_id = @id, @repuestos = @rep;
    IF @per IS NOT NULL EXEC dbo.sp_vx_intervencion_personal_guardar @actor_id = @a, @intervencion_id = @id, @personal = @per;
    FETCH co INTO @clave, @eq, @mo, @tipo, @sub, @clase, @pri, @sap, @est, @lug, @comp, @causa, @paro, @ti, @tr, @tl, @tg, @tf, @tra, @esp, @rei, @mot, @hal, @acc, @rep, @per;
END
CLOSE co; DEALLOCATE co;
PRINT 'S3b5 ordenes nuevas: correctivas=' + CAST(@nA AS VARCHAR(5)) + ' inspecciones=' + CAST(@nI AS VARCHAR(5)) + ' preventivas=' + CAST(@nP AS VARCHAR(5)) + ' (ya existian ' + CAST(@ya AS VARCHAR(5)) + ')';

-- ---------- Confirmar revision (sin orden) en CERO-019 y CERO-028, 20 h despues de la marca ----------
DECLARE @qe UNIQUEIDENTIFIER, @qc VARCHAR(50), @qi DATETIME2(3), @nr INT = 0;
DECLARE cr CURSOR LOCAL FAST_FORWARD FOR SELECT equipo_id, codigo, DATEADD(HOUR, 20, CAST(revisar_desde AS DATETIME2(3))) FROM dbo.Equipos WHERE codigo IN ('CERO-019', 'CERO-028') AND revisar_antes_uso = 1 ORDER BY codigo;
OPEN cr; FETCH cr INTO @qe, @qc, @qi;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_revision_confirmar @actor_id = @a, @equipo_id = @qe, @nota = N'Revision en la linea: motor frio, sin ruido ni fugas; se vuelve a usar.', @instante = @qi;
    SET @nr += 1; FETCH cr INTO @qe, @qc, @qi;
END
CLOSE cr; DEALLOCATE cr;
PRINT 'S3b5 revisiones confirmadas ahora=' + CAST(@nr AS VARCHAR(3));

-- ---------- E) carga de ordenes de SAP: 12 preventivas desde el Excel, 2 por clasificar, cruce con la ultima fecha ----------
IF NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '4009001')
BEGIN
    SELECT n, codigo, fin, ubic INTO #sp FROM (
        SELECT ROW_NUMBER() OVER (ORDER BY i.fecha_inicio, i.intervencion_id) AS n, e.codigo, i.fecha_fin AS fin, l.codigo AS ubic
        FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id JOIN dbo.Lugares l ON l.lugar_id = i.lugar_zona_id
        WHERE CHARINDEX('S3b5/P/', i.motivo) = 1 AND i.estado = 'CERRADA' AND i.fecha_fin < '2026-08-01T05:00:00') q WHERE n <= 12;
    IF (SELECT COUNT(*) FROM #sp) <> 12 THROW 50004, N'Faltan preventivos de julio para la carga de SAP.', 1;
    DECLARE @filas NVARCHAR(MAX) = (
        SELECT s.n + 1 AS [fila], CONCAT('40090', RIGHT(CONCAT('00', s.n), 2)) AS [Orden], s.ubic AS [Ubicacion], s.codigo AS [Equipo],
               CONVERT(VARCHAR(10), CAST(DATEADD(DAY, 90, s.fin) AS DATE), 103) AS [Fecha inicio],
               CONVERT(VARCHAR(10), CAST(DATEADD(DAY, CASE s.n WHEN 3 THEN 16 WHEN 7 THEN -18 WHEN 11 THEN 12 ELSE CHOOSE(s.n % 4 + 1, 0, 1, -2, 3) END, s.fin) AS DATE), 103) AS [Ultima orden],
               N'Mantenimiento preventivo trimestral' AS [Texto],
               CASE WHEN s.n = 11 THEN 'Mecanico y electrico' WHEN s.n = 12 THEN 'General' WHEN s.n IN (4, 9) THEN 'Electrico' ELSE 'Mecanico' END AS [Clase]
        FROM #sp s ORDER BY s.n FOR JSON PATH);
    EXEC dbo.sp_vx_ordenes_cargar @actor_id = @a, @filas = @filas,
         @mapeo = N'{"Orden":"numero_sap","Ubicacion":"ubicacion","Equipo":"equipo","Fecha inicio":"fecha_programada","Ultima orden":"fecha_ultima_sap","Texto":"descripcion"}',
         @columna_tipo = N'Clase', @instante = '2026-08-31T15:00:00';
    DECLARE @cid INT = (SELECT TOP (1) carga_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '4009001');
    DECLARE @o11 UNIQUEIDENTIFIER = (SELECT intervencion_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '4009011'),
            @o12 UNIQUEIDENTIFIER = (SELECT intervencion_id FROM dbo.IntervencionesMantenimiento WHERE numero_sap = '4009012');
    EXEC dbo.sp_vx_orden_clasificar @actor_id = @a, @orden_id = @o11, @especialidad = 'ELECTRICA', @instante = '2026-08-31T15:30:00';
    EXEC dbo.sp_vx_orden_clasificar @actor_id = @a, @orden_id = @o12, @especialidad = 'MECANICA', @instante = '2026-08-31T15:31:00';
    EXEC dbo.sp_vx_ordenes_confirmar @actor_id = @a, @carga_id = @cid, @instante = '2026-08-31T16:00:00';
    PRINT 'S3b5 carga SAP ' + CAST(@cid AS VARCHAR(9)) + ' confirmada (12 ordenes, 2 clasificadas a mano)';
END
ELSE PRINT 'S3b5 carga SAP ya existia: no se repite';
SQL
armar mant.src.sql mant.sql

corre(){
  echo "== $(date -u +%FT%TZ) mantenimiento (ordenes, horas-hombre, repuestos, revision, carga SAP)"
  Q -d $DB -h -1 -i mant.sql > mant.out 2>&1; rc=$?
  grep -E "^S3b5|Msg |Error|rror:" mant.out | cut -c1-260
  [ "$rc" != "0" ] && { echo "FALLO el procedimiento o el SQL (rc=$rc)"; grep -v -E '^\s*$' mant.out | tail -8 | cut -c1-300; exit 1; }
}
corre
echo "-- conteos"; Q -d $DB -h -1 -i cuenta.sql | grep -v -E '^\s*$'
if [ "${IDEMP:-0}" = "1" ]; then
  A=$(Q -d $DB -h -1 -i cuenta.sql | tr '\n' ' ')
  echo "== idempotencia: segunda corrida completa"
  corre > idemp.out 2>&1
  B=$(Q -d $DB -h -1 -i cuenta.sql | tr '\n' ' ')
  [ "$A" = "$B" ] && echo "OK idempotencia" || echo "FALLO idempotencia: antes [$A] despues [$B]"
fi
echo "== $(date -u +%FT%TZ) fin minado bloque 5 (la verificacion se corre aparte)"

# ---- Postura y ubicacion del CERO en el banco (E4): ACOSTADO desde que sale de la linea hasta que regresa (los dos ultimos siguen en el banco) ----
# Senales usadas: EventosPostura por sp_vx_postura_registrar (baliza con acelerometro: acostado + sin conexion = mantenimiento). De pie = sin evento ACOSTADO.
# Ubicacion (UbicacionesActivo / Balizas): el modelo no tiene procedimiento para registrarla, no se genera. Las lecturas de la toma de linea no existen mientras esta en el banco.
cat > postura_banco.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE estancias_banco.inc.sql
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @cod VARCHAR(30), @ret DATETIME2(0), @reg DATETIME2(0), @eq UNIQUEIDENTIFIER, @n INT = 0;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT equipo_id, codigo, ret, reg FROM #est ORDER BY ret, codigo;
OPEN cp; FETCH cp INTO @eq, @cod, @ret, @reg;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @ret IS NULL OR (@reg IS NOT NULL AND @reg <= @ret) THROW 50006, N'Estancia con hora NULL o regreso anterior a la salida.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.EventosPostura WHERE equipo_id = @eq AND inicio = @ret)
    BEGIN
        EXEC dbo.sp_vx_postura_registrar @actor_id = @a, @equipo_codigo = @cod, @postura = 'ACOSTADO', @angulo_max_gr = 90, @inicio = @ret, @fin = @reg,
             @motivo = N'Estancia en el banco de mantenimiento (generador jul-ago)';
        SET @n += 1;
    END
    FETCH cp INTO @eq, @cod, @ret, @reg;
END
CLOSE cp; DEALLOCATE cp;
PRINT '# posturas ACOSTADO registradas ahora=' + CAST(@n AS VARCHAR(5));
SQL
armar postura_banco.src.sql postura_banco.sql
sql_ok postura_banco.sql || { echo "FALLO en la postura del banco"; exit 1; }
echo "== $(date -u +%FT%TZ) fin generador 50_mantenimiento"
