# Firmas de los objetos _v2 (generado por guion, 13/12/2026, 28.ª)

Fuente: cabecera y parámetros de cada `database/procedures/R__*_v2.sql`. Para el resto, leer el .sql.

## dbo.fn_vx_conexion_en_equipo_v2 (function)
- Parámetros: @instante DATETIME2(3); @equipo_num SMALLINT
- Misma foto y columnas que dbo.fn_vx_conexion_en_v2(@instante) pero solo la fila del equipo @equipo_num (la Bandeja la llama por caso; con un equipo cuesta ~1 ms).
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Columnas: las de fn_vx_conexion_en_v2 (caja_num, sistema_id, inversor_num, posicion_en_caja, movimiento_num, equipo_num ...; sin nodo).
- Regla del motor/sonda (usuario): motor = MovimientosEquipo.motor_id del inversor donde esta el equipo -> su funcion -> sonda_id = sonda del MISMO equipo y de ESA funcion (AsignacionesEquipo vigente).
-   Solo si el movimiento no trae motor se cae a la funcion de la sonda de la ultima lectura.
- Un CERO solo sale si esta conectado: se inlina la regla de fn_vx_ubicacion_cero_en_v2 (la sonda es la senal mas reciente) = no hay movimiento de UBICACION del equipo con desde en (ultima lectura, @instante].
-   Si esa regla cambia en fn_vx_ubicacion_cero_en_v2, cambiarla aqui. Sin sonda leida o equipo inactivo: sin fila. Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_conexion_en_equipo_v2;

## dbo.fn_vx_conexion_en_v2 (function)
- Parámetros: @instante DATETIME2(3)
- Foto de la conexion en un instante: cada equipo activo (CERO, motor de tramo o tipo nuevo) en el INVERSOR donde se leyo su sonda por
- ultima vez (v2.LecturasInversor5min.equipo_num, lectura mas reciente <= @instante). Misma logica que dbo.fn_vx_conexion_en.
- CAMBIOS DE COLUMNAS (guid -> numero): toma_id/toma_num/toma_numero -> inversor_num / posicion_en_caja (la toma vieja ES el inversor v2);
-   inversor_id e inversor_num fisico viejo desaparecen; caja_id -> caja_num; linea_id/linea_codigo -> sistema_id/sistema_codigo;
-   equipo_id desaparece (equipo_num); nodo_id/nodo_num/nodo_nombre -> desaparecen: el nodo ESP32 es la caja (v2.Cajas.mac); la
-   asignacion nodo<->caja ya no existe (la caja lleva su ESP32), asi que nodo = caja_num. historial_id -> movimiento_num.
-   motor_id y funcion_motor_id: el motor del MOVIMIENTO vigente (v2.MovimientosEquipo.motor_id, V055) y su funcion (v2.Motores.funcion_motor_id);
-   sonda_id = la sonda del MISMO equipo y de ESA funcion en v2.AsignacionesEquipo (vigente en @instante). Solo si el movimiento no trae motor

## dbo.fn_vx_corrida_cajas_v2 (function)
- Parámetros: @tramo_id int
- ESCRITA, SIN APLICAR. Detalle de corrida por caja de un tramo de produccion, calculado desde los resumenes diarios:
-   una fila por caja de la linea del tramo (v2.Cajas.sistema_id = CorridasLote.sistema_id).
-   piezas, m2, perdida, obstruido_s (promedio ponderado por piezas) = de v2.ResumenDiarioCaja;
-   seg_marcha, arranques, kwh = suma de v2.ResumenDiarioEquipo de los inversores de la caja (v2.Inversores.caja_num);
-   horas = seg_marcha / 3600.
- LIMITE (decision a confirmar): el resumen es DIARIO. Se suman los dias UTC que toca el tramo (de inicio_real o inicio_clic hasta
-   fin_real, cierre_clic o ahora). Si el tramo no cubre completos el primer o el ultimo dia, parcial = 1 y las cifras de esos
-   dias incluyen produccion de otros tramos de la misma linea ese dia. Para cifras exactas en los bordes, calcularlas con el

## dbo.fn_vx_corrida_ceros_v2 (function)
- Parámetros: @tramo_id INT
- ESCRITA, SIN APLICAR. Por corrida (@tramo_id de v2.CorridasLote): una fila por CERO (equipo_num), caja y rol, EXACTA en la ventana real [inicio_real, fin_real) (fin_real NULL = ahora UTC).
-   Fuente: v2.LecturasInversor5min de los inversores de las cajas del sistema de la corrida, con equipo_num atribuido por sonda y tipo de equipo CERO.
-   Recorte de bordes: la lectura de 5 min con instante = fin de ventana cubre (instante-5 min, instante]; cada valor se multiplica por la fraccion de esa ventana que cae dentro
-   de la corrida (kwh, seg_marcha, ah, arranques). Las ventanas completas pesan 1; no hay prorrateo entre meses ni entre equipos.
-   rol_cero (BOMBA | AGITADOR ...): v2.MovimientosEquipo vigente en el instante (equipo, inversor) -> motor_id -> Motores.funcion_motor_id -> FuncionesMotor.codigo
-   (no usa MovimientosEquipo.rol, que esta NULL). NULL si el movimiento no trae motor.
- Columnas: tramo_id, equipo_num, cero_codigo, caja_num, caja_codigo, posicion, rol_cero, kwh, seg_marcha, horas, ah (corr_prom_ca/100 x seg / 3600), arranques, ventanas.
- DIFERENCIA con lo sellado (ProduccionLoteEquipo / fn_vx_energia_linea_v2, que cortan por instante >= desde y < hasta sin fraccion): solo en los bordes de la corrida y del mes (< 1 ventana).

## dbo.fn_vx_corte_lineas_v2 (function)
- ESCRITA, SIN APLICAR. Misma logica: una fila por sistema (antes linea) con su «corte»: el ultimo instante con lectura minada del sistema
- (v2.LecturasInversor5min por inversor de las cajas del sistema y v2.LecturasNodo5min por caja). Modo demo (dbo.fn_vx_modo_demo_v2() = 1): corte =
- ultima lectura, sin lecturas '0001-01-01'; si no es demo: '9999-12-31' (sin recorte).
- CAMBIOS: linea_id (guid) -> sistema_id (smallint) en la salida. Tomas -> v2.Inversores (toma_num -> inversor_num); Nodos/AsignacionNodoCaja ya no existen:
-   el ESP32 es la caja y LecturasNodo5min trae caja_num. dbo.Lineas -> v2.Sistemas.
- Requiere dbo.fn_vx_modo_demo_v2. REVERSA: DROP FUNCTION dbo.fn_vx_corte_lineas_v2;

## dbo.fn_vx_detalle_filas_mes_v2 (function)
- Parámetros: @mes DATE
- Filas de detalle de 5 min que hay en la base para un mes (las que archiva y purga el cierre). Misma logica que dbo.fn_vx_detalle_filas_mes.
- CAMBIOS: LecturasInversorExtra (columna 'extra') y Mediciones (columna 'mediciones') ELIMINADAS en v2: las columnas se quitan
-   (el tipo de salida cambia: ancha, nodo, estados, total). EstadoRegistros -> v2.BloquesEstado clase 'R' (columna inicio, antes event_time).
-   LecturasNodo5min -> v2.LecturasNodo5min. Los llamadores (cierre de mes / purga) deben dejar de leer extra y mediciones.
- Re-ejecutable (CREATE OR ALTER).

## dbo.fn_vx_energia_linea_v2 (function)
- Parámetros: @sistema_id SMALLINT; @desde DATETIME2(3); @hasta DATETIME2(3)
- Version _v2 de fn_vx_energia_linea: energia y marcha de TODO equipo con inversor de un sistema (linea) en [@desde, @hasta): una fila por equipo, por SONDA (regla V032):
- lectura (v2.LecturasInversor5min con equipo_num) -> inversor -> caja del sistema. Lecturas huerfanas (equipo_num NULL) no cuentan.
- CAMBIOS: @linea_id guid -> @sistema_id smallint; CajasInversores/Tomas -> Cajas/Inversores (toma_num -> inversor_num); sin equipo_id (se usa equipo_num); columna linea_id -> sistema_id.
- Columnas: equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, kwh, seg_marcha, arranques, ventanas. Re-ejecutable.

## dbo.fn_vx_estados_parametros_v2 (function)
- ESCRITA, SIN APLICAR. Huella (SHA-256) de todo lo que decide el calculo de estados, leida de v2:
-   parametros vigentes (v2.Parametros: PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) + cuantos cambios llevan,
-   umbrales generales (v2.Variables.ajustes: UMBRAL_MIN / UMBRAL_MAX / HABILITADO; antes ConfiguracionVariables),
-   umbrales por modelo/inversor (v2.Umbrales), intervenciones que reinician el ciclo (v2.Intervenciones, tabla del dia 3),
-   posturas ACOSTADO (v2.Eventos tipo POSTURA) y la version del algoritmo de dbo.sp_vx_estados_recalcular_v2.
- Misma logica que dbo.fn_vx_estados_parametros. Al cambiar una regla del recalculo, subir VERSION_ALGORITMO.
- Tabla del dia 3 usada (nombre destino de ESQUEMA_67_TABLAS.md): v2.Intervenciones (reinicia_ciclo, creado_en), SUPUESTO: igual que la vieja.

## dbo.fn_vx_lecturas_equipo_conexion_v2 (function)
- Parámetros: @equipo_num SMALLINT; @desde DATETIME2(0); @hasta DATETIME2(0)
- Filas de la tabla ancha v2.LecturasInversor5min de un equipo en [@desde, @hasta), cada una con la conexion vigente EN SU INSTANTE: inversor (la toma vieja), caja, sistema,
- movimiento, motor y funcion. Un CERO movido de caja a mitad del dia sale con la caja de cada ventana.
- CAMBIOS: li.* ya trae sonda_id e inversor_num; toma_numero -> posicion_en_caja; caja_id -> caja_num; linea_* -> sistema_*; historial_id -> movimiento_num; nodo_id/nodo_num desaparecen
-   (el nodo ESP32 es la caja). Sin Tomas/TomaInversorHistorial/AsignacionNodoCaja. @equipo_num ya era SMALLINT.
- Regla del motor/sonda (usuario): motor = MovimientosEquipo.motor_id del inversor del equipo en ese instante -> su funcion -> sonda_funcion_id = sonda del MISMO equipo y de ESA funcion
-   (AsignacionesEquipo vigente; columna NUEVA, distinta de li.sonda_id que es la sonda que envio la lectura). Sin motor en el movimiento: funcion de la sonda de la lectura (evidencia).
-   Diferencia con la vieja: el movimiento se busca por (equipo, inversor), antes por (toma, inversor).
- Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lecturas_equipo_conexion_v2;

## dbo.fn_vx_lecturas_equipo_v2 (function)
- Parámetros: @equipo_num SMALLINT; @desde DATETIME2(3); @hasta DATETIME2(3)
- Lecturas de un equipo en un rango como filas (variable, valor, instante), despivotando la tabla ancha v2.LecturasInversor5min con las variables de v2.Variables.
- CAMBIOS: @equipo_id guid -> @equipo_num SMALLINT; dbo.Mediciones esta ELIMINADA: solo queda la tabla ancha; variable_id -> variable_num SMALLINT;
-   inversor_id guid -> inversor_num SMALLINT (antes NULL en las filas de Mediciones; ahora siempre trae valor). Columnas: variable_num, valor, event_time, inversor_num.
- La usan sp_vx_estados_recalcular y sp_vx_resumen_estados. Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lecturas_equipo_v2;

## dbo.fn_vx_linea_id_v2 (function)
- Parámetros: @planta_num TINYINT; @codigo VARCHAR(30)
- ESCRITA, SIN APLICAR. Resuelve un sistema (antes linea) por (planta, codigo). NULL si no existe.
- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT; devuelve sistema_id SMALLINT (antes guid). La planta del sistema sale de Sistemas -> Secciones.
- Si el codigo se repitiera en dos secciones de la planta, devuelve el de menor sistema_id. REVERSA: DROP FUNCTION dbo.fn_vx_linea_id_v2;

## dbo.fn_vx_lote_condicion_v2 (function)
- Parámetros: @mes DATE
- ESCRITA, SIN APLICAR. Misma logica y mismas columnas de salida (lote_id, estado, condicion, mes_origen, estado_codigo, estado_mostrado).
- CAMBIOS: dbo.ProduccionLotes -> v2.ProduccionLotes; dbo.ProduccionTramos -> v2.CorridasLote. Sin cambio de firma (@mes DATE).
- Condicion EN_TRANSICION: lote EN_PROCESO o DETENIDO cuyo PRIMER inicio real es anterior al inicio del mes (hora de Colombia, UTC-5).

## dbo.fn_vx_lote_equipo_5min_v2 (function)
- Parámetros: @lote_id INT; @ahora DATETIME2(3)
- Consumo EN VIVO por equipo de un lote: una fila por ventana de 5 min y equipo desde v2.LecturasInversor5min (energia_wh), mientras el lote esta en produccion
- (corridas con inicio_real hasta fin_real; abierta, hasta @ahora). El equipo sale de la SONDA (equipo_num de la lectura); caja/inversor de donde se leyo; solo cuentan
- lecturas en cajas del sistema del lote. kwh = energia_wh / 1000 (NULL = 0). trabajando = seg_marcha > 0. instante = fin de ventana (UTC).
- CAMBIOS: ProduccionLotes.linea_id -> sistema_id; ProduccionTramos -> CorridasLote; CajasInversores/Tomas -> Cajas/Inversores; equipo_id desaparece (equipo_num);
-   caja_id -> caja_num; toma_numero -> inversor_num y posicion_en_caja; tipo_equipo = TiposEquipo.grupo (CERO, MOTOR_TRAMO_CORREA). Firma sin cambio (@lote_id INT).
- Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lote_equipo_5min_v2;

## dbo.fn_vx_lote_equipo_mes_v2 (function)
- Parámetros: @lote_id INT; @mes_desde DATE; @mes_hasta DATE; @ahora DATETIME2(3)
- Version _v2 de fn_vx_lote_equipo_mes: energia y marcha de un lote POR EQUIPO y por mes calendario (corte exacto, mes de 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente).
- Cada corrida del lote (v2.CorridasLote.inicio_real a fin_real; abierta, hasta @ahora) se corta por mes y cada trozo se lee con fn_vx_energia_linea_v2 en el sistema del lote.
- CAMBIOS: ProduccionTramos -> CorridasLote; ProduccionLotes.linea_id -> sistema_id; sin equipo_id; columna linea_id -> sistema_id. @mes_desde/@mes_hasta (dia 1; NULL = sin limite).
- Columnas: mes, equipo_num, equipo_codigo, tipo_equipo, es_cero, sistema_id, kwh, seg_marcha, arranques, ventanas. La usa el sello de sp_vx_cierre_mes_archivar_v2. Re-ejecutable.

## dbo.fn_vx_lote_equipo_total_v2 (function)
- Parámetros: @lote_id INT; @ahora DATETIME2(3)
- kWh y costo POR EQUIPO y mes de un lote: meses sellados -> v2.ProduccionLoteEquipo (origen CIERRE_LOTE / CIERRE_MES / CORTE_MES); sin sello -> calculo en vivo
- (dbo.fn_vx_lote_equipo_mes_v2, origen EN_VIVO) hasta @ahora. cop_kwh = tarifa UNICA vigente de la planta del sistema en el mes (sin tarifa = NULL; no se estima); costo = kwh x cop_kwh.
- CAMBIOS: equipo_id desaparece (equipo_num); linea_id -> sistema_id; Lineas -> Sistemas -> Secciones (planta_num); TarifasEnergia -> v2.CostosUnitarios (franja_catalogo_id -> v2.Catalogos
-   catalogo FRANJA_TARIFA, codigo UNICA); tipo_equipo = TiposEquipo.grupo. Firma sin cambio. Requiere R__fn_vx_lote_equipo_mes_v2.sql. Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lote_equipo_total_v2;

## dbo.fn_vx_minado_filas_v2 (function)
- ESCRITA, SIN APLICAR. Version v2 de dbo.fn_vx_minado_filas (la vieja no se toca).
- Las filas que inyecta el minado en las tablas operativas v2, con su Clave (PK en texto; compuesta separada por '|', en el orden de la PK v2) y la
- fecha propia del dato (UTC). La usan sp_vx_minado_indexar_v2 y sp_vx_minado_revisar_v2. Sin filtro de mes: lo pone quien la llama.
- Tabla y Clave son varchar (igual que v2.MinadoFila): se comparan sin conversion implicita.
- NO incluye el lote de captura (v2.Paquetes): su fecha sale de las lecturas comprimidas y la calcula el indexado.
- TRADUCCION DE NOMBRES (viejo -> nuevo): InterrupcionesEnergiaRed y EventosTension -> EventosRed (tipo ENERGIA / TENSION; evento_red_id);
-   EventosInversor -> Eventos (solo FALLA, ALARMA, SOBRECARGA, REARME; ARRANQUE, CAMBIO_FRECUENCIA y POSTURA son derivados y siguen fuera);
-   CambiosEstado + AvisosLecturasSinIdentificar -> CambiosEstado (cambio_num; los avisos son tipo LECT_SIN_IDENT con fecha = desde;

## dbo.fn_vx_motor_vigente_v2 (function)
- Parámetros: @equipo_num SMALLINT; @funcion_motor_id SMALLINT; @instante DATETIME2(3)
- Motor montado en un equipo para una funcion en un instante: v2.AsignacionesEquipo (objeto motor) es el unico enlace con vigencia. Una fila (motor_id, motor_codigo, fecha_inicio, fecha_fin) o ninguna.
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. EquipoMotorHistorial -> AsignacionesEquipo (desde/hasta); motor_id SMALLINT (antes guid).
- Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_motor_vigente_v2;

## dbo.fn_vx_parametro_v2 (function)
- Parámetros: @clave VARCHAR(80); @ambito VARCHAR(16); @ambito_id VARCHAR(40); @instante DATETIME2(3)
- Valor de un parametro vigente en @instante (NULL = ahora UTC). Misma precedencia que dbo.fn_vx_parametro y sp_vx_parametro_leer_v2:
- el ambito pedido (@ambito + @ambito_id, si no es GLOBAL) y, si no hay fila, el GLOBAL. NULL = la clave no existe.
- Auxiliar de los procedimientos _v2 de Energia y Retencion (reemplaza dbo.fn_vx_parametro). Re-ejecutable.

## dbo.fn_vx_planta_id_v2 (function)
- Parámetros: @codigo VARCHAR(20)
- ESCRITA, SIN APLICAR. Resuelve la planta por su codigo. Si @codigo es NULL y hay UNA sola planta activa, devuelve esa. NULL si el codigo no existe o hay varias y no se indico.
- CAMBIO DE FIRMA: devuelve planta_num TINYINT (antes planta_id guid); la entrada no cambia. REVERSA: DROP FUNCTION dbo.fn_vx_planta_id_v2;

## dbo.fn_vx_produccion_duracion_h_v2 (function)
- Parámetros: @sistema_id SMALLINT; @formato_id INT; @m2_esperados DECIMAL(14, 2); @inicio DATETIME2(0); @fin DATETIME2(0); @rendimiento_pct DECIMAL(5, 2)
- ESCRITA, SIN APLICAR. Misma logica: con capacidad vigente, horas = m2_esperados / (piezas_min x 60 x area_m2) (/ rendimiento_pct/100 si > 0);
- sin capacidad, la ventana programada (fin - inicio) en horas; NULL si no hay forma de estimar.
- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Resto igual.
- Tablas: dbo.CapacidadLineaFormato -> v2.CapacidadFormato (sistema_id); dbo.ProduccionFormatos -> v2.ProduccionFormatos.

## dbo.fn_vx_produccion_tramo_cajas_v2 (function)
- Parámetros: @tramo_id INT
- ESCRITA, SIN APLICAR. Tabla de CEROS de una corrida (antes tramo), una fila por caja y CERO:
-   corrida ABIERTA -> calculo en vivo (fn_vx_produccion_tramo_ceros_v2); m2 = piezas x area_m2 de la corrida; obstruido_s = obs_suma_ms / piezas / 1000; perdida NULL (como V036).
-   corrida SELLADA -> ya no existe la foto ProduccionTramoCajas (sin tabla en v2, 0 filas): se devuelve v2.fn_vx_corrida_cajas_v2 (desglose por CAJA desde los resumenes
-     diarios; equipo_num, cero_codigo, ah y rol_cero salen NULL porque ese desglose no es por CERO) y un campo nuevo `parcial` (1 = los dias de borde incluyen otras corridas).
- CAMBIOS DE SALIDA: caja_id -> caja_num; equipo_id (guid) -> equipo_num; + parcial al final. Entrada igual (@tramo_id INT = CorridasLote.tramo_id).
- Requiere fn_vx_produccion_tramo_ceros_v2 y fn_vx_corrida_cajas_v2. REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_cajas_v2;

## dbo.fn_vx_produccion_tramo_ceros_v2 (function)
- Parámetros: @tramo_id INT
- ESCRITA, SIN APLICAR. Calculo en vivo de una corrida (antes tramo), una fila por caja y CERO + una fila «de nodo» por caja con sensor. Misma logica.
- CAMBIOS DE FIRMA / SALIDA (guid -> numero): caja_id -> caja_num SMALLINT; equipo_id UNIQUEIDENTIFIER -> equipo_num SMALLINT (la salida
-   ya no trae equipo_id). Entrada igual (@tramo_id INT). Resto de columnas igual: caja_codigo, posicion, cero_codigo, piezas, obs_suma_ms, horas, ah, kwh, seg_marcha, arranques, rol_cero.
- Tablas: ProduccionTramos -> v2.CorridasLote; ProduccionLotes -> v2.ProduccionLotes (sistema_id); CajasInversores -> v2.Cajas (sistema_id; es_sensor_piezas -> sensor_piezas);
-   Tomas -> v2.Inversores (toma_num -> inversor_num; caja_id -> caja_num); LecturasInversor5min igual (toma_num -> inversor_num);
-   LecturasPiezasNodo -> v2.LecturasNodo5min (piezas, obs_suma_ms por caja_num e instante); Equipos/TiposEquipo/SesionesMarcha -> v2.*.
- Requiere V051 y V075-V079 (lecturas). REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_ceros_v2;

## dbo.fn_vx_produccion_tramo_resumen_v2 (function)
- Parámetros: @tramo_id INT
- ESCRITA, SIN APLICAR. Totales de una corrida (antes tramo), una fila: sellada -> los totales grabados en v2.CorridasLote;
- abierta -> calculo en vivo con dbo.fn_vx_produccion_tramo_ceros_v2 (piezas del nodo con sensor, m2 = piezas x area, obstruido por pieza,
- perdida NULL, horas/ah/kwh de los CEROS). Sin cambio de firma (@tramo_id INT) ni de columnas de salida.
- Requiere R__fn_vx_produccion_tramo_ceros_v2.sql. REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_resumen_v2;

## dbo.fn_vx_resumen_caja_calc_v2 (function)
- Parámetros: @desde date; @hasta date
- ESCRITA, SIN APLICAR. Calculo del resumen diario por caja para los dias UTC [@desde, @hasta].
- Devuelve las columnas de v2.ResumenDiarioCaja (menos calculado_en). Lee v2.LecturasNodo5min (caja_num; piezas y obs_suma_ms por 5 min, V055),
- v2.CorridasLote (area_m2 y ventana del tramo activo por sistema; CorridasLote.sistema_id = v2.Cajas.sistema_id) y v2.Cajas (sistema_id, posicion, sensor_piezas).
- m2 = SUM(piezas x area_m2 del tramo activo de la linea en ese instante); sin tramo activo el m2 de ese instante es 0.
- perdida = piezas de la primera caja con sensor de la linea (menor posicion) - piezas de esta; NULL en la primera.
- obstruido_s = SUM(obs_suma_ms) / SUM(piezas) / 1000.

## dbo.fn_vx_resumen_equipo_calc_v2 (function)
- Parámetros: @desde date; @hasta date
- ESCRITA, SIN APLICAR. Requiere V075 no (solo lee); lee v2.LecturasInversor5min, v2.Eventos (FALLA/ALARMA), v2.BloquesEstado (clase 'T')
- y v2.Intervenciones (todo por equipo_num; sin MapaLlaves).
- Calculo del resumen diario por equipo para los dias UTC [@desde, @hasta] (@desde <= @hasta; maximo ~4000 dias).
- Devuelve las mismas columnas que v2.ResumenDiarioEquipo (menos calculado_en). Lo usan sp_vx_resumen_diario_recalcular_v2
- y sp_vx_resumen_diario_control_v2 (misma formula en los dos: el control detecta cambios del detalle, no de la formula).
- Reglas: fila si el equipo tiene lecturas ese dia o algun bloque de EstadoTramos que lo toque. Minutos de estado = segundos de
-   solape con el dia / 60 redondeados; hoy el dia mide hasta ahora. min_sin_datos = minutos del dia - (encendido+apagado+evento) (A 12/12); muestras = instantes con lectura.

## dbo.fn_vx_ubicacion_cero_en_v2 (function)
- Parámetros: @instante DATETIME2(3)
- MISMA LOGICA que la vieja (ver R__fn_vx_ubicacion_cero_en.sql): UBICACION VIGENTE del CERO en @instante, por EVENTOS: gana la senal MAS RECIENTE entre
-   (a) SONDA: la ultima lectura (v2.LecturasInversor5min, instante <= @instante, con equipo_num) -> la caja del inversor donde se leyo;
-   (b) BALIZA: el ultimo movimiento a una ubicacion con fuente BALIZA (v2.MovimientosEquipo.desde = instante de la senal);
-   (c) MANUAL: el ultimo movimiento a una ubicacion con fuente distinta de BALIZA (hecho a mano).
- Empates: la sonda gana a las demas; el manual gana a la baliza. Sonda mas reciente = CONECTADO en esa caja; baliza = BALIZA; manual = MANUAL; ninguna = SIN_UBICACION.
- Como la vieja, solo cuenta el instante «desde» (no «hasta»): lo que cuenta es la ultima senal, no la vigencia del tramo. Sin constantes de tiempo.
- CAMBIO DE FIRMA / MAPEO (viejo -> v2)
-   Entrada: igual (@instante DATETIME2(3)). Se llama dbo.fn_vx_ubicacion_cero_en_v2 (convencion de los procedimientos v2).

## dbo.fn_vx_umbral_v2 (function)
- Parámetros: @inversor_num SMALLINT; @variable_num SMALLINT; @instante DATETIME2(3)
- Umbral vigente de una variable para un inversor: INVERSOR > MODELO > GENERAL.
- CAMBIOS DE FIRMA: @inversor_id GUID -> @inversor_num SMALLINT; @variable_id GUID -> @variable_num SMALLINT.
- GENERAL ya no sale de ConfiguracionVariables: sale de v2.Variables.ajustes (JSON UMBRAL_MIN / UMBRAL_MAX / HABILITADO).
- Umbrales.ambito 'INVERSOR' | 'MODELO' (v2.Umbrales). REVERSA: DROP FUNCTION dbo.fn_vx_umbral_v2;

## dbo.sp_vx_actor_verificar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @roles VARCHAR(400); @accion VARCHAR(80); @entidad VARCHAR(50); @entidad_id NVARCHAR(400) = NULL; @ip_origen VARCHAR(45) = NULL; @username NVARCHAR(200) OUTPUT; @contexto VARCHAR(20) OUTPUT
- ESCRITA, SIN APLICAR. Dos auxiliares (los procedimientos viejos sp_vx_actor_*_verificar y sp_vx_planta_auditar leen dbo.Usuarios / dbo.Auditoria):
-   dbo.sp_vx_actor_verificar_v2  @roles = codigos de v2.Roles separados por coma. Usuario activo (v2.Usuarios) con alguno de esos roles activos; si no,
-                                 escribe DENEGADO en v2.Auditoria y lanza 50403. Devuelve username y contexto por OUTPUT.
-   dbo.sp_vx_auditar_v2          escribe una fila EXITO en v2.Auditoria (valor_anterior / valor_nuevo / detalle / motivo).
- Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_actor_verificar_v2; DROP PROCEDURE dbo.sp_vx_auditar_v2;

## dbo.sp_vx_arbol_obtener_v2 (procedure)
- Parámetros: @linea TINYINT = NULL; @solo_activas BIT = 0; @planta_codigo VARCHAR(20) = NULL; @usuario_id UNIQUEIDENTIFIER = NULL
- ESCRITA, SIN APLICAR. Arbol de planta: sistema -> caja -> inversor (toma) -> CERO. Solo lectura. UN resultado plano (una fila por inversor activo; caja sin inversores con toma NULL),
- mismas columnas y orden que el viejo: linea, posicion, caja, estado, nodo_mac, nodo_nombre, toma, inversor_serie, inversor_modelo, cero, linea_codigo, planta_codigo, tramo, motor, motor_funcion, inversor_marca.
- CAMBIOS: @linea TINYINT = Sistemas.numero (igual). Nodos/AsignacionNodoCaja/Tomas/TomaInversorHistorial ya no existen: el ESP32 es la caja (nodo_mac = Cajas.mac; nodo_nombre = NULL, ya no hay nombre de nodo);
-   toma = Inversores.posicion_en_caja; el CERO y el motor vigentes salen de v2.MovimientosEquipo (hasta IS NULL). estado: APAGADA o ACTIVA_CON_NODO (toda caja trae mac; ACTIVA_SIN_NODO ya no ocurre).
-   NUEVO @usuario_id (ultimo, opcional): con valor, solo las secciones que puede ver (dbo.sp_vx_permiso_seccion_verificar_v2: sin area no ve nada; ADMINISTRADOR ve todo). NULL = sin filtro (como antes).
-   El filtro usa INSERT ... EXEC: no llamar este procedimiento desde otro INSERT ... EXEC.

## dbo.sp_vx_archivo_mensual_listar_v2 (procedure)
- Parámetros: @mes DATE = NULL; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_archivo_mensual_listar. Solo lectura. @mes NULL = todos; @planta_num NULL = todas.
- Conjunto 1 (un archivo por fila): archivo_id, planta_num (antes planta_id), mes, linea (Sistemas.numero), linea_codigo, tipo, nombre_archivo, huella_hex, tamano_bytes, filas, tablas_incluidas,
-   version_formato, generado_en, generado_por, copias_requeridas, copias_registradas, copias_verificadas, destinos_faltantes.
- Conjunto 2 (copias): archivo_id, destino, copiado_en, verificado_en, huella_ok, referencia, nota. Las 4 copias son columnas de la misma fila (USB, CORREO_1, CORREO_2, DRIVE).
- Solo filas de archivo (tipo GRAFICA / DATOS_5MIN); la fila COMPILACION no es un archivo. Re-ejecutable.

## dbo.sp_vx_archivo_mensual_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mes DATE; @tipo VARCHAR(12); @nombre_archivo NVARCHAR(200); @huella_sha256 BINARY(32); @tamano_bytes BIGINT; @filas BIGINT; @tablas_incluidas VARCHAR(200); @version_formato VARCHAR(20); @linea INT = NULL; @planta_num TINYINT = NULL; @ip_origen VARCHAR(45) = NULL
- Version _v2 de sp_vx_archivo_mensual_registrar: registra el archivo comprimido de un mes (DATOS_5MIN por linea/planta y mes, o GRAFICA). Solo ADMINISTRADOR (50403).
- CAMBIOS DE FIRMA: @planta_id (guid) -> @planta_num (tinyint, NULL = la de la linea o la unica planta). @linea sigue siendo el NUMERO de linea (Sistemas.numero; NULL = archivo de planta).
-   El mes debe tener su fila COMPILACION en v2.ArchivosDetalle (antes CompilacionesMensuales): COMPILADO; 50404 si no existe; 50409 si ARCHIVADO o PURGADO (en modo demo el ARCHIVADO se puede volver a registrar).
- HUELLAS: la huella de un archivo ya registrado solo cambia por re-exportacion mientras el mes sigue COMPILADO (igual que antes); registrar de nuevo REEMPLAZA la fila y las
-   copias pierden su verificacion (copia_*_huella_ok y copia_*_verificado_en NULL, con nota). Nada se borra (trigger TR_v2_ArchivosDetalle_no_borrar).
- Devuelve 1 fila: archivo_id, planta_num, mes, linea, tipo, reemplazado. Audita ARCHIVO_MENSUAL_REGISTRAR (entidad 'ArchivosDetalle'). Re-ejecutable.

## dbo.sp_vx_area_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @planta_codigo VARCHAR(20) = NULL; @nombre NVARCHAR(100) = NULL; @activo BIT = NULL; @orden TINYINT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una SECCION (antes area: PASTA, ESMALTE, LINEAS, ...) de la planta. Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @codigo); @planta_codigo NULL = la unica planta activa (50404).
- Al crear, @nombre obligatorio; NULL conserva el valor. @motivo obligatorio (50400). Sin cambios: cambio = 0 y no audita. Audita AREA_GUARDAR (entidad Secciones) en v2.Auditoria.
- CAMBIOS DE FIRMA: v2.Secciones NO tiene descripcion ni tiene_totalizador -> se quitan @descripcion y @tiene_totalizador (y la columna tiene_totalizador de la salida). Nuevo @orden TINYINT (opcional;
-   al crear = siguiente de la planta). Salida: planta_codigo, area_codigo, nombre, activo, orden, creado, cambio, seccion_id (tinyint, nuevo al final). Las llaves guid desaparecen (planta_num/seccion_id).
- Requiere R__fn_vx_planta_id_v2.sql y R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_area_guardar_v2;

## dbo.sp_vx_auditoria_listar_v2 (procedure)
- Parámetros: @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL; @area CHAR(3) = NULL; @desplazar INT = 0; @tam INT = 25; @usuario NVARCHAR(50) = NULL; @categoria VARCHAR(30) = NULL; @cero VARCHAR(30) = NULL; @resultado VARCHAR(20) = NULL; @incluir_ingresos BIT = 1
- Lista del "Registro de cambios": v2.Auditoria + v2.CambiosEstado clasificados por el SISTEMA. Solo lectura. Misma firma, mismos 3 conjuntos y columnas
- (id sigue siendo texto: auditoria_num / cambio_num). Fechas UTC: @desde inclusivo, @hasta exclusivo.
- CAMBIOS: #reg -> variable de tabla @reg (sin tempdb: evita choque de collation); Auditoria.auditoria_id -> auditoria_num; EquiposCero/Tomas/CajasInversores ->
-   v2.Equipos (codigo) y v2.Cajas (CambiosEstado.caja_num directo); entidad 'Cajas' (y la vieja 'CajasInversores' en filas historicas) da la columna caja.
- Filtro por seccion: el backend lo aplica con sp_vx_permiso_seccion_verificar_v2 (la auditoria se filtra por @area SEG/PLA/AJU/PRO/MAN, que no es la seccion de planta).

## dbo.sp_vx_baliza_asignar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mac VARCHAR(17); @equipo_codigo VARCHAR(30) = NULL; @desde DATETIME2(3) = NULL; @confirmar_reemplazo BIT = 0; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Pega una baliza movil a un CERO (o la retira). Solo administrador (50403). Cierra la asignacion anterior de la baliza y la del CERO (misma hora, sin traslape) y abre la nueva.
- Misma logica y errores: 50400 / 50404 / 50409 REEMPLAZO_REQUIERE_CONFIRMACION. Devuelve: mac, cero, desde, cambio (0/1), cero_anterior, baliza_reemplazada. Audita BALIZA_ASIGNAR.
- CAMBIOS: dbo.AsignacionBalizaEquipo -> v2.AsignacionesEquipo (objeto baliza; quien = actor, motivo = motivo); baliza_id INT -> SMALLINT; equipo_id guid -> equipo_num SMALLINT;
-   actor: sp_vx_actor_verificar_v2 (rol ADMINISTRADOR) y auditoria sp_vx_auditar_v2. NUEVO: v2 exige hasta > desde; si @desde (o ahora) no es posterior al inicio de la asignacion que se cierra: 50400.
- Firma de entrada SIN cambio. Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_baliza_asignar_v2;

## dbo.sp_vx_baliza_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mac VARCHAR(17); @modelo NVARCHAR(120) = NULL; @pila_tipo VARCHAR(10) = NULL; @pila_fecha DATE = NULL; @estado VARCHAR(6) = NULL; @pila_pct TINYINT = NULL; @ultima_senal DATETIME2(0) = NULL; @es_referencia BIT = NULL; @ubicacion_id SMALLINT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Alta o edicion de una baliza BLE con acelerometro (movil pegada a un CERO, o fija de referencia en una ubicacion). Solo administrador (50403). Misma logica y errores (50400/50404/50409).
- CAMBIOS DE FIRMA: @lugar_id INT -> @ubicacion_id SMALLINT (v2.Ubicaciones, antes Lugares); @pila_instalada_en -> @pila_fecha (columna pila_fecha); @ultima_lectura_en -> @ultima_senal (columna ultima_senal);
-   @modelo NVARCHAR(60) -> NVARCHAR(120). Devuelve baliza_id (SMALLINT), mac, modelo, estado, pila_pct, ultima_senal (era ultima_lectura_en), es_referencia, ubicacion_id (era lugar_id), creado, cambio.
-   baliza_id SMALLINT; la asignacion vigente sale de v2.AsignacionesEquipo (objeto baliza): la baja la cierra. Alta con estado ACTIVA explicito (v2.Balizas no tiene valor por defecto).
- Actor: sp_vx_actor_verificar_v2 (ADMINISTRADOR); auditoria sp_vx_auditar_v2 (BALIZA_GUARDAR). Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_baliza_guardar_v2;

## dbo.sp_vx_caja_activar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @caja_codigo VARCHAR(8); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @desde DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Enciende una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400); caja inexistente 50404; codigo repetido en varios sistemas 50409 (nuevo; el codigo es unico solo por sistema).
- Si ya esta activa no hace nada (cambio = 0). @desde = inicio real (NULL = ahora UTC; no futuro, 50400). Audita CAJA_ACTIVAR (entidad Cajas) con antes/despues.
- CAMBIOS: v2.Cajas NO tiene activada_en ni actualizada_en: el instante de activacion (@desde) viaja en valor_nuevo de v2.Auditoria; la salida activada_en = ese instante si hubo cambio; si no, la ultima activacion
-   auditada o, a falta de ella, instalada_en. Firma sin cambios (la caja se busca por codigo, no por guid). Salida: caja, activa, cambio, activada_en (+ caja_num al final).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_activar_v2;

## dbo.sp_vx_caja_desactivar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @caja_codigo VARCHAR(8); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Apaga una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400); caja inexistente 50404; codigo repetido 50409. Ya apagada: cambio = 0. El historial no se borra. Audita CAJA_DESACTIVAR (entidad Cajas).
- CAMBIO DE LOGICA (dudas de diseno): se QUITA el bloqueo 50409 CAJA_CON_NODO. En v2 el ESP32 es parte de la caja (Cajas.mac NOT NULL): toda caja tiene «nodo», asi que el bloqueo impediria apagar cualquiera.
-   No existe «retirar el nodo»; para cambiar de ESP32 se reasigna (sp_vx_nodo_asignar_caja_v2). Firma sin cambios. Salida: caja, activa, cambio (+ caja_num).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_desactivar_v2;

## dbo.sp_vx_caja_detalle_obtener_v2 (procedure)
- Parámetros: @caja_codigo VARCHAR(8); @usuario_id UNIQUEIDENTIFIER = NULL
- ESCRITA, SIN APLICAR. Detalle de una caja. Solo lectura. Caja inexistente 50404; codigo repetido en varios sistemas 50409. CUATRO resultados, mismas columnas y orden que el viejo:
-   1) caja: linea, posicion, caja, estado, activa, ubicacion, observaciones, creada_en, activada_en, actualizada_en, linea_codigo, planta_codigo, tramo, guardamotor_riel (+ al final caja_num, sistema_id, instalada_en)
-   2) nodo vigente (1 fila: el ESP32 de la caja): mac, nombre, fecha_instalacion, intervalo_envio_min, firmware_version, dispositivo, desde, tipo, ultimo_contacto
-   3) tomas activas (un inversor por toma): toma, conectada, inversor_serie, inversor_modelo, perfil, cero, sonda_rom, sonda_alias, inversor_desde, motor, motor_funcion, inversor_marca, rol
-   4) historial de ESP32 de la caja, del mas reciente al mas antiguo: mac, nombre, desde, hasta (NULL = vigente), motivo, usuario
- CAMBIOS: v2.Cajas NO guarda ubicacion (fundida en observaciones), creada_en, activada_en ni actualizada_en: salen NULL (columnas conservadas por compatibilidad). nodo.nombre NULL (el nodo ya no tiene nombre); dispositivo = 'NODO-' + MAC;
-   desde / fecha_instalacion = instalada_en; ultimo_contacto = ultima fila de v2.LecturasNodo5min (recibido_en). Resultado 3: Tomas/TomaPresencia/TomaInversorHistorial -> v2.Inversores (conectada = conectado) y MovimientosEquipo vigente;
-   sonda de v2.AsignacionesEquipo (objeto sonda) -> v2.Sondas (rom = huella_64 en hex de 16); rol de AsignacionesEquipo (objeto rol) vigente; perfil = modelo en mayusculas con _ (v2 no tiene PerfilesRegistros).

