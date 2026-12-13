# Equivalencia y reglas de logica (VERTEX_PRUEBA -> VERTEX_V2)

Controles automaticos por dominio. Horas en UTC; mes de produccion corta a las 05:00 UTC del dia 1 (V034).

## 1. Tomar la foto (antes de migrar)
```
powershell -File foto_tomar.ps1                      # VERTEX_PRUEBA en localhost
powershell -File foto_tomar.ps1 -Base VERTEX_V2      # misma foto sobre el esquema nuevo (carpeta -Salida distinta)
```
Solo SELECT. Genera `foto\<indicador>.csv` (claves de negocio: codigo de equipo/caja/linea/lote, dia, mes):
a_minutos_estado_equipo_dia, b_paros_equipo_mes, c_kwh_costo_equipo_lote_mes, c2_kwh_costo_lote_mes,
d_mantenimiento_equipo_mes, e_lecturas5min_equipo_dia (la lenta, tabla de ~4 M filas), f_produccion_lote,
g_resumen_mensual_equipo (cache, solo contraste). Para conservar la foto de PRUEBA, copiar `foto\` a `foto_prueba\`
antes de tomar la de V2 (usar `-Salida`).

## 2. Reglas de logica
```
sqlcmd -S localhost -E -d VERTEX_PRUEBA -I -W -s"|" -f 65001 -i reglas_logica.sql
```
Devuelve el detalle de filas que violan (50 por regla) y un resumen (regla, violaciones, OK/FALLO).
Solo escribe en tablas temporales. Reglas: R01 minutos/dia, R02 negativos, R03 fuera de mes, R04a/b/c equipo en dos
tomas/motores/sondas, R05 horas en marcha vs lecturas, R06a/b kWh lote = suma equipos, R07a/b m2 lote = corridas.

## 3. Comparacion contra VERTEX_V2 (66 tablas)
Se escribira por dominio, con las mismas claves de negocio y los mismos nombres de result set / columnas,
y se comparara CSV contra CSV (tolerancia 0,01 en kWh/m2, 0,01 COP). Si difiere, deciden las reglas:
dato viejo malo -> se anota corregido; dato nuevo malo -> se corrige la migracion.
