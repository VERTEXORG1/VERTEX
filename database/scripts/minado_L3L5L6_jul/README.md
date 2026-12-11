# Minado de julio 2026 · L3, L5 y L6 (VERTEX_PRUEBA)
Escrito el 11/12/2026, **sin correr** (solo bash -n y SET PARSEONLY). No toca L2, L1, L4 ni agosto. Sin respaldos ni reversas.
Uso: `bash corre_jul.sh cuenta` (preflight de solo lectura + etapa 10 y 2 dias de la 20 con ROLLBACK) · `CONFIRMO=SI bash corre_jul.sh completa [etapa]`. `verificar_sintaxis.sh` = bash -n + PARSEONLY.
Etapas: 05 preflight · 10 programa/capacidad/precios · 15 relevos de CERO · 20 lecturas+sesiones+piezas (+comprobaciones y regla del 30 %) · 30 derivados, Bandeja (resolver_mes de L2, motivos solo de L3/5/6) · 40 produccion y contadores de linea · 50 correctivas · 60 revision y corte de julio.

| Linea | Producto | m2 | Piezas | CEROS (dobles) | Falla (cambio) | Leves |
|---|---|---|---|---|---|---|
| L3 | Cervino blanco 30x60 | 127.500 | 708.333 | 008, 065, 070D, 059D | - | 008 (T), 065 (C) |
| L5 | Solera 30x60 | 221.000 | 1.227.778 | 015, 026, 002, 041, 016D, 028 | 015 oC 17/07 -> 001 (Banco 1); 026 oH1 23/07 -> 006 (Banco 2) | 002 (T), 041 (C) |
| L6 | Crosella plata 90x45 | 127.500 | 314.815 | 044, 064, 036, 009D, 054D, 003D, 052D | 044 oC 13/07 -> 034 (Banco 1) | 064 (T), 036 (C) |

Regla del 30 %: parametro `PORCENTAJE_EVENTO` = 30; `sp_vx_estados_recalcular` (ciclo: registros en marcha con marca / registros en marcha >= pe, acumulado desde el ultimo mantenimiento). Marca = temp > 65 C o corriente > 2,40 A. La etapa 20 comprueba que cada CERO con falla cruce 30 % antes de fallar y que las leves queden por debajo.

## Dudas / riesgos
1. Julio ya tiene programa CONFIRMADO (id 25, solo L2-2607-01): la etapa 10 agrega los lotes con `sp_vx_programa_modificar @agregar`. ANTES hay que aplicar `database/scripts/52_aplicar_programa_modificar.sh` (reversa: `52_revertir_programa_modificar.sql`).
2. `00_conteo_L2.sql` cuenta las filas de L2 antes y despues (salida de corre_jul.sh) para comprobarlo. 30/60 revisan julio completo (tambien dias de L2); deberian ser idempotentes. `corte_mes` y `resolver_mes` igual.
3. Contador de PLANTA de julio ya tiene lecturas (solo L2); no se actualiza.
4. Capacidad de L5 30x60 (20 pz/min) se reemplaza por ~42,4; precios de Cervino/Solera 30x60 afectan tambien a L2.
5. Los CEROS de las lineas fuera de #set envian lecturas en paro (como L2): generan paros PROPUESTO en la Bandeja.
