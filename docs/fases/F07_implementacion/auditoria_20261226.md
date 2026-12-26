# Auditoría de tiempos y lógica repetida · 26/12/2026

Solo lectura, en `VERTEX_V2` local. Guiones y salidas en `C:\Users\Public\vertex\auditoria_20261226\` (`medir.mts`, `extra*.mjs`, `v1.sql`, `v2.sql`, `kwh.sql`, `r1.txt`–`r5.txt`).
Se llamó a los servicios reales del backend, sin HTTP ni navegador, con una llamada previa de calentamiento. **M** = medido, **E** = estimado. Con poca memoria libre (≈0,9 GB) el mismo caso varió hasta 2×: diferencias menores del 30 % no prueban nada.

## Correcciones a lo que se daba por hecho
1. **El Dashboard no usa `planta.resumen_estados`.** Llama a `/api/dashboard/resumen` (`series.service.ts`, `leerResumen`), que arma los estados con `bandeja.SesionesMarcha`, intervenciones y eventos: 72–113 ms. `resumen_estados` solo lo ejecutan `/api/equipos/:codigo/bloques` y `/resumen`, que no aparecen llamados en el frontend. Por tanto corregirlo no cambia los minutos del Dashboard; el punto 34 sí cambia los minutos ENCENDIDO/EVENTO de Gráficas y lo que el resumen diario toma de los tramos.
2. **«Planta noviembre, 16 variables» no se puede pedir desde la web.** `graficas.service.ts:54` limita a 4 variables y el servicio rechaza fechas fuera del mes con datos (hoy, diciembre). No merece más trabajo.

## A · Tiempos (local, mediana, ms)
| Pantalla | 12 días dic | nov | jul–dic |
|---|---|---|---|
| Bandeja | 203 | 220–454 | 1.241–2.262 |
| Ficha CERO-003 | 240 | 357–474 | 2.085–2.844 |
| Ficha CERO-001 | – | 274 | 799 |
| Producción | 534 | 337–963 | máx. 62 días |
| Energía | 325 | 241–398 | máx. 62 días |
| Gráfica planta, 2 / 4 variables por hora | 735 / 525–624 | no permitido | no permitido |
| Gráfica línea / CERO, 4 variables | 205 / 99 | no permitido | no permitido |
| Mantenimiento | 287 | 138–340 | 229 |
| Mantenimiento: KPI / tendencia | – | 153 | 278 (6 meses) |
| Dashboard: resumen / serie corriente | 72 / 61 | 93 / 105 | 83 / 382 |
| Red | 104 | 116 | máx. 62 días |
| Planta: momento / CERO | 98 / 80 | 100 / 48 | 109 / 83 |
| Árbol por periodo / Auditoría | 44 / 57 | 54 / 7 | 37 / 63 |
| `resumen_estados` (sin pantalla) | 2.753 | 2.687 | 2.912 |

Ningún servicio lanzó dos veces la misma consulta con los mismos parámetros dentro de una llamada (columna «repetidas» = 0). No se comprobó si el frontend repite peticiones al cambiar de pestaña.

### Bandeja jul–dic
- Devuelve **17.674 casos, 12,8 MB de JSON** (542 KB con gzip). De 2.379–2.625 ms, **1.532–1.781 ms son CPU de Node** (M): el freno principal es leer y armar filas, no SQL.
- Cambio: el servidor cuenta y agrupa todo, y envía los casos por páginas. Meta < 700 ms en local (E, sin prototipo). Riesgo medio: filtros, Pareto y contadores hoy trabajan sobre la lista completa.
- Probado y descartado: `RECOMPILE` y `MAXDOP 1` al agrupar sobrecargas. Datos iguales, pero con corridas alternadas no hubo mejora (medianas ≈2.200 y ≈2.450). Reescribirlo con `GROUP BY` fue más lento (194 → 442 ms, 0 diferencias).

### Ficha jul–dic
| Parte (CERO-003, 94.272 lecturas) | Hoy | Variante | |
|---|---|---|---|
| Leer lecturas: 362.501 lecturas lógicas; el índice no trae frecuencia, potencia ni bus DC | 553 | 90 | M, sobre copia temporal de un CERO ya ordenada |
| Crear índice de `#lx` | 156 | 0 | E |
| Serie de la máquina + serie por motor | 456 | 236 | M, 0 diferencias en 3.929 + 7.858 filas |
- Total: ≈2.085 → ≈1.250 (E, suma de partes). Servidor: 2.209 → ≈1.300 (E, misma proporción).
- Cambio: añadir `frec_prom_chz, pot_prom_w, bus_dc_prom_v` como incluidas en `IX_LectInv5_equipo` (hoy 85 MB; +25 MB o menos, E) y un solo agrupado por hora e inversor. Leer por la clave agrupada no ayuda (555 ms).

