# F02a · 02 · Migraciones propuestas para la sección de administrador

Fecha: 29/11/2026. Es solo una propuesta en papel: no escribí SQL ni toqué la base. Parto de las tablas V011/V012 del informe `07_base_datos_backend.md`, de las decisiones de F01b (`11_aclaraciones_y_decisiones.md` §1c y §2) y de las tablas que ya existen (V003, V004, V008, V010). Se mantiene la regla de siempre: la aplicación escribe solo por procedimientos `sp_vx_*`, y cada cambio de administrador queda en `Auditoria` (V004, que ya guarda el antes y el después en JSON, el usuario, la IP y la fecha). Lo que tomé de internet lo investigó el agente A2 (Sonnet 5.5) en Microsoft Learn.

## 1. Resumen

| Migración | Para qué | Tablas nuevas |
|---|---|---|
| V011 | Sondas y su asignación a CEROS, con historial | `Sondas`, `AsignacionSondaCero` |
| V012 | Cajas, nodos, tomas e inverters | `CajasInversores`, `Nodos`, `Tomas`, `Inversores`, `TomaInversorHistorial`, `PerfilesRegistros`, `TomaPresencia` |
| V013 | Sesiones de marcha, avisos y marcas manuales | `SesionesMarcha`, `LecturasPendientes`, `AvisosAdmin`, `MarcasEstadoCero` |
| V014 | Retención por capacidad (purga al 80 %, hasta el 50 %) | `ResumenVariableHora`, `ResumenVariableDia`, `EjecucionesMantenimiento` y un cambio de índice en `Mediciones` |

## 2. V011 · Sondas y asignaciones

| Tabla | Qué guarda | Reglas |
|---|---|---|
| `Sondas` | ROM de la sonda (único), tipo (DS18B20), estado (`POR_ASIGNAR`, `ACTIVA`, `BAJA`, `EXTRAVIADA`), fecha de alta y observación | Una sonda nunca se borra: pasa a `BAJA`. Si llega un ROM nunca visto, se crea sola como `POR_ASIGNAR` y aparece en Pendientes. |
| `AsignacionSondaCero` | Sonda, CERO, vigente desde, vigente hasta (vacío = vigente), motivo y usuario | Cada sonda y cada CERO tiene como máximo una asignación abierta, y las vigencias no se traslapan. Asignar cierra en el mismo paso la vigencia anterior de la sonda y la del CERO, así que sirve en los dos sentidos. |

Elegí una vigencia propia ("desde / hasta") y no las tablas temporales de SQL Server. Estas **guardan la hora del sistema en que se hizo el cambio, en UTC, y no la fecha real del negocio** (Microsoft, 2026c), y yo necesito poder registrar "la moví el martes" el jueves. Es el patrón de vigencia de la investigación BI/UX (`01_investigacion_bi_ux.md` §2).

Procedimientos (solo nombres): registrar, asignar, desasignar y dar de baja una sonda, listar las asignaciones y ver el historial.

## 3. V012 · Infraestructura de la Opción B

| Tabla | Qué guarda |
|---|---|
| `CajasInversores` | Código (p. ej. L3-C07), línea, posición, activa |
| `Nodos` | La caja (uno por caja), el dispositivo con el que se autentica (`Dispositivos`, V010), la versión del firmware y el último contacto |
| `Tomas` | La caja, el puerto (1 o 2), la dirección Modbus y si está activa |
| `Inversores` | Fabricante, modelo (GA500), serie y perfil de registros |
| `TomaInversorHistorial` | Qué inverter estuvo en qué toma, con vigencia |
| `PerfilesRegistros` | Por modelo de inverter: qué registro Modbus es cada variable, con su escala y unidad |
| `TomaPresencia` | Qué sonda vio el nodo en cada toma, desde y hasta. La mantiene sola la captura; yo no la tecleo |

Al cambiar un nodo averiado solo cambia el dispositivo de la caja, y queda en `Auditoria`. Las bajas dejan `activa = no` con fecha.

