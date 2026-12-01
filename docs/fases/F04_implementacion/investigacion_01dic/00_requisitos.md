# Requisitos del usuario (01/12/2026) — encargo común para los agentes

VERTEX: sistema de monitoreo de motores "CERO" en la línea de esmaltado de Cerámicas Italia S.A. (Cúcuta, Colombia).
React + Vite, Express, SQL Server 2025 Express. Interfaz en español. Producción en `vertex.sinerbyte.com`.
Hoy la base `VERTEX_DEMO` tiene datos demo (CEROS 001–070 en 6 líneas; cajas L1-C01…L6-C10 con tomas 1–8; un ESP32
por caja envía paquetes cada 5 min con temperatura, corriente, etc.). Las fechas se guardan en UTC y se muestran en
hora de Colombia (UTC−5, sin horario de verano).

## A. Pantalla "Registro de cambios" (consola, solo ADMINISTRADOR)
- Junta en una sola lista: toda `dbo.Auditoria` (migración `database/migrations/V004__create_maintenance_audit_config.sql`:
  usuario, fecha UTC, accion, entidad, entidad_id, resultado EXITO/FALLO/DENEGADO, valor_anterior/valor_nuevo JSON,
  detalle), **incluidos ingresos y contraseñas fallidas** (visibles, con un filtro para ocultarlos), y las
  **clasificaciones** de `dbo.CambiosEstado` (`V013__cambios_estado.sql`: quién eligió el motivo, SISTEMA o USUARIO, y cuándo).
- Hoy escriben en Auditoria: registrar/asignar/desasignar/dar de baja sonda, cambios de planta (caja, toma, nodo),
  cambio de opción de captura, crear usuario, contraseñas, ingreso (login), verificación de administrador,
  registrar intervención (mantenimiento), modificar medición demo, restablecer demo.
- Al abrir muestra **todo**; se filtra arriba. Filtro por **día o rango de días** (calendario), por CERO, por sonda,
  por caja/línea, por usuario, por tipo de acción, por resultado.
- **Filtro principal por área**: Mantenimiento / Producción / (otras que el diseñador proponga). Al elegir un área
  aparecen solo los filtros que le corresponden.
- Cada fila dice si el cambio fue **Manual o Automático** y, si fue manual, **quién, cuándo y por qué** (nota obligatoria).
- Al tocar una fila: el **antes → después** legible (no JSON crudo).
- Filas por página / todo en una lista: lo decide el diseño (el usuario prefiere no pasar hojas y hojas).
- Debe servir después para **gráficas y estadísticas** (no se hacen ahora): categoría de acción estable, fecha, usuario,
  CERO/caja, resultado, origen manual/automático.

## B. Programa de producción (fase siguiente; ahora solo estudio y boceto)
- Tabla con lo programado del mes: **producto** (con su **formato**, p. ej. "Diamante 60×60"), **línea**,
  **metros² programados**, **fecha programada de inicio** (obligatorios), hora programada, **inicio real** y **fin real**
  (fecha y hora; pueden quedar vacíos y llenarse después). Programado ≠ real: puede iniciar antes o después.
- Carga: en Manual el usuario **sube un archivo Excel**; el sistema extrae las columnas que sirven y llena la tabla;
  lo que falte queda vacío para completar a mano. Más adelante, modo Automático.
- Metros (m²): **programados**; **producidos según sensor** = número de piezas contadas × área del formato
  (60×60 = 0,36 m²); **reales de primera** (se cargan después); **explicación de la diferencia**: m² de **segunda** y
  de **rotura**, para que cuadre con lo del sensor.
- El ESP32 enviará la variable "Producción" = **número de piezas** en sus paquetes de 5 min (aún no instalado).
- Con el rango real y la línea, el sistema toma los CEROS que estuvieron en las tomas de esa línea en ese rango
  (`TomaInversorHistorial`, V012) y calcula **horas de trabajo y corriente consumida por producto**.
- Pregunta abierta: ¿esta tabla debe ir **independiente** de las demás? ¿Cómo se relaciona con productos, líneas y
  mediciones?

## C. Regla Manual / Automático (todo el sistema)
- En Automático, el sistema calcula y pone los valores (p. ej. un umbral de 5 pasa a 4,85 según las lecturas).
- Si el usuario ve algo raro, pasa a Manual y ajusta; **cada ajuste manual exige una nota con el porqué**, que va al
  Registro de cambios. Esas notas servirán para entrenar más adelante un agente que recomiende en producción y mantenimiento.
- Pregunta abierta: ¿el selector Manual/Automático va **por página** o **por valor**?

## D. Catálogo de productos
- Productos que fabrica Cerámicas Italia S.A.: **nombre** y **formato** (medidas). Se cargarán en una tabla de la base.