### Producción, Energía y Gráficas
- Producción: una sola consulta ocupa casi todo (6 → 328 de 337 ms); 25 consultas, casi todas en paralelo. Ya usa el resumen diario. Sin mejora probada.
- Energía: 19 consultas en paralelo; varias rehacen la tabla de inversores por línea. Unirlas ahorraría conexiones más que tiempo. Sin mejora probada.
- Gráfica de planta: por día, `kwh`, `marcha` y `arr` podrían salir de `ResumenDiarioEquipo`. Sin probar; el día del resumen es UTC, y habría que cuadrarlo con el de la gráfica.

### `planta.resumen_estados`
- 1.639 de 2.896 ms se van en buscar el umbral vigente fila por fila (142.968 búsquedas); el resto, en releer y clasificar.
- **¿Puede leer los tramos?** Solo para periodos dentro del mes abierto (hoy, diciembre: 283 tramos, todos con acumulados). En CERO-001 y CERO-003 dio las mismas horas que los tramos. **No** para julio–octubre (378 tramos sin acumulados) ni noviembre (ningún tramo iniciado).
- Como ninguna pantalla lo usa, lo sensato es retirar sus dos rutas, no acelerarlo.

## B · Lógica repetida
| Qué | Dónde | ¿Difieren hoy? | Pieza única |
|---|---|---|---|
| **Estados del CERO, 3 reglas** | `series.service.ts` (`construirBloques`); `R__planta.resumen_estados.sql`; `R__planta.recalcular_estados_equipo.sql` | **Sí.** Dashboard frente a tramos, 1–12 dic, 52 CEROS: EVENTO 85 h y 2.875 h; APAGADO 7.206 y 3.461; ENCENDIDO 6.437 y 6.186; en 19 CEROS ENCENDIDO difiere > 15 min. Los dos procedimientos coinciden en los 2 CEROS probados | Primero decidir qué es EVENTO: en Dashboard dura lo que el evento; en tramos marca el resto del ciclo. Luego, tramos como única fuente del mes abierto |
| Intervalo de MANTENIMIENTO | Los mismos tres | **Sí, por regla.** Dashboard: retiro → regreso, sin ANULADAS. Procedimientos: `fecha_inicio` → `fecha_fin`, sin filtrar ANULADAS. 5 de 21 intervenciones tienen fechas distintas; hoy hay 0 anuladas | Función en línea `mantenimiento.intervalos_fuera_servicio` |
| Marcas por umbral y parámetros por instante | `resumen_estados` y `recalcular_estados_equipo` (bloques casi iguales); umbrales también en `detectar_paros_y_advertencias`, `obtener_tendencia_variable`, `recibir_lote_ventanas_5min` | En los dos primeros, no | Desaparece al retirar `resumen_estados`; los otros, sin comparar |
| Marcha una vez por instante y kWh (resumen + bordes) | `energia.repository.ts:59`, `mantenimiento.repository.ts:53,273,347,417,508`, `periodo.repository.ts:93`, `vista.repository.ts:186,292,297`, `obtener_detalle_lote.sql:103` | kWh por línea de Producción, igual al crudo en 4 líneas; el resto, sin comparar | Ampliar `shared/resumenDiario.ts`, ya compartido en parte. No función multisentencia |
| Lote vigente en un instante | `bandeja.repository.ts:131`, `periodo.repository.ts:143`, `vista.repository.ts:413` | Bandeja incluye el instante exacto de cierre; las otras, sin comparar | Función en línea; en Bandeja mantener la precarga, que es más rápida |
| Precio de calidad PRIMERA | `bandeja.repository.ts:110,120`, `energia.repository.ts:238`, `vista.repository.ts:106`, `CostoOportunidad.sql:59`, `obtener_series_grafica.sql:429` | Sin comparar | Vista `produccion.PrecioPrimera` |
| Parámetro vigente | 16 procedimientos y 4 repositorios leen `sistema.Parametros` directo, aunque existe `sistema.valor_parametro` | Sin comparar | Usarla para un valor suelto; nunca por fila (es escalar) |
| Utilidades del backend | `fechaIso` ×6, `consulta` ×6 o más, `romano` ×2, `MARGEN_ATRASO_MIN = 1440` ×3 | Las 6 `fechaIso` tienen texto distinto; el margen es igual | `shared/fechas.ts` y `shared/consulta.ts` |