## 4. V013 · Sesiones de marcha, avisos y marcas manuales

| Tabla | Qué guarda | Reglas |
|---|---|---|
| `SesionesMarcha` | Toma, inicio, fin, sonda, CERO y estado (`ABIERTA`, `ASOCIADA`, `HUERFANA`, `ASOCIADA_A_MANO`), con quién la asoció | La sesión se asocia sola si la sonda aparece en esa toma dentro de la ventana (30 min, estimado). Si no aparece, pasa a `HUERFANA` y genera un aviso. |
| `LecturasPendientes` | Las lecturas del inverter de una sesión huérfana, o de una sonda sin asignar | No llegan al dashboard hasta que asocio la sesión. Entonces pasan a `Mediciones` con el CERO correcto. |
| `AvisosAdmin` | Tipo (`SONDA_24H`, `SESION_HUERFANA`, `BALIZA`, `SONDA_NUEVA`, `NODO_SIN_CONTACTO`), CERO, toma o sonda, abierto desde, estado (`ABIERTO`, `ATENDIDO`, `CERRADO_SOLO`), quién lo atendió y cómo | Hay un solo aviso abierto por tipo y por elemento, así no se repiten. Se cierra solo cuando la causa desaparece, por ejemplo cuando vuelve la sonda. |
| `MarcasEstadoCero` | CERO, estado manual (`MANTENIMIENTO` o `APAGADO`), desde, hasta, motivo, usuario y aviso que la originó | La marco a mano desde el aviso de 24 h, porque no hay estado automático (P1). "Parado" pasa a llamarse "apagado" (29/11). Si es `MANTENIMIENTO`, también se crea una fila en `IntervencionesMantenimiento` (V004), que ya existe, y empieza un ciclo nuevo. |

### Aviso de 24 h sin señal: color según lo que pasó antes (decisión del 29/11)

Cuando el CERO lleva menos de 24 h sin señal, cuenta como APAGADO y no hay aviso. Pasadas las 24 h, se abre el aviso con un color que depende de su ciclo actual (desde el último mantenimiento):

| Color y texto | Cuándo | Qué hago |
|---|---|---|
| Rojo · "Para mantenimiento" | El ciclo ya pasó la regla del 30 %: al menos el 30 % del tiempo encendido tuvo eventos | Lo marco como mantenimiento y lo llevo al sitio donde se le hace |
| Amarillo · "Algo pasó" | Tuvo eventos en el ciclo, pero menos del 30 % | Lo reviso en planta y decido |
| Gris · "Sin eventos" | No tuvo eventos y se apagó | Lo reviso y marco "Mantenimiento" o "Apagado" |

- Los tres avisos tienen los botones "Mantenimiento" y "Apagado". El color siempre va acompañado del texto, para no depender solo del color (`01_investigacion_bi_ux.md` §4).
- Hay un botón "Exportar lista" (Excel o CSV) con los CEROS en aviso: color, último dato, caja y toma donde se vio por última vez. Así puedo salir a buscarlos en la planta.

**Quién revisa las 24 h y el espacio.** Express no tiene SQL Server Agent (Microsoft, 2025a; 2025b), así que nada corre solo dentro de la base. Propongo que el backend llame cada 5 min (estimado) a un procedimiento que abre y cierra los avisos. La otra opción es una tarea programada del servidor con `sqlcmd`.

**Baliza en el dashboard.** El estado de la baliza no se guarda aparte: sale de las sesiones `ABIERTA` sin sonda que llevan más del tiempo de gracia (30–120 s, estimado). El nodo además informa en su lote si la baliza está encendida, y si las dos cosas no coinciden se abre un aviso.

**Parámetros nuevos** en `ConfiguracionCalculo`: horas sin sonda para avisar (24), ventana de asociación (30 min), gracia de la baliza (60 s), nodo "Retrasado" (10 min) y "Sin contacto" (60 min), límite de almacenamiento (GB), umbral de purga (80 %) y meta tras la purga (50 %). Son estimados, salvo las 24 h y el 80/50 %, que los decidí yo.

