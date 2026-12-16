# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

> Aquí solo lo vigente. Todo lo anterior está en `ESTADO_HISTORICO.md`: buscar el título, nunca leerlo completo.
> Al cerrar una conversación, la sección ya cumplida se mueve al historial.

## Siguiente conversación (17/12/2026) · bloque 4
**Con commit local y sin push.** Todo lo del 15/12: árbol con periodo, 1M/2M, oración de Planta, fecha local por pestaña, caja de equipo común, recuadros
de 40 px, dona nueva y las dos correcciones del Dashboard. Últimas pruebas: 427 (servidor) y 353 (página), anteriores a los retoques finales de la dona y a
las dos correcciones; de estas solo se revisaron los tipos.

**0. Hecho (15/12):** la raya de mantenimiento va siempre en 270° (con varios en el periodo, el primero; los demás en su fecha) y la tabla «Resumen del
período» sigue al ciclo elegido. Código: `DonaCiclos.tsx` (`ORI`) y `DashResumen.tsx` (`filasDeCiclo`).

**1. Reglas vigentes (decididas por el usuario, no volver a preguntar):**
- **Pruebas:** en lo de pantalla no se hacen pruebas ni capturas; él mira. Cualquier prueba indispensable (cálculos, datos) se le pregunta antes, en el plan.
- El árbol elige lo grande para todas las pestañas: periodo y línea o banco. Nunca CEROS, tramos ni sus números. Es la fecha «padre».
- Al entrar, la fecha es el último mes con datos. La ✕ y Esc borran todo (fecha, línea, equipo y fecha local) y vuelven a ese mes. Solo se pide
  «Ahora elige una línea»; ya no existe «Ahora elige un periodo».
- La fecha elegida dentro de una pestaña es local y temporal: no mueve el árbol y se borra al cambiar de pestaña. Sin letrero que lo avise.
- Dashboard y Equipos usan la misma caja (`CajaEquipo.tsx`, igual tamaño y letra): fechas (varios meses), línea, y CERO o Tramo con su número. Entra el
  primer CERO que trabajó; con fecha local se conserva el elegido. Los tramos aún no tienen ficha ni gráficas.
- Momento y ficha admiten hasta 366 días (`MAX_DIAS`).
- Planta: oración de la línea (`planta/FraseLote.tsx`); ahí solo se elige el lote; en azul solo la fecha, los CEROS, las piezas por minuto y el lote.
- Recuadro de datos de cada pestaña: 40 px de alto (`--altoCaja` en `.hd`) y dato principal en 16. «Línea» en la dona dice solo la línea, sin caja ni tomas.
- Todo CERO lleva «1M» o «2M» (`motores.ts`; 28 y 42). El aro interno solo sale en los 2M.
- Dona (`DonaCiclos.tsx`): el mes corta los dos aros y su nombre va por fuera. En el centro, las fechas del mantenimiento: abajo el inicio, arriba el fin. Con un
  ciclo cerrado elegido, las del que lo cierra; en curso, las del que lo abrió.
- Ciclos (`series.service.ts`): el mantenimiento cierra su ciclo y el siguiente arranca en su fin; cuentan también los anteriores a la primera lectura.
- A futuro: el árbol se filtra según el rol o área del usuario. Por decidir: guardar en memoria lo ya consultado; elegir el año para 2027.
- Límites conocidos: en rangos largos la lista trae los CEROS conectados en la fecha final; los tramos de la oración de Planta son los activos hoy; el momento
  usa el detalle de 5 min, así que al archivar meses saldrían CEROS «sin trabajo».

**2. Bloque 4 (plan presentado, sin aprobar; nada ejecutado).** Cada paso con su «sí»: 1 respaldo de `VERTEX_V2` y prueba de los 5 procedimientos sin
caso real · 2 guion **V086** (V085 ya está usado) · 3 ensayo en copia · 4 corte local, queda en 67 tablas · 5 push, buscando antes claves, IP o datos
privados · 6 servidor: respaldo, base nueva con otro nombre, código aparte, comparar usuarios posteriores al 10/12 y medir tiempos · 7 cambio de nombres:
la actual pasa a `VERTEX_PRUEBA_124` y la nueva a `VERTEX_DEMO`.
- Ojo: el push publica solo la demo de Cloudflare (`workers.dev`); Netlify ya no interviene. El servidor es SQL Server Express con 2 núcleos: los tiempos
  de menos de 1 s no están garantizados allí. Tras el paso 4 no se puede minar con las herramientas actuales.

**Rendimiento, lo que falta:** Mantenimiento de septiembre (mediana 0,9 s) y la primera carga de Planta pasan a veces de 1 s; picos sueltos de 2 a 4 s sin
causa hallada. Un índice o resumen nuevo se decide tras medir en el servidor.

**Forma de trabajo (15/12):** un agente Sonnet por tarea independiente, hasta 5 en paralelo, máximo 30 llamadas; Opus encarga y revisa el diff; pruebas solo con permiso.
Quien escribe el guion de base no escribe ni corre sus pruebas.

**Falta que el usuario lo vea en pantalla:** los puntos 0 y 1, Mantenimiento por línea y árbol de Planta en septiembre.
**Sigue abierto de antes:** solo se corrigen errores de cálculo, no de minado; horas paradas por línea; pedir equipo o tramo al registrar un paro; «Anotar
causa» no guarda; la gráfica de un CERO doble mezcla motores; qué mide el contador de línea; m² del lote completo frente al mes; D-01 y D-08.
**Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`).
**Archivos a leer:** solo esta sección.