## dbo.sp_vx_caja_editar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @caja_codigo VARCHAR(8); @observaciones NVARCHAR(500) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Edita las observaciones de una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Caja inexistente 50404; codigo repetido 50409. El valor REEMPLAZA al actual (NULL o vacio lo borra).
- Sin cambio: cambio = 0 y no audita. Audita CAJA_EDITAR (entidad Cajas).
- CAMBIO DE FIRMA (duda de diseno): v2.Cajas NO tiene columna ubicacion (la migracion V050 la fundio en observaciones como «Ubicacion: ...») -> se QUITA @ubicacion y la columna ubicacion de la salida.
-   Salida: caja, observaciones, cambio (+ caja_num). Observaciones: NVARCHAR(500).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_editar_v2;

## dbo.sp_vx_caja_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @sistema_codigo VARCHAR(30); @posicion TINYINT; @planta_codigo VARCHAR(20) = NULL; @observaciones NVARCHAR(500) = NULL; @guardamotor_riel NVARCHAR(40) = NULL; @tramo_codigo VARCHAR(20) = NULL; @activa BIT = NULL; @mac CHAR(12) = NULL; @firmware VARCHAR(40) = NULL; @intervalo_envio_min SMALLINT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una caja. Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @sistema_codigo, @posicion). El codigo de la caja (L<n>-C<pp>) lo calcula este procedimiento (v2.Cajas.codigo es columna normal).
-   @tramo_codigo liga la caja a un tramo del mismo sistema ('' la desliga); @activa 1 enciende, 0 apaga. NULL conserva el valor actual. @motivo obligatorio (50400). Sin cambios: cambio = 0 y no audita. Audita CAJA_GUARDAR (entidad Cajas).
- CAMBIOS DE FIRMA: @linea_codigo -> @sistema_codigo; se QUITAN @tomas (en v2 una toma ES un inversor: se crea con sp_vx_inversor_registrar_v2, ya no hay tomas vacias) y @ubicacion (fundida en observaciones, V050);
-   @guardamotor_riel pasa a Cajas.riel (NVARCHAR(40), igual nombre de parametro). NUEVOS (todos opcionales, al final): @mac CHAR(12), @firmware VARCHAR(40), @intervalo_envio_min SMALLINT. Una caja NUEVA exige @mac (50400; 50409 si ya la usa otra caja):
-   v2.Cajas.mac es NOT NULL porque el ESP32 es parte de la caja. En una caja existente @mac solo puede repetir la actual: para cambiar de ESP32 usar sp_vx_nodo_asignar_caja_v2 (audita CAJA_NODO_ASIGNAR). Intervalo por omision: parametro INTERVALO_ENVIO_MIN
-   (v2.Parametros, GLOBAL) y, si no existe, 5 minutos. Se quita el bloqueo CAJA_CON_NODO al apagar (toda caja trae ESP32). instalada_en = ahora al crear. activada_en / actualizada_en ya no existen.
-   Salida: caja, linea (= Sistemas.numero), posicion, activa, tomas_activas (= inversores activos de la caja), tramo, creado, cambio (+ caja_num).
- Requiere R__fn_vx_planta_id_v2.sql, R__fn_vx_linea_id_v2.sql, R__fn_vx_parametro_v2.sql y R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_guardar_v2;

## dbo.sp_vx_calendario_lineas_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @sistema_id SMALLINT; @desde DATETIME2(0); @hasta DATETIME2(0) = NULL; @estado VARCHAR(16); @motivo NVARCHAR(300) = NULL; @origen VARCHAR(10) = 'MANUAL'; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Guarda un periodo de v2.CalendarioSistemas (antes CalendarioLineas; tambien lo llama el minado). MISMA logica y errores (50400/50403/50404/50409), mismo particionado y recortes de periodos,
- mismo aviso (LINEAS_APAGADAS_PROGRAMA via dbo.fn_vx_parametro_v2) y rotacion. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita CALENDARIO_LINEA_GUARDAR (entidad CalendarioSistemas) en v2.Auditoria.
- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Salida: linea_id -> sistema_id, linea_codigo -> sistema_codigo (resto igual: cal_id, desde, hasta, estado, cambio, apagadas_simultaneas, aviso, rotacion).
-   cal_id sigue INT. Los mensajes dicen «sistema» donde decian «linea». El valor LINEAS_APAGADAS_PROGRAMA cuenta sistemas apagados por programa (igual que antes contaba lineas).
- Requiere R__sp_vx_actor_auditar_v2.sql y R__fn_vx_parametro_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_calendario_lineas_guardar_v2;

## dbo.sp_vx_cambio_estado_clasificar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @cambio_num INT; @motivo VARCHAR(15) = NULL; @nota NVARCHAR(500) = NULL; @ip_origen VARCHAR(45) = NULL; @causa_id SMALLINT = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_cambio_estado_clasificar: el administrador elige el motivo de un aviso de la Bandeja.
- CAMBIO DE FIRMA: @cambio_id UNIQUEIDENTIFIER -> @cambio_num INT (v2.CambiosEstado.cambio_num). El resultado devuelve cambio_num.
- Misma logica: solo administrador (50403, DENEGADO en v2.Auditoria); aviso inexistente 50404; motivo fuera de lista o aviso cerrado 50400;
- reclasificable mientras siga abierto. Motivos: RETIRADO, SONDA_DANADA, MANTENIMIENTO, APAGADO, OTRO. @causa_id enlaza con v2.CausasParo (activa);
- si el aviso tiene paro enlazado, el paro PROPUESTO pasa a CONFIRMADO con esa causa. Aplica a todo tipo de aviso (tambien LECT_SIN_IDENT y CONTROL_RESUMEN).
- Cambios de esquema: el CERO sale de v2.Equipos por equipo_num (LECT_SIN_IDENT puede no tener equipo: se rotula con el inversor);
-   CatalogosValores -> v2.Catalogos (advertencia_valor_id = catalogo_id); admin por v2.Usuarios/UsuarioRoles/Roles; auditoria directa en v2.Auditoria.
- DUDA DE DISENO: v2.Equipos ya no tiene revisar_cambio_id (el vinculo "esta marca la puso este aviso"). Se apaga revisar_antes_uso solo si NO queda

## dbo.sp_vx_cambios_estado_detectar_v2 (procedure)
- Parámetros: @completo BIT = 0; @hasta DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_cambios_estado_detectar. Misma logica: revisa cada CERO por su SONDA (ultima lectura atribuida,
- v2.LecturasInversor5min.equipo_num). Lo llama el backend cada 5 min y al abrir la Bandeja. Re-ejecutable: no duplica avisos.
- FIRMA: igual (@completo, @hasta). Resultado: referencia, clave_min, nuevos, cerrados, reemplazos, cortes_nuevos, marca_previa, ventana_desde.
- MEDICIONES ELIMINADA: todas las senales salen de v2.LecturasInversor5min (inversor = ultima ventana del equipo; sonda = ultima ventana con temp_motor_prom_dc).
- "Ahora" = la lectura mas reciente de la planta. Clave CAMBIO_ESTADO_SIN_DATOS_MIN (30):
-   inversor si, sonda si -> nada | inversor no, sonda si -> CERO parado, nada (sin aviso) | inversor si, sonda no -> aviso SONDA, ALTA
-   todo calla -> aviso SIN_DATOS, ALTA. Cierre: si el CERO vuelve a enviar, el aviso abierto se cierra (SISTEMA).
-   Reemplazo: si otro CERO empieza a leer en el MISMO INVERSOR donde el anterior dio su ultima lectura, el anterior queda REEMPLAZADO / RETIRADO.

## dbo.sp_vx_cambios_estado_listar_v2 (procedure)
- Parámetros: @limite INT = 200
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_cambios_estado_listar: lista de la consola "Cambios de estado" (la Bandeja). Solo lectura.
- Misma firma (@limite). Devuelve cinco resultados, en el mismo orden:
-   1) resumen: pendientes, referencia (CORTES_REVISADO_HASTA), clave_min (CAMBIO_ESTADO_SIN_DATOS_MIN, 30 si falta)
-   2) pendientes (prioridad ALTA primero, lo mas reciente arriba)
-   3) historial: clasificados y cerrados (los @limite mas recientes)
-   4) cortes de energia de planta (dbo.CortesEnergia_v2, los @limite mas recientes)
-   5) interrupciones de energia y red: v2.EventosRed tipo ENERGIA (los @limite mas recientes)
- CAMBIOS EN LAS COLUMNAS DE RESULTADO (no de parametros): cambio_id -> cambio_num; toma -> inversor_num (+ inversor2_num, desde, hasta, ventanas,

## dbo.sp_vx_capacidad_linea_formato_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @sistema_id SMALLINT; @piezas_min DECIMAL(7, 2); @formato_id INT = NULL; @formato NVARCHAR(30) = NULL; @vigente_desde DATE = NULL; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Guarda la capacidad (piezas por minuto) de un sistema (antes linea) para un formato, con vigencia. MISMA logica y errores (50400/50403/50404/50409): cierra la vigente anterior del par
- sistema-formato (vigente_hasta = dia anterior), abre la nueva; mismo valor = no cambia. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita PROD_CAPACIDAD_GUARDAR (entidad CapacidadFormato) en v2.Auditoria.
- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Salida: linea_id -> sistema_id, linea_codigo -> sistema_codigo (resto igual: cap_id INT, formato_id INT, formato, piezas_min, vigente_desde, vigente_hasta, cambio).
-   v2.ProduccionFormatos ya no tiene codigo y area_m2 calculados: al crear un formato (@formato = «60x60») este procedimiento los escribe (codigo = ancho + NCHAR(215) + largo; area_m2 = ancho*largo/10000, como la formula vieja).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_capacidad_linea_formato_guardar_v2;

## dbo.sp_vx_captura_lote_recibir_v2 (procedure)
- Parámetros: @dispositivo_codigo VARCHAR(50); @registros NVARCHAR(MAX) = NULL; @provenance VARCHAR(20) = 'REAL'; @lecturas NVARCHAR(MAX) = NULL; @nodo_mac VARCHAR(12) = NULL; @con_alarma BIT = 0
- Version _v2 de sp_vx_captura_lote_recibir: camino de ingreso del ESP32. Guarda un lote de ventanas de 5 minutos de la CAJA del
- dispositivo (el nodo y la caja son una sola fila: v2.Cajas). Misma firma de entrada que la vieja. La logica es la misma salvo lo que cambia el modelo:
-   Dispositivos / Nodos / AsignacionNodoCaja -> v2.Cajas (la caja se halla por v2.MapaLlaves 'Dispositivo' (codigo) o por 'NODO-' + mac)
-   Tomas / TomaInversorHistorial             -> v2.Inversores (inversor_num; la toma vieja es el inversor nuevo)
-   RegistrosOriginales + PaquetesAdquisicion -> v2.Paquetes (lote entero COMPRESS; idempotente por caja + numero_paquete_esp32 = 'N<caja>-<huella SHA-256>')
-   Sondas.rom -> v2.Sondas.huella_64 (ROM de 16 hex); AsignacionSondaCero -> v2.AsignacionesEquipo (objeto sonda)
-   EventosInversor -> v2.Eventos; CodigosFallaInversor -> v2.CodigosFalla; fn_vx_parametro -> v2.Parametros; fn_vx_umbral -> v2.Umbrales
-   AvisosLecturasSinIdentificar -> v2.CambiosEstado tipo LECT_SIN_IDENT; sp_vx_huerfanas_reatribuir -> bloque 6 de este procedimiento

## dbo.sp_vx_catalogo_valor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @catalogo VARCHAR(30); @codigo VARCHAR(80); @nombre NVARCHAR(300) = NULL; @orden SMALLINT = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Crea o edita un valor de v2.Catalogos (catalogo+codigo). Misma firma y errores (50400/50403/50404). Solo ADMINISTRADOR.
- CAMBIOS: CatalogosValores -> v2.Catalogos (valor_id -> catalogo_id; el resultado devuelve catalogo_id Y valor_id como alias);
-   actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2. Codigo hasta 80 y nombre hasta 300 (ampliados en v2).

## dbo.sp_vx_causa_paro_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30) = NULL; @causa_id SMALLINT = NULL; @nombre NVARCHAR(100) = NULL; @grupo VARCHAR(14) = NULL; @planificado BIT = NULL; @es_falla BIT = NULL; @firma NVARCHAR(300) = NULL; @activo BIT = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Crea o edita una causa de paro del catalogo unico v2.CausasParo. Misma logica, parametros, errores (50400/50403/50404/50409)
- y salida (fila de la causa + creada). Solo ADMINISTRADOR. SIN_CLASIFICAR no se apaga. Una causa nunca se borra. Audita CAUSA_PARO_GUARDAR.
- FIRMA: sin cambios (causa_id sigue siendo smallint). Actor y auditoria: dbo.sp_vx_actor_verificar_v2 / dbo.sp_vx_auditar_v2.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_causa_paro_guardar_v2;

## dbo.sp_vx_cierre_mes_archivar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mes DATE; @restauracion_ok BIT; @nota NVARCHAR(300) = NULL; @ip_origen VARCHAR(45) = NULL; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_cierre_mes_archivar: pasa un mes de COMPILADO a ARCHIVADO (archivos con copias verificadas y restauracion en cero). Solo ADMINISTRADOR (50403). 50409 si falla alguna condicion.
- CAMBIOS: @planta_num (NULL = unica planta) nuevo; el estado vive en la fila COMPILACION de v2.ArchivosDetalle; filas de detalle = dbo.fn_vx_detalle_filas_mes_v2 (sin extra ni mediciones); las copias son columnas
-   de cada archivo DATOS_5MIN. SELLO: dentro del cierre, igual que el viejo, se sella v2.ProduccionLoteEquipo del mes con dbo.fn_vx_lote_equipo_mes_v2 (V058); el corte ProduccionLoteMes ya es vista.
- Audita CIERRE_MES_ARCHIVAR. Devuelve 1 fila: mes, estado, archivado_en, archivos, filas. Re-ejecutable.

## dbo.sp_vx_codigo_falla_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @marca NVARCHAR(60); @modelo NVARCHAR(60); @sigla VARCHAR(8); @descripcion NVARCHAR(400) = NULL; @grupo VARCHAR(14) = NULL; @es_alarma BIT = NULL; @valor_registro SMALLINT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Crea o edita un codigo de falla de inversor (v2.CodigosFalla) por marca+modelo+sigla. Misma firma y errores. Solo ADMINISTRADOR.
- CAMBIOS: CodigosFallaInversor -> v2.CodigosFalla; ModelosInversor -> v2.ModelosInversor; descripcion hasta 400.
-   actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2 (entidad CodigosFalla). Devuelve codigo_falla_id como antes.

## dbo.sp_vx_compilacion_datos_v2 (procedure)
- Parámetros: @mes DATE; @linea INT; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_compilacion_datos: datos de una linea y un mes compilado para la grafica y el CSV. 4 conjuntos (siempre): 1) por hora y variable (hora, variable, unidad,
-   minimo, promedio, maximo, ceros, muestras); 2) tramos de produccion que tocan el mes (tramo_id, lote, producto, formato, desde, hasta, cierre); 3) detalle por CERO y hora; 4) puntos anomalos (cero, instante, indice).
- CAMBIOS: @linea sigue siendo el NUMERO (Sistemas.numero), @planta_id -> @planta_num. v2 NO tiene ResumenMedicionHora ni Mediciones: las horas se calculan al vuelo sobre v2.LecturasInversor5min
-   (SQL dinamico por Variables.columna_lectura, igual que antes al compilar); mes PURGADO = detalle vacio (igual que el viejo, que purgaba ResumenMedicionHora). Un CERO cuenta en la linea por SONDA
-   (lecturas con equipo_num en un inversor de una caja del sistema). toma_num -> inversor_num; ProduccionTramos -> CorridasLote (depende de V058). Mes sin compilar: 50404; linea inexistente: 50400.

## dbo.sp_vx_compilacion_mensual_v2 (procedure)
- Parámetros: @mes DATE; @silencioso BIT = 0; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_compilacion_mensual: compila un mes cerrado ANTES de archivar y purgar su detalle de 5 min. Misma intencion, otra mecanica:
-   * ResumenMensualEquipo/Toma/Nodo/Linea NO se escriben: ahora son consultas (dbo.vw_ResumenMensualEquipo_v2 / _Caja_v2 sobre los resumenes DIARIOS). Aqui solo se asegura que cada dia
-     del mes tenga su resumen diario (EXEC sp_vx_resumen_diario_recalcular_v2: solo toca dias que aun tienen detalle; el dia ya purgado conserva el suyo).
-   * ResumenMedicionHora desaparece (no hay Mediciones): la grafica/CSV leen el detalle (sp_vx_compilacion_datos_v2) y el svg queda en v2.GraficasGuardadas tipo MENSUAL.
-   * La fila del mes (antes CompilacionesMensuales) es la fila tipo COMPILACION de v2.ArchivosDetalle: estado, filas (= detalle total), filas_resumen (= filas diarias equipo + caja del mes),
-     compilado_utc, parametros_json/hash (foto de v2.Parametros vigentes al final del mes), filas_ancha, filas_nodo. Idempotente. El historial (antes EjecucionesMantenimiento) va a v2.TareasProgramadas.
-   * ResumenMensualLinea (m2, kWh/m2, minutos activa) NO se guarda: se consulta con vw_ProduccionLoteMes (V058) y v2.ProduccionLoteEquipo; ya no hace falta rehacer el corte (ProduccionLoteMes es vista).
- @mes: cualquier fecha del mes; el mes en curso o futuro no se compila (50400). Mes sin detalle, o ARCHIVADO / PURGADO / purga iniciada: OMITIDA (en modo demo el ARCHIVADO si se recompila).

## dbo.sp_vx_compilaciones_listar_v2 (procedure)
- sp_vx_compilaciones_listar_v2: un mes por fila (la fila tipo COMPILACION de v2.ArchivosDetalle), el mas reciente primero. Columnas como la vieja + planta_num:
-   mes, estado, filas_detalle (= ArchivosDetalle.filas), filas_resumen, compilado_utc, purgado_utc, filas_purgadas, graficas, lineas_con_grafica (numeros de Sistemas), archivado_en,
-   filas_ancha, filas_nodo, archivos (DATOS_5MIN), copias_verificadas, copias_requeridas.
- sp_vx_grafica_guardar_v2 @mes, @linea (Sistemas.numero), @svg [, @planta_num]: inserta/reemplaza la grafica MENSUAL (v2.GraficasGuardadas tipo MENSUAL), comprimida (svg NULL).
-   50400 datos invalidos / linea inexistente; 50404 mes no compilado; 50409 mes PURGADO. Devuelve mes, linea, generada_utc (= creada_en), bytes. @planta_id -> @planta_num.
- sp_vx_grafica_obtener_v2 @mes, @linea [, @planta_num]: mes, linea, svg (descomprimido), generada_utc. Re-ejecutable.