**Variable nueva:** `FALLA_INVERSOR` (código de falla), cuando se confirme su registro en el GA500.

## 5. V014 · Retención por capacidad: purga al 80 %, hasta el 50 % (decisión del 29/11)

Los 30 días eran solo un supuesto. La regla que decidí:
- Se guarda todo el detalle mientras haya espacio.
- Cuando el espacio ocupado llega al **80 %** del límite, se borra lo más antiguo, desde la primera muestra hacia adelante, hasta que el uso baje al **50 %**.
- Aplica solo a `VERTEX_REAL`. `VERTEX_DEMO` no se purga.

### Lo que encontré
- **Express 2025 admite más espacio por base que Express 2022** (Microsoft, 2025a; 2025b). [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026].
- **Express sí admite compresión, particionado y columnstore, pero no SQL Server Agent ni la reconstrucción de índices en línea** (Microsoft, 2025a; 2025b).
- **Borrar por particiones de fecha ("ventana deslizante") es solo un cambio de metadatos: no borra fila por fila ni llena el registro de transacciones** (Microsoft, 2026a).
- **Si hay que borrar por filas, conviene hacerlo en lotes de unas 10.000, empezando por las más antiguas** (Microsoft, 2026a).
- **La clave agrupada debe ser estrecha, única y creciente; un GUID aleatorio fragmenta el índice** (Microsoft, 2026b). Hoy `Mediciones` tiene como clave un GUID.

### Volumen para 70 CEROS, un registro cada 5 min (estimado)

| Supuesto | Valor |
|---|---|
| Variables por CERO | 6 a 8: temperatura de la sonda, y del inverter frecuencia, corriente, potencia, estado y falla (más voltaje y RPM si se leen) |
| Registros por mes | 70 CEROS × 12 por hora × 24 h × 30 días = 604.800 (cota superior: motor siempre encendido) |
| Filas de `Mediciones` | 3,6 a 4,8 millones al mes |
| Tamaño por fila con índices | ~0,6 KB, medido en la demo (654.470 filas) |

| Resultado (estimado) | Cota superior (24 h) | Con turnos reales (~55 %; motor apagado = no envía) |
|---|---|---|
| `Mediciones` | 2,1–2,8 GB/mes | 1,2–1,5 GB/mes |
| JSON crudo de los 35 nodos | 0,7–1,3 GB/mes | 0,4–0,7 GB/mes |
| **Total** | **2,8–4,1 GB/mes** | **1,5–2,2 GB/mes** |

Son unas 2 a 3 veces menos que los ~9 GB del informe 07, porque ahora son 5 min en lugar de 1 min y no hay vibración. La compresión PAGE lo bajaría más; lo mido en el piloto.

| Dónde | Límite | Primera purga (80 %) | Cada purga libera (80 → 50 %) |
|---|---|---|---|
| Servidor actual (Express 2025) | 10 GB por base (límite operativo), o menos si el disco tiene menos espacio libre [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026] | Por recalcular con 10 GB (el cálculo original usaba el tope del producto) | 3 GB (80 → 50 % de 10 GB) |
| Base de la empresa con 2 TB | 2 TB | Más de 30 años | — |

Con 2 TB la purga casi nunca ocurriría. Igual queda programada, porque el límite es un parámetro (`LIMITE_ALMACENAMIENTO_GB`) y sirve en cualquier servidor.

### Lo que propongo

