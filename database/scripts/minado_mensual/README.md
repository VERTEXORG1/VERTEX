# Minado mensual ago–dic 2026 (VERTEX_PRUEBA)
Escrito el 12/12/2026 por el agente 09, **sin correr** (solo `verificar_sintaxis.sh`: bash -n + SET PARSEONLY, 0 errores; y `00_rango.sql`, solo lectura, que imprime el plan). Plan: `PLAN.md` (manda). Solo VERTEX_PRUEBA.

## Uso
- `MES=2026-08 [LINEAS=2,3,5,6] [HASTA=aaaammddhhmm] bash corre_mes.sh cuenta` → por línea, una transacción con ROLLBACK, 2 días desde el último dato (no incluye los motores de tramo; para eso `minado_tramos/corre.sh cuenta`).
- `CONFIRMO=SI MES=2026-08 LINEAS=5,6 HASTA=202609010500 bash corre_mes.sh completa` → paso 1 del PLAN (L5/L6 hasta 01/09 05:00 UTC). `DESDE_ETAPA=20` reanuda; cada etapa se puede repetir. El último dato de cada línea queda en `l0_<MES>_L<n>.txt` (borrarlo para una corrida nueva del mismo mes). Salida: `<MES>_<modo>_salida.txt`, con `t=Ns` por etapa y el resumen de errores abiertos al final.
- `bash verificar_sintaxis.sh` (no escribe).

## Etapas (por línea) y qué hace cada una
| Etapa | Archivo | Qué |
|---|---|---|
| 05 | `05_programa.sql` | lotes del plan que no existen → `sp_vx_programa_modificar @agregar` (mes con programa) o `sp_vx_produccion_programa_cargar` (mes sin programa) |
| 10 | `10_paros.sql` | paro de LINEA conectado de cada cambio (CAMBIO_REFERENCIA / CAMBIO_FORMATO) y 1–2 paros no programados por lote (30–150 min) |
| 15 | `15_relevos.sql` | `sp_vx_inversor_asignar_toma`: al cambio de lote trae CEROS del banco si faltan dobles/sencillos; falla mayor (#falla) → sale +15 min, entra otro +65 min |
| 20 | `20_lecturas.sql` | CEROS a 5 min por día (patrón L3 lote 2; apagados = solo sonda), TRY/CATCH por día, piezas sin las ventanas de paro |
| 25 | `minado_tramos` 20/25/30 | motores de tramo a 20 min con `LINEA=n DESDE=L0 HASTA=LF` (sin tocar su `plan.inc.sql`; su etapa 45 de medidores NO se llama) |
| 30 | `30_derivados.sql` | interrupciones, cambios de estado y paros día a día |
| 40 | `40_mantenimiento.sql` | correctivo de cada falla relevada (reparado vuelve a DISPONIBLES a los 7–12 d) y preventivo trimestral en la primera parada desde el 01/10 (≥ 6 h) |
| 50 | `50_produccion.sql` | INICIAR / cerrar lotes con las horas del plan; el último queda EN_PROCESO |
| 60 | `60_contadores.sql` | MED-Lx semanal desde la primera semana tocada |
| 75 | `75_paros_abiertos.sql` | generaliza la 70 de L3: sesiones SIN_SENAL del corte → PARADA y borra los paros abiertos del corte |
| 70/78/80 (una vez) | `70_limpieza.sql`, `resolver_mes.sql`, `80_cierre.sql` | limpieza de CambiosEstado ajenos (copia de la 35), resolver_mes por mes tocado, `minado_indexar/revisar` y `corte_mes` (no en diciembre) |

`plan.inc.sql` es el único lugar con el plan: productos (puestos/dobles/ritmo), anclajes por línea, secuencia de lotes (estática, rotación Itria→Cervino→Solera→Crosella), códigos Lx-AAMM-NN, paros, fallas, leves y qué CEROS marchan (sale de las tomas en la base). Cada etapa y cada día va en TRY/CATCH: el error se registra (`#err_minado` → `MinadoError`, como L3) y sigue; en `cuenta` solo se imprime.

## Decisiones
1. Plan de lotes **estático** (no depende del estado de la base), para que las etapas reanudadas vean lo mismo. Duración = m² / ritmo (m²/día salido de julio: Itria 9.114, Cervino y Solera 8.500, Crosella 7.500), en horas completas.
2. CEROS en marcha por lote: los `dobles` CEROS dobles y `puestos−dobles` sencillos de las tomas al inicio del lote (primero los de la lista `#pri` y los que entraron por relevo); el resto, conectado y apagado.
3. Fallas: CERO-060 y 069 (L2), 064 (L6), 002 (L5) con `tf` estimado para que la regla del 30 % cruce en la fecha del PLAN (15/09, 05/10, 25/10, 08/11). Las 4 «cerca del 30 %» (053, 008, 041, 036) son leves con p alto (5 ventanas por casilla). **Todo estimado**: la comprobación «regla30» (etapa 20) imprime el cruce real y marca error si una leve llega a 30 %.
4. Mantenimiento correctivo reparado se recorta a 1 h antes del fin de datos de la corrida (si el mes termina antes de 7–12 d).

## Dudas / riesgos para el revisor (no se pudo probar nada con escritura)
- `sp_vx_produccion_programa_cargar`: la forma de `@filas` es la de `@agregar` (supuesto). `sp_vx_inversor_asignar_toma` con dobles (`@motor_codigo`, `@numero_en_caja`) y la serie de la toma 2 (puede no existir) sin probar. Si fallan, queda en MinadoError y el minado sigue.
- Calendario: `CalendarioLineas` de L4 (APAGADA_PROGRAMA) y L5 (ACTIVA hasta el fin) no se tocan: diciembre pide ponerlo antes (la etapa 20 lo anota como error y mina igual). No hay escritura de calendario en este generador.
- Capacidades `CapacidadLineaFormato` faltan para varios formatos (L5/L6 60x60 y 90x45, L2/L3 90x45, etc.): no se usan (duración por ritmo) pero PLAN.md las nombra.
- Etapa 25: `minado_tramos` ya admite `LINEA/DESDE/HASTA`; no se modificó su `plan.inc.sql`. Sus lecturas MT de L4/L5/L6 usan su `#pat` de leves (pos 1–20) igual que en L2/L3.
- Marcadores de relevo en `TomaInversorHistorial.motivo` («MINADO MENSUAL: cambio entra …», «falla entra (sale …)»): se supone que la fila que entra guarda el motivo.
- `cuenta` no cubre tramos ni `80_cierre`. Corte de julio se vuelve a hacer en la corrida de agosto porque L5/L6 retoman en julio.
- Esperado en L5 «lote 2» y L6 «lote 2»: los lotes Lx-2607-02 se agregan al programa de julio (instante antes del mes); sus paros de cambio caen en julio (fuera del mes minado, es el tramo que cruza).