## dbo.sp_vx_componente_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @tipo_componente_codigo VARCHAR(30) = NULL; @serie VARCHAR(50) = NULL; @componente_id SMALLINT = NULL; @descripcion NVARCHAR(200) = NULL; @estado VARCHAR(6) = NULL; @equipo_codigo VARCHAR(30) = NULL; @desde DATETIME2(3) = NULL; @intervencion_num INT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una pieza (v2.Componentes) y su instalacion en un equipo. Solo ADMINISTRADOR (50403). @motivo obligatorio. Audita COMPONENTE_GUARDAR.
- Misma logica y errores (50400/50403/50404): identificacion por @componente_id o (@tipo_componente_codigo, @serie); @estado ACTIVO|BAJA; @equipo_codigo instala (cierra la instalacion vigente y abre la nueva),
-   '' la retira; una pieza de BAJA se retira de su equipo.
- CAMBIOS DE FIRMA: @componente_id INT -> SMALLINT (v2.Componentes.componente_id no es IDENTITY: una pieza nueva toma MAX + 1 bajo bloqueo);  @intervencion_id -> @intervencion_num INT.
-   @tipo_componente_codigo se conserva por nombre pero ahora es el codigo de v2.Repuestos (el tipo es un repuesto; Componentes.repuesto_id).
- Cambios internos: EquipoComponenteHistorial -> v2.AsignacionesEquipo (objeto y cual son columnas calculadas: no se escriben; equipo_num, desde/hasta, motivo, quien, intervencion_num; asignacion_num no es IDENTITY: MAX + 1).
-   La instalacion se cierra con hasta = @ahora, o desde + 1 s si no fuera posterior (CK_v2_Asig_fechas exige hasta > desde).
- Devuelve: componente_id, tipo, serie, descripcion, estado, equipo (instalacion vigente), creado, cambio.

## dbo.sp_vx_contador_ciclo_inicial_v2 (procedure)
- Parámetros: @equipo_num SMALLINT; @registrado_por UNIQUEIDENTIFIER; @motivo NVARCHAR(300) = NULL; @origen VARCHAR(10) = 'MANUAL'; @ip_origen VARCHAR(45) = NULL
- Abre el CICLO INICIAL (ciclo = 1) de un CERO que ya funciona pero nunca tuvo contador (v2.CiclosMotor clase 'C'). Misma logica y errores: 50400 / 50403 / 50404 / 50409.
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Salida: contador_id -> ciclo_id INT, equipo_id -> equipo_num, motor_id SMALLINT, ciclo_numero (= ciclo), inicio_ciclo (= inicio), horas_acumuladas, motivo_inicio, activo, creado.
- Reglas: motor = el motor abierto del CERO en v2.AsignacionesEquipo (hasta NULL; con varios, el de menor funcion_motor_id). inicio = desde de esa asignacion si es <= primera lectura; si no, primera lectura - 1 s
-   (v2.LecturasInversor5min). Idempotente: con un ciclo clase C activo del equipo devuelve ese con creado = 0. Si ya tuvo ciclos y ninguno activo: 50409. Motor con contador activo en otro equipo (UX_v2_Ciclos_activo): 50409.
-   horas_acumuladas = 0 (las llena el recalculo de horas desde v2.ResumenDiarioEquipo / v2.SesionesMarcha). intervencion_num NULL. Actor: roles de mantenimiento (como sp_vx_registrar_intervencion_v2).
- Audita CONTADOR_CICLO_INICIAL. Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_contador_ciclo_inicial_v2;

## dbo.sp_vx_copia_archivo_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @archivo_id INT; @destino VARCHAR(8); @copiado_en DATETIME2(3) = NULL; @huella_ok BIT = NULL; @verificado_en DATETIME2(3) = NULL; @referencia NVARCHAR(200) = NULL; @nota NVARCHAR(300) = NULL; @simulada BIT = 0; @ip_origen VARCHAR(45) = NULL
- Version _v2 de sp_vx_copia_archivo_registrar: registra o actualiza la copia de un archivo en un destino ('DRIVE','CORREO_1','CORREO_2','USB') y su verificacion de huella.
- Solo ADMINISTRADOR (50403). La copia ya no es una fila de CopiasArchivoMensual: son 6 columnas de v2.ArchivosDetalle por destino (copia_<usb|correo1|correo2|drive>_en / _verificado_en /
- _huella_ok / _referencia / _por / _nota; el prefijo sale de una lista fija, no del texto del usuario). Firma igual (@archivo_id int se conserva). @simulada solo en VERTEX_PRUEBA (aqui nunca: la base es VERTEX_V2, 50400).
- Solo aplica a filas de archivo (GRAFICA / DATOS_5MIN). Devuelve 1 fila: archivo_id, destino, copiado_en, verificado_en, huella_ok, copias_verificadas, copias_requeridas. Audita COPIA_ARCHIVO_REGISTRAR.

## dbo.sp_vx_costo_unitario_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @concepto VARCHAR(30); @desde DATE; @fuente NVARCHAR(300); @valor_cop DECIMAL(12, 2) = NULL; @valor_min_cop DECIMAL(12, 2) = NULL; @valor_max_cop DECIMAL(12, 2) = NULL; @planta_num TINYINT = NULL; @hasta DATE = NULL; @es_estimado BIT = 1; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Version _v2 de sp_vx_costo_unitario_guardar. Misma logica (vigencias que nunca se borran: el nuevo cierra el abierto el dia anterior; traslape = 50409;
- solo ADMINISTRADOR 50403; @motivo 10 a 300). CAMBIO DE FIRMA: @planta_id (guid) -> @planta_num (tinyint, NULL = general). Escribe la FORMA COSTO de v2.CostosUnitarios
- (concepto_catalogo_id; franja y cop_kwh NULL). Devuelve 1 fila: costo_id, planta_num, concepto_catalogo_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado.
- Audita COSTO_UNITARIO_GUARDAR en v2.Auditoria. Re-ejecutable.

## dbo.sp_vx_costos_listar_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER; @mes DATE = NULL; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_costos_listar: listados de pesos. Solo lectura. 5 conjuntos (siempre): 1) tarifas (planta_num, franja, desde, hasta, cop_kwh, fuente, es_estimado);
- 2) precios de producto; 3) costos unitarios (concepto, ...); 4) precios de repuesto (repuesto_id, codigo, ...); 5) costo de oportunidad (vw_CostoOportunidad_v2: mes, linea_codigo, paros, minutos, m2_perdidos, cop).
- CAMBIOS: @planta_id (guid) -> @planta_num (tinyint); el permiso VER_COSTOS se verifica en v2.Permisos (accion VER_COSTOS, nivel EDITAR; usuario o roles activos); si falta: DENEGADO en v2.Auditoria y 50403.
- Re-ejecutable.

## dbo.sp_vx_dispositivo_credencial_v2 (procedure)
- Parámetros: @codigo VARCHAR(50)
- ESCRITA, SIN APLICAR. Datos para autenticar un dispositivo de captura: el backend compara el SHA-256 de la clave recibida con clave_hash. Sin filas si no existe o no tiene clave.
- CAMBIOS: Dispositivos y Nodos se fundieron en v2.Cajas (mac, clave_hash). El codigo del dispositivo es 'NODO-' + MAC (12 hex, como en dbo.Dispositivos): se busca por Cajas.mac (indice unico).
-   Los dispositivos de CERO (equipo_id) no existen (0 filas en el viejo): equipo_codigo sale siempre NULL. Una caja apagada SIGUE autenticando (el viejo solo miraba Dispositivos.activo; el ESP32 de una caja apagada no se bloquea).
-   Firma sin cambios. Salida igual: codigo, clave_hash, equipo_codigo, tipo ('NODO'), nodo_mac (+ caja_num al final).

## dbo.sp_vx_distribucion_obtener_v2 (procedure)
- Parámetros: @linea TINYINT = NULL; @planta_codigo VARCHAR(20) = NULL
- ESCRITA, SIN APLICAR. Solo lectura. @linea NULL = todos los sistemas (Sistemas.numero); @planta_codigo NULL = todas las plantas. DOS resultados:
-  1) cajas: linea, posicion, caja, estado ('ACTIVA_CON_NODO' | 'APAGADA'; toda caja trae ESP32), activa, observaciones, nodo_mac, nodo_nombre, nodo_desde (instalada_en), firmware_version, intervalo_envio_min, tomas_activas (inversores activos), linea_codigo, linea_nombre, lado, planta_codigo, tramo, guardamotor_riel (= Cajas.riel), nodo_ultimo_contacto + caja_num. Se QUITA la columna ubicacion (la caja no tiene ubicacion propia).
-  2) tomas (un inversor activo por fila): caja, toma (= posicion_en_caja), conectada, inversor_serie, inversor_modelo, perfil (= modelo, V050), cero, sonda_rom (huella_64 en hexadecimal), sonda_alias, inversor_desde, motor, motor_funcion, inversor_marca, rol + inversor_num. El CERO, motor y desde salen del movimiento vigente en MovimientosEquipo; la sonda es la vigente del CERO para la funcion del motor (AsignacionesEquipo); el rol, el vigente de AsignacionesEquipo.
- Sin parametro de actor (como el viejo): el filtro «cada usuario ve su area» lo aplica el backend con sp_vx_permiso_seccion_verificar_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_distribucion_obtener_v2;

## dbo.sp_vx_equipo_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30) = NULL; @tipo_equipo_codigo VARCHAR(30) = NULL; @planta_codigo VARCHAR(20) = NULL; @nombre NVARCHAR(100) = NULL; @perfil_codigo VARCHAR(30) = NULL; @area_codigo VARCHAR(30) = NULL; @sistema_codigo VARCHAR(30) = NULL; @tramo_codigo VARCHAR(20) = NULL; @serie VARCHAR(50) = NULL; @fabricante NVARCHAR(100) = NULL; @modelo NVARCHAR(100) = NULL; @anio_fabricacion SMALLINT = NULL; @tiene_postdata BIT = NULL; @activo BIT = NULL; @rol VARCHAR(9) = NULL; @principal_codigo VARCHAR(30) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Alta o edicion de un equipo generico: un CERO (movil) o un motor de tramo (fijo en un tramo de correa). Solo administrador (50403). Misma logica y errores (50400/50404/50409).
- CAMBIOS DE FIRMA:
-   TIPO y PERFIL: v2.TiposEquipo absorbio PerfilesEquipo (una fila por perfil; grupo = tipo viejo CERO / MOTOR_TRAMO_CORREA). @tipo_equipo_codigo acepta el codigo del tipo v2 (CERO_DOBLE, MT...) o el GRUPO (CERO);
-     @perfil_codigo se conserva y, si viene, fija el tipo v2 (debe ser del grupo indicado, 50400). Alta con solo el grupo: el perfil activo con menos motores esperados (igual que antes). Edicion: se puede cambiar de perfil
-     dentro del mismo grupo; de grupo no (50400).
-   @linea_codigo -> @sistema_codigo (v2.Sistemas; planta/seccion/sistema); @num_serie -> @serie; @descripcion ELIMINADO (v2.Equipos no lo tiene); @area_codigo se conserva solo para validar que exista (50404): v2.Equipos no guarda area, sale
-     de sistema_id -> seccion_id.
-   Sin cambio: @actor_id, @codigo, @planta_codigo, @nombre, @tramo_codigo, @fabricante, @modelo, @anio_fabricacion, @tiene_postdata, @activo, @rol, @principal_codigo, @motivo, @ip_origen.

## dbo.sp_vx_equipo_mover_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @tipo_activo VARCHAR(10); @activo_id VARCHAR(40); @ubicacion_id SMALLINT = NULL; @nota NVARCHAR(300) = NULL; @fuente VARCHAR(7) = 'MANUAL'; @confianza_pct TINYINT = NULL; @desde DATETIME2(0) = NULL; @inversor_num SMALLINT = NULL; @motor_id SMALLINT = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. «Mover equipo...»: pone un CERO en una ubicacion (senal manual / baliza / sonda) y/o en un inversor (toma). Cierra el movimiento vigente (hasta = @desde) y abre otro en v2.MovimientosEquipo,
- en la misma transaccion que la auditoria EQUIPO_MOVER. Solo ADMINISTRADOR (50403).
- CAMBIOS DE FIRMA: @lugar_id INT -> @ubicacion_id SMALLINT (v2.Ubicaciones; ahora opcional si se da @inversor_num); @inversor_serie + @toma_numero -> @inversor_num SMALLINT (la toma vieja es el inversor);
-   NUEVO @motor_id SMALLINT (motor conectado a ese inversor; NULL = el unico motor montado del equipo, y si hay mas de uno, NULL). @activo_id: codigo del equipo o su equipo_num.
-   @tipo_activo: solo EQUIPO (NODO y CAJA son uno solo y fijos; COMPONENTE se asigna con sp_vx_componente_guardar_v2: 50400). Delegar en sp_vx_inversor_asignar_toma desaparece: con @inversor_num se escribe
-   directo un movimiento fuente TOMA (confianza 100, rol vigente del equipo); un equipo de 1 inversor esperado cierra su inversor anterior, uno de 2 (CERO_DOBLE) conserva el otro.
- Fuente de la ubicacion: MANUAL (defecto), BALIZA o SONDA (confianza 0-100 obligatoria si no es MANUAL). Misma ubicacion y fuente vigentes: sin escribir.
- Devuelve: tipo_activo, equipo_num, activo_id (codigo), ubicacion_id, ubicacion, inversor_num, fuente, desde, cambio. movimiento_num = MAX + 1.

## dbo.sp_vx_equipo_rol_cambiar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @equipo_codigo VARCHAR(30); @rol VARCHAR(9); @principal_codigo VARCHAR(30) = NULL; @linea_codigo VARCHAR(30) = NULL; @planta_codigo VARCHAR(20) = NULL; @desde DATETIME2(3) = NULL; @origen VARCHAR(10) = 'MANUAL'; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @silencioso BIT = 0
- ESCRITA, SIN APLICAR. Cambia el rol de un equipo (PRINCIPAL o RESERVA) con historial en v2.AsignacionesEquipo (objeto rol: sistema + rol): cierra el vigente (hasta = @desde) y abre el nuevo.
- Solo ADMINISTRADOR (50403). Solo tipos con usa_roles = 1 (50400). @motivo obligatorio (50400). @desde NULL = ahora UTC, posterior al inicio del rol vigente (50400).
- Mismo rol y sistema que el vigente: cambio = 0 y no escribe. @silencioso = 1 no devuelve resultado. Audita EQUIPO_ROL_CAMBIAR. Devuelve: equipo, rol, principal (NULL), linea (codigo del sistema), desde, cambio.
- ORDEN DE PARAMETROS IGUAL A LA VIEJA (lo llama sp_vx_equipo_guardar_v2 en posicional): actor, equipo_codigo, rol, principal_codigo, linea_codigo, planta_codigo, desde, origen, motivo, ip_origen, silencioso.
- CAMBIOS: el rol AUXILIAR YA NO EXISTE (V051): @rol solo PRINCIPAL o RESERVA y @principal_codigo debe venir NULL (si no, 50400); se conserva el parametro por compatibilidad posicional.
-   @linea_codigo es el codigo del SISTEMA (v2.Sistemas; con @planta_codigo si el codigo se repite entre plantas); NULL = el sistema del equipo. La asignacion de rol exige sistema (CHECK): sin
-   sistema indicado ni del equipo: 50400. @origen ya no se guarda (EquipoRolHistorial.origen no se migro): va en la auditoria. asignacion_num = MAX + 1.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_equipo_rol_cambiar_v2;

## dbo.sp_vx_equipos_listar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER
- ESCRITA, SIN APLICAR. CEROS activos (grupo CERO) con al menos una lectura y el sistema, caja y toma donde estan conectados hoy (v2.MovimientosEquipo vigente con inversor ->
- v2.Inversores -> v2.Cajas). Alimenta el arbol del dashboard (GET /api/equipos). Solo lectura. Los disponibles (sin toma vigente) se incluyen aunque no tengan lecturas.
- Una fila por CERO: un CERO DOBLE ocupa dos inversores y muestra la de menor sistema/caja/posicion.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id UNIQUEIDENTIFIER (regla 12/12: solo los equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos;
-   sin area ninguno; por sp_vx_permiso_seccion_verificar_v2).
- Resultado: columna linea -> sistema (codigo del sistema); toma = posicion del inversor en su caja; columnas al final: equipo_num, perfil (v2.TiposEquipo.codigo), rol
-   (vigente), lugar (codigo de ubicacion, vw_EquipoLugarVigente_v2), tiene_postdata, y NUEVAS inversor_num, sistema_id. El EXISTS de lecturas usa v2.LecturasInversor5min (la tabla Mediciones ya no existe).
- Requiere R__vw_EquipoLugarVigente_v2.sql y R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_equipos_listar_v2;

## dbo.sp_vx_espacio_obtener_v2 (procedure)
- Parámetros: @porcentaje_out DECIMAL(5, 1) = NULL OUTPUT; @umbral_out INT = NULL OUTPUT; @silencioso BIT = 0
- Espacio de la base y del disco (V016). Devuelve UNA fila:
-   datos_usados_mb, datos_archivo_mb, log_usados_mb, log_archivo_mb,
-   disco_total_mb (NULL sin permiso), disco_libre_mb (NULL sin permiso),
-   reserva_mb, capacidad_mb, porcentaje (DECIMAL(5,1)), limite ('DISCO' | 'LIMITE_10GB'),
-   umbral_pct (NULL = nunca), ultima_compilacion (DATE), ultima_purga_utc.
-   [S2 etapa 3] Agregadas al final: meta_pct (retencion_meta_pct, NULL si no esta) y meses_con_detalle (meses
-   COMPILADO o ARCHIVADO: su detalle de 5 min sigue en la base). umbral y meta se leen con fn_vx_parametro.
- reserva = datos_usados + 2048 (un respaldo + 2 GB de log).

## dbo.sp_vx_estados_recalcular_v2 (procedure)
- Parámetros: @equipo_num SMALLINT; @desde_cambio DATETIME2(3) = NULL; @completo BIT = 0
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_estados_recalcular: llena la cache del calculo de estados de UN equipo. Re-ejecutable.
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Resto igual (@desde_cambio, @completo).
- Mismas reglas de clasificacion y misma version de algoritmo (v3, ver dbo.fn_vx_estados_parametros_v2). Al cambiar una regla: cambiarla aqui y subir la version alli.
- DONDE ESCRIBE (antes EstadoRegistros / EstadoTramos / EstadoCiclos / EstadoCalculo):
-   v2.BloquesEstado clase 'R' = un registro por ventana (ciclo, reg_enc, reg_enc_marca, marca, sin_dato)         (PK equipo_num, clase, inicio)
-   v2.BloquesEstado clase 'T' = un tramo (inicio, fin, bloque, ciclo, segmento, regla, registros, marcas)
-   v2.CiclosMotor  clase 'E' = ciclo del calculo (ciclo, inicio, ultimo_registro, evento_desde, primera_marca)
-   v2.Equipos.calculo_ultimo / calculo_pendiente_desde / calculo_version  (EstadoCalculo absorbido; calculo_version es el contador del trigger de lecturas)

## dbo.sp_vx_evento_inversor_clasificar_v2 (procedure)
- Parámetros: @evento_id BIGINT; @motivo_codigo VARCHAR(30); @usuario_id UNIQUEIDENTIFIER; @origen_frecuencia VARCHAR(16) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Anota el motivo del operario (catalogo MOTIVO_OPERARIO) de un CAMBIO_FRECUENCIA y, si se sabe, su origen (TECLADO_INVERSOR, PLC_POSTDATA, DESCONOCIDO). Solo ADMINISTRADOR (50403). Audita EVENTO_INVERSOR_CLASIFICAR (entidad Eventos).
- CAMBIOS: EventosInversor -> v2.Eventos (tipo CAMBIO_FRECUENCIA); CatalogosValores.valor_id -> v2.Catalogos.catalogo_id (Eventos.motivo_valor_id). Firma igual (evento_id es BIGINT en ambos). Salida: evento_id, tipo, motivo, origen_frecuencia.
- Requiere R__sp_vx_actor_verificar_v2 / sp_vx_auditar_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_evento_inversor_clasificar_v2;

## dbo.sp_vx_formato_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @formato_id INT = NULL; @ancho_cm SMALLINT = NULL; @largo_cm SMALLINT = NULL; @formato NVARCHAR(30) = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un formato (v2.ProduccionFormatos). Misma logica y errores (50400 / 50403 / 50404 / 50409).
- SIN CAMBIO DE FIRMA (formato_id ya era INT; actor_id sigue guid de v2.Usuarios). Misma salida.
- CAMBIOS: en v2 codigo y area_m2 son columnas normales (en dbo eran calculadas): el procedimiento las escribe
-   (codigo = ancho + NCHAR(215) + largo; area_m2 = ancho x largo / 10000). Uso: v2.ProduccionLotes y v2.CapacidadFormato.
-   Roles: dbo.sp_vx_actor_verificar_v2 (ADMINISTRADOR, DIRECTOR_PRODUCCION); auditoria: dbo.sp_vx_auditar_v2 (PROD_FORMATO_GUARDAR).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_formato_guardar_v2;

## dbo.sp_vx_funcion_motor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @tipo_equipo_codigo VARCHAR(30); @codigo VARCHAR(20); @nombre NVARCHAR(60) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una funcion de motor (BOMBA, AGITADOR, TRACCION_CORREA...). Solo ADMINISTRADOR (50403). @motivo obligatorio. NULL conserva. Audita FUNCION_MOTOR_GUARDAR.
- v2.FuncionesMotor tiene una fila por (tipo_equipo_num, funcion_motor_id) (absorbe PerfilesEquipoFuncion). @tipo_equipo_codigo = codigo de v2.TiposEquipo (un perfil) o, si no hay, el GRUPO
-   (CERO | MOTOR_TRAMO_CORREA = el tipo viejo): la funcion se crea o edita en TODOS los perfiles de ese grupo con el mismo funcion_motor_id (MAX + 1 global al crear: no es IDENTITY).
-   Tipo inexistente: 50404. Al crear, @nombre obligatorio. Una funcion que falta en alguno de los perfiles destino se agrega ahi (con el nombre existente si @nombre es NULL).
- Resultado: una fila por perfil afectado: funcion_motor_id, tipo_equipo_codigo (codigo del perfil), codigo, nombre, activo, creado, cambio. (Antes una fila.)
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_funcion_motor_guardar_v2;

## dbo.sp_vx_get_ciclos_motor_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @motor_id SMALLINT
- ESCRITA, SIN APLICAR. Historial de ciclos (contador del ciclo vigente y los cerrados) de un motor, el mas reciente primero. Solo lectura.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo ciclos de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
-   @motor_id UNIQUEIDENTIFIER -> SMALLINT. ContadoresCicloMotor -> v2.CiclosMotor (clase C). Resultado: contador_id -> ciclo_id; equipo_id -> equipo_num; mismas columnas
-   ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, motivo_inicio, activo, estado_ciclo, dias_ciclo; NUEVA intervencion_num al final.

## dbo.sp_vx_get_estado_datos_v2 (procedure)
- Parámetros: @motor_id SMALLINT = NULL; @equipo_num SMALLINT = NULL
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_get_estado_datos: actualidad de los datos de un motor o equipo. Solo lectura.
- CAMBIO DE FIRMA: @motor_id UNIQUEIDENTIFIER -> SMALLINT (v2.Motores.motor_id); @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT.
- Mediciones y ResultadosIndividuales ELIMINADAS: la ultima medicion sale solo de v2.LecturasInversor5min (por equipo_num; un motor se busca por sus
-   equipos en v2.AsignacionesEquipo durante la vigencia de cada asignacion). Umbral: UMBRAL_ACTUALIDAD_MIN (v2.Parametros; 12 si falta).
- Resultado motor : motor_id, motor_codigo, motor_nombre, ultima_medicion, minutos_desde_ultima, estado_actualidad,
-                   estado_confianza (NULL: ResultadosIndividuales ya no existe), horas_ciclo_vigente (v2.CiclosMotor clase C activo), period_start (inicio del ciclo), period_end (NULL).
- Resultado equipo: equipo_num, equipo_codigo, equipo_nombre, ultima_medicion, minutos_desde_ultima, estado_actualidad, estado_confianza (NULL),
-                   horas_equipo_vigente (DUDA: = suma de seg_marcha de v2.ResumenDiarioEquipo / 3600; antes HORAS_EQUIPO_AGREGADO de ResultadosIndividuales),

## dbo.sp_vx_get_horas_motor_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @motor_id SMALLINT = NULL; @equipo_num SMALLINT = NULL; @period_start DATETIME2(3) = NULL; @period_end DATETIME2(3) = NULL; @tipo_resultado VARCHAR(30) = NULL
- ESCRITA, SIN APLICAR. Horas por motor y por equipo en un periodo. Solo lectura.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
-   @motor_id UNIQUEIDENTIFIER -> SMALLINT; @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Error de falta de ambos: THROW 50400 (antes RAISERROR).
- ORIGEN DE LOS DATOS: ResultadosIndividuales esta ELIMINADA. Ahora salen dos tipos de resultado (@tipo_resultado NULL = ambos):
-   HORAS_CICLO   = horas_acumuladas de cada ciclo clase C de v2.CiclosMotor contenido en el periodo (fuente CICLO; el ciclo abierto termina en @period_end).
-   HORAS_PERIODO = horas de marcha del periodo: por equipo, SUM(seg_marcha)/3600 de v2.ResumenDiarioEquipo (dias entre las fechas); por motor, SUM(seg_marcha)/3600 de las
-                   sesiones de marcha v2.SesionesMarcha ASIGNADA / ASOCIADA_A_MANO del motor que empiezan en el periodo (fuente RESUMEN_DIARIO / SESIONES).
- Resultado (ambos): scope, motor_id | equipo_num, codigo, nombre, tipo_resultado, period_start, period_end, valor, unidad ('h'), fuente. Se QUITAN resultado_id, estado_confianza,

## dbo.sp_vx_get_indicadores_motor_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @motor_id SMALLINT; @period_start DATETIME2(3) = NULL; @period_end DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Indicadores PROVISIONALES (utilizacion y dias sin funcionamiento) de un motor; formulas pendientes de aprobacion de Mantenimiento. Solo lectura.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo sesiones de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todas; sin area nada); @motor_id -> SMALLINT.
- ORIGEN: dbo.vw_IntervalosFuncionamiento (legado) se cambia por las sesiones de marcha CERRADAS del motor en v2.SesionesMarcha (ASIGNADA / ASOCIADA_A_MANO). Mismas columnas.
- (El inventario lo lista sin cambio; se reescribe porque la vista del legado ya no cubre los datos v2.)

## dbo.sp_vx_get_intervenciones_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @equipo_num SMALLINT = NULL; @motor_id SMALLINT = NULL; @tipo_mantenimiento VARCHAR(20) = NULL; @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Historial de intervenciones de v2.Intervenciones, mas recientes primero. Misma logica de filtros.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id UNIQUEIDENTIFIER (regla 12/12: solo se ven las intervenciones de las secciones que el usuario puede ver, por la seccion de la
-   ubicacion o del equipo; ADMINISTRADOR ve todo; sin area no ve nada; sin seccion determinable solo el ADMINISTRADOR);
-   @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT;  @motor_id UNIQUEIDENTIFIER -> @motor_id SMALLINT.
- Resultado: intervencion_id -> intervencion_num, equipo_id -> equipo_num, lugar_zona_id -> ubicacion_id, tipo_componente_id -> repuesto_id; al final columnas nuevas
-   especialidad, fecha_programada_sap, fecha_sugerida_vertex, horas_reales_al_ejecutar, condicion.
- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_get_intervenciones_v2;

## dbo.sp_vx_get_serie_variable_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @variable_codigo VARCHAR(50); @motor_id SMALLINT = NULL; @equipo_num SMALLINT = NULL; @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL; @solo_calidad VARCHAR(20) = NULL; @max_puntos INT = 500
- ESCRITA, SIN APLICAR. Serie temporal de una variable por motor o equipo (valor, calidad, procedencia), submuestreada a @max_puntos. Solo lectura.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada);
-   @motor_id UNIQUEIDENTIFIER -> SMALLINT; @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Errores: THROW 50400 (faltan motor y equipo) y 50404 (variable no existe) en vez de RAISERROR.
- ORIGEN: dbo.vw_MedicionesUnificadas_v2 (v2.LecturasInversor5min despivotada; MedicionesModificacion y Mediciones estan eliminadas: no hay valores modificados).
- El motor de cada lectura sale de v2.MovimientosEquipo.motor_id del inversor de esa lectura vigente en el instante (regla: la funcion/motor conectado a su inversor); sin motor, NULL.
- Resultado: medicion_id (siempre NULL), motor_id, equipo_num (era equipo_id), inversor_num (NUEVA), event_time, valor_vigente, unidad, calidad, modificada (0), provenance,
-   valor_original / flag_modificacion / motivo_modificacion (siempre NULL, se conservan por contrato), total_puntos, variable_codigo.
- Requiere R__vw_MedicionesUnificadas_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_get_serie_variable_v2;

## dbo.sp_vx_grafica_guardar_v2 (procedure)
- Parámetros: @mes DATE; @linea INT; @svg NVARCHAR(MAX); @planta_num TINYINT = NULL
- Guarda (inserta o reemplaza) la grafica mensual de una linea en v2.GraficasGuardadas tipo 'MENSUAL' (svg_comprimido; svg NULL).
- CAMBIOS: @linea INT sigue siendo el numero de la linea (Sistemas.numero); @planta_id GUID -> @planta_num TINYINT (via Secciones). GraficasMensuales -> v2.GraficasGuardadas.
-   Ya no hay CompilacionesMensuales en v2: se quitan los errores 50404 (mes no compilado) y 50409 (mes purgado); el backend decide si el mes admite grafica.
- Devuelve mes, linea, sistema_id, generada_utc, bytes. REVERSA: DROP PROCEDURE dbo.sp_vx_grafica_guardar_v2;