| Pieza | Qué hace |
|---|---|
| Índice de `Mediciones` | La clave agrupada pasa a (fecha del evento, CERO, variable), con partición diaria por fecha y compresión PAGE. Antes mido el ahorro real. |
| `ResumenVariableHora` y `ResumenVariableDia` | Por CERO, variable y hora (o día): promedio, mínimo, máximo, lecturas y marcas. Con eso se dibuja la tendencia de lo que ya se purgó. |
| Totales de estados | Ya existen en la caché de V008 (`EstadoTramos`, `EstadoCiclos`) y se conservan para siempre. `EstadoRegistros` es detalle y se purga con `Mediciones`. |
| Revisión diaria del espacio | Un procedimiento mide el espacio ocupado de la base frente al límite. Si pasa del 80 %: 1) calcula los resúmenes de los días más viejos; 2) saca esas particiones, del día más antiguo hacia adelante; 3) se detiene al llegar al 50 %. |
| `EjecucionesMantenimiento` | Registra cada revisión y cada purga (inicio, fin, días borrados, espacio antes y después, error). Si falla, aparece en Pendientes. |
| Lo que no se purga nunca | Asignaciones, presencias, sesiones, avisos, marcas, auditoría, intervenciones y los resúmenes. |

## 6. Decisiones tomadas el 29/11

1. **Retención:** la regla 80 % / 50 % del §5 reemplaza la de "~1 mes". Cambia la regla "nunca se borran mediciones" solo para `VERTEX_REAL`. Para los períodos ya purgados, el dashboard leerá la caché de V008 y los resúmenes (trabajo de F03).
2. **Regla de huecos:** un hueco ya no es mantenimiento. Hasta 24 h sin señal = APAGADO. Desde 24 h, aviso rojo, amarillo o gris (§4), y el mantenimiento sale solo de mi marca manual. Esto cambia el cálculo entregado (`sp_vx_resumen_estados`, regla 1).
3. **SQL Server:** el servidor ya tiene **SQL Server 2025 Express**, según `docs/OPERACION.md`. Es gratis y no hay que instalar nada. Esa nota debe decir "límite operativo de 10 GB por base" [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026]. Cuando se pase a la base de la empresa, ella fija la edición y el espacio.
4. **Volumen:** queda el estimado del §5 (1,5–4,1 GB/mes). Lo confirmo midiendo un mes real del piloto.
5. **Opción A de respaldo:** antes de empezar a programar la Opción B (F03), dejo una copia fija del proyecto tal como está, con la Opción A disponible, por si la empresa no permite leer los inverters (ver `ESTADO.md`).

## 7. Cómo llegan los datos filtrados a la base

1. **El nodo de la caja** lee los 2 inverters por Modbus y la sonda de cada toma. Solo toma las variables de su perfil de registros (`PerfilesRegistros`) y arma un registro cada 5 min. Es el primer filtro.
2. **El nodo envía el lote por el Wi-Fi de la planta** a la API de VERTEX (`/api/captura/lotes`). Si no hay red, guarda hasta 24 h y reenvía después.
3. **El backend** comprueba la clave del nodo, el formato y que cada variable exista en el catálogo. Rechaza lo que no cumpla. Es el segundo filtro.
4. **El procedimiento de captura** (`sp_vx_captura_lote_recibir`, ampliado) guarda el JSON crudo, ubica el CERO (toma → sonda → CERO), descarta los duplicados y escribe en `Mediciones`. Si no encuentra el CERO, manda la lectura a `LecturasPendientes`.

## 8. Pendientes que no cambian el diseño
- La ventana de asociación y el tiempo de gracia de la baliza: se fijan en el piloto.
- Cuántos días se guarda `LecturasPendientes` sin resolver (propongo 30, estimado).
- Los registros del GA500 para la falla y la potencia (pendientes desde F01).
- El espacio libre real del disco del servidor actual.

## Referencias

Microsoft. (2025a). *Editions and supported features of SQL Server 2022*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2022

Microsoft. (2025b). *Editions and supported features of SQL Server 2025*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2025

Microsoft. (2026a). *Manage historical data in system-versioned temporal tables*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/relational-databases/tables/temporal/manage-retention

Microsoft. (2026b). *SQL Server and Azure SQL index architecture and design guide*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-index-design-guide

Microsoft. (2026c). *Temporal tables*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/relational-databases/tables/temporal/overview