**No unir:** kWh por línea de Producción (toda la línea: L2 noviembre 16.809,552) y de Energía (solo CEROS: 4.988,465). Ambos coinciden con el crudo; son cosas distintas.

## Sin uso
Búsqueda en backend, guiones del proyecto y módulos SQL de la base:
- **Nadie los llama:** `bandeja.Bandeja` (vista), `bandeja.registrar_paro`, `mantenimiento.guardar_repuestos_intervencion`.
- **Sin pantalla:** `planta.resumen_estados` y su auxiliar `resumen_estados_sin_lecturas`.
- `planta.recalcular_estados_equipo` sí se usa (`retencion/tramosEstado.ts:43`).
- `red.MedicionesPorVariable` la usan `obtener_tendencia_variable` y `lecturasPrueba.ts`.
Antes de borrar, confirmar que no haya pantallas pendientes que los vayan a usar.

## C · Prioridad
| # | Cambio | Beneficio | Riesgo | Tamaño aproximado |
|---|---|---|---|---|
| 1 | Decidir la regla de EVENTO y MANTENIMIENTO, y alinear los tramos | Dashboard y Gráficas dejan de contradecirse | Medio | 1–2 procedimientos, 20 líneas; más si cambia el Dashboard |
| 2 | Ficha: columnas incluidas y un solo agrupado | ≈ -40 % en periodos largos | Bajo | 1 migración (10 líneas) + `ficha.repository.ts` (60) |
| 3 | Bandeja por páginas | La mayor mejora visible | Medio | 5–6 archivos, 250 líneas |
| 4 | Confirmar gzip en nginx para `/api` | 12,8 MB → 0,5 MB por la red | Bajo | 3 líneas |
| 5 | Retirar rutas `/bloques` y `/resumen`, `resumen_estados` y los tres sin uso | Una copia menos de la regla | Bajo–medio | 6–8 archivos, casi todo borrar |
| 6 | Utilidades y precio PRIMERA compartidos | Mantenimiento, no velocidad | Bajo | 10 archivos, 120 líneas |

**Antes de desplegar el punto 34:** resolver el #1, al menos MANTENIMIENTO. Los tramos usan inicio → fin e incluirían una intervención anulada. No bloquea técnicamente: el mes abierto se puede recalcular después, pero un mes ya cerrado no se reescribe. Conviene que quede bien antes de cerrar diciembre. #2 y #3 pueden ir después.

## Sin comprobar
- El servidor: tiempos, gzip y memoria. Sus cifras son las del encargo o proporciones.
- Varios usuarios a la vez, navegador, detalle de lote de Producción, Administración y guardados.
- El total de Ficha con las dos mejoras juntas y el tamaño real del índice; exige modificar la tabla.
- La Bandeja por páginas, que no tiene prototipo.
- La igualdad de los dos procedimientos de estados en los otros 50 CEROS, y las copias marcadas «sin comparar».
- El efecto exacto de los tramos en el resumen diario.