## dbo.sp_vx_grafica_obtener_v2 (procedure)
- Parámetros: @mes DATE; @linea INT; @planta_num TINYINT = NULL
- Devuelve la grafica mensual (svg descomprimido) de una linea: mes, linea, svg, generada_utc. @planta_id GUID -> @planta_num TINYINT.
- Fuente: v2.GraficasGuardadas tipo 'MENSUAL' (creada_en = generada_utc). REVERSA: DROP PROCEDURE dbo.sp_vx_grafica_obtener_v2;

## dbo.sp_vx_grafica_borrar_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER; @grafica_id INT
- Versiones _v2 de sp_vx_grafica_borrar, sp_vx_grafica_vista_guardar y sp_vx_graficas_listar: las vistas personales viven en v2.GraficasGuardadas con tipo = 'VISTA'
- (grafica_id conservado). Misma firma y mismas columnas y errores que las viejas (preferencia personal: no se audita). Solo cambia la tabla y el filtro de tipo.

## dbo.sp_vx_graficas_bandas_v2 (procedure)
- Parámetros: @ambito CHAR(1); @objeto NVARCHAR(60); @desde DATETIME2(0); @hasta DATETIME2(0)
- Version _v2 de sp_vx_graficas_bandas. Mismos parametros (@ambito C|K|L|P|T, @objeto, @desde, @hasta UTC, hasta exclusivo) y mismo resultset (tipo 'lote'|'paro'|'corte', inicio, fin, texto).
- Errores: 50400 ambito o rango invalido; 50404 objeto inexistente. CAMBIOS: Lineas -> Sistemas, CajasInversores -> Cajas, TramosLinea -> Tramos, Tomas -> Inversores, guid -> numeros
-   (caja_num, sistema_id, equipo_num, tramo_id); Paros.detiene... no se usa; InterrupcionesEnergiaRed + EventosTension -> v2.EventosRed (tipo ENERGIA = corte de energia; TENSION = evento de tension; WIFI se excluye: el viejo no mostraba la red del nodo);
-   ProduccionLotes (V058) por sistema_id (lotes solo en ambitos L y P). Pertenencia como antes: conjunto de cajas del ambito; sin caja pero con sistema, si el sistema es el de alguna caja; sin ninguno, siempre.
- Re-ejecutable.

## dbo.sp_vx_graficas_objetos_v2 (procedure)
- Version _v2 de sp_vx_graficas_objetos. Sin parametros, solo lectura. Resultset 1: desde/hasta (AAAA-MM-DD) del mes Colombia (UTC-5) de MAX(v2.LecturasInversor5min.instante).
- Resultset 2 (ambito, codigo, linea): C = CEROS (v2.Equipos CERO-%; primero los con lecturas en el mes; linea = numero del sistema de su ultima lectura); K = cajas (v2.Cajas.codigo; linea = numero del sistema);
-   L = 'Linea N' de v2.Sistemas activos; T = tramos activos (Sistemas.codigo + '-' + Tramos.codigo); P = v2.Plantas.nombre activas (linea NULL).
- CAMBIOS: Lineas -> Sistemas, CajasInversores -> Cajas, Tomas -> Inversores (toma_num -> inversor_num), TramosLinea -> Tramos. Sin cambio de firma ni de columnas. Re-ejecutable.

## dbo.sp_vx_graficas_series_v2 (procedure)
- Parámetros: @ambito CHAR(1); @objeto NVARCHAR(60); @variables NVARCHAR(200); @desde DATETIME2(0); @hasta DATETIME2(0); @agr CHAR(1)
- Misma firma y mismo resultado largo (t, var_id, valor) que la vieja. @ambito C,K,L,P,T; @objeto = codigo como lo lista sp_vx_graficas_objetos;
-   @variables = ids separados por coma; @desde / @hasta UTC (hasta exclusivo); @agr '5','h','d' (dia Colombia = UTC-5). Errores 50400 / 50404 igual.
- CAMBIOS v2 (guid -> numero; ningun parametro cambia de tipo):
-   Equipos por equipo_num; CajasInversores -> v2.Cajas (caja_num); Lineas -> v2.Sistemas (sistema_id, tipo 'transporte'); TramosLinea -> v2.Tramos;
-   Plantas -> v2.Plantas (planta_num; la planta de un sistema sale de v2.Secciones). Toma -> inversor: LI5.inversor_num -> v2.Inversores.caja_num.
-   Nodos / AsignacionNodoCaja ya no existen: el nodo ESP32 ES la caja, v2.LecturasNodo5min trae caja_num. Ventanas perdidas ('perd'): una esperada
-     por caja activa (v2.Cajas.activa = 1, instalada_en <= ventana); se pierde la foto historica de reasignaciones nodo<->caja (no existe en v2).
-   EstadoTramos -> v2.BloquesEstado clase 'T'. CambiosEstado: cambio_id -> cambio_num; la caja sale de ce.caja_num (si es NULL, del inversor).

## dbo.sp_vx_guardado_aplicar_v2 (procedure)
- Parámetros: @simular bit = 1; @hoy date = NULL; @lote_filas int = 20000
- ESCRITA, SIN APLICAR. Integra los parametros de guardado con la retencion actual. NO borra nada por si solo:
- @simular = 1 (por defecto) solo devuelve que borraria; hay que llamarla con @simular = 0 a proposito (tarea programada o admin).
- PARAMETROS (v2.Parametros via dbo.fn_vx_parametro; V077 los siembra; si faltan se usan estos valores):
-   CRUDO_DIAS       14       dias que se guarda el JSON crudo (contenido_comprimido de v2.Paquetes; el paquete se borra despues). Si no existe,
-                             se lee el CRUDO_RETENCION_DIAS de V019/V048.
-   DETALLE_CORTES   '15,FIN' dias del mes (1..28 o FIN) en que se cierra un trozo del detalle de 5 min para archivarlo.
-                             '15,FIN' = trozos 1-15 y 16-fin; '10,20,FIN' = tres trozos. FIN es obligatorio. Se normaliza por orden.
-   DETALLE_MESES    3        meses COMPLETOS de detalle de 5 min que quedan en la base ademas del mes en curso.

