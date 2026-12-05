# F02a · Investigación BI/UX y migraciones propuestas para la consola de administrador

**Estado:** aprobada (29/11/2026). Commit `F02a: …` y marca de git `fase-F02a`, sin push.

## Conversación y agentes (29/11/2026)
- Yo (Opus 5.5) reuní lo investigado y escribí los documentos.
- A1, investigador BI/UX (Sonnet 5.5): NN/g, W3C y Fowler.
- A2, investigador de datos (Sonnet 5.5): Microsoft Learn.
- Aclaración del usuario: la "consola de administrador" es la sección de administrador de la web publicada, que se usa en el celular y en el computador. No hay pantallas en planta.

## Entregables
- `01_investigacion_bi_ux.md`: hallazgos BI/UX y las 6 secciones propuestas (Pendientes, CEROS, Sondas, Cajas, Sesiones huérfanas, Auditoría), cada una en celular y en computador.
- `02_migraciones_propuestas.md`: V011 (sondas), V012 (cajas, nodos, tomas, inverters), V013 (sesiones, avisos, marcas manuales) y V014 (retención), sin código.

## Archivos tocados
- Nuevos: los dos entregables.
- Editados: este `ESTADO.md` y la fila F02a del `CLAUDE.md` raíz.
- No se tocó código ni la base de datos.

## Pruebas
No aplica: es un documento. Las fuentes y sus limitaciones se indican en cada entregable.

## Decisiones del usuario (29/11/2026, ver `02_` §4 y §6)
1. **Retención por capacidad**, solo en `VERTEX_REAL`: al llegar al 80 % del espacio se borra lo más antiguo hasta bajar al 50 %. Los 30 días eran solo un supuesto.
2. **Regla de huecos:** hasta 24 h sin señal cuenta como APAGADO. Desde 24 h se abre un aviso de color según el ciclo: rojo "Para mantenimiento" (≥ 30 % de eventos), amarillo "Algo pasó" (con eventos) o gris "Sin eventos". Tiene los botones "Mantenimiento" y "Apagado" y una lista exportable. "Parado" pasa a llamarse "apagado".
3. **SQL Server:** el servidor ya tiene 2025 Express, que es gratis. [corregido en S0 (05/12/2026): límite operativo de 10 GB por base, fijado por el servidor, decisión del usuario del 03/12/2026]. En la etapa final se usará la base de la empresa (supuesto: 2 TB).
4. **Volumen** para 70 CEROS cada 5 min: 1,5–4,1 GB/mes (estimado). Se confirma midiendo en el piloto.
5. **Copia fija de la Opción A:** antes de empezar a programar la Opción B (F03), se deja una copia quieta del proyecto con la Opción A disponible, por si la empresa no permite leer los inverters. Propuesta: una marca de git `opcion-A` y una carpeta hermana de solo lectura (`VERTEX.APP-opcionA`, con `git worktree`). Se hará con la aprobación del usuario al iniciar F03.

## Pendiente
- El espacio libre real del disco del servidor actual.
- La ventana de asociación y el tiempo de gracia de la baliza (en el piloto).
- Los registros GA500 de la falla y la potencia.

## Cómo corregir esta fase
Leer este archivo y los dos entregables. Para el contexto, `docs/evaluacion-opciones-captura/07_base_datos_backend.md` y `11_aclaraciones_y_decisiones.md`.

## Para empezar
- Leer solo este archivo y luego:
  - `docs/evaluacion-opciones-captura/11_aclaraciones_y_decisiones.md`: decisiones de F01b, sobre todo §1c y §2.
  - `docs/evaluacion-opciones-captura/07_base_datos_backend.md`: tablas V011/V012 propuestas.
  - `database/CLAUDE.md`, solo si hace falta para las migraciones.
- Primer mensaje (regla del `CLAUDE.md` raíz), breve y en este orden: 1) agentes; 2) parte de la fase; 3) cómo; 4) qué modelo elige el usuario para la conversación y qué modelo usa cada agente. Después, esperar la aprobación.

## Decisiones de F01 que afectan a F02a
- Opción B: un nodo ESP32 por caja de inverters lee los 2 GA500 por Modbus. Cada toma tiene su puerto 1-Wire y en el CERO va solo la sonda DS18B20, identificada por su código ROM.
- Consola de administrador: asignar sondas a CEROS, cambiables en los dos sentidos y con historial. También dar de alta y de baja sondas, cajas, tomas e inverters.
- P1: después de 24 h sin datos de la sonda, la app avisa al administrador, que marca a mano "mantenimiento" o "parado". Por ahora no hay un estado automático.
- No hay estado "sin datos". El nodo guarda 24 h y reenvía los datos al volver la red.
- Retención: el detalle de cada CERO se guarda ~1 mes o hasta que cierre su ciclo; después quedan los totales y las gráficas. Esto cambia la regla actual "nunca se borran mediciones".
- Sesiones de marcha por toma: se asocian a una sonda si esta aparece en el mismo puerto (ventana de ~30 min, estimada). Si no aparece, quedan como sesiones huérfanas para revisión manual.
- Baliza o LED por toma cuando hay marcha sin sonda: estado visible también en el dashboard.

## Reglas
- Sin código ni push. Commit solo con "aprobado".
- Sin contraseñas, IP ni valores de `.env`.
- Lo tomado de internet va en **negrilla**, con cita (Autor, año) y referencias APA 7 al final.
- Primera persona y respuestas concisas.
