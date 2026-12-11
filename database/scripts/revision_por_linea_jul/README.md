# Revision por linea de julio (corte de linea, modo demo)

Decision 11/12/2026: la base demo se construye «por tramos, como un muro». Cada linea se evalua solo hasta su ultimo dato minado (corte de linea); lo no minado no genera alarmas.
Solo `VERTEX_PRUEBA` (modo demo = 1). Escrito por el agente 09; revisa Opus; ejecuta solo con «sí» nuevo del usuario (corridas completas con permiso).

## Cambio en procedimientos (`database/procedures/`)
- NUEVO `R__fn_vx_corte_lineas.sql`: corte por linea derivado de los datos (ultima lectura de inversores/nodos de la linea). Modo 0: `9999-12-31` (sin recorte). Linea sin lecturas (L1, L4): `0001-01-01`.
- `sp_vx_interrupciones_revisar`: hueco abierto de un nodo medido hasta el corte de su linea (no crea SIN_DATOS); «nodos activos» de una caida de planta = solo nodos de lineas cuyo corte >= inicio de la isla (sin cortes de planta falsos).
- `sp_vx_paros_revisar`: el «hasta» de cada sesion es el corte de su linea (sin paros de fin de lote ni paros abiertos hasta «ahora»).
- `sp_vx_cambios_estado_detectar`: el «ahora» y el umbral de silencio de cada CERO se recortan al corte de la linea de su ultima toma (sin SIN_DATOS de CEROS cuya linea ya termino).
- `sp_vx_minado_revisar`: INTERRUPCION_FIN_INVALIDO, INTERRUPCION_SIN_RESOLVER y PARO_SIN_FIN (paros sin toma ni equipo) omiten filas ABIERTAS cuya linea (o toda la planta) aun no llega al fin del mes.
- Las versiones anteriores estan en `previo/` (copia de git HEAD antes del cambio). Las revierte `aplicar_procedimientos.sh revertir`.

## Etapas (`corre.sh`)
`cuenta` = una sola transaccion con ROLLBACK final (conteos antes/despues, errores abiertos de julio por codigo, L2 antes/despues). `completa` (CONFIRMO=SI) = de verdad:
05 conteos antes (00 L2, 40 estado) · 10 aplicar procedimientos · 15 limpieza (corte falso 61, paros 1439/1440/1479/93 falsos, 36 SIN_DATOS) · 30 interrupciones + estados + paros dia a dia + resolver_mes · 60 indexar y `sp_vx_minado_revisar` · 50 comprobacion (0 errores ABIERTOS de huecos/paros sin fin, 0 cortes de planta abiertos, 0 SIN_DATOS abiertas, 0 paros desde el corte) · 00 L2 despues (debe coincidir con antes).
Otros: `aplicar_procedimientos.sh aplicar|revertir`, `verificar_sintaxis.sh` (bash -n + PARSEONLY, sin tocar la base).

## Riesgos
1. La limpieza 15 es la unica excepcion a «sin parches» (aprobada); sus guardas hacen THROW si los conteos no son 96 = 2 + 1 + 93 y 36 SIN_DATOS sin paros.
2. Con modo demo = 0 los procedimientos quedan identicos; con modo 1 el corte se recalcula en cada llamada (4 lineas, barato). Al minar un tramo nuevo de una linea, su corte avanza solo.
3. `INTERRUPCIONES_REVISADO_HASTA` es global: al extender una linea ya pasada, correr la revision con `@desde` explicito (como 30_revision).
4. `cambios_estado_detectar`: un CERO sin toma (solo mediciones del piloto) conserva el «ahora» global.
5. resolver_mes.sql es el generico de L2 (no se toca); tras la limpieza no hay interrupciones que resolver en julio.