## dbo.sp_vx_huerfanas_reatribuir_v2 (procedure)
- Parámetros: @inversor_num SMALLINT = NULL; @instante DATETIME2(0) = NULL; @hasta DATETIME2(0) = NULL; @silencioso BIT = 0 -- 1 = sin conjunto de resultados (lo usa la captura
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_huerfanas_reatribuir. Cuando una sonda identifica el equipo de un inversor (ventana de
- v2.LecturasInversor5min con equipo_num), las ventanas huerfanas anteriores de ese inversor pasan solas a ese equipo.
- CAMBIO DE FIRMA: @toma_num -> @inversor_num (toma_num = inversor_num en v2). Resto igual (@instante, @hasta, @silencioso).
-   @inversor_num / @instante / @hasta: ventanas "ancla" = ventanas con equipo_num del inversor (NULL = todos) con instante = @instante (si @hasta NULL)
-   o entre @instante y @hasta. Sin parametros: revisa todo (administrador, desde la Bandeja).
-   Por cada ancla se recorre hacia atras el inversor: pasan al equipo del ancla las ventanas con equipo_num NULL (y se completa su sonda_id por la REGLA
-   DEL USUARIO si no la tenian: motor_id del movimiento vigente del inversor [v2.MovimientosEquipo.motor_id, equipo del ancla] -> funcion de ese motor
-   [v2.Motores.funcion_motor_id] -> sonda del MISMO equipo y de ESA funcion en v2.AsignacionesEquipo vigente en el ancla; sin motor en el movimiento

## dbo.sp_vx_interrupcion_resolver_v2 (procedure)
- Parámetros: @tipo VARCHAR(12); @id BIGINT; @causa_id SMALLINT; @usuario_id UNIQUEIDENTIFIER; @causa VARCHAR(16) = NULL; @nota NVARCHAR(500) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_interrupcion_resolver: anota la causa de una interrupcion de energia / red o de un bajon de
- tension (queda "resuelto"). Solo ADMINISTRADOR (50403, DENEGADO en v2.Auditoria).
-   @tipo 'INTERRUPCION' (v2.EventosRed tipo ENERGIA o WIFI) o 'TENSION' (v2.EventosRed tipo TENSION); @causa_id de v2.CausasParo (50404).
-   @causa (solo INTERRUPCION): RED_EXTERNA, INTERNA, GUARDAMOTOR_RIEL, GUARDAMOTOR_CAJA, WIFI_PLANTA, PROGRAMADA, DESCONOCIDA.
- CAMBIO DE FIRMA: ninguno de tipo. @id sigue BIGINT, pero ahora es SIEMPRE v2.EventosRed.evento_red_id (una sola tabla para las dos clases; el @tipo
-   solo comprueba que la fila sea de esa clase: si no, 50404). Los ids de interrupciones viejas se conservaron (V053); los de EventosTension no (ids nuevos).
- Audita INTERRUPCION_RESOLVER (entidad EventosRed). Devuelve: id, tipo, causa_id, resuelto_en.

## dbo.sp_vx_interrupciones_revisar_v2 (procedure)
- Parámetros: @desde DATETIME2(0) = NULL; @hasta DATETIME2(0) = NULL; @planta_nuevas INT = NULL OUTPUT; @silencioso BIT = 0
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_interrupciones_revisar: deriva de v2.LecturasNodo5min (y v2.LecturasInversor5min) las interrupciones de
- energia y red y los bajones de tension, ahora filas de v2.EventosRed (tipo ENERGIA y tipo TENSION). Incremental e idempotente.
- FIRMA: igual (@desde, @hasta, @planta_nuevas OUTPUT, @silencioso). Devuelve: interrupciones_nuevas, interrupciones_cerradas, planta_nuevas, bajones_nuevos.
- Misma logica (huecos de nodo, lecturas recuperadas, caida de planta por islas, CAJA/NODO, GUARDAMOTOR_RIEL, bajones agrupados). Cambios de esquema:
-   nodo = caja (nodo_num -> caja_num; AsignacionNodoCaja y Nodos ya no existen); Lineas -> Sistemas; Tomas -> Inversores (inversor_num);
-   InterrupcionesEnergiaRed -> v2.EventosRed tipo ENERGIA (alcance PLANTA / SISTEMA / CAJA / NODO; el CHECK exige caja_num en CAJA y NODO);
-   EventosTension -> v2.EventosRed tipo TENSION (alcance INVERSOR / CAJA / SISTEMA / PLANTA; antes TOMA / CAJA / LINEA / PLANTA);
-   guardamotor_riel -> v2.Cajas.riel (SUPUESTO por el nombre; comprobar); CodigosFallaInversor -> v2.CodigosFalla;

## dbo.sp_vx_intervencion_cerrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @intervencion_num INT; @accion VARCHAR(16) = 'CERRAR'; @fecha_fin DATETIME2(3) = NULL; @hallazgos NVARCHAR(2000) = NULL; @acciones NVARCHAR(2000) = NULL; @retirado_en DATETIME2(0) = NULL; @llegada_lugar_en DATETIME2(0) = NULL; @regreso_en DATETIME2(0) = NULL; @trabajo_min INT = NULL; @espera_repuesto_min INT = NULL; @causa_id SMALLINT = NULL; @ubicacion_id SMALLINT = NULL; @reinicia_ciclo BIT = NULL; @nota NVARCHAR(500) = NULL; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Avanza, cierra o anula una orden de mantenimiento. Misma logica y errores (50400/50403/50404/50409).
- CAMBIOS DE FIRMA (guid -> numero):
-   @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT (v2.Intervenciones)      @lugar_id INT -> @ubicacion_id SMALLINT (v2.Ubicaciones; Lugares -> Ubicaciones, mismos ids)
- Cambios internos: Equipos/Motores por numero; el contador de ciclo del motor es v2.CiclosMotor clase 'C' (ciclo_numero -> ciclo, inicio_ciclo -> inicio, fin_ciclo -> fin;
-   reiniciado_por -> intervencion_num, que se pone en el ciclo cerrado y en el nuevo como hacia la vieja); se apaga v2.Equipos.revisar_antes_uso (revisar_cambio_id ya no existe).
- Roles: ADMINISTRADOR, ING_MANTENIMIENTO, TECNICO, TECNICO_ELECTRICO, TECNICO_MECANICO, DIRECTOR_PRODUCCION (sp_vx_actor_verificar_v2). Audita INTERVENCION_CERRAR / INTERVENCION_ESTADO.
- Devuelve: intervencion_num, estado, fecha_inicio, fecha_fin, clase, prioridad, trabajo_min, espera_repuesto_min, marca_revisar_apagada.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_intervencion_cerrar_v2;

## dbo.sp_vx_intervencion_personal_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @intervencion_num INT; @personal NVARCHAR(MAX); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Fija las horas-hombre de una orden: reemplaza v2.IntervencionPersonal de la orden. Misma logica y errores (50400/50403/50404/50409).
-   @personal JSON [{"codigo":"TEC-01","horas":3.5},{"usuario_id":"<guid>","horas":1}] (cada tecnico una vez; horas > 0 y <= 200).
- CAMBIOS DE FIRMA / FORMA: @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT. En el JSON, "personal_id" (int) -> "usuario_id" (guid): el tecnico es un v2.Usuarios con
-   personal_codigo (V071). Se acepta por "codigo" (= personal_codigo) o por "usuario_id"; debe estar activo. Devuelve usuario_id en vez de personal_id.
- Audita INTERVENCION_PERSONAL_GUARDAR. Devuelve: usuario_id, codigo, horas y total_horas.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_intervencion_personal_guardar_v2;

## dbo.sp_vx_intervencion_repuestos_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @intervencion_num INT; @repuestos NVARCHAR(MAX); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Fija los repuestos usados por una orden: reemplaza v2.IntervencionRepuestos de la orden. Misma logica y errores (50400/50403/50404/50409).
-   @repuestos JSON [{"codigo":"RODAMIENTO_6205_2RS_C3","cantidad":2,"sin_existencia":1},{"repuesto_id":3,"cantidad":1}]
- CAMBIOS DE FIRMA: @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT; "repuesto_id" del JSON es ahora smallint de v2.Repuestos (los ids viejos cambiaron: V057, #mRep).
-   La columna vieja `cantidad` es v2.IntervencionRepuestos.cantidad_usada (la cantidad_programada no se toca aqui; se conserva la que ya tuviera cada repuesto de la orden).
-   El JSON sigue usando la clave "cantidad" y la respuesta devuelve `cantidad` (= cantidad_usada).
- Audita INTERVENCION_REPUESTOS_GUARDAR. Devuelve: repuesto_id, codigo, nombre, cantidad, sin_existencia.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_intervencion_repuestos_guardar_v2;

## dbo.sp_vx_inversor_asignar_toma_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @serie VARCHAR(50); @caja_codigo VARCHAR(8); @toma_numero TINYINT; @cero_codigo VARCHAR(30) = NULL; @motivo NVARCHAR(300); @confirmar_traslado BIT = 0; @ip_origen VARCHAR(45) = NULL; @motor_codigo VARCHAR(30) = NULL; @silencioso BIT = 0; @desde DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Pone un inversor en una posicion (toma) de una caja ACTIVA, con el equipo (CERO) y el motor que mueve. Solo ADMINISTRADOR (50403). @motivo obligatorio. Inversor/caja/equipo/motor inexistente 50404; caja apagada 50400 'CAJA_APAGADA'.
- MODELO v2: la posicion fisica es Inversores.caja_num/posicion_en_caja (no hay tabla de tomas); el CERO y el motor que mueve son la fila vigente (hasta NULL) de MovimientosEquipo (fuente TOMA, confianza 100, motor_id). Equipo sin @cero_codigo = sin fila vigente.
-   - Motor: @motor_codigo debe estar montado en el equipo (AsignacionesEquipo vigente con motor; 50400/50404). Sin @motor_codigo: el unico motor; si hay varios, el que no tiene inversor; si no se decide, 50400 'MOTOR_REQUERIDO'. Equipo sin motores: motor_id NULL.
-   - Mover el inversor a otra caja/posicion y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION'. Si la posicion destino la ocupa otro inversor, INTERCAMBIAN posiciones (un inversor no puede quedar sin posicion: Inversores.caja_num es NOT NULL); el desplazado pierde su CERO vigente (como el «retiro» del viejo) y sale como inversor_reemplazado. Direcciones Modbus repetidas en la caja: 50409.
-   - Si ese CERO + motor ya lo mueve otro inversor y @confirmar_traslado = 0: 50409 'CERO_EN_OTRA_TOMA'; confirmado, se cierra esa fila. Mismo lugar, CERO y motor: cambio = 0. Marca el inversor conectado (tiene_toma = 1).
-   - @desde (NULL = ahora UTC): no futuro (50400) ni solapado con movimientos del inversor, del desplazado o del equipo (50400). @silencioso = 1 no devuelve resultado.
- CAMBIOS DE FIRMA: se QUITA @numero_en_caja (en v2 el numero en la caja ES posicion_en_caja = @toma_numero). @toma_numero = posicion_en_caja. Audita INVERSOR_ASIGNAR_TOMA (entidad Inversores).
-   Salida: serie, caja, toma, cero, desde, cambio, trasladado, inversor_reemplazado, motor (+ inversor_num).

## dbo.sp_vx_inversor_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @modelo NVARCHAR(100); @serie VARCHAR(50); @perfil_codigo VARCHAR(120) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @marca NVARCHAR(60) = NULL; @corriente_nominal_ca SMALLINT = NULL; @corriente_motor_programada_ca SMALLINT = NULL; @direccion_modbus TINYINT = NULL; @potencia_kw DECIMAL(6, 2) = NULL; @firmware VARCHAR(20) = NULL; @caja_codigo VARCHAR(8) = NULL; @posicion_en_caja TINYINT = NULL
- ESCRITA, SIN APLICAR. Registra un inversor (modelo + serie) o, si la serie existe, edita sus datos. Solo ADMINISTRADOR (50403). @motivo, @serie y @modelo obligatorios (50400); serie en mayusculas. Sin cambios: cambio = 0 y no audita. Audita INVERSOR_REGISTRAR o INVERSOR_EDITAR (entidad Inversores).
- El modelo se resuelve por @perfil_codigo (en v2 el perfil ES el modelo: se compara con ModelosInversor.modelo; 50404; @marca desambigua, 50400 si varios) o por @modelo/@marca (50400 MODELO_DESCONOCIDO). Al editar, si @modelo/@marca difieren del actual se resuelve igual.
- CAMBIOS DE FIRMA: @corriente_motor_programada_ca -> mismo nombre, columna corriente_programada_ca; @potencia_kw -> Inversores.kw. Se QUITA @motor_codigo (v2.Inversores no tiene motor: el motor lo fija sp_vx_inversor_asignar_toma_v2 en MovimientosEquipo.motor_id). NUEVOS al final: @caja_codigo y @posicion_en_caja (obligatorios al CREAR, 50400: en v2 un inversor es una toma y vive en una caja; UNIQUE caja+posicion, 50409), @direccion_modbus pasa a obligatorio al crear. En edicion no se cambia de caja/posicion (usar sp_vx_inversor_asignar_toma_v2).
-   Salida: serie, modelo, perfil (= modelo), creado, cambio, marca, motor (codigo del motor del movimiento vigente; NULL si no hay) + inversor_num, caja, posicion_en_caja.

## dbo.sp_vx_linea_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @planta_codigo VARCHAR(20) = NULL; @numero TINYINT = NULL; @nombre NVARCHAR(100) = NULL; @area_codigo VARCHAR(30) = NULL; @lado_codigo VARCHAR(30) = NULL; @centro_costo VARCHAR(20) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @tipo VARCHAR(14) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una linea (= v2.Sistemas). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @codigo; @area_codigo desambigua si el codigo se repite en dos secciones). @planta_codigo NULL = la unica planta activa.
- Al crear: @nombre obligatorio; @numero NULL = el siguiente entre los sistemas del mismo tipo de la planta; @area_codigo NULL = la seccion de otro sistema del mismo tipo en la planta. NULL conserva. @motivo obligatorio. Sin cambio: cambio = 0, no audita. Audita LINEA_GUARDAR (entidad Sistemas).
- CAMBIOS DE FIRMA: @area_codigo = Secciones.codigo (antes Areas.codigo); se QUITA @descripcion (v2.Sistemas no tiene la columna); @lado_codigo = Catalogos LADO_PLANTA (se guarda el codigo en Sistemas.lado); NUEVO al final @tipo ('transporte' por omision; proceso | almacenamiento). linea_id guid -> sistema_id SMALLINT.
-   Si cambia el numero, se recalcula el codigo L<n>-C<pp> de las cajas del sistema (antes lo copiaba CajasInversores.linea). Salida: planta_codigo, linea_codigo, linea_id (= sistema_id), numero, nombre, area_codigo, lado, centro_costo, activo, creado, cambio.
- Requiere R__fn_vx_planta_id_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_linea_guardar_v2;

## dbo.sp_vx_lote_siguiente_elegir_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @lote_cerrado_id INT; @modo VARCHAR(10); @lote_id INT = NULL; @producto_id INT = NULL; @formato_id INT = NULL; @motivo NVARCHAR(300) = NULL; @instante DATETIME2(3) = NULL; @ip_origen VARCHAR(45) = NULL; @origen VARCHAR(7) = 'PERSONA'; @m2_programados DECIMAL(12, 2) = NULL
- ESCRITA, SIN APLICAR. Cierre encadenado: tras cerrar el lote A con hora real, elige el lote B (SIGUE | ADELANTAR | NUEVO) que arranca en ese mismo
- instante en el mismo sistema, abre su corrida 1 y desplaza en cadena los demas lotes PROGRAMADO. Misma logica, errores (50400/50403/50404/50409) y 2 conjuntos de salida.
- SIN CAMBIO DE PARAMETROS (lote_id/producto_id/formato_id ya eran INT; @actor_id sigue guid de v2.Usuarios). Cambios internos (guid -> numero, V058):
-   linea_id guid + linea tinyint -> sistema_id SMALLINT (prefijo del codigo del lote nuevo: L<Sistemas.numero>-AAMM-NN).
-   ProduccionLoteConsecutivo (tabla, UPDATE ultimo+1) -> SEQUENCE v2.ProduccionLoteConsecutivo (NEXT VALUE FOR; un ROLLBACK deja un hueco en la numeracion).
-   ProduccionTramos -> v2.CorridasLote (linea -> sistema_id). ProduccionLoteFechas -> v2.HistorialPlanes con tipo = 'LOTE'.
-   carga_id (guid, ya no existe) se omite. Roles: dbo.sp_vx_actor_verificar_v2 (ADMINISTRADOR, DIRECTOR_PRODUCCION). Auditoria: dbo.sp_vx_auditar_v2 (PROD_LOTE_SIGUIENTE).
- Requiere R__sp_vx_actor_auditar_v2.sql y V058. REVERSA: DROP PROCEDURE dbo.sp_vx_lote_siguiente_elegir_v2;

## dbo.sp_vx_lotes_vencer_v2 (procedure)
- Parámetros: @instante DATETIME2(3) = NULL; @selladas INT = NULL OUTPUT
- ESCRITA, SIN APLICAR. Sella el vencimiento de los lotes EN_PROCESO abiertos despues de su fin vigente: fin_abierto_en = @instante, UNA sola vez.
- Misma logica, firma (@instante, @selladas OUTPUT) y salida (sin conjuntos de resultados).
- CAMBIOS: dbo.ProduccionLotes -> v2.ProduccionLotes; la fila FIN_ABIERTO va a v2.HistorialPlanes (tipo 'LOTE', origen SISTEMA);
-   la auditoria PROD_LOTE_VENCER (sin usuario) va a v2.Auditoria.

## dbo.sp_vx_lugar_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(20) = NULL; @lugar_id SMALLINT = NULL; @planta_codigo VARCHAR(20) = NULL; @padre_codigo VARCHAR(20) = NULL; @nombre NVARCHAR(100) = NULL; @tipo_codigo VARCHAR(30) = NULL; @linea_codigo VARCHAR(30) = NULL; @referencia NVARCHAR(200) = NULL; @x_m DECIMAL(7, 2) = NULL; @y_m DECIMAL(7, 2) = NULL; @ancho_m DECIMAL(7, 2) = NULL; @alto_m DECIMAL(7, 2) = NULL; @activa BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una ubicacion de planta (antes Lugar; v2.Ubicaciones). Solo ADMINISTRADOR (50403).
-   Identificacion: @lugar_id (edita ese y permite cambiar su @codigo) o (@planta_codigo, @codigo). @padre_codigo ('' = sin padre; no el mismo ni un descendiente, 50400). @tipo_codigo = Catalogos TIPO_LUGAR (50404; obligatorio al crear con @nombre).
-   @linea_codigo liga a un sistema ('' lo desliga). @x_m,@y_m,@ancho_m,@alto_m = plano_x,plano_y,plano_ancho,plano_largo. @motivo obligatorio. Sin cambio: cambio = 0. Audita LUGAR_GUARDAR (entidad Ubicaciones).
- CAMBIOS DE FIRMA: @lugar_id INT -> SMALLINT (= ubicacion_id). Se QUITAN @caja_codigo y @tramo_codigo (v2.Ubicaciones no tiene caja ni tramo; la caja ya no tiene ubicacion propia). Salida: lugar_id, planta_codigo, codigo, nombre, padre, tipo, linea, activa, creado, cambio (sin caja ni tramo).
- Requiere R__fn_vx_planta_id_v2 y R__fn_vx_linea_id_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_lugar_guardar_v2;

## dbo.sp_vx_mapa_registros_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @marca NVARCHAR(60); @modelo NVARCHAR(60); @variable_codigo VARCHAR(60); @registro VARCHAR(12) = NULL; @registro_alto VARCHAR(12) = NULL; @tipo_dato VARCHAR(6) = NULL; @escala DECIMAL(12, 6) = NULL; @columna_lectura SYSNAME = NULL; @confirmado BIT = NULL; @vigente_desde DATETIME2(0) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Mapa de registros Modbus de un modelo: una fila vigente por (modelo, variable). Solo ADMINISTRADOR (50403). VERSIONADO: si hay fila vigente con otros valores se cierra (vigente_hasta = @vigente_desde) y se abre la nueva; igual = cambio 0. @marca/@modelo (50404); @variable_codigo = v2.Variables.codigo (50404). NULL conserva. Audita MAPA_REGISTROS_GUARDAR (entidad MapaRegistrosInversor).
- CAMBIOS: variable_id guid -> variable_num SMALLINT (se resuelve por @variable_codigo; firma sin cambio). Salida igual (+ mapa_id).

## dbo.sp_vx_medidor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(20); @alcance VARCHAR(6); @motivo NVARCHAR(300); @sistema_id SMALLINT = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. SIN DESTINO EN v2 (duda de diseno): MedidoresEnergia fue absorbida por v2.LecturasMedidorEnergia (el medidor es medidor_codigo + alcance + sistema_id de cada lectura); no hay donde guardar un medidor sin lectura ni desactivarlo.
- Solo da un error claro al backend: verifica al actor (ADMINISTRADOR, 50403) y responde 50400. Recomendacion: quitar el endpoint y usar sp_vx_medidor_lectura_registrar_v2; si se quiere catalogo de medidores, crear v2.Medidores en una migracion.

## dbo.sp_vx_medidor_lectura_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @medidor_codigo VARCHAR(20); @alcance VARCHAR(6); @periodo_desde DATE; @periodo_hasta DATE; @kwh DECIMAL(12, 1); @fuente VARCHAR(10); @motivo NVARCHAR(300); @sistema_id SMALLINT = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Registra el consumo de un medidor en un periodo (v2.LecturasMedidorEnergia). Solo ADMINISTRADOR (50403). @periodo_desde < @periodo_hasta, @kwh >= 0, @fuente CONTADOR | FACTURA | MINADO, @motivo 10 a 300 caracteres.
- Repetir (medidor, periodo_desde) REEMPLAZA la lectura (antes/despues en Auditoria); traslape con otro periodo del medidor = 50409. Audita MEDIDOR_LECTURA_REGISTRAR.
- CAMBIOS DE FIRMA (duda de diseno: en v2 el medidor ya no es tabla, es la clave medidor_codigo de la lectura): @medidor_id INT -> @medidor_codigo VARCHAR(20); NUEVOS @alcance (LINEA | AREA | PLANTA, obligatorio) y @sistema_id SMALLINT (obligatorio con LINEA, prohibido en los otros, como el CHECK de la tabla). Se quitan «medidor no existe / inactivo».
-   Salida: medidor_codigo, periodo_desde, periodo_hasta, kwh, fuente, reemplazada. REVERSA: DROP PROCEDURE dbo.sp_vx_medidor_lectura_registrar_v2;

## dbo.sp_vx_minado_accion_v2 (procedure)
- Parámetros: @ErrorId INT; @Accion VARCHAR(20); @NuevaFecha DATETIME2(3) = NULL; @Columna SYSNAME = NULL; @Usuario NVARCHAR(100) = NULL; @Silencioso BIT = 0; @Ok BIT = NULL OUTPUT; @Mensaje NVARCHAR(400) = NULL OUTPUT
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_minado_accion (la vieja no se toca). Requiere V054 y dbo.sp_vx_minado_revisar_v2.
- Resuelve UN error de v2.MinadoError (debe estar ABIERTO). @Accion:
-   CAMBIAR_FECHA  pone @NuevaFecha (UTC) en la columna @Columna de la fila origen. Lista blanca de columnas por tabla v2, validada contra sys.columns y
-                  armada con QUOTENAME; la fecha nueva debe estar en el rango 2026-01-01 a 2027-12-31 UTC. Guarda ValorAnterior / ValorNuevo y vuelve a revisar el mes.
-   CORRER         vuelve a correr el procedimiento NORMAL de esa tabla (sin parches), en su version _v2: SesionesMarcha y CambiosEstado tipo LECT_SIN_IDENT
-                  (antes AvisosLecturasSinIdentificar) -> sp_vx_huerfanas_reatribuir_v2 (+ sp_vx_sesiones_revisar_v2 en las sesiones); Paros -> sp_vx_paros_revisar_v2;
-                  EventosRed (antes InterrupcionesEnergiaRed y EventosTension) -> sp_vx_interrupciones_revisar_v2; ProduccionLotes -> sp_vx_lotes_vencer_v2 (dia 3).
-                  SUPUESTO: esos procedimientos _v2 aun no existen (se escriben con su dominio) y se les pasa lo mismo que a los viejos cambiando

## dbo.sp_vx_minado_indexar_v2 (procedure)
- Parámetros: @Mes CHAR(7); @Bloque NVARCHAR(40); @Guion NVARCHAR(100) = NULL; @IncluirCaptura BIT = 1; @Silencioso BIT = 0; @CorridaId SMALLINT = NULL OUTPUT
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_minado_indexar (la vieja no se toca). Requiere V054 y dbo.fn_vx_minado_filas_v2.
- Crea una v2.MinadoCorrida (@Bloque, @Mes 'AAAA-MM') y registra en v2.MinadoFila todas las filas de ese mes de las tablas operativas v2 que
- inyecta el minado (las lista dbo.fn_vx_minado_filas_v2: sesiones, paros, eventos de red, cambios de estado, fallas de inversor, lecturas del
- medidor) mas el lote de captura (v2.Paquetes, un paquete por caja y dia: su fecha es la primera ventana de las lecturas comprimidas del paquete
- [JSON $[0].instante de contenido_comprimido, que absorbio a RegistrosOriginales]; sin ella, recibido_en).
- Las tablas de produccion, calendario, programa y mantenimiento se agregan a la funcion el dia 3; aqui no cambia nada para ellas.
- Re-ejecutable: no duplica (UX Tabla + Clave); una fila ya indexada en otra corrida no se registra de nuevo.
- El mes es el mes de Colombia: [AAAA-MM-01 05:00, mes siguiente 05:00) en UTC. Horas en UTC.

## dbo.sp_vx_minado_revisar_v2 (procedure)
- Parámetros: @Mes CHAR(7); @Silencioso BIT = 0
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_minado_revisar (la vieja no se toca). Requiere V054, dbo.fn_vx_minado_filas_v2 y dbo.fn_vx_corte_lineas_v2.
- Revisa las filas indexadas de @Mes ('AAAA-MM') con el catalogo ACTIVO de v2.MinadoChequeo. Cada chequeo corre en su propio BEGIN TRY / BEGIN CATCH: si uno
- falla se anota un error REVISION_FALLIDA (con el mensaje) y la revision sigue. Cada chequeo anota UNA fila de v2.MinadoError por fila mala, con el detalle
- concreto, y pone v2.MinadoFila.Estado = 'ERROR'. Los errores ABIERTOS de un chequeo que corrio bien y que ya no aparecen pasan a CORREGIDO (Accion AUTOMATICA
- si no la fijo una accion); un error CANCELADO (aceptado) no se reabre. Una fila sin errores abiertos vuelve a OK (CORREGIDA si tuvo alguno corregido).
- Las filas CANCELADA y ELIMINADA no se revisan. Re-ejecutable. Horas en UTC. Devuelve (si @Silencioso = 0) un resumen por codigo.
- Modo demo (dbo.fn_vx_modo_demo_v2() = 1): cada sistema (linea) se evalua solo hasta su corte (dbo.fn_vx_corte_lineas_v2: lee v2 y devuelve
-   linea_id guid; aqui se traduce a sistema_id por v2.MapaLlaves 'Sistema'. Sustituirlo por una fn_vx_corte_lineas_v2 cuando se migre ese dominio).

## dbo.sp_vx_modelo_inversor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @marca NVARCHAR(60); @modelo NVARCHAR(60); @protocolo VARCHAR(12) = NULL; @funciones_modbus VARCHAR(20) = NULL; @baudios INT = NULL; @paridad CHAR(1) = NULL; @notas NVARCHAR(600) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un modelo de inversor. Solo ADMINISTRADOR (50403). Clave (@marca, @modelo). Al crear: @protocolo obligatorio (MODBUS_RTU, MODBUS_TCP u OTRO). NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0. Audita MODELO_INVERSOR_GUARDAR (entidad ModelosInversor).
- CAMBIOS: solo dbo.ModelosInversor -> v2.ModelosInversor (tabla igual; notas pasa a NVARCHAR(600): @notas NVARCHAR(600)). Firma y salida iguales.

## R__sp_vx_modificar_medicion_demo_v2.sql (?)
- El procedimiento viejo modifica una fila de dbo.Mediciones (provenance SIMULADA, solo VERTEX_DEMO) y guarda el original en
- dbo.MedicionesModificacion. Ambas tablas estan ELIMINADAS en v2; v2.LecturasInversor5min no tiene identificador de medicion,
- ni columna de modificacion, ni tabla de originales. El backend NO lo llama (sin referencias en apps/backend), VERTEX_DEMO se borrara
- y la regla vigente es corregir el dato sembrado directo, sin historial (memoria "errores de minado se corrigen directo").
- DECISION: retirar. Este archivo solo asegura que no exista la version _v2 (idempotente). El dbo.sp_vx_modificar_medicion_demo viejo
-   se deja como esta mientras exista dbo; se borra en la fase de limpieza de dbo.
- Alternativa descartada: reescribirlo sobre v2.LecturasInversor5min (UPDATE directo de una columna por (instante, inversor_num) y
-   auditoria en v2.Auditoria). Exigiria permiso DEMO_MODIFICAR_MEDICION, columna a elegir y un lugar para el valor original que v2 no tiene.

## dbo.sp_vx_motor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @nombre NVARCHAR(100) = NULL; @funcion_codigo VARCHAR(20) = NULL; @tipo_equipo_codigo VARCHAR(30) = NULL; @marca NVARCHAR(40) = NULL; @modelo NVARCHAR(100) = NULL; @fabricante NVARCHAR(100) = NULL; @potencia_kw DECIMAL(8, 3) = NULL; @rpm_nominal DECIMAL(8, 2) = NULL; @tiene_reductor BIT = NULL; @corriente_nominal_a DECIMAL(6, 2) = NULL; @voltaje_nominal_v SMALLINT = NULL; @frecuencia_nominal_hz DECIMAL(4, 1) = NULL; @polos TINYINT = NULL; @factor_potencia DECIMAL(3, 2) = NULL; @eficiencia_pct DECIMAL(4, 1) = NULL; @factor_servicio DECIMAL(3, 2) = NULL; @placa_verificada BIT = NULL; @conexion VARCHAR(4) = NULL; @regimen_alterno_json NVARCHAR(600) = NULL; @corriente_nominal_alt_a DECIMAL(6, 2) = NULL; @voltaje_trabajo_v SMALLINT = NULL; @clase_eficiencia VARCHAR(4) = NULL; @montaje VARCHAR(12) = NULL; @grado_ip VARCHAR(4) = NULL; @clase_aislamiento CHAR(1) = NULL; @servicio VARCHAR(8) = NULL; @rodamiento_de VARCHAR(20) = NULL; @rodamiento_nde VARCHAR(20) = NULL; @peso_kg DECIMAL(5, 1) = NULL; @fabricado VARCHAR(7) = NULL; @activo BIT = NULL; @equipo_codigo VARCHAR(30) = NULL; @desde DATETIME2(3) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un motor con los datos de su placa (placa_verificada = 1 exige @corriente_nominal_a) y, opcionalmente, su montaje en un equipo
- (v2.AsignacionesEquipo, objeto motor; absorbe EquipoMotorHistorial). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @nombre y @funcion_codigo obligatorios; motor_id = MAX + 1 (no es IDENTITY).
- @equipo_codigo monta el motor en ese equipo con su funcion (cierra el montaje vigente del motor y el de esa funcion en el equipo); '' lo retira. La funcion debe ser de un perfil del equipo (50400).
- @motivo obligatorio. Nada cambia: cambio = 0. Audita MOTOR_GUARDAR. Devuelve: motor, nombre, funcion, marca, modelo, placa_verificada, equipo, activo, creado, cambio. Misma firma.
- CAMBIOS: la funcion se busca en v2.FuncionesMotor (tipo_equipo_num; @tipo_equipo_codigo = codigo de perfil o GRUPO); si el codigo existe con distintos funcion_motor_id: 50400. Insertar un motor
-   da tiene_reductor = 0, placa_verificada = 0, activo = 1 (columnas NOT NULL sin default). Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_motor_guardar_v2;

## dbo.sp_vx_nodo_asignar_caja_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mac VARCHAR(17); @caja_codigo VARCHAR(8); @motivo NVARCHAR(300); @confirmar_traslado BIT = 0; @ip_origen VARCHAR(45) = NULL; @desde DATETIME2(3) = NULL; @firmware VARCHAR(40) = NULL
- ESCRITA, SIN APLICAR. Pone un ESP32 (@mac) como el ESP32 de una caja ACTIVA. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Caja inexistente 50404 (codigo repetido 50409); caja apagada 50400 'CAJA_APAGADA'; MAC invalida 50400.
- En v2 el ESP32 es parte de la caja (Cajas.mac NOT NULL UNIQUE): asignar = REEMPLAZAR el ESP32 de la caja. Mismo @mac que el actual: cambio = 0.
-   - Caja con otro ESP32 y @confirmar_traslado = 0: 50409 'REEMPLAZO_REQUIERE_CONFIRMACION'.
-   - @mac ya en OTRA caja y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION'; confirmado, las dos cajas INTERCAMBIAN sus ESP32 (mac, firmware, clave_hash, instalada_en), porque ninguna caja puede quedar sin mac (la otra caja tampoco necesita estar activa).
-   - El ESP32 que entra queda sin clave (clave_hash = NULL: hay que aprovisionarlo) y con firmware = @firmware (NULL: lo informa el ESP32); instalada_en = @desde (NULL = ahora UTC; no futuro, 50400).
- REGLA (la usa sp_vx_caja_detalle_obtener_v2): actualiza Cajas (mac, firmware, instalada_en) y audita accion 'CAJA_NODO_ASIGNAR', entidad 'Cajas', entidad_id = codigo de la caja, valor_anterior y valor_nuevo JSON {mac, firmware, instalada_en} (en el intercambio, una fila por caja).
- CAMBIO DE FIRMA: NUEVO al final @firmware VARCHAR(40). Salida: mac, caja, desde, cambio, trasladado, caja_anterior (la otra caja si hubo intercambio), nodo_reemplazado (MAC que tenia la caja) + caja_num.

## dbo.sp_vx_nodo_historial_v2 (procedure)
- Parámetros: @mac VARCHAR(17) = NULL; @caja_codigo VARCHAR(8) = NULL
- ESCRITA, SIN APLICAR. Historial de ESP32 de una caja (o de un ESP32 por su MAC), del mas reciente al mas antiguo. Solo lectura. Sin ninguno de los dos o sin filas: 50404.
- CAMBIO DE FIRMA: @mac pasa a opcional y se agrega @caja_codigo (el historial ya no vive en AsignacionNodoCaja, que no existe en v2: sale de v2.Auditoria accion CAJA_NODO_ASIGNAR, valor_anterior/valor_nuevo {mac, firmware, instalada_en}).
-   Cada periodo: mac, caja, desde (instalada_en), hasta (NULL = vigente; = desde del siguiente), motivo, usuario. El ESP32 anterior a la primera reasignacion sale de valor_anterior de esa primera fila; una caja sin reasignaciones sale con su MAC actual (motivo «Alta o migracion»).

## dbo.sp_vx_nodo_registrar_editar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mac VARCHAR(17); @fecha_instalacion DATE = NULL; @intervalo_envio_min INT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. EDITA los datos del ESP32 de una caja (por su MAC). Solo ADMINISTRADOR (50403). @motivo obligatorio. MAC invalida 50400; intervalo 1..1440 (50400). Nada cambia: cambio = 0, sin auditoria. Audita NODO_EDITAR (entidad Cajas, entidad_id = codigo de la caja).
- CAMBIOS DE FIRMA (dudas de diseno): ya NO REGISTRA (un ESP32 solo existe dentro de una caja: nueva caja = sp_vx_caja_guardar_v2; cambiar ESP32 = sp_vx_nodo_asignar_caja_v2; MAC desconocida = 50404). Se QUITAN @nombre, @dispositivo_codigo (el codigo es 'NODO-'+mac), @tipo y @lugar_id (no existen en v2.Cajas). @fecha_instalacion DATE (-> instalada_en) y @intervalo_envio_min se conservan.
-   Salida: mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo, creado (siempre 0), cambio, tipo ('CAJA'), lugar_id (NULL) + caja, caja_num.

## dbo.sp_vx_nodo_retirar_caja_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @mac VARCHAR(17); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. SIN DESTINO EN v2 (decision de sp_vx_caja_desactivar_v2): el ESP32 es parte de la caja (Cajas.mac NOT NULL), no se «retira». Para cambiar de ESP32: sp_vx_nodo_asignar_caja_v2; para dejar de usar la caja: sp_vx_caja_desactivar_v2.
- Solo da un error claro al backend: verifica al actor (ADMINISTRADOR, 50403) y responde 50400. Firma igual.

## dbo.sp_vx_nodos_listar_v2 (procedure)
- ESCRITA, SIN APLICAR. Lista los ESP32 (en v2 son parte de v2.Cajas: una fila por caja). Solo lectura.
- Salida igual: mac, nombre (= 'NODO <codigo de caja>'), fecha_instalacion (fecha de instalada_en), intervalo_envio_min, firmware_version, dispositivo ('NODO-'+mac), caja, desde (instalada_en), tipo ('CAJA'), ultimo_contacto (ultimo recibido_en de LecturasNodo5min), lugar (NULL: la caja no tiene ubicacion), nodo_num (= caja_num, como MapaLlaves 'Nodo'); + caja_num.
- CAMBIO: sin RECEPTOR_BANCO ni PILOTO (el receptor de banco no se migro, V050 decision 1). Una caja apagada tambien aparece. REVERSA: DROP PROCEDURE dbo.sp_vx_nodos_listar_v2;

## dbo.sp_vx_opcion_captura_cambiar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @opcion VARCHAR(1); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Cambia la opcion de captura A/B. @opcion 'A' o 'B' (50400 si no); @motivo obligatorio (50400). Si ya esta en esa opcion no hace
- nada (cambio = 0). Falta la clave: 50404. Solo ADMINISTRADOR (50403, lo verifica sp_vx_parametro_guardar_v2 y audita el DENEGADO).
- v2: la clave vive SOLO en v2.Parametros (se acabo la doble escritura ConfiguracionSistema + ParametrosHistorial). El cambio delega en
-   dbo.sp_vx_parametro_guardar_v2 (cierra la vigencia GLOBAL y abre otra); la auditoria 'OPCION_CAPTURA_CAMBIAR' la escribe este
-   procedimiento en v2.Auditoria con el mismo patron (guardar se llama con @sin_auditoria = 1, solo permitido desde un procedimiento).
-   Admin verificado aqui con v2.Usuarios/UsuarioRoles/Roles (patron de parametro_guardar_v2; sp_vx_actor_admin_verificar sigue en dbo).
- Firma igual que la vieja (@actor_id sigue siendo UNIQUEIDENTIFIER: v2.Usuarios conserva el guid). Devuelve: opcion, desde, cambio (0/1).
- Re-ejecutable (CREATE OR ALTER).

## dbo.sp_vx_opcion_captura_leer_v2 (procedure)
- Opcion de captura vigente (A | B). Solo lectura. Devuelve: opcion, desde (UTC, inicio de la vigencia abierta).
- ConfiguracionSistema + ParametrosHistorial -> v2.Parametros: la fila GLOBAL abierta (vigente_hasta IS NULL) ES el valor.
- Sin firma nueva. Sin fila = sin resultado (igual que antes cuando faltaba la clave).

## dbo.sp_vx_orden_clasificar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @orden_num INT; @especialidad VARCHAR(12); @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. El director de mantenimiento fija la especialidad (ELECTRICA o MECANICA) de una orden de una carga en BORRADOR. Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403).
- Misma logica y errores (50400/50403/50404/50409). CAMBIO DE FIRMA: @orden_id UNIQUEIDENTIFIER -> @orden_num INT (v2.Intervenciones.intervencion_num).
- Audita ORDEN_CLASIFICAR. Devuelve: intervencion_num, numero_sap, especialidad, carga_id, sin_clasificar (de la carga).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_orden_clasificar_v2;

## dbo.sp_vx_ordenes_cargar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @planta_num TINYINT = NULL; @filas NVARCHAR(MAX); @mapeo NVARCHAR(MAX); @columna_tipo NVARCHAR(100); @archivo_hash VARBINARY(32) = NULL; @instante DATETIME2(3) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Carga de las ordenes que SAP exporta a Excel: nace en BORRADOR (v2.CargasOrdenesMant) y se confirma con sp_vx_ordenes_confirmar_v2.
- Misma logica, mapeo, formatos y errores (50400/50403/50404/50409) que la vieja (ver su cabecera). Solo ADMINISTRADOR o ING_MANTENIMIENTO. Audita ORDENES_CARGAR.
- CAMBIOS DE FIRMA (guid -> numero): @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resto igual (@filas, @mapeo, @columna_tipo, @archivo_hash, @instante, @ip_origen).
- Cambios internos: ubicacion -> v2.Ubicaciones (planta_num, codigo o nombre unico; Lugares -> Ubicaciones); equipo -> v2.Equipos por codigo, de la planta por sistema -> seccion
-   (un equipo sin sistema se acepta); fecha_programada -> fecha_programada_sap y fecha_inicio; las ordenes entran en v2.Intervenciones (intervencion_num IDENTITY, no se
-   genera guid). Tablas temporales -> variables de tabla (collation de tempdb).
- Devuelve: 1) la carga (carga_id, planta_num, estado, filas, sin_clasificar, columna_tipo, archivo_hash, cargado_por, cargado_en);
-   2) sus ordenes (fila, intervencion_num, numero_sap, especialidad, estado, ubicacion, ubicacion_id, equipo, equipo_num, fecha_programada, fecha_ultima_sap, descripcion, tipo_texto).

## dbo.sp_vx_ordenes_confirmar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @carga_id INT; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Confirma una carga de ordenes de SAP: BORRADOR -> CONFIRMADO con su huella, y cruce de control (dec. 109) contra la ultima orden CERRADA del CERO.
- Misma logica y errores (50400/50403/50404/50409). Solo ADMINISTRADOR o ING_MANTENIMIENTO. Audita ORDENES_CONFIRMAR. @carga_id sigue INT (carga_id conservado: no cambia la firma).
- Cambios internos: Intervenciones/CargasOrdenesMant en v2; la tolerancia sale de v2.Parametros (clave PREVENTIVO_TOLERANCIA_DIAS, ambito GLOBAL, vigente; ConfiguracionSistema -> Parametros);
-   el aviso es una fila de v2.CambiosEstado (equipo_num, tipo CRUCE_SAP, PENDIENTE); «es un CERO» = v2.TiposEquipo.grupo = 'CERO' (vista dbo.EquiposCero eliminada).
- Devuelve: carga_id, estado, filas, sin_clasificar, confirmado_en, avisos; y los avisos (equipo, equipo_num, numero_sap, dias_diferencia, detalle).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_ordenes_confirmar_v2;

## dbo.sp_vx_ordenes_pendientes_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @especialidad VARCHAR(12) = NULL; @planta_num TINYINT = NULL
- ESCRITA, SIN APLICAR. Ordenes pendientes (ABIERTA, EN_CURSO, ESPERA_REPUESTO) ordenadas por fecha programada y numero SAP; las de una carga de SAP solo cuentan si la carga esta CONFIRMADA.
- Misma logica de especialidad por ROL que la vieja (ADMINISTRADOR e ING_MANTENIMIENTO ven todas; TECNICO_ELECTRICO / ING_MANT_ELECTRICO las ELECTRICA; TECNICO_MECANICO / ING_MANT_MECANICO las MECANICA).
- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resultado: intervencion_id -> intervencion_num, equipo_id -> equipo_num, lugar_id/lugar_codigo/lugar_nombre ->
-   ubicacion_id/ubicacion_codigo/ubicacion_nombre, fecha_programada -> fecha_programada_sap (columna nueva; se devuelve tambien con el alias fecha_programada).
- NUEVO (regla 12/12): ademas del rol, solo se ven las ordenes cuya seccion (la de la ubicacion o, si no, la del equipo) el usuario puede ver (sp_vx_permiso_seccion_verificar_v2:
-   ADMINISTRADOR ve todo; usuario sin area no ve nada). Una orden sin seccion determinable solo la ve el ADMINISTRADOR.
- Errores: 50403 (rol sin permiso de mantenimiento). Es una consulta: no audita.
- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_ordenes_pendientes_v2;

## dbo.sp_vx_parametro_guardar_v2 (procedure)
- Parámetros: @clave VARCHAR(80); @ambito VARCHAR(16) = 'GLOBAL'; @ambito_id VARCHAR(40) = NULL; @valor NVARCHAR(1000); @motivo NVARCHAR(300) = NULL; @usuario_id UNIQUEIDENTIFIER = NULL; @vigente_desde DATETIME2(3) = NULL; @ip_origen VARCHAR(45) = NULL; @sin_auditoria BIT = 0
- Version _v2 de sp_vx_parametro_guardar: cambia un parametro con vigencia en v2.Parametros (una sola tabla; ya no hay
- ConfiguracionSistema / ConfiguracionCalculo / ParametrosHistorial). Cierra la fila abierta (vigente_hasta = @vigente_desde) y abre
- otra con valor_anterior, valor, cambiado_por (quien), vigente_desde (cuando) y motivo.
-   @ambito  GLOBAL, PLANTA, LINEA, TIPO_EQUIPO, EQUIPO, MODELO_INVERSOR, INVERSOR, VARIABLE o NODO (50400 si no). GLOBAL no lleva
-            @ambito_id; los demas si: planta_num, sistema_id (LINEA), equipo_num, inversor_num, modelo_inversor_id, variable_num,
-            caja_num (NODO: el nodo viejo es la caja) o el codigo del tipo. Se comprueba que exista en las tablas v2 (50404).
-   @vigente_desde  NULL = ahora (UTC); debe ser posterior al inicio de la vigencia actual (50400).
-   @valor   no vacio; igual al vigente: no hace nada (cambio = 0). (El umbral de retencion "nunca" = '' va por

## dbo.sp_vx_parametro_leer_v2 (procedure)
- Parámetros: @clave VARCHAR(80) = NULL; @ambito VARCHAR(16) = NULL; @ambito_id VARCHAR(40) = NULL; @instante DATETIME2(3) = NULL; @con_historial BIT = 0
- Lee parametros de v2.Parametros. Solo lectura, sin verificar actor.
-   @clave NULL  -> todos los parametros vigentes en @instante (clave, ambito, ambito_id, valor, vigente_desde, descripcion, solo_lectura).
-   @clave dado  -> resultado 1: el valor aplicable en @instante (NULL = ahora UTC), con la misma precedencia de dbo.fn_vx_parametro:
-                   el ambito pedido (@ambito + @ambito_id, si no es GLOBAL) y, si no hay fila, el GLOBAL. Sin filas = la clave no existe.
-                   Columnas: clave, ambito, ambito_id, valor, vigente_desde, descripcion, solo_lectura.
-   @con_historial = 1 -> resultado 2: todas las vigencias de la clave (filtradas por @ambito/@ambito_id si se dan), de la mas
-                   nueva a la mas vieja, con valor_anterior, valor, vigente_desde, vigente_hasta, quien (username), cambiado_por, motivo.
- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.

## dbo.sp_vx_paro_clasificar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @paro_id BIGINT; @accion VARCHAR(10); @causa_id SMALLINT = NULL; @nota NVARCHAR(500) = NULL; @desenlace_defecto CHAR(1) = NULL; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Misma logica: el usuario confirma o descarta un paro (Bandeja). @accion CONFIRMAR | DESCARTAR; errores 50400/50403/50404/50409.
- Cambios v2: dbo.Paros -> v2.Paros; CambiosEstado enlazado por paro_id o cambio_num (antes cambio_id guid); la causa que descarta la sedimentacion
-   apaga v2.Equipos.revisar_antes_uso/revisar_desde (v2.Equipos ya no tiene revisar_cambio_id: se localiza por equipo_num + advertencia POSIBLE_SEDIMENTACION
-   del catalogo ADVERTENCIA); la interrupcion enlazada (Paros.interrupcion_id) es ahora una fila de v2.EventosRed (evento_red_id).
-   Actor y auditoria: dbo.sp_vx_actor_verificar_v2 / dbo.sp_vx_auditar_v2 (v2.Usuarios, v2.Auditoria). Roles: ADMINISTRADOR, ING_MANTENIMIENTO, TECNICO,
-   TECNICO_ELECTRICO, TECNICO_MECANICO, DIRECTOR_PRODUCCION.
- FIRMA: igual que la vieja (@actor_id sigue siendo guid de usuario; @paro_id bigint). Devuelve las mismas columnas.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_paro_clasificar_v2;

## dbo.sp_vx_paro_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @alcance VARCHAR(8); @inicio DATETIME2(0); @fin DATETIME2(0) = NULL; @equipo_num SMALLINT = NULL; @inversor_num SMALLINT = NULL; @caja_num SMALLINT = NULL; @tramo_id SMALLINT = NULL; @sistema_id SMALLINT = NULL; @planta_num TINYINT = NULL; @conectado BIT = 0; @rol_cero VARCHAR(9) = NULL; @detiene_sistema BIT = 0; @causa_id SMALLINT = NULL; @causa_sugerida_id SMALLINT = NULL; @puntaje_firma TINYINT = NULL; @desenlace_defecto CHAR(1) = NULL; @sesion_id BIGINT = NULL; @interrupcion_id BIGINT = NULL; @intervencion_num INT = NULL; @cambio_num INT = NULL; @nota NVARCHAR(500) = NULL; @origen VARCHAR(10) = 'MANUAL'; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Registra a mano un paro que el sistema no propuso (y el minado, origen MINADO). Misma logica y errores (50400/50403/50404).
- CAMBIOS DE FIRMA (guid -> numero, V053):
-   @equipo_id -> @equipo_num SMALLINT        @toma_id -> @inversor_num SMALLINT       @caja_id -> @caja_num SMALLINT
-   @linea_id  -> @sistema_id SMALLINT        @planta_id -> @planta_num TINYINT        @tramo_id INT -> SMALLINT
-   @intervencion_id -> @intervencion_num INT (v2.Intervenciones, tabla del dia 3)     @cambio_id -> @cambio_num INT (v2.CambiosEstado)
-   @detiene_linea -> @detiene_sistema.  @alcance: EQUIPO | INVERSOR | CAJA | TRAMO | SISTEMA | PLANTA (se aceptan los viejos TOMA -> INVERSOR y LINEA -> SISTEMA).
- La planta, el sistema y la caja se completan desde el objeto: equipo -> sistema, inversor -> caja, caja -> sistema, tramo -> sistema,
-   sistema -> seccion -> planta. Sin planta y con una sola planta activa, esa. Roles: como paro_clasificar. Audita PARO_REGISTRAR. Devuelve la fila de v2.Paros.

## dbo.sp_vx_paros_revisar_v2 (procedure)
- Parámetros: @desde DATETIME2(0) = NULL; @hasta DATETIME2(0) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Revision automatica de paros y advertencias (el backend cada 5 min y el minado con fechas pasadas). MISMA LOGICA que la vieja:
-   1) cierra paros abiertos de un CERO cuando empieza su siguiente sesion; 2) propone paros de equipo desde sesiones ASIGNADA / ASOCIADA_A_MANO (>= PARO_MIN_MIN),
-   con causa sugerida y puntaje (LINEA_APAGADA_PROGRAMA 95, CORTE_ENERGIA 90, ORDEN_MANTENIMIENTO 85, VIBRACION_OBJETO_ESFUERZO 70, SIN_SENAL_WIFI 70,
-   SOSPECHA_DEFECTO 65, STANDBY_PRODUCCION 60, FALLA_ELECTRICA 55; el sistema nunca confirma); 3) paros de CAJA o PLANTA desde las interrupciones de energia;
-   4) advertencias en la Bandeja (v2.CambiosEstado tipo ADVERTENCIA): POSIBLE_SEDIMENTACION (+ refuerzos y marca revisar_antes_uso), RECALENTAMIENTO,
-   SOBRECORRIENTE, PICO_VOLTAJE. Una corrida a la vez (sp_getapplock). Idempotente. Modo demo: cada sistema se evalua solo hasta su corte.
- CAMBIOS v2 (V053): ids guid -> numeros (equipo_num, inversor_num, caja_num, sistema_id, planta_num); dbo.Paros -> v2.Paros (alcance TOMA -> INVERSOR, LINEA -> SISTEMA,
-   detiene_linea -> detiene_sistema, intervencion_id -> intervencion_num); InterrupcionesEnergiaRed -> v2.EventosRed (tipo ENERGIA; PK evento_red_id, que sigue

## dbo.sp_vx_perfil_equipo_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @tipo_equipo_codigo VARCHAR(30) = NULL; @nombre NVARCHAR(100) = NULL; @descripcion NVARCHAR(500) = NULL; @motores_esperados TINYINT = NULL; @sondas_esperadas TINYINT = NULL; @inversores_esperados TINYINT = NULL; @funciones VARCHAR(400) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un perfil de equipo (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO...): en v2 el perfil ES una fila de v2.TiposEquipo (PerfilesEquipo absorbida; grupo = tipo viejo)
- y sus funciones son filas de v2.FuncionesMotor de ese tipo_equipo_num (PerfilesEquipoFuncion absorbida). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @tipo_equipo_codigo (un GRUPO existente,
-   50404) y @nombre obligatorios; es_movil, usa_roles y prefijo se copian de otro perfil del grupo; el grupo de un perfil existente no cambia (50400). tipo_equipo_num = MAX + 1.
- @funciones = lista de codigos separados por coma: REEMPLAZA las del perfil (las listadas quedan activas, agregandolas si faltan con el mismo funcion_motor_id del grupo; las demas se desactivan: activo = 0,
-   no se borran por las FK de asignaciones). Cada codigo debe existir como funcion en el grupo (50404). NULL conserva. @motivo obligatorio. Audita PERFIL_EQUIPO_GUARDAR.
- CAMBIOS DE FIRMA: @tomas_esperadas -> @inversores_esperados (columna inversores_esperados; la toma vieja es el inversor); mismo lugar en la lista. Resultado: perfil_codigo, tipo_equipo_codigo (grupo),
-   tipo_equipo_num (NUEVA), nombre, motores_esperados, sondas_esperadas, inversores_esperados, funciones, activo, creado, cambio.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_perfil_equipo_guardar_v2;

## dbo.sp_vx_permiso_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @motivo NVARCHAR(300); @rol_id UNIQUEIDENTIFIER = NULL; @usuario_id UNIQUEIDENTIFIER = NULL; @pestana VARCHAR(20) = NULL; @accion VARCHAR(100) = NULL; @seccion_codigo VARCHAR(30) = NULL; @nivel VARCHAR(6) = NULL; @quitar BIT = 0; @ip_origen VARCHAR(45) = NULL
- Version _v2 que reemplaza a la vez sp_vx_permisos_pestana_guardar, sp_vx_usuario_area_asignar y la gestion de RolPermisos:
- pone o quita UN permiso de un rol o de un usuario en v2.Permisos. Solo ADMINISTRADOR (50403).
-   Sujeto: exactamente uno de @rol_id o @usuario_id (50400; 50404 si no existe). Un usuario ADMINISTRADOR no se edita (50400):
-           ve todo y no depende de la tabla.
-   Objeto: exactamente uno de @pestana (catalogo PESTANA), @accion (catalogo PERMISO_ACCION) o @seccion_codigo (v2.Secciones.codigo,
-           activa). 50400 si el texto no esta en el catalogo, 50404 si la seccion no existe.
-   @nivel: pestana NO/VER/EDITAR; accion NO/EDITAR (EDITAR = otorgado); seccion NO/VER (VER = el usuario ve esa seccion).
-           Obligatorio salvo @quitar = 1 (borra la fila).

## dbo.sp_vx_permiso_seccion_verificar_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER; @seccion_codigo VARCHAR(30) = NULL
- Dice que secciones puede ver un usuario ("cada usuario ve solo su area"). Solo lectura.
-   @usuario_id obligatorio; @seccion_codigo NULL = devuelve todas las secciones activas, o una sola.
-   Reglas (en este orden):
-     1. Usuario inexistente o inactivo: puede_ver = 0 (motivo USUARIO_NO_VALIDO).
-     2. Rol ADMINISTRADOR activo: ve todo (ADMIN).
-     3. (Usuario 12/12) Sin NINGUNA fila de seccion en v2.Permisos (propia ni por sus roles): NO ve nada (SIN_AREA).
-        Cada operador ve solo su area; solo el ADMINISTRADOR ve todo.
-     4. Con filas de seccion: manda la fila del propio usuario (VER = si, NO = no; USUARIO); si no la hay, ve si algun rol suyo

## dbo.sp_vx_permisos_pestana_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @usuario_objetivo_id UNIQUEIDENTIFIER; @motivo NVARCHAR(300); @pestana VARCHAR(20) = NULL; @nivel VARCHAR(6) = NULL; @matriz_json NVARCHAR(MAX) = NULL; @ip_origen VARCHAR(45) = NULL
- Guarda el nivel NO/VER/EDITAR de pestanas para un USUARIO. Misma firma y errores. Solo ADMINISTRADOR.
- CAMBIOS: PermisosPestana -> v2.Permisos (tipo calculado = 'pestana'; usuario_id, rol_id NULL); CatalogosValores PESTANA -> v2.Catalogos;
-   Usuarios/UsuarioRoles/Roles -> v2; actor: sp_vx_actor_verificar_v2; auditoria: sp_vx_auditar_v2 (entidad Permisos).

## dbo.sp_vx_permisos_pestana_listar_v2 (procedure)
- Parámetros: @usuario_objetivo_id UNIQUEIDENTIFIER = NULL
- Matriz usuario x pestana (solo lectura). Misma firma y columnas. v2.Permisos (tipo='pestana', por usuario) + v2.Catalogos PESTANA.
- Nota: solo permisos directos del usuario (como la vieja); los de rol se resuelven en el backend. REVERSA: DROP PROCEDURE dbo.sp_vx_permisos_pestana_listar_v2;

## dbo.sp_vx_personal_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(20) = NULL; @usuario_id UNIQUEIDENTIFIER = NULL; @rol VARCHAR(30) = NULL; @especialidad VARCHAR(30) = NULL; @activo BIT = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Crea o edita un tecnico. El tecnico ya no es una tabla Personal: es una fila de v2.Usuarios con personal_codigo, rol_personal_id y especialidad_id (V071);
- las que se crean aqui nacen con puede_entrar = 0 y sin clave (no inician sesion), username = codigo en minusculas, nombre = codigo, como las de V071.
-   @usuario_id (edita) o @codigo (busca por personal_codigo; si no existe, crea). @rol y @especialidad son codigos de v2.Catalogos (ROL_PERSONAL, ESPECIALIDAD); el rol es obligatorio al crear.
-   @activo 1/0 (no se borra). NULL = sin cambio al editar. Solo ADMINISTRADOR (50403). Audita PERSONAL_GUARDAR. Errores 50400/50403/50404.
- CAMBIOS DE FIRMA: @personal_id INT -> @usuario_id UNIQUEIDENTIFIER (la llave del tecnico es el usuario). QUITADO el @usuario_id viejo (enlace tecnico -> usuario): ahora el tecnico ES el usuario.
- Devuelve: usuario_id, codigo, rol, especialidad, activo, puede_entrar, creado.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_personal_guardar_v2;

## dbo.sp_vx_plan_mantenimiento_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @plan_id INT = NULL; @tipo_equipo_num SMALLINT = NULL; @equipo_num SMALLINT = NULL; @base VARCHAR(10) = NULL; @cada_dias SMALLINT = NULL; @cada_horas INT = NULL; @variable_num SMALLINT = NULL; @limite DECIMAL(12, 3) = NULL; @sentido VARCHAR(5) = NULL; @duracion_min INT = NULL; @vigente_desde DATE = NULL; @vigente_hasta DATE = NULL; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Guarda un plan de v2.PlanesMantenimiento de un tipo de equipo o de un equipo. Misma logica (cierra el plan vigente anterior del mismo dueno y base; 50409 si empezo ese dia o despues;
- edicion de intervalos y vigencia). Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403). Audita PLAN_MANTENIMIENTO_GUARDAR. Errores 50400/50403/50404/50409.
- CAMBIOS DE FIRMA: @perfil_id UNIQUEIDENTIFIER -> @tipo_equipo_num SMALLINT (PerfilesEquipo absorbida en v2.TiposEquipo);  @equipo_id -> @equipo_num SMALLINT.
-   NUEVOS (base CONDICION, que la tabla nueva admite): @variable_num SMALLINT, @limite DECIMAL(12,3), @sentido VARCHAR(5) (MAYOR|MENOR), @duracion_min INT. @base: CALENDARIO | HORAS | CONDICION.
-   En edicion tambien se pueden cambiar limite y duracion_min (NULL = sin cambio).
- Devuelve la fila del plan.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_plan_mantenimiento_guardar_v2;

