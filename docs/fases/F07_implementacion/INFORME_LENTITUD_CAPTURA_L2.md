# Informe: lentitud de sp_vx_captura_lote_recibir en L2 (solo lectura, 11/12/2026)

## Hallazgo
El tiempo NO esta en la captura sino en el hijo `dbo.sp_vx_huerfanas_reatribuir` (llamado en el bucle `#ct`, linea ~443 de
R__sp_vx_captura_lote_recibir.sql, una vez por toma del lote). DMV (dm_exec_query_stats, 57 ejecuciones del hijo):
- INSERT INTO #anc (rama con `@instante` no nulo): 1.100 s de CPU/total, max 23,4 s por ejecucion, 14,5 M lecturas logicas.
- Todas las sentencias de la captura juntas suman ~3 s (INSERT LecturasInversor5min 1,2 s, #lt 0,6 s, etc.): despreciables.
- dm_exec_requests (4 fotos, sesion 94): siempre `running`, wait NULL, sin bloqueos, misma sentencia #anc; CPU 1.120 -> 1.130 s y
  lecturas 15,69 M -> 15,81 M. Es CPU pura de una exploracion, no esperas ni bloqueos.

## Causa
El plan vivo (dm_exec_query_statistics_xml) del `CROSS APPLY (SELECT TOP (1) ... FROM LecturasInversor5min p WHERE p.toma_num=a.toma_num
AND p.instante < a.instante ORDER BY p.instante DESC)` usa **Clustered Index Scan BACKWARD sobre PK_LectInv5 (instante, toma_num)**, sin
predicado de busqueda (0 SeekPredicates en el plan): arranca desde el FINAL de la tabla y retrocede hasta pasar `a.instante`, filtrando
toma_num como residuo. Coste por ejecucion = filas de TODAS las tomas entre el fin de la tabla y la ventana de la toma. Se ejecuta una vez por
ventana ancla (64 en la foto) y por toma. Cada ejecucion ~4.000 paginas = casi toda la tabla (PK 10.991 paginas, 777 k filas).
- El optimizador no uso IX_LectInv5_toma (toma_num, instante), que daria un seek directo: plan compilado con sniffing (@toma_num=303) y
  el patron `@toma_num IS NULL OR a.toma_num=@toma_num`; con la toma como parametro y TOP 1 prefiere el PK ordenado por instante.

## Por que L2 si y L3 no
- La tabla es compartida: lo que cuenta es la distancia entre la ventana y el MAX(instante) de toda la tabla. L3 llega a 11/08 (el fin
  de la tabla): sus ventanas estan en la cola, el retroceso es corto (~4 s). L2 (MT mina julio, tabla ya llena de L3/L5/L6 hasta agosto) esta a
  semanas del fin: retroceso sobre cientos de miles de filas (~20 s). Lineas hoy: L2 136 k filas, L3 228 k, L5 232 k, L6 181 k; 128 tomas.
- Con 72 o 288 ventanas casi igual: la rama solo se activa por toma, y el coste lo domina el retroceso de la primera ventana/ancla
  (misma distancia al fin de tabla), no el numero de ventanas. Crecera linealmente al llenar mas meses (cada dia minado cuesta mas).
- Agrava: indices al ~99 % de fragmentacion (PK, IX_toma, IX_equipo) por inserciones fuera de orden; no es la causa pero encarece cada pagina.
- No hay huerfanas (0 filas con equipo_num NULL) ni indice faltante: el indice bueno existe y no se elige.

## Correccion propuesta (NO aplicada)
1. En `sp_vx_huerfanas_reatribuir` (rama con rango, ~lineas 53-62): forzar el seek por toma, p. ej. `FROM dbo.LecturasInversor5min p WITH (INDEX(IX_LectInv5_toma))`
   (y igual en el MAX de `b`), o dividir la rama en `@toma_num IS NOT NULL` sin el OR, o `OPTION (RECOMPILE)`. Coste esperado: de ~4.000
   lecturas a ~5 por ventana -> la llamada L2 bajaria de ~20 s a <1 s. Alternativa: acotar `p.instante >= DATEADD(DAY,-N,@ini)`
   (cambia semantica si hay huecos > N dias, menos recomendable).
2. Esto TOCA un procedimiento sp_vx_* -> se plantea aparte al usuario (no se cambia desde el guion).
3. Solo guion/mantenimiento (sin tocar sp): `ALTER INDEX ALL ON LecturasInversor5min REBUILD` al terminar (alivia fragmentacion, no la causa);
   o minar L2 antes que lineas que llenen la tabla mas alla (no escala). No hay arreglo real dentro de 20_lecturas.sql, porque la lentitud
   esta en el procedimiento invocado.