## dbo.sp_vx_planta_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(20); @nombre NVARCHAR(100) = NULL; @ciudad NVARCHAR(80) = NULL; @zona_horaria VARCHAR(40) = NULL; @moneda CHAR(3) = NULL; @opera_24_7 BIT = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de una planta. Solo ADMINISTRADOR (50403). Clave @codigo. Al crear, @nombre obligatorio (50400); en edicion NULL conserva. Sin cambio: cambio = 0 y no audita. Audita PLANTA_GUARDAR (entidad Plantas).
- CAMBIOS DE FIRMA: se QUITA @descripcion (v2.Plantas no tiene esa columna). @activo se conserva y mapea a Plantas.activa. v2.Plantas no tiene valores por omision: al crear, zona_horaria = 'America/Bogota', moneda = 'COP', opera_24_7 = 1 si no se envian. Llave: planta_id guid -> planta_num (TINYINT).
-   Salida: planta_codigo, planta_num, nombre, ciudad, zona_horaria, moneda, opera_24_7, activo, creado, cambio.

## dbo.sp_vx_postura_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @equipo_codigo VARCHAR(30); @postura VARCHAR(9) = NULL; @angulo_max_gr TINYINT = NULL; @inicio DATETIME2(0) = NULL; @fin DATETIME2(0) = NULL; @motivo NVARCHAR(300) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Registra un evento de postura de un CERO (ACOSTADO o INCLINADO) segun la baliza: ahora es una fila de v2.Eventos con tipo POSTURA
- (equipo_num, instante = inicio, fin, postura, angulo_max_gr; inversor_num NULL, como pide el CHECK). Misma logica y errores (50400/50403/50404).
-   Abrir: @postura + @angulo_max_gr + @inicio; @fin NULL deja abierto y cierra (fin = @inicio) el evento POSTURA abierto anterior del CERO.
-   Cerrar: @postura NULL y @fin dado cierra el evento abierto. Solo ADMINISTRADOR. Audita POSTURA_REGISTRAR (entidad Eventos).
- FIRMA: igual (@equipo_codigo sigue siendo el codigo). Devuelve las mismas columnas; postura_id = v2.Eventos.evento_id (id nuevo, sigue el rango existente).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_postura_registrar_v2;

## dbo.sp_vx_precio_producto_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @calidad VARCHAR(30); @desde DATE; @cop_m2 DECIMAL(12, 2); @fuente NVARCHAR(300); @planta_num TINYINT = NULL; @producto_id INT = NULL; @formato_id INT = NULL; @hasta DATE = NULL; @es_estimado BIT = 1; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Guarda el precio de venta del m2 (sin IVA) por producto x formato x calidad con vigencia. Misma logica y errores (50400 / 50403 / 50409).
- CAMBIO DE FIRMA (guid -> numero): @planta_id UNIQUEIDENTIFIER = NULL -> @planta_num TINYINT = NULL.
-   DECISION: v2.PreciosProducto.planta_num es NOT NULL (ya no existe el precio «general» sin planta). @planta_num NULL = la planta activa unica;
-   si hay mas de una planta activa y no llega @planta_num -> 50400. Producto y formato NULL siguen significando «todos».
- CAMBIOS: dbo.CatalogosValores (valor_id) -> v2.Catalogos (catalogo_id, catalogo = 'CALIDAD_PRODUCTO'); calidad_valor_id -> calidad_catalogo_id;
-   Plantas/ProduccionProductos/ProduccionFormatos -> v2.*. Solo ADMINISTRADOR (dbo.sp_vx_actor_verificar_v2). Auditoria: dbo.sp_vx_auditar_v2 (PRECIO_PRODUCTO_GUARDAR).
- Salida: precio_id, planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_precio_producto_guardar_v2;

## dbo.sp_vx_precio_repuesto_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @repuesto_id SMALLINT; @desde DATE; @cop_unidad DECIMAL(12, 2); @fuente NVARCHAR(300); @planta_num TINYINT = NULL; @hasta DATE = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Guarda el precio de un repuesto (COP por unidad) con vigencia en v2.PreciosRepuesto; la tabla nunca se borra ni se sobrescribe (un valor nuevo cierra el vigente el dia anterior;
- un tramo con @hasta carga historia; traslape = 50409). Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita PRECIO_REPUESTO_GUARDAR. Errores 50400/50403/50404/50409.
- CAMBIOS DE FIRMA: @repuesto_id INT -> SMALLINT (v2.Repuestos; ids nuevos, V057);  @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT (NULL = general).
- Devuelve: precio_id, repuesto_id, planta_num, desde, hasta, cop_unidad, fuente.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_precio_repuesto_guardar_v2;

## dbo.sp_vx_precios_producto_sembrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @motivo NVARCHAR(300); @desde DATE = '2026-07-01'; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Misma logica: siembra PRIMERA y SEGUNDA por producto x formato de v2.ProduccionLotes sin precio vigente. Solo ADMINISTRADOR (50403);
- @motivo 10 a 300 (50400). Audita PRECIO_PRODUCTO_GUARDAR en v2.Auditoria. Devuelve 1 fila: sembrados. Idempotente.
- CAMBIOS: v2.PreciosProducto.planta_num es NOT NULL (la vieja aceptaba planta NULL = general): se siembra para la planta ACTIVA unica (si hay 0 o varias: 50400);
-   calidad_valor_id -> calidad_catalogo_id (v2.Catalogos, catalogo CALIDAD_PRODUCTO). La firma no cambia. REVERSA: DROP PROCEDURE dbo.sp_vx_precios_producto_sembrar_v2;

## dbo.sp_vx_produccion_config_cambiar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @clave VARCHAR(80); @valor NVARCHAR(20); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Umbrales del Programa de produccion (PROD_ESPERA_PAQUETE_MIN, PROD_HUECO_MAX_MIN 1..240; PROD_FORMATO_TOLERANCIA_PCT, PROD_FORMATO_PAQUETES 1..100).
- Solo ADMINISTRADOR (50403); valor entero en rango (50400); clave inexistente 50404. Audita PROD_UMBRAL_CAMBIAR (entidad Parametros) con antes/despues.
- CAMBIOS: ConfiguracionSistema + ParametrosHistorial -> v2.Parametros (una fila abierta por clave). El cambio lo hace dbo.sp_vx_parametro_guardar_v2 (cierra la vigencia y abre otra)
-   con @sin_auditoria = 1; la auditoria PROD_UMBRAL_CAMBIAR la escribe este procedimiento. Firma igual. Requiere R__sp_vx_parametro_guardar_v2.sql.

## dbo.sp_vx_produccion_config_leer_v2 (procedure)
- ESCRITA, SIN APLICAR. Lee los 4 umbrales PROD_* de la fila GLOBAL abierta de v2.Parametros. Mismas columnas: clave, valor, descripcion, actualizado_en
- (= vigente_desde), actualizado_por (username de cambiado_por). Solo lectura. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_config_leer_v2;

## dbo.sp_vx_produccion_corte_mes_v2 (procedure)
- Parámetros: @mes DATE; @instante DATETIME2(3) = NULL; @devolver BIT = 1
- ESCRITA, SIN APLICAR. Corte de produccion de un mes, exacto y sin prorrateo (mes de corte: 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente). Misma logica y parametros
- (@mes, @instante, @devolver). Piezas solo del nodo de la caja con sensor_piezas = 1 (v2.LecturasNodo5min, instante > ini y <= fin) x area_m2; kWh de los CEROS por equipo;
- costo = kWh x tarifa UNICA vigente de la planta del sistema.
- CAMBIOS (ProduccionLoteMes ya NO es tabla: es la vista v2.vw_ProduccionLoteMes, V058):
-   * No se borra ni se rehace ProduccionLoteMes. El resultado por lote x mes (horas, m2, piezas, kwh, costo, desde, hasta, tramos, equipos, ceros...) se calcula en una tabla temporal
-     interna; si quien llama creo antes #corte_mes (lote_id INT, mes DATE, horas DECIMAL(10,2), kwh DECIMAL(12,3), piezas DECIMAL(14,2), m2 DECIMAL(14,4), costo_energia DECIMAL(14,2),
-     desde DATETIME2(3), hasta DATETIME2(3), tramos INT), el procedimiento inserta ahi sus filas (lo usa sp_vx_produccion_lote_cerrar_v2). Con @devolver = 1 las devuelve (linea = Sistemas.codigo).
-   * Tablas: ProduccionTramos -> v2.CorridasLote; linea -> sistema_id; CajasInversores/Tomas/Equipos -> v2.Cajas/v2.Inversores/v2.Equipos (llave equipo_num); LecturasPiezasNodo -> v2.LecturasNodo5min;

## dbo.sp_vx_produccion_horas_confirmar_v2 (procedure)
- Parámetros: @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Confirma las horas reales pendientes de las corridas y sella las cerradas. Misma logica, parametro (@instante) y resultado (confirmadas, sellados, ocupado).
- Hora real: primera lectura de 5 min EN MARCHA de un CERO (por sonda, equipo_num) de los inversores de las cajas del sistema, llegada (instante + atraso_min) >= clic; respaldo: hora del clic
- (CLIC) tras PROD_ESPERA_PAQUETE_MIN o si ningun CERO envio datos en CAMBIO_ESTADO_SIN_DATOS_MIN antes. Una sola ejecucion (sp_getapplock). Audita PROD_HORA_CONFIRMAR (AUTOMATICO).
- CAMBIOS: ProduccionTramos -> v2.CorridasLote; linea_id -> sistema_id; CajasInversores/Tomas/LecturasInversor5min(toma_num) -> v2.Cajas/v2.Inversores/v2.LecturasInversor5min(inversor_num);
-   fn_vx_parametro / ConfiguracionSistema -> v2.Parametros (fila GLOBAL vigente en @ahora); fn_vx_modo_demo -> dbo.fn_vx_modo_demo_v2(); auditoria a v2.Auditoria.
-   SELLO: ya no existe ProduccionTramoCajas (sin tabla): se sellan los totales y el hash en la misma fila de CorridasLote. El hash cubre los datos de la corrida y el desglose por caja de
-   dbo.fn_vx_corrida_cajas_v2 (granularidad diaria): el texto hasheado NO es igual al de la vieja. Al final llama dbo.sp_vx_lotes_vencer_v2 (Produccion, otro agente).
- Requiere dbo.fn_vx_produccion_tramo_resumen_v2, dbo.fn_vx_corrida_cajas_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_horas_confirmar_v2;

## dbo.sp_vx_produccion_lote_accion_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @lote_id INT; @accion VARCHAR(10); @nota NVARCHAR(500); @ip_origen VARCHAR(45) = NULL; @m2_primera DECIMAL(12, 2) = NULL; @m2_segunda DECIMAL(12, 2) = NULL; @m2_rotura DECIMAL(12, 2) = NULL; @m2_tercera DECIMAL(12, 2) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Maquina de estados del lote (INICIAR, DETENER, REANUDAR, FINALIZAR, CANCELAR). Mismas reglas, errores (50400/50403/50404/50409), parametros y resultado
- (lote_id, codigo, estado, tramo_id, tramo_numero, m2_tramo_id). Solo ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita PROD_<accion> con antes/despues y la nota.
- CAMBIOS: ProduccionLotes/ProduccionTramos -> v2.ProduccionLotes/v2.CorridasLote (linea y linea_id -> sistema_id; la corrida ya no guarda la copia `linea`).
-   Los m2 (antes INSERT en ProduccionTramoM2, solo una vez) pasan a UPDATE de m2_* de la misma corrida: "ya guardados" = m2_guardado_en NOT NULL (50409). Auditoria a v2.Auditoria
-   (entidad ProduccionLotes, id = codigo del lote). Firma igual. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lote_accion_v2;

## dbo.sp_vx_produccion_lote_cerrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @lote_id INT; @m2_censado_primera DECIMAL(12, 2); @m2_censado_segunda DECIMAL(12, 2); @m2_censado_rotura DECIMAL(12, 2); @m2_censado_tercera DECIMAL(12, 2) = NULL; @nota NVARCHAR(500) = NULL; @corrige_motivo NVARCHAR(300) = NULL; @ip_origen VARCHAR(45) = NULL; @m2_digitado_primera DECIMAL(12, 2) = NULL; @m2_digitado_segunda DECIMAL(12, 2) = NULL; @m2_digitado_rotura DECIMAL(12, 2) = NULL; @m2_digitado_tercera DECIMAL(12, 2) = NULL; @instante DATETIME2(3) = NULL; @fin_real DATETIME2(3) = NULL; @fuente VARCHAR(9) = 'DIGITADO'
- ESCRITA, SIN APLICAR. Cierre de un lote TERMINADO (m2 censados y digitados, kWh de los CEROS, horas de marcha, CEROS usados; ProduccionLoteCierre inmutable, correccion = version nueva).
- Mismos parametros, reglas, errores (50400/50403/50404/50409) y 4 resultados. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita PROD_LOTE_CERRAR. Con @fin_real: cierra la corrida abierta,
- la sella (sp_vx_produccion_horas_confirmar_v2), pasa el lote a TERMINADO y deja las fechas en v2.HistorialPlanes (tipo LOTE).
- CAMBIOS: tablas -> v2 (ProduccionTramos+TramoM2 -> CorridasLote; ProduccionLoteFechas -> HistorialPlanes tipo LOTE; CompilacionesMensuales -> v2.ArchivosDetalle tipo COMPILACION;
-   ProduccionLoteEquipo sin equipo_id guid); linea_id -> sistema_id; modo demo -> dbo.fn_vx_modo_demo_v2(); auditoria -> v2.Auditoria.
-   * ProduccionLoteMes (ya vista): el corte de cada mes se pide a sp_vx_produccion_corte_mes_v2, que entrega sus filas en la tabla temporal #corte_mes creada aqui. kwh_ceros = suma de
-     los kWh del corte del lote (si no hay, la de las corridas); m2_corte_total = suma de m2 del corte; el resultado 3 usa los meses del corte.
-   * Horas de marcha y CEROS usados: exactos por CERO con dbo.fn_vx_corrida_ceros_v2 (ventana real de la corrida, recorte de bordes de 5 min); horas_marcha_ceros = seg_marcha / 3600,

## dbo.sp_vx_produccion_lote_detalle_v2 (procedure)
- Parámetros: @lote_id INT; @mes DATE = NULL
- ESCRITA, SIN APLICAR. Detalle de un lote (lote inexistente: 50404). Mismos 6 resultados y orden: 1 cabecera, 2 tramos, 3 cajas, 4 movimientos sin cierre de tramo, 5 recuadros, 6 cierres.
- Parametros iguales (@lote_id, @mes). Solo lectura.
- CAMBIOS: ProduccionTramos + ProduccionTramoM2 -> v2.CorridasLote (m2_primera.., m2_nota, m2_guardado_* en la fila); Lineas -> v2.Sistemas; Usuarios/Auditoria -> v2.
-   Cabecera: linea = Sistemas.numero, linea_id -> sistema_id, linea_codigo = Sistemas.codigo. Resultado 3 (cajas x CERO): cero_codigo, horas, ah, kwh, seg_marcha, arranques y rol_cero salen EXACTOS de dbo.fn_vx_corrida_ceros_v2;
-   piezas, m2, perdida y obstruido_s por caja (diarios) de fn_vx_corrida_cajas_v2. Requiere fn_vx_corrida_ceros_v2, fn_vx_lote_condicion_v2,
-   fn_vx_produccion_tramo_resumen_v2, fn_vx_corrida_cajas_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lote_detalle_v2;

## dbo.sp_vx_produccion_lotes_listar_v2 (procedure)
- Parámetros: @linea TINYINT = NULL; @estado VARCHAR(12) = NULL; @sistema_id SMALLINT = NULL; @programa_id INT = NULL; @mes DATE = NULL
- ESCRITA, SIN APLICAR. Tabla principal y recuadros del Programa de produccion (mismos 2 resultados y columnas, solo lectura).
- CAMBIOS DE FIRMA: @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. @linea TINYINT sigue (= v2.Sistemas.numero; v2.ProduccionLotes ya no guarda la copia `linea`).
-   Columnas del resultado 1: linea = Sistemas.numero; linea_id -> sistema_id; linea_codigo = Sistemas.codigo. m2 por calidad salen de v2.CorridasLote (ya no hay ProduccionTramoM2).
- Requiere dbo.fn_vx_lote_condicion_v2 y dbo.fn_vx_produccion_tramo_resumen_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lotes_listar_v2;

## dbo.sp_vx_produccion_m2_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @tramo_id INT; @m2_primera DECIMAL(12, 2); @m2_segunda DECIMAL(12, 2); @m2_rotura DECIMAL(12, 2); @nota NVARCHAR(500); @ip_origen VARCHAR(45) = NULL; @m2_tercera DECIMAL(12, 2) = NULL
- ESCRITA, SIN APLICAR. Guarda los m2 de primera, segunda y rotura de una corrida CERRADA. Se escriben una sola vez (50409 si ya estan); nota 10 a 500; valores >= 0; tercera > 0 se rechaza.
- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Corrida inexistente 50404. Audita PROD_M2_GUARDAR. Devuelve la fila guardada (mismas columnas).
- CAMBIOS: ProduccionTramos + ProduccionTramoM2 -> v2.CorridasLote (m2_primera, m2_segunda, m2_tercera, m2_rotura, m2_nota, m2_guardado_por, m2_guardado_en en la misma fila):
-   "ya guardado" = m2_guardado_en NOT NULL, y el INSERT pasa a UPDATE de esa fila. Firma igual (@tramo_id INT). REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_m2_guardar_v2;

## dbo.sp_vx_produccion_programa_cargar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @filas NVARCHAR(MAX); @confirmar BIT = 0; @ip_origen VARCHAR(45) = NULL; @planta_num TINYINT = NULL; @mes DATE = NULL; @fecha_lanzamiento DATE = NULL; @turnos_dia TINYINT = NULL; @horas_turno TINYINT = NULL; @rendimiento_pct DECIMAL(5, 2) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Carga del programa de produccion pegado desde Excel (@filas JSON). Misma logica, reglas de rechazo/aviso, maximo 500 filas, vista previa (@confirmar = 0) y
- carga atomica (@confirmar = 1); codigo L{linea}-{aamm}-{nn}; mismos 2 resultados. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Audita PROD_PROGRAMA_CARGAR.
- CAMBIOS DE FIRMA: @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT. Resultado 1: planta_id -> planta_num. Resultado 2: linea_id -> sistema_id (linea = Sistemas.numero; linea_codigo = codigo).
-   * Linea = v2.Sistemas de las secciones de la planta (por codigo o numero). Duracion: dbo.fn_vx_produccion_duracion_h_v2.
-   * Consecutivo: la tabla ProduccionLoteConsecutivo es ahora la SEQUENCE v2.ProduccionLoteConsecutivo. La vista previa lee el siguiente valor sin consumirlo; la carga reserva el rango
-     con sys.sp_sequence_get_range, serializada con sp_getapplock (antes lo hacia el UPDLOCK de la fila). DUDA DE DISENO: una SEQUENCE no revierte en ROLLBACK, asi que una carga que
-     falle despues de reservar deja un hueco en `numero` (antes no habia huecos). Los codigos por linea y mes se calculan de los lotes existentes: no tienen huecos.
-   * carga_id (guid) desaparecio de ProduccionLotes: la auditoria usa entidad ProgramasMensuales con el programa_id. origen_lote toma su DEFAULT ('PROGRAMA').

## dbo.sp_vx_programa_modificar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @programa_id INT; @motivo NVARCHAR(300); @cambios NVARCHAR(MAX) = NULL; @ip_origen VARCHAR(45) = NULL; @fecha_lanzamiento DATE = NULL; @turnos_dia TINYINT = NULL; @horas_turno TINYINT = NULL; @rendimiento_pct DECIMAL(5, 2) = NULL; @instante DATETIME2(3) = NULL; @agregar NVARCHAR(MAX) = NULL
- ESCRITA, SIN APLICAR. Edicion reautenticada de un programa mensual CONFIRMADO (@cambios JSON por lote, @agregar lotes nuevos, variables del programa). Misma logica, reglas, errores
- (50400/50403/50404/50409), parametros y resultado (lote_id, codigo, cambiados, hist_id). Solo ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita PROD_PROGRAMA_MODIFICAR.
- CAMBIOS: ProgramaMensualHistorial -> v2.HistorialPlanes tipo PROGRAMA (hist_id BIGINT IDENTITY; el hash sigue siendo el mismo texto); ProduccionLoteFechas -> HistorialPlanes tipo LOTE
-   (INICIO_VIGENTE / FIN_VIGENTE al reprogramar); Lineas -> v2.Sistemas (linea del cambio = codigo o numero, dentro de las secciones de la planta); planta_id guid -> planta_num (se toma del programa);
-   ArchivosMensuales (mes archivado) -> v2.ArchivosDetalle (tipo distinto de COMPILACION); numero de lote nuevo = rango de la SEQUENCE v2.ProduccionLoteConsecutivo (sp_sequence_get_range, bajo
-   sp_getapplock; DUDA DE DISENO: la SEQUENCE no revierte en ROLLBACK, puede dejar huecos en `numero`); carga_id ya no existe; origen_lote = DEFAULT 'PROGRAMA'; fn_vx_produccion_duracion_h_v2.
-   La firma no cambia. Mantiene SESSION_CONTEXT 'vx_programa_modificar' = 1 durante la edicion: el trigger v2 de plan inmutable (TR_ProdLotes_plan_inmutable_v2, otro agente) debe leer la misma llave.
- HUECOS DE LA SEQUENCE: aceptados por el orquestador (12/12/2026); el codigo visible L{linea}-{aamm}-{nn} no tiene huecos.

## dbo.sp_vx_punto_acceso_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @nombre VARCHAR(20); @planta_codigo VARCHAR(20) = NULL; @bssid VARCHAR(17) = NULL; @lado_codigo VARCHAR(30) = NULL; @referencia NVARCHAR(200) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un punto de acceso Wi-Fi (v2.PuntosAcceso). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @nombre). @bssid 12 hex con o sin separadores (50409 si lo usa otro). @lado_codigo = Catalogos LADO_PLANTA (se guarda el codigo en PuntosAcceso.lado). NULL conserva. Sin cambio: cambio = 0. Audita PUNTO_ACCESO_GUARDAR.
- CAMBIOS: planta_id guid -> planta_num (interno; la firma sigue con @planta_codigo); lado_valor_id -> lado (codigo). Firma y salida iguales (ap_id SMALLINT en ambos).
- Requiere R__fn_vx_planta_id_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_punto_acceso_guardar_v2;

## dbo.sp_vx_purga_ejecutar_v2 (procedure)
- Parámetros: @lote_filas INT = 20000; @forzar BIT = 0; @max_meses INT = NULL; @mes DATE = NULL; @planta_num TINYINT = NULL
- Version _v2 de sp_vx_purga_ejecutar: purga el detalle de 5 min de meses ARCHIVADOS (con archivo, copias verificadas y filas que coinciden). Solo la llama el backend.
- Mismos parametros (@lote_filas 1000..200000, @forzar, @max_meses, @mes) y misma regla de umbral/meta (retencion_umbral_pct y retencion_meta_pct de v2.Parametros). Mismo resultado:
-   resultado ('OK'|'OMITIDA'), meses_purgados, filas_purgadas, porcentaje_antes, porcentaje_despues, duracion_ms, mensaje, meses_omitidos.
- CAMBIOS: borra v2.LecturasInversor5min, v2.LecturasNodo5min y v2.BloquesEstado (clase 'R', por inicio): las 3 de dbo.fn_vx_detalle_filas_mes_v2. YA NO EXISTEN Mediciones, LecturasInversorExtra,
-   EstadoRegistros ni ResumenMedicionHora, ni FKs (MedicionesModificacion/ConflictosAdquisicion): no se conserva ninguna fila. El mes es la fila COMPILACION de v2.ArchivosDetalle; las copias
-   son columnas de cada archivo DATOS_5MIN. v2.ResumenDiario* NO se toca (queda para siempre). El historial va a v2.TareasProgramadas (tipo PURGAR). Si un trigger de estados marca equipos
-   como "pendientes desde" el mes borrado, en el mismo lote se restablece calculo_pendiente_desde / calculo_version de v2.Equipos (como hacia con EstadoCalculo).
- Audita PURGA_MEDICIONES (accion conservada, entidad 'Lecturas'). @planta_num NULL = unica planta. Re-ejecutable.

## dbo.sp_vx_registrar_intervencion_v2 (procedure)
- Parámetros: @equipo_num SMALLINT; @motor_id SMALLINT = NULL; @tipo_mantenimiento VARCHAR(20); @subtipo VARCHAR(50) = NULL; @fecha_inicio DATETIME2(3); @fecha_fin DATETIME2(3) = NULL; @registrado_por UNIQUEIDENTIFIER; @motivo NVARCHAR(500); @hallazgos NVARCHAR(2000) = NULL; @acciones NVARCHAR(2000) = NULL; @reinicia_ciclo BIT = 0; @clase VARCHAR(12) = NULL; @prioridad VARCHAR(6) = 'NORMAL'; @numero_sap VARCHAR(20) = NULL; @estado VARCHAR(16) = NULL; @ubicacion_id SMALLINT = NULL; @repuesto_id SMALLINT = NULL; @causa_id SMALLINT = NULL; @paro_id BIGINT = NULL; @retirado_en DATETIME2(0) = NULL; @llegada_lugar_en DATETIME2(0) = NULL; @regreso_en DATETIME2(0) = NULL; @trabajo_min INT = NULL; @espera_repuesto_min INT = NULL; @es_retroactivo BIT = NULL; @origen VARCHAR(10) = 'MANUAL'; @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Registra una intervencion como ORDEN en v2.Intervenciones. Misma logica (retroactivo permitido y auditado, clase/estado deducidos, ciclo del motor, apagar
- «revisar antes de usar») y errores (50400/50403/50404/50409). Audita REGISTRAR_INTERVENCION.
- CAMBIOS DE FIRMA: @equipo_id -> @equipo_num SMALLINT;  @motor_id UNIQUEIDENTIFIER -> SMALLINT;  @lugar_id INT -> @ubicacion_id SMALLINT (Lugares -> Ubicaciones);
-   @tipo_componente_id -> @repuesto_id SMALLINT (TiposComponente -> Repuestos);  QUITADO @autorizacion_id (VERTEX mide, no autoriza: AutorizacionesOperacion eliminada).
-   @paro_id BIGINT igual; se enlaza v2.Paros.intervencion_num.
- Cambios internos: el ultimo dato del equipo sale solo de v2.LecturasInversor5min (dbo.Mediciones no existe en v2; el filtro por motor de la vieja se pierde);
-   el ciclo del motor es v2.CiclosMotor clase 'C' (ciclo, inicio, fin; intervencion_num en vez de reiniciado_por). Columnas nuevas de v2.Intervenciones que aqui quedan NULL:
-   especialidad, fecha_sugerida_vertex, horas_reales_al_ejecutar, condicion.

## dbo.sp_vx_repuesto_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30) = NULL; @repuesto_id SMALLINT = NULL; @nombre NVARCHAR(150) = NULL; @generico VARCHAR(30) = NULL; @unidad VARCHAR(6) = NULL; @grupo_equipo VARCHAR(30) = NULL; @tipo_equipo_num SMALLINT = NULL; @es_serializado BIT = NULL; @codigo_sap VARCHAR(20) = NULL; @activo BIT = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Crea o edita un repuesto del catalogo v2.Repuestos (sin precio: va en PreciosRepuesto). Misma logica y errores (50400/50403/50404). Solo ADMINISTRADOR. Audita REPUESTO_GUARDAR.
-   @repuesto_id (edita) o @codigo (busca; si no existe, crea con @nombre obligatorio). NULL = sin cambio al editar. Devuelve la fila y `creado`.
- CAMBIOS DE FIRMA (TiposComponente y PerfilesEquipo absorbidos en v2.Repuestos / v2.TiposEquipo, V057):
-   @repuesto_id INT -> SMALLINT (v2.Repuestos.repuesto_id NO es IDENTITY: un repuesto nuevo toma MAX + 1 bajo bloqueo).
-   @tipo_componente VARCHAR (codigo de TiposComponente) -> @generico VARCHAR(30): codigo del repuesto generico (el antiguo tipo, otra fila de v2.Repuestos) -> generico_id.
-   @tipo_equipo_id SMALLINT -> @grupo_equipo VARCHAR(30) (CERO | MOTOR_TRAMO_CORREA: el grupo de v2.TiposEquipo).   @perfil_id UNIQUEIDENTIFIER -> @tipo_equipo_num SMALLINT (v2.TiposEquipo).
-   NUEVO @es_serializado BIT.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_repuesto_guardar_v2;

## dbo.sp_vx_restablecer_demo_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER
- ESCRITA, SIN APLICAR. Restablece los datos de uso de la DEMO a lo sembrado: borra las intervenciones NO sembradas (origen <> 'MINADO' y hallazgos no SEED:) con sus personal/repuestos/historial de planes,
- suelta sus referencias (Paros, AsignacionesEquipo) y borra los ciclos de motor (clase C) que nacieron de ellas, reabriendo el ultimo ciclo de cada motor que se quede sin ciclo activo. No toca usuarios, roles,
- secciones, equipos ni variables. Audita RESTABLECER_DEMO.
- Solo con el interruptor demo (dbo.fn_vx_modo_demo_v2() = 1; antes DB_NAME() = 'VERTEX_DEMO'): 50400 si no. Solo ADMINISTRADOR (50403; el permiso DEMO_RESTABLECER viejo no existe en v2).
- QUITADO: AutorizacionesOperacion (eliminada: VERTEX mide, no autoriza), MedicionesModificacion / Mediciones / ResultadosIndividuales (eliminadas; no hay ediciones de lecturas ni resultados que restaurar).
- Firma igual (@usuario_id). Devuelve resultado, timestamp_utc, mensaje. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_restablecer_demo_v2;

## dbo.sp_vx_restauracion_comparar_v2 (procedure)
- Parámetros: @mes DATE; @base_temporal SYSNAME = NULL; @diferencias INT = NULL OUTPUT
- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_restauracion_comparar (la vieja no se toca). Solo lectura.
- Guion de restauracion: compara los totales que se recalculan desde el detalle de 5 min con lo guardado en el resumen diario
- (v2.ResumenDiarioEquipo / v2.ResumenDiarioCaja, que absorbieron a ResumenMensualToma / ResumenMensualNodo) y con la cuenta de filas del archivo.
-   @mes
-   @base_temporal NULL = el detalle que hay en ESTA base (antes de purgar). Si no, el nombre de la base temporal donde el backend reimporto
-     el archivo descomprimido (mismas tablas en su esquema v2: LecturasInversor5min, LecturasNodo5min, BloquesEstado); debe existir y llamarse
-     VERTEX_TEMP* o VERTEX_RESTAURA* (50400 si no). El backend la borra al terminar.
-   @diferencias OUTPUT: filas con diferencia distinta de 0.

## dbo.sp_vx_resumen_diario_control_v2 (procedure)
- Parámetros: @dias int = NULL; @hasta date = NULL; @fallar bit = 0; @diferencias int = NULL OUTPUT
- ESCRITA, SIN APLICAR. Control nocturno: recalcula en memoria los dias UTC [@desde, @hasta] desde el detalle de 5 min y los compara
- con v2.ResumenDiarioEquipo y v2.ResumenDiarioCaja. Solo se comparan los dias que todavia tienen detalle (un dia purgado no se
- compara). No modifica nada.
-   @dias    NULL = ConfiguracionSistema RESUMEN_CONTROL_DIAS (7).
-   @hasta   NULL = ayer (UTC); el dia en curso se excluye (cambia cada 5 min).
-   @fallar  1 = si hay diferencias, THROW 50775 (la tarea programada queda en ERROR y el administrador lo ve);
-            0 (por defecto) = solo devuelve las diferencias.
-   @diferencias OUTPUT  numero de diferencias.

## dbo.sp_vx_resumen_diario_recalcular_v2 (procedure)
- Parámetros: @desde date = NULL; @hasta date = NULL; @lote_dias int = 7
- ESCRITA, SIN APLICAR. Recalcula v2.ResumenDiarioEquipo y v2.ResumenDiarioCaja para los dias UTC [@desde, @hasta].
-   @desde  NULL = ultimos N dias terminando en @hasta (N = ConfiguracionSistema RESUMEN_DIAS_RECALCULO, por defecto 3, hoy incluido).
-   @hasta  NULL = hoy (UTC). Nunca pasa de hoy.
-   @lote_dias  dias por transaccion (1..60, por defecto 7): el llenado inicial no deja un registro de transacciones enorme.
- Idempotente: por lote DELETE + INSERT dentro de una transaccion, SOLO de los dias que todavia tienen detalle de 5 min
-   (un dia cuyo detalle ya se purgo conserva su resumen intacto: no se borra nada que no se pueda recalcular).
- Lo llama la tarea programada (cada 5 min el dia en curso; de noche los ultimos 3 dias) y V078 (llenado inicial).
- Devuelve 1 fila: desde, hasta, dias_con_detalle, filas_equipo, filas_caja, duracion_ms.

## dbo.sp_vx_resumen_estados_cache_v2 (procedure)
- Parámetros: @equipo_codigo VARCHAR(30); @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL; @dias INT = NULL; @detalle BIT = 0; @ciclos BIT = 0
- ESCRITA, SIN APLICAR. Mismos parametros, columnas, tipos y orden que dbo.sp_vx_resumen_estados_v2, leidos de la cache (v2.BloquesEstado + v2.CiclosMotor) en vez de
- clasificar las lecturas en cada consulta. Numeros de ciclo relativos (1 = el ciclo que contiene el inicio del periodo); 'completo' = lo cierra un ciclo posterior.
- MAPEO: EstadoTramos -> v2.BloquesEstado clase 'T' (inicio, fin, ciclo, bloque, segmento, regla, registros, marcas); EstadoRegistros -> clase 'R' (inicio = event_time,
-   reg_enc, reg_enc_marca, marca, sin_dato); EstadoCiclos -> v2.CiclosMotor clase 'E' (ciclo, inicio, ultimo_registro, evento_desde, primera_marca);
-   EstadoCalculo -> v2.Equipos.calculo_ultimo / calculo_pendiente_desde / calculo_version.
- CAMBIOS: el equipo se pide por codigo (igual); ya no hay EstadoCalculo.ultimo_segmento ni primer_registro ni huella de parametros: el estado_actual sale del ultimo
-   bloque T con inicio <= @hasta y la cache se considera al dia si calculo_pendiente_desde IS NULL y calculo_ultimo = ultimo registro del equipo
-   (calculo_version no se compara: ver duda de diseno en el informe). Si no esta al dia llama a dbo.sp_vx_estados_recalcular_v2 @equipo_num (NO ESCRITO en este encargo: la

## dbo.sp_vx_resumen_estados_sin_lecturas_v2 (procedure)
- Parámetros: @equipo_num SMALLINT; @equipo_codigo VARCHAR(30); @desde DATETIME2(3); @hasta DATETIME2(3); @detalle BIT = 0; @ciclos BIT = 0
- Auxiliar de sp_vx_resumen_estados(_cache): el equipo NO tiene lecturas de CORRIENTE_MOTOR / ESTADO_MOTOR pero se pidio [@desde, @hasta].
- Misma logica y MISMOS conjuntos y columnas que la version vieja (1 resumen, 2 ciclos, 3 mantenimientos, 4 bloques si @detalle, 5 y 6 si @ciclos).
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT (v2.Equipos.equipo_num). @equipo_codigo se conserva (solo rotula).
- DEPENDENCIA DIA 3: IntervencionesMantenimiento -> v2.Intervenciones (ESQUEMA_67_TABLAS.md), aun NO creada. Se asumen conservadas las columnas
-   equipo_num (antes equipo_id guid), fecha_inicio, fecha_fin y reinicia_ciclo. La tabla se resuelve al ejecutar (resolucion diferida):
-   el procedimiento compila ahora; verificar nombres de columna cuando exista la migracion de Mantenimiento.
- Temporales -> variables de tabla (tempdb Modern_Spanish_CI_AS vs base Latin1_General_CI_AS). Re-ejecutable (CREATE OR ALTER).

## dbo.sp_vx_resumen_estados_v2 (procedure)
- Parámetros: @equipo_codigo VARCHAR(30); @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL; @dias INT = NULL; @detalle BIT = 0; @ciclos BIT = 0
- ESCRITA, SIN APLICAR. Minutos por estado (ENCENDIDO / APAGADO / EVENTO / SIN_SENAL / MANTENIMIENTO) de un equipo en un periodo, calculados desde las lecturas.
- MISMA LOGICA (registro = instante; el tiempo hasta el siguiente registro se asigna al primero; hueco > TOLERANCIA_HUECO_MIN = SIN_SENAL sin reiniciar el ciclo;
- MANTENIMIENTO solo donde una intervencion cubre el tramo y el ciclo se reinicia con reinicia_ciclo = 1; corriente 0 = CORRIENTE_MOTOR <= CORRIENTE_CERO_MAX o, sin
- corriente, ESTADO_MOTOR = 0; marca = variable habilitada fuera de umbral; ciclo con > PORCENTAJE_EVENTO de registros encendidos con marca = EVENTO;
- postura ACOSTADO tambien marca). Mismos parametros, 6 resultados y columnas.
- CAMBIOS v2: lecturas directas de v2.LecturasInversor5min por equipo_num (ya no existen Mediciones ni dbo.fn_vx_lecturas_equipo): CORRIENTE_MOTOR = corr_prom_ca * escala de
-   v2.Variables; ESTADO_MOTOR = (seg_marcha > 0); varias lecturas del mismo instante (CERO doble) = MAX, como el GROUP BY viejo. Parametros: v2.Parametros (EQUIPO con
-   ambito_id = equipo_num en texto, luego GLOBAL). Umbrales: v2.Umbrales (INVERSOR, MODELO) y, sin fila, v2.Variables.ajustes (JSON UMBRAL_MAX / UMBRAL_MIN / HABILITADO), por SQL

## dbo.sp_vx_retencion_umbral_guardar_v2 (procedure)
- Parámetros: @umbral_pct INT = NULL; @usuario_id UNIQUEIDENTIFIER; @motivo NVARCHAR(400); @ip_origen VARCHAR(45) = NULL
- Version _v2 de sp_vx_retencion_umbral_guardar. Cambia el umbral de purga (parametro GLOBAL 'retencion_umbral_pct' de v2.Parametros).
-   @umbral_pct NULL = "nunca" (se guarda vacio ''); si no, entero 50..95 (50400). @motivo obligatorio, 10 a 400 (50400).
-   Solo ADMINISTRADOR (50403). Audita RETENCION_UMBRAL_CAMBIAR en v2.Auditoria (entidad nueva 'Parametros') con antes y despues.
- CORRIGE el defecto del original: este ya no consulta OBJECT_ID('dbo.ParametrosHistorial') (tras fusionar tablas devolvia NULL y
-   omitia el historial sin error). Aqui el historial ES la tabla: si el valor cambia se cierra la fila abierta y se abre otra con
-   valor_anterior, quien y motivo; la fila abierta falta = THROW 50404 (nada se omite en silencio).
- Devuelve 1 fila: umbral_pct (NULL = nunca), actualizado_en, actualizado_por.
- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.

## dbo.sp_vx_revision_confirmar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @equipo_num SMALLINT; @nota NVARCHAR(500); @ip_origen VARCHAR(45) = NULL; @instante DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. «Confirmar revision»: apaga v2.Equipos.revisar_antes_uso (y revisar_desde) sin abrir una orden. Exige @nota (10+ caracteres).
- Cierra la advertencia POSIBLE_SEDIMENTACION abierta del equipo en v2.CambiosEstado (CERRADO por el USUARIO). v2.Equipos ya no guarda revisar_cambio_id:
-   la advertencia se localiza por equipo_num + advertencia_valor_id (catalogo ADVERTENCIA / POSIBLE_SEDIMENTACION) + estado <> CERRADO.
- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Devuelve: equipo_num (antes equipo_id), codigo, revisar_antes_uso, cambio_cerrado.
- Errores: 50400, 50403, 50404 (equipo), 50409 (marca ya apagada). Roles como paro_clasificar. Audita REVISION_CONFIRMAR.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_revision_confirmar_v2;

## dbo.sp_vx_sesion_resolver_v2 (procedure)
- Parámetros: @sesion_id BIGINT; @accion VARCHAR(10); @usuario_id UNIQUEIDENTIFIER; @equipo_codigo VARCHAR(30) = NULL; @causa_id SMALLINT = NULL; @nota NVARCHAR(300) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Resuelve una sesion de marcha (Bandeja). Solo ADMINISTRADOR (50403). @accion ASOCIAR | DESCARTAR | CAUSA. Misma logica y errores.
- Cambios v2: SesionesMarcha.toma_num -> inversor_num; EquiposCero/Equipos -> v2.Equipos (tipo_equipo_num 1 CERO_DOBLE o 2 CERO_SIMPLE, por codigo);
-   sonda del CERO -> v2.AsignacionesEquipo (objeto = 'sonda'); las ventanas de v2.LecturasInversor5min del inversor dentro de la sesion reciben el equipo_num.
-   Mes purgado: dbo.CompilacionesMensuales (purgado_utc) -> v2.ArchivosDetalle (tabla del dia 3). SUPUESTO A CONFIRMAR: columnas `mes` (date, dia 1) y
-   `purgado_utc` (no nulo = detalle purgado). Si el esquema final usa otros nombres, cambiar solo el EXISTS marcado.
- FIRMA: igual (@usuario_id sigue siendo guid de usuario). La salida cambia: toma_num -> inversor_num.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sesion_resolver_v2;

## dbo.sp_vx_sesiones_revisar_v2 (procedure)
- Parámetros: @desde DATETIME2(0) = NULL; @hasta DATETIME2(0) = NULL; @inversor_num SMALLINT = NULL
- ESCRITA, SIN APLICAR. Abre, actualiza, cierra y asigna las sesiones de marcha (v2.SesionesMarcha) desde v2.LecturasInversor5min. Misma logica
- (rachas con seg_marcha > 0, corte por ventana sin marcha, hueco > TOLERANCIA_HUECO_MIN o cambio de CERO; cierres PARADA/FALLA/SIN_SENAL/CORTE/DESCONEXION;
- dueno = equipo_num de las ventanas, que viene de la sonda; cerrada con equipo = ASIGNADA, sin equipo = HUERFANA). Incremental e idempotente.
- CAMBIOS: llave toma_num -> inversor_num (el inversor_num FISICO viejo ya no existe; v2.LecturasInversor5min y v2.SesionesMarcha usan inversor_num);
-   FIRMA: @toma_num -> @inversor_num SMALLINT. Parametro TOLERANCIA_HUECO_MIN (GLOBAL) y su historia salen de v2.Parametros (vigente_desde / vigente_hasta).
-   CORTE: dbo.InterrupcionesEnergiaRed -> v2.EventosRed (tipo ENERGIA, clase ENERGIA_PLANTA / ENERGIA_CAJA; alcance PLANTA, o caja_num / sistema_id de la caja).
-   REGLA DEL USUARIO (V055): motor_id = el del movimiento vigente del inversor al inicio (v2.MovimientosEquipo.motor_id; sirve tambien en CERO doble);
-   rol_cero = codigo de la funcion de ese motor (BOMBA / AGITADOR, v2.Motores -> v2.FuncionesMotor); sonda_id = sonda del MISMO equipo y de ESA funcion en

## dbo.sp_vx_sonda_asignar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16); @equipo_codigo VARCHAR(30); @motivo NVARCHAR(300); @confirmar_traslado BIT = 0; @ip_origen VARCHAR(45) = NULL; @funcion_codigo VARCHAR(20) = NULL; @desde DATETIME2(3) = NULL
- ESCRITA, SIN APLICAR. Asigna una sonda a un CERO y a una FUNCION de motor (v2.AsignacionesEquipo, objeto sonda): cierra la asignacion anterior de la sonda y la del CERO para esa funcion
- y abre la nueva (sin traslape). Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda o CERO inexistente: 50404; sonda de baja: 50400.
- Si la sonda esta abierta en OTRO CERO y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION...'. Si el CERO ya tiene otra sonda en esa funcion, esa se cierra (reemplazo).
- Si ya esta abierta en ese CERO y funcion: cambio = 0. @desde (NULL = ahora UTC): no futuro ni solapado (50400). Audita SONDA_ASIGNAR.
- REGLA DEL USUARIO (funcion de la sonda): sale de la funcion del MOTOR CONECTADO A SU INVERSOR, o sea de v2.MovimientosEquipo.motor_id del movimiento vigente del CERO en un inversor.
-   @funcion_codigo (opcional) manda si se indica (debe existir para el tipo del equipo, 50404). Sin @funcion_codigo: el motor de los movimientos vigentes con inversor; si ninguno trae motor
-   (banco o sin resolver), el unico motor montado (AsignacionesEquipo objeto motor vigente); si hay varias funciones posibles o ninguna: 50400 pidiendo @funcion_codigo.
-   (El viejo, sin motor unico, elegia la primera funcion activa del tipo: ya no se adivina.)

## dbo.sp_vx_sonda_baja_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Da de baja una sonda: estado 'baja' (baja_en, baja_motivo, baja_por) y cierra su asignacion abierta en v2.AsignacionesEquipo. La fila nunca se borra.
- Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda inexistente: 50404. Ya de baja: cambio = 0. Audita SONDA_BAJA. Devuelve: rom, cambio, cero_anterior.
- CAMBIOS: AsignacionSondaCero -> v2.AsignacionesEquipo (objeto sonda); Sondas -> v2.Sondas (sonda_id SMALLINT, huella_64). Misma firma. La asignacion se cierra en el instante actual
-   (o 1 ms despues de su inicio si empezara en el futuro, por CHECK hasta > desde).
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_baja_v2;

## dbo.sp_vx_sonda_desasignar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16); @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Cierra la asignacion abierta de una sonda en v2.AsignacionesEquipo. La sonda sigue activa. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400).
- Sonda inexistente: 50404. Sin asignacion abierta: cambio = 0. Audita SONDA_DESASIGNAR. Devuelve: rom, cambio, cero_anterior.
- CAMBIOS: AsignacionSondaCero -> v2.AsignacionesEquipo (objeto sonda); Sondas -> v2.Sondas (sonda_id SMALLINT, huella_64). Misma firma.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_desasignar_v2;

## dbo.sp_vx_sonda_editar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16); @alias NVARCHAR(100) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Edita el alias de una sonda (el ROM no cambia). Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda inexistente: 50404. De baja: 50400.
- Alias igual al actual (NULL = vacio): cambio = 0 y no audita. Audita SONDA_EDITAR. Devuelve: rom, alias, estado, cambio.
- CAMBIOS: Sondas.sonda_id/rom -> v2.Sondas (sonda_id SMALLINT, huella_64 = rom en hex); misma firma. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_editar_v2;

## dbo.sp_vx_sonda_historial_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16)
- ESCRITA, SIN APLICAR. Historial de asignaciones de una sonda (v2.AsignacionesEquipo, objeto sonda), de la mas reciente a la mas antigua. Solo lectura. Sonda inexistente: 50404; rom no valido: 50400.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (solo tramos de equipos de las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area nada).
-   @rom (16 hex) se busca en v2.Sondas.huella_64. Usuarios -> v2.Usuarios. Resultado igual: rom, cero, desde, hasta, motivo, usuario, funcion.

## dbo.sp_vx_sonda_registrar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @rom VARCHAR(16); @alias NVARCHAR(100) = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Registra una sonda nueva en v2.Sondas. @rom = 16 hex de la DS18B20 (se guarda como v2.Sondas.huella_64 BIGINT UNIQUE). Solo ADMINISTRADOR (50403).
- Errores: 50403 sin permiso, 50400 ROM invalido, 50409 ya registrada. Audita SONDA_REGISTRAR. sonda_id = MAX + 1 (la tabla no es IDENTITY).
- CAMBIOS: guid -> numero: devuelve sonda_id SMALLINT (antes UNIQUEIDENTIFIER); creada_por -> alta_por, alta_en = ahora UTC. Misma firma de parametros. Auditoria en v2.Auditoria (sp_vx_auditar_v2).
- Devuelve: sonda_id, rom, alias, estado. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_registrar_v2;

## dbo.sp_vx_sondas_listar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @incluir_baja BIT = 1
- ESCRITA, SIN APLICAR. Lista las sondas con su asignacion abierta (v2.AsignacionesEquipo, objeto sonda). Solo lectura. @incluir_baja = 0 oculta las de baja.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (las sondas asignadas, solo si su equipo esta en las secciones que el usuario puede ver; las SIN asignar solo las ve el ADMINISTRADOR;
-   sin area nada). rom: ahora se calcula de v2.Sondas.huella_64 (16 hex, mayusculas); NUEVA columna sonda_id (smallint) al final.
- Resultado: rom, alias, estado, cero, desde, funcion, sonda_id.
- Requiere R__sp_vx_permiso_seccion_verificar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sondas_listar_v2;

## dbo.sp_vx_tarifa_energia_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @desde DATE; @cop_kwh DECIMAL(10, 2); @fuente NVARCHAR(300); @planta_num TINYINT = NULL; @franja VARCHAR(30) = 'UNICA'; @hasta DATE = NULL; @es_estimado BIT = 1; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- Version _v2 de sp_vx_tarifa_energia_guardar. Misma logica (COP/kWh por planta y franja con vigencia; cierra el abierto el dia anterior; traslape 50409; ADMINISTRADOR 50403).
- CAMBIO DE FIRMA: @planta_id (guid) -> @planta_num (tinyint; NULL = la unica planta). Escribe la FORMA TARIFA de v2.CostosUnitarios (franja_catalogo_id, cop_kwh).
- Devuelve 1 fila: costo_id (antes tarifa_id), planta_num, franja_catalogo_id (antes franja_valor_id), desde, hasta, cop_kwh, fuente, es_estimado.
- Audita TARIFA_ENERGIA_GUARDAR (entidad 'CostosUnitarios'). Re-ejecutable.

## dbo.sp_vx_tendencia_variable_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @equipo_codigo VARCHAR(30); @variable_codigo VARCHAR(50); @dias INT = NULL; @desde DATETIME2(3) = NULL; @hasta DATETIME2(3) = NULL; @minutos_punto INT = NULL
- ESCRITA, SIN APLICAR. Tendencia de una variable de un equipo por intervalos (15 min, 1 h, 4 h o 1 dia), solo con el motor encendido. Solo lectura. Misma logica.
- "Encendido": CORRIENTE_MOTOR > CORRIENTE_CERO_MAX (dbo.fn_vx_parametro_v2, ambito EQUIPO = equipo_num en texto, en el instante de la lectura); sin corriente, ESTADO_MOTOR <> 0.
- Periodo: @desde/@hasta, o con @dias los ultimos @dias hasta el ultimo registro del equipo; @hasta se recorta al ultimo registro. Punto automatico: <=2 dias 15 min; <=16 dias 1 h;
-   <=60 dias 4 h; mas 1 dia (alineado a 00:00 UTC). Resultado 1: unidad, fecha_referencia, desde, minutos_punto, umbral_min, umbral_max, umbral_habilitado. Resultado 2: inicio, dia,
-   promedio, minimo, maximo, lecturas, marcas.
- CAMBIOS DE FIRMA: NUEVO primer parametro @actor_id (el equipo debe estar en las secciones que el usuario puede ver; ADMINISTRADOR todos; sin area: no devuelve nada, como equipo inexistente).
- ORIGEN: lecturas de dbo.vw_MedicionesUnificadas_v2 (dbo.fn_vx_lecturas_equipo y Mediciones ya no existen); equipos por v2.Equipos del grupo CERO. Umbral: ConfiguracionVariables -> v2.Variables.ajustes
-   (JSON UMBRAL_MIN / UMBRAL_MAX / HABILITADO) y, si hay fila vigente en v2.Umbrales para el inversor (o su modelo) en el instante de la lectura, esa manda (dbo.fn_vx_umbral ya no existe;

## dbo.sp_vx_tipo_componente_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @nombre NVARCHAR(100) = NULL; @es_serializado BIT = NULL; @tipo_equipo_codigo VARCHAR(30) = NULL; @perfil_codigo VARCHAR(30) = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un tipo de componente (rodamiento, POSTDATA, MOTOR_TRACCION...). En v2 el tipo es una fila de v2.Repuestos (TiposComponente absorbida; mismo repuesto_id que el
- tipo_componente_id viejo). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @nombre obligatorio; repuesto_id nuevo = MAX + 1 (la tabla no es IDENTITY). @motivo obligatorio. Audita TIPO_COMPONENTE_GUARDAR.
- Firma SIN cambios de tipo: @tipo_equipo_codigo es ahora un GRUPO de v2.TiposEquipo.grupo (CERO | MOTOR_TRAMO_CORREA) -> v2.Repuestos.grupo_equipo;
-   @perfil_codigo es un codigo de v2.TiposEquipo.codigo (PerfilesEquipo absorbida) -> v2.Repuestos.tipo_equipo_num. '' quita; NULL conserva.
- Devuelve: repuesto_id (era tipo_componente_id), codigo, nombre, es_serializado, tipo_equipo (grupo), perfil (tipo de equipo), creado, cambio.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_tipo_componente_guardar_v2;

## dbo.sp_vx_tipo_equipo_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(30); @nombre NVARCHAR(100) = NULL; @descripcion NVARCHAR(300) = NULL; @es_movil BIT = NULL; @usa_roles BIT = NULL; @prefijo_codigo VARCHAR(10) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un tipo de equipo. En v2 el TIPO viejo (CERO, MOTOR_TRAMO_CORREA) es el GRUPO de v2.TiposEquipo y cada fila es un perfil (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO).
- Solo ADMINISTRADOR (50403). @codigo = un grupo o un codigo de perfil (su grupo). Propiedades del tipo (es_movil, usa_roles, prefijo_codigo, activo) se aplican a TODOS los perfiles del grupo; @nombre y
-   @descripcion solo a la fila cuyo codigo = @codigo. Codigo nuevo: se crea un perfil con codigo = grupo = @codigo (nombre obligatorio, esperados 0; es_movil/usa_roles 0 si no se envian).
-   NULL conserva. @motivo obligatorio. Nada cambia: cambio = 0. Audita TIPO_EQUIPO_GUARDAR. tipo_equipo_num = MAX + 1 al crear (no es IDENTITY).
- Resultado: una fila por perfil del grupo: tipo_equipo_codigo, tipo_equipo_num, grupo, nombre, es_movil, usa_roles, prefijo_codigo, activo, creado, cambio.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_tipo_equipo_guardar_v2;

## dbo.sp_vx_toma_configurar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @caja_codigo VARCHAR(8); @accion VARCHAR(10); @numero TINYINT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @guardamotor NVARCHAR(100) = NULL
- ESCRITA, SIN APLICAR. En v2 NO hay tabla de tomas: una toma ES un inversor (posicion_en_caja = numero de toma; V050/parte 1). Solo ADMINISTRADOR (50403). @motivo obligatorio. @accion AGREGAR | QUITAR (50400). Caja o toma inexistente 50404.
-   - AGREGAR (@numero obligatorio): reactiva (activo = 1, tiene_toma = 1) el inversor de esa posicion si estaba quitado; si ya estaba activo y llega @guardamotor distinto, lo cambia (audita TOMA_GUARDAMOTOR); si no, cambio = 0. Sin inversor en esa posicion: 50404 (una toma vacia ya no existe: se crea con sp_vx_inversor_registrar_v2).
-   - QUITAR (@numero obligatorio): activo = 0 y tiene_toma = 0 del inversor; si tiene un CERO vigente (MovimientosEquipo.hasta NULL) falla 50409 'TOMA_CON_CERO' (equivale a TOMA_CON_INVERSOR). Ya quitada: cambio = 0.
- CAMBIOS DE FIRMA: @numero ya no es opcional en AGREGAR (no hay «primera toma libre»). @guardamotor -> Inversores.guardamotor (NVARCHAR(100)). Audita TOMA_AGREGAR / TOMA_QUITAR / TOMA_GUARDAMOTOR, entidad Inversores, entidad_id caja/T<n>. Salida: caja, numero, activa, cambio (+ inversor_num).

## dbo.sp_vx_tramo_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @linea_codigo VARCHAR(30); @codigo VARCHAR(20); @planta_codigo VARCHAR(20) = NULL; @nombre NVARCHAR(100) = NULL; @orden SMALLINT = NULL; @longitud_m DECIMAL(7, 2) = NULL; @velocidad_nominal_m_min DECIMAL(6, 2) = NULL; @m_min_por_hz DECIMAL(8, 4) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL; @tipo VARCHAR(14) = NULL
- ESCRITA, SIN APLICAR. Alta o edicion de un tramo de un sistema (v2.Tramos). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @linea_codigo, @codigo). Al crear: @nombre obligatorio; @orden NULL = el siguiente del sistema.
- @m_min_por_hz NULL y velocidad dada: velocidad / parametro FRECUENCIA_NOMINAL_HZ (fn_vx_parametro_v2, ambito LINEA, ambito_id = sistema_id como texto); sin parametro queda NULL. NULL conserva. Sin cambio: cambio = 0. Audita TRAMO_GUARDAR (entidad Tramos).
- CAMBIOS DE FIRMA: se QUITA @proceso (Tramos.tipo es lista cerrada: tramo_linea, mesa, surtidor, ducto, banda); NUEVO al final @tipo (NULL = 'tramo_linea' al crear). @velocidad_nominal_m_min mapea a Tramos.velocidad_nominal. tramo_id INT -> SMALLINT.
-   Salida: planta_codigo, linea_codigo, tramo_id, tramo_codigo, nombre, orden, tipo (en lugar de proceso), longitud_m, velocidad_nominal_m_min, m_min_por_hz, activo, creado, cambio.
- Requiere R__fn_vx_planta_id_v2, R__fn_vx_linea_id_v2, R__fn_vx_parametro_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_tramo_guardar_v2;

## dbo.sp_vx_umbral_inversor_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @ambito VARCHAR(8); @variable_codigo VARCHAR(50); @modelo_inversor_id SMALLINT = NULL; @inversor_num SMALLINT = NULL; @umbral_min DECIMAL(18, 6) = NULL; @umbral_max DECIMAL(18, 6) = NULL; @habilitado BIT = 1; @umbral_paro DECIMAL(18, 6) = NULL; @histeresis DECIMAL(18, 6) = NULL; @motivo NVARCHAR(300); @vigente_desde DATETIME2(3) = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Cambia un umbral por modelo o por inversor con vigencia: cierra la fila vigente de v2.Umbrales y abre otra. Solo ADMINISTRADOR (50403); @motivo obligatorio. @ambito MODELO (con @modelo_inversor_id) o INVERSOR (con @inversor_num). @variable_codigo = v2.Variables.codigo. Iguales al vigente: cambio = 0. Audita UMBRAL_INVERSOR_GUARDAR (entidad Umbrales).
- CAMBIOS DE FIRMA: se QUITA @inversor_id (guid): el inversor se identifica por @inversor_num. variable_id -> variable_num; UmbralesInversor -> Umbrales (umbral_num sale como umbral_id).

## dbo.sp_vx_usuario_area_asignar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @username NVARCHAR(50); @area_codigo VARCHAR(30); @motivo NVARCHAR(300); @quitar BIT = 0; @ip_origen VARCHAR(45) = NULL; @planta_num TINYINT = NULL
- Asigna / quita una SECCION (antes "area") a un usuario: fila v2.Permisos (tipo es columna calculada: 'seccion'), nivel 'VER' (quitar = borrar la fila; quedar sin ninguna = no ve nada, salvo ADMINISTRADOR).
- CAMBIOS: Areas -> v2.Secciones (@area_codigo = Secciones.codigo); UsuarioAreas -> v2.Permisos. NUEVO @planta_num TINYINT = NULL (solo si el codigo se repite en varias plantas).
- Solo ADMINISTRADOR. Auditoria entidad Permisos. REVERSA: DROP PROCEDURE dbo.sp_vx_usuario_area_asignar_v2;

## dbo.vw_AlarmaLecturasSinIdentificar_v2 (view)
- Version _v2 de dbo.vw_AlarmaLecturasSinIdentificar (V032). Alarma de baliza/sirena de la caja: una fila por caja e inversor con
- avisos LECT_SIN_IDENT pendientes en v2.CambiosEstado (los avisos AvisosLecturasSinIdentificar viejos son ahora esos avisos).
- Cambios frente a la vieja:
-   * ya no hay nodo_id: el nodo ES la caja (Cajas.mac); se filtra por caja_num.
-   * la toma es el inversor: toma_en_caja = inversor_en_caja = Inversores.posicion_en_caja (el numero de entrada del ESP32
-     ya no se distingue del "programado por el admin": la posicion del inversor en la caja es la sola fuente).
-   * un CERO doble sin sonda trae el segundo inversor del par (inversor2_num, inversor2_en_caja) y modo_detectado
-     (OPERACION = bomba y agitador, DESOCUPANDO = solo bomba, AUXILIAR = solo agitador).

## dbo.vw_Bandeja_v2 (view)
- ESCRITA, SIN APLICAR. Una fila por caso de la Bandeja. Mismas columnas y tipos de caso que la vista vieja; las columnas de llave cambian de guid a numero:
-   planta_id -> planta_num (tinyint), linea_id -> sistema_id (smallint), caja_id -> caja_num (smallint), equipo_id -> equipo_num (smallint). caso_id sigue siendo texto
-   (cambio_num, paro_id, evento_red_id, sesion_id y equipo_num en texto; antes guid).
- Fuentes: v2.CambiosEstado (CAMBIO_ESTADO / ADVERTENCIA y, nuevos, LECTURAS_SIN_IDENTIFICAR = tipo LECT_SIN_IDENT y CONTROL_RESUMEN; REEMPLAZADO no se muestra),
-   v2.Paros, v2.EventosRed (ENERGIA -> CORTE_ENERGIA o NODO_SIN_SENAL segun la clase; TENSION -> BAJON_TENSION; WIFI -> NODO_SIN_SENAL), v2.SesionesMarcha
-   (SESION_HUERFANA), v2.Equipos con revisar_antes_uso (REVISAR_ANTES_USO). AvisosLecturasSinIdentificar ya no existe: vive en CambiosEstado (LECT_SIN_IDENT: caja,
-   inversor e inversor2 del par del CERO doble, desde/hasta, ventanas, modo_detectado AUXILIAR / DESOCUPANDO / OPERACION; CERRADO = RESUELTO con resuelto_en).
-   Solo sonda (CERO parado) no genera aviso, por eso no hay fila.

## dbo.vw_CicloEquipo_v2 (view)
- ESCRITA, SIN APLICAR. Ciclo de mantenimiento de cada equipo: inicio = fin de la ultima intervencion CERRADA con reinicia_ciclo = 1 (si no hay, el alta del equipo);
- dias del ciclo (dia SAP) frente al plan CALENDARIO; horas de marcha (suma de seg_marcha de v2.SesionesMarcha ASIGNADA / ASOCIADA_A_MANO) frente al plan HORAS o
- HORAS_CICLO_OBJETIVO (2160). El plan del equipo manda sobre el del tipo. Misma logica.
- CAMBIOS: equipo_id (guid) sale; perfil_id -> tipo_equipo_num; linea_id -> sistema_id; IntervencionesMantenimiento -> v2.Intervenciones; PlanesMantenimiento.perfil_id ->
-   tipo_equipo_num; ParametrosHistorial -> dbo.fn_vx_parametro_v2. El alta del equipo (Equipos.creado_en) NO se migro: se usa el primer ciclo de motor, o la primera
-   asignacion, o el primer movimiento del equipo; sin ninguno, ahora.

## dbo.CortesEnergia_v2 (view)
- ESCRITA, SIN APLICAR. Version v2 de dbo.CortesEnergia: los cortes de energia de PLANTA, ahora filas de v2.EventosRed
- (tipo ENERGIA, clase ENERGIA_PLANTA). Mismas columnas que la vista vieja, salvo:
-   corte_id  era un GUID armado con el interrupcion_id; ahora es el evento_red_id (BIGINT).
-   ceros_afectados = inversores_en_marcha (antes tomas_en_marcha); ceros = nota; registrado_en = inicio.
- Solo lectura. Los triggers de insercion/no-borrar de la vista vieja (TR_CortesVista_*) NO se crean aqui (otro encargo).
- Nombre: dbo.CortesEnergia_v2 (convencion _v2 de los objetos de codigo; la vista vieja dbo.CortesEnergia no se toca).

## dbo.vw_CostoOportunidad_v2 (view)
- Version _v2 de vw_CostoOportunidad: paros que detienen el sistema (linea) con fin y no descartados x piezas/min (CapacidadFormato vigente) x area del
- formato = m2 perdidos; x precio de PRIMERA vigente a la fecha del paro = COP sin IVA. Sin precio o sin capacidad: cop NULL (nunca se estima).
- Lote = el que estaba en proceso en el sistema al iniciar el paro (corrida abierta) o, si no, el programado para esa hora.
- CAMBIOS: dbo.Paros -> v2.Paros (detiene_linea -> detiene_sistema; linea por sistema_id o por equipo/caja/tramo); Lineas -> Sistemas (columna linea_id -> sistema_id,
-   linea_codigo se conserva); ProduccionTramos -> CorridasLote; CapacidadLineaFormato -> CapacidadFormato (sistema_id); CatalogosValores -> Catalogos;
-   planta_id -> planta_num (el precio de la planta gana al general = planta_num NULL). ProduccionLotes.estado 'CANCELADO' -> cancelado_en IS NULL.
- La vista NO aplica VER_COSTOS: lo hace sp_vx_costos_listar_v2. Re-ejecutable.

## dbo.vw_EnergiaProductoLinea_v2 (view)
- ESCRITA, SIN APLICAR. Por producto, formato, sistema (antes linea) y MES DEL CORTE: lotes, lotes corregidos (cierre version > 1), kWh de los CEROS, horas de marcha de los CEROS,
- m2 por calidad (lo censado del cierre repartido por la parte de m2 que cayo en el mes), m2_total, kwh_por_m2 y ceros_usados. Mismas columnas; linea_id -> sistema_id.
- CAMBIO: ProduccionLoteMes ya no es tabla. kwh, horas_marcha y ceros salen de v2.ProduccionLoteEquipo (solo equipos CERO; hay fila por lote x mes x equipo con lecturas);
-   m2 del mes = piezas del nodo con sensor (v2.LecturasNodo5min, instante > inicio y <= fin del trozo de cada corrida dentro del mes 05:00 UTC a 05:00 UTC) x area_m2, igual que sp_vx_produccion_corte_mes_v2.
-   El m2 se calcula al consultar (puede ser pesado en meses largos). Incluye lotes aun abiertos. REVERSA: DROP VIEW dbo.vw_EnergiaProductoLinea_v2;

## dbo.vw_EquipoLugarVigente_v2 (view)
- ESCRITA, SIN APLICAR. Donde esta cada CERO (grupo CERO de v2.TiposEquipo) ahora: la toma (inversor) si esta en una, si no la ultima senal manual o de baliza,
- si no la ubicacion tipo DISPONIBLES de su planta. Misma logica; nombre con _v2.
- CAMBIOS: equipo_id (guid) -> sale solo equipo_num; planta_id -> planta_num; lugar_id/lugar_codigo/lugar_nombre -> ubicacion_id/ubicacion_codigo/ubicacion_nombre;
-   Lugares -> v2.Ubicaciones; TomaInversorHistorial/UbicacionesActivo -> v2.MovimientosEquipo (destino inversor / ubicacion). v2.Ubicaciones NO tiene caja_id: la ubicacion
-   de una toma es la de su sistema (v2.Ubicaciones.sistema_id, tipo LINEA primero), como la fila de linea del viejo. Planta: la del sistema del equipo/toma; sin sistema, la unica planta activa.

## dbo.EquiposCero_v2 (view)
- Los equipos de tipo CERO (v2.TiposEquipo.grupo = 'CERO': CERO_SIMPLE y CERO_DOBLE). Vista dbo.EquiposCero_v2.
- CAMBIOS: equipo_id guid -> equipo_num; tipo_equipo_id/perfil_id -> tipo_equipo_num (el perfil ES el tipo en v2; se expone tipo_codigo);
-   area_id desaparece (el area sale de sistema_id -> seccion_id, se expone seccion_id); linea_id -> sistema_id; num_serie -> serie;
-   campo con enie de la vieja -> anio_fabricacion; descripcion y creado_en no existen en v2.Equipos (no migrados). REVERSA: DROP VIEW dbo.EquiposCero_v2;

## dbo.vw_EstadoMotores_v2 (view)
- ESCRITA, SIN APLICAR. Por motor: equipo CERO donde esta montado (asignacion abierta), seccion, ciclo vigente (v2.CiclosMotor clase C activo), horas del ciclo y
- horas historicas del motor (suma de sus ciclos clase C), y desde cuando esta asignado.
- CAMBIOS: motor_id guid -> smallint; equipo_id (guid) sale (equipo_num); area_nombre -> seccion_nombre (v2.Secciones); ContadoresCicloMotor -> v2.CiclosMotor (clase C);
-   EquipoMotorHistorial -> v2.AsignacionesEquipo (motor_id, hasta IS NULL; asignado_desde = desde). ELIMINADAS horas_ciclo_calculadas, estado_confianza y estado_actualidad:
-   venian de ResultadosIndividuales (tabla eliminada); la hora del ciclo es horas_ciclo_vigente (v2.CiclosMotor.horas_acumuladas).

## dbo.vw_LecturasInversor_v2 (view)
- Lecturas de inversor de 5 min en unidades reales. Misma logica y mismas escalas que dbo.vw_LecturasInversor.
- CAMBIOS: v2.LecturasInversor5min ya no tiene toma_num ni el inversor_num fisico: la toma vieja pasa a ser inversor_num (v2.Inversores).
-   Salen: toma_id, inversor_id, equipo_id (guid), toma_num. Entran: inversor_num (= toma vieja), sonda_id (sonda de la lectura, dada por la
-   funcion del motor de su inversor), equipo_num se conserva.
- Re-ejecutable (CREATE OR ALTER VIEW).

## dbo.vw_LotesFranjaRoja_v2 (view)
- ESCRITA, SIN APLICAR. dbo.vw_LotesFranjaRoja_v2: lotes EN_PROCESO que pasaron su fin vigente (COALESCE(fin_vigente, fin_prog)) sin cierre. Mismas columnas
- salvo: linea_id -> sistema_id y linea = v2.Sistemas.numero (la copia `linea` ya no esta en v2.ProduccionLotes). Requiere dbo.fn_vx_produccion_tramo_resumen_v2.

## dbo.vw_MedicionesUnificadas_v2 (view)
- Mediciones por variable despivotadas de la tabla ancha. Misma logica que la segunda mitad de dbo.vw_MedicionesUnificadas.
- CAMBIOS: la tabla Mediciones esta ELIMINADA en v2, asi que la vista queda SOLO con v2.LecturasInversor5min (se pierde el UNION ALL).
-   Columnas: medicion_id (siempre NULL) y variable_id/equipo_id guid -> variable_num (v2.Variables) y equipo_num; motor_id era siempre
-   NULL en esta mitad y se quita. Mismas 6 variables (CORRIENTE_MOTOR, VOLTAJE_MOTOR, FRECUENCIA_SALIDA, POTENCIA_MOT, TEMPERATURA_MOT,
-   ESTADO_MOTOR) con las mismas escalas. calidad / provenance / modificada igual (modificada = 0: no hay edicion de lecturas).
- Re-ejecutable (CREATE OR ALTER VIEW).

## dbo.PerfilRegistroVariables_v2 (view)
- Variables que lee cada perfil (modelo de inversor): registros vigentes de v2.MapaRegistrosInversor. Vista dbo.PerfilRegistroVariables_v2.
- CAMBIOS: perfil_id guid -> SMALLINT (= modelo_inversor_id, igual que dbo.PerfilesRegistros_v2); variable_id guid -> variable_num SMALLINT.

## dbo.PerfilesRegistros_v2 (view)
- Un perfil de registros por modelo de inversor (v2.ModelosInversor). Vista dbo.PerfilesRegistros_v2.
- CAMBIOS: perfil_id (guid fabricado del modelo) -> perfil_id SMALLINT = modelo_inversor_id; PerfilesRegistros_V012 esta eliminada: codigo
-   siempre sale del modelo (UPPER, espacios -> _), descripcion = notas del modelo; creado_en ya no existe. REVERSA: DROP VIEW dbo.PerfilesRegistros_v2;

## dbo.vw_ResumenIntervenciones_v2 (view)
- ESCRITA, SIN APLICAR. Resumen de intervenciones por CERO y tipo de mantenimiento. «CERO» = v2.TiposEquipo.grupo = 'CERO' (la vista dbo.EquiposCero ya no existe).
- CAMBIO: equipo_id (guid) -> equipo_num (smallint). Una vista no recibe el actor: no aplica el filtro de area (lo aplican los procedimientos y el backend).

## dbo.vw_ResumenMensualLinea_v2 (view)
- ResumenMensualLinea ya no es tabla (V059): es CONSULTA mensual por linea (sistema). Misma salida que la tabla vieja, linea_id -> sistema_id (SMALLINT):
-   mes, sistema_id, min_activa, kwh_ceros, kwh_medidor, min_paro_no_planificado, m2_primera, m2_segunda, m2_tercera, m2_rotura, kwh_por_m2, ceros_distintos.
- Fuentes: min_activa = minutos del mes - APAGADA_PROGRAMA (v2.CalendarioSistemas); kwh_ceros = SUM(v2.ResumenDiarioEquipo.kwh) de equipos con TiposEquipo.grupo='CERO';
-   kwh_medidor = LecturasMedidorEnergia (alcance LINEA) prorrateado por dias del mes; min_paro_no_planificado = v2.Paros con detiene_sistema=1, no descartados y
-   causa no planificada; m2_* y kwh_por_m2 = vw_EnergiaProductoLinea_v2 (suma de productos); ceros_distintos = CEROS con kwh>0 ese mes.
- Meses: los que tienen datos diarios de energia o m2 (sin filas vacias). Solo sistemas activos. Mes actual: min_activa llega al fin de mes (igual que la vieja).

## dbo.vw_ResumenMensualEquipo_v2 (view)
- ResumenMensualToma/Equipo -> vw_ResumenMensualEquipo_v2 (sobre v2.ResumenDiarioEquipo); ResumenMensualNodo -> vw_ResumenMensualCaja_v2 (sobre v2.ResumenDiarioCaja).
- No hay tabla mensual: la granularidad guardada es diaria y el mes se agrega al consultar (dias UTC, mes = dia 1 del mes de la fecha). Paros, ordenes, horas-hombre y repuestos
- ya no se guardan por mes (se consultan en v2.Paros / v2.Intervenciones, que no se purgan). Re-ejecutable.

## dbo.vw_SerieCorriente_v2 (view)
- Serie de corriente del motor (CORRIENTE_MOTOR) con valor vigente. Misma salida base que dbo.vw_SerieCorriente.
- CAMBIOS: Mediciones y MedicionesModificacion estan ELIMINADAS: la corriente sale de v2.LecturasInversor5min.corr_prom_ca / 100.
-   medicion_id desaparece (la clave de la fila es instante + inversor_num); equipo_id guid -> equipo_num; EquiposCero -> v2.Equipos.
-   motor_id: el motor del MOVIMIENTO vigente del inversor en ese instante (v2.MovimientosEquipo.motor_id, V055). Solo si el movimiento no trae
-   motor (NULL) se cae al motor del equipo con la funcion de la sonda de la lectura (v2.AsignacionesEquipo).
-   Se quitan valor_original / flag_modificacion / motivo_modificacion (no existe modificacion de lecturas); modificada = 0.
-   unidad sale de v2.Variables (CORRIENTE_MOTOR).
- Re-ejecutable (CREATE OR ALTER VIEW).

## dbo.UbicacionesEquipo_v2 (view)
- Movimientos de ubicacion de los equipos: filas de v2.MovimientosEquipo con ubicacion_id (destino ubicacion; las de inversor no entran). Vista dbo.UbicacionesEquipo_v2.
- CAMBIOS: ubicacion_id (llave del movimiento) -> movimiento_num INT; equipo_id guid -> equipo_num; zona_id = ubicacion_id (v2.Ubicaciones, era Lugares);
-   confianza_pct = confianza; registrado_por = quien. REVERSA: DROP VIEW dbo.UbicacionesEquipo_v2;

## dbo.ZonasPlanta_v2 (view)
- ESCRITA, SIN APLICAR. Vista de compatibilidad con el nombre «zona» sobre v2.Ubicaciones (antes dbo.Lugares). Solo lectura.
- CAMBIOS: lugar_id -> zona_id = ubicacion_id (smallint); padre_lugar_id -> padre_zona_id = padre_id; planta_id (guid) -> planta_num (tinyint);
-   tipo_valor_id -> tipo (texto: codigo de TIPO_LUGAR); linea_id (guid) -> sistema_id (smallint); x_m, y_m, ancho_m, alto_m = plano_x, plano_y, plano_ancho, plano_largo.
-   caja_id y tramo_id YA NO EXISTEN en Ubicaciones (la caja y el tramo apuntan a la ubicacion, no al reves): salen de la vista. Se agrega seccion_id.

## dbo.sp_vx_login_obtener_usuario_v2 (procedure)
- Parámetros: @credencial NVARCHAR(150) = NULL; @usuario_id UNIQUEIDENTIFIER = NULL; @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Dos resultados como el viejo: ip_bloqueada; y 0/1 fila (usuario_id, username, nombre, email, password_hash, debe_cambiar_password, bloqueado, roles).
- CAMBIOS: dbo.* -> v2.*. Solo entra quien tiene puede_entrar = 1 y password_hash (personal fusionado en v2.Usuarios). Misma firma. REVERSA: DROP PROCEDURE dbo.sp_vx_login_obtener_usuario_v2;

## dbo.sp_vx_login_registrar_resultado_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER = NULL; @resultado VARCHAR(20); @accion VARCHAR(80) = 'LOGIN'; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(200) = NULL
- ESCRITA, SIN APLICAR. Contadores, bloqueo (5 fallos -> 15 min) y auditoria del intento. Errores 50400. Misma firma y reglas; v2.Usuarios / v2.Auditoria. REVERSA: DROP PROCEDURE dbo.sp_vx_login_registrar_resultado_v2;

## dbo.sp_vx_password_cambiar_v2 (procedure)
- Parámetros: @usuario_id UNIQUEIDENTIFIER; @password_hash NVARCHAR(255); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. El usuario cambia su clave (hash bcrypt de Node). 50404 si no esta activo o no puede entrar (puede_entrar = 0). Audita CAMBIAR_PASSWORD. Misma firma. REVERSA: DROP PROCEDURE dbo.sp_vx_password_cambiar_v2;

## dbo.sp_vx_password_restablecer_admin_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @usuario_id UNIQUEIDENTIFIER; @password_hash NVARCHAR(255); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Clave temporal con cambio obligatorio. Errores 50403 / 50404 / 50400. Audita RESTABLECER_PASSWORD. Misma firma.
- CAMBIOS: v2.*; NUEVO 50400 si el destino no puede entrar (puede_entrar = 0). REVERSA: DROP PROCEDURE dbo.sp_vx_password_restablecer_admin_v2;

## dbo.sp_vx_usuario_crear_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @username VARCHAR(50); @nombre NVARCHAR(100); @email NVARCHAR(150) = NULL; @rol_codigo VARCHAR(50); @password_hash NVARCHAR(255); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Crea usuario con rol y clave temporal (puede_entrar = 1, cambio obligatorio). Errores 50400 / 50403 / 50409. Audita CREAR_USUARIO. Devuelve usuario_id. Misma firma. REVERSA: DROP PROCEDURE dbo.sp_vx_usuario_crear_v2;

## dbo.sp_vx_rol_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @codigo VARCHAR(50); @nombre NVARCHAR(200) = NULL; @descripcion NVARCHAR(1000) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Alta/edicion de rol (v2.Roles), solo ADMINISTRADOR. Audita ROL_GUARDAR. Devuelve codigo, nombre, descripcion, activo, creado, cambio.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_rol_guardar_v2;

## dbo.sp_vx_usuario_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @username VARCHAR(50); @nombre NVARCHAR(200) = NULL; @email NVARCHAR(300) = NULL; @rol_codigo VARCHAR(50) = NULL; @activo BIT = NULL; @motivo NVARCHAR(300); @ip_origen VARCHAR(45) = NULL
- ESCRITA, SIN APLICAR. Edita nombre, correo, rol (unico) y activo de un usuario. Errores 50400 / 50403 / 50404 / 50409. Audita USUARIO_EDITAR. Devuelve usuario_id, username, nombre, email, rol, activo, cambio.
- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_usuario_guardar_v2;

## dbo.sp_vx_producto_guardar_v2 (procedure)
- Parámetros: @actor_id UNIQUEIDENTIFIER; @producto_id INT = NULL; @nombre NVARCHAR(200) = NULL; @activo BIT = NULL; @ip_origen VARCHAR(45) = NULL; @motivo NVARCHAR(300) = NULL
- ESCRITA, SIN APLICAR. Alta/edicion de producto (v2.ProduccionProductos). CAMBIO DE FIRMA: quitados @espesor_mm, @esmalte_g_m2, @absorcion (la tabla v2 solo tiene nombre y activo); salida: producto_id, nombre, activo, creado, cambio.
- ADMINISTRADOR o DIRECTOR_PRODUCCION. Audita PROD_PRODUCTO_GUARDAR. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_producto_guardar_v2;

## dbo.fn_vx_tomas_equipo_en_v2 (function)
- Parámetros: @instante DATETIME2(3); @equipo_num SMALLINT
- ESCRITA, SIN APLICAR. Todas las tomas vigentes del equipo en @instante (una fila por movimiento con inversor_num; un CERO doble devuelve dos). No cambia fn_vx_conexion_en_v2.
- Columnas: equipo_num, movimiento_num, desde, inversor_num, inversor_serie, posicion_en_caja, caja_num, caja_codigo, caja_posicion, sistema_id, sistema_codigo, motor_id, funcion_motor_id. REVERSA: DROP FUNCTION dbo.fn_vx_tomas_equipo_en_v2;

## v2.vw_ProduccionLoteMes (view, migración V080)
- ESCRITA, SIN APLICAR (migración V080__v2_vw_produccion_lote_mes_m2.sql). Se agrega la columna m2 AL FINAL (decimal(14,4), NULL si no hay resumen): SUM(piezas de ResumenDiarioCaja de la caja con sensor_piezas del sistema, en los días locales de cada corrida dentro del mes) x CorridasLote.area_m2.
- Límite: el primer y último día de la corrida cuentan completos. Si V058 se vuelve a correr, reaplicar V080. REVERSA: reaplicar la definición de V058.
