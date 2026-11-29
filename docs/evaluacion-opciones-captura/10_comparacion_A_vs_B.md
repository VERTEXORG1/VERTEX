# Comparación de las dos formas de captura: A (dispositivo por CERO) frente a B (nodo por caja de inversores)

Fecha: 28/11/2026. Reúno aquí los nueve informes por rol (`01_…` a `09_…`). No elijo ninguna opción: la decisión es mía como usuario y administrador del sistema, y la tomaré con esta tabla y los pendientes del final. Las cifras marcadas como "estimado" no tienen cotización ni medición en planta; las fuentes de internet están citadas en cada informe.

> **Corrección F01b (29/11/2026).** Elegí la **Opción B**. En el CERO va solo la sonda DS18B20, sin vibración. Por eso, en B ya no aplican las filas de vibración (criterios 3 y 4, en lo que toca a la vibración) ni el sensor de vibración del §1. Tampoco aplica el estado SIN_DATOS del §5: el ESP32 guarda 24 h con su RTC y reenvía los datos al volver la red. Los costos de B quedan reemplazados por los de `11_09c_fuente_baliza_costos_F01b.md`, que usan el Wi-Fi de la compañía y una fuente de 110 V a 5 V por caja, sin baterías ni mano de obra externa: con imprevistos, ~144 M COP de inversión y ~205 M a 3 años (estimado). Las decisiones y los pendientes P1–P4 están en `11_aclaraciones_y_decisiones.md`. Dejo el resto como registro de la comparación.

## 1. Las dos opciones en una línea

- **A:** cada CERO lleva su propio dispositivo (ESP32, RTC, sonda de temperatura, vibración, pinza de corriente, power bank, caja IP65 con imanes, microSD, Wi-Fi). El dato viaja con el equipo.
- **B:** cada caja de inversores tiene un nodo fijo que lee los dos inversores por Modbus (frecuencia, corriente, voltaje, potencia, estado, fallas), y cada CERO solo lleva su sonda y su sensor de vibración en un cable de 2–3 m. El CERO se identifica por el código de su sonda y se asocia a la toma donde se conecta.

## 2. Criterios medibles

| # | Criterio | A | B | Informe |
|---|---|---|---|---|
| 1 | Variables disponibles | Temperatura, vibración, corriente por pinza (y batería) | Temperatura, vibración + 7 del inversor (frecuencia, corriente, voltaje, potencia, RPM estimada, estado, fallas) | 02, 03, 06 |
| 2 | Calidad de la corriente | Dudosa a la salida de un variador (armónicos, frecuencia variable); exige un ensayo contra un instrumento de referencia | La da el propio inversor; direcciones de registro del GA500 [PENDIENTE confirmar en su manual] | 01, 02 |
| 3 | Vibración interpretable | Solo puede medir cuando la corriente está estable; no conoce la velocidad | Puede medir solo a frecuencia estable y comparar por frecuencia; descarta golpes por curtosis y factor de cresta | 03 |
| 4 | Detección de fallas sin vibración | Corriente y temperatura | Además potencia, frecuencia, RPM y códigos de falla del inversor | 03, 06 |
| 5 | Identificación del CERO | Directa: el dispositivo es del CERO (como hoy) | Depende de que la sonda y el cable de potencia queden en la misma toma; riesgo de cruce de datos | 06, 08 |
| 6 | Alcance de una falla del sistema | 1 CERO | 2 tomas por nodo; la fuente o el enlace pueden afectar varias cajas | 04, 06 |
| 7 | Tarea recurrente del operario | Cargar o cambiar el power bank; retirar y montar la caja al lavar | Conectar el cable de sonda y vibración en cada arranque; sin baterías | 08 |
| 8 | Autonomía y energía | Power bank de 20 000 mAh: ~2–2,7 días con Wi-Fi permanente, ~5–7 días con Wi-Fi solo al enviar (estimado); algunos bancos se apagan con consumo bajo | 24 V centralizados: ~1,5 W de media y ~11 W en pico por nodo con módem (estimado); con la carga media, 1,5 mm² a 60 m (estimado) | 04 |
| 9 | Exposición al calor y al lavado | Batería de Li-ion cerca del vapor y de los golpes | Cable y conector del CERO expuestos al arrastre, al lavado y al vapor | 04, 08 |
| 10 | Conectividad | 70 clientes Wi-Fi móviles, roaming del ESP32 débil; ~14–57 MB/mes por unidad (estimado) | 60 clientes fijos, antena y AP fijados una vez; celular de respaldo por línea (6 módems) o por caja; ~24–67 MB/mes por nodo (estimado) | 05 |
| 11 | Cambios de base de datos | V011: sondas por código ROM, asignación sonda-CERO con vigencia, auditoría, cuarentena | V011 + V012: cajas, nodos, tomas, inversores, perfiles de registros, presencia en la toma | 07 |
| 12 | Cambios de firmware y API | Contrato de lote v2 con código de sonda; la v1 actual sigue válida | Lote con varias tomas y sondas, lectura Modbus, cola en LittleFS, canal de configuración hacia el nodo | 01, 07 |
| 13 | Volumen de datos (40 CEROS por minuto, con índices) | ~4 GB/mes | ~9 GB/mes | 07 |
| 14 | Inversión inicial (70 CEROS) | ~84 M COP (estimado) | ~183 M COP; ~210 M con imprevistos (estimado) | 09 |
| 15 | Operación anual | ~25 M COP (estimado; sobre todo daños y baterías) | ~26 M COP (estimado) | 09 |
| 16 | Costo total a 3 años | ~175 M COP (rango 140–230 M, estimado) | ~261 M COP (rango 200–320 M, estimado) | 09 |
| 17 | Sensibilidad del costo | Crece con el número de CEROS | Casi todo fijo por cajas: con 30 cajas, ~170 M; con solo 40 CEROS, ~230 M (estimado) | 09 |

## 3. Ventajas

| A | B |
|---|---|
| Ya funciona la cadena RTC → cola → lote → base (CERO-011). | Datos del inversor más ricos y confiables que una pinza. |
| El modelo actual de la base ya la soporta ("un dispositivo = un CERO"). | La vibración se puede medir a velocidad conocida. |
| El dato sigue al CERO aunque cambie de toma: horas continuas. | Sin baterías en el CERO; energía fija desde el tablero. |
| Costo bajo al empezar y crece por equipo; se puede instrumentar por etapas. | Nodos fijos: antena, red y actualizaciones más fáciles de controlar. |
| No hay que intervenir los tableros de 440 V. | Códigos de falla del inversor disponibles para mantenimiento. |

## 4. Riesgos

| Riesgo | A | B |
|---|---|---|
| Regla "hueco > 30 min = MANTENIMIENTO" | Batería agotada → falso mantenimiento | CERO desconectado o trasladado → falso mantenimiento y ciclo cerrado |
| Datos mal asignados | Bajo | Medio: sonda y potencia en tomas distintas, o cambio de toma no detectado |
| Ambiente | Calor y golpes sobre la batería y la caja | Cable de 2–3 m y conector expuestos; ruido eléctrico de los variadores sobre RS-485 y 1-Wire |
| Seguridad eléctrica | No aplica | Trabajos en tableros de 440 V (RETIE, bloqueo y etiquetado); una configuración errónea podría permitir escribir al variador |
| Medición | Corriente por pinza poco exacta con variador | Mapa de registros distinto en inversores que no son GA500 |
| Abastecimiento | Tasa real de daño desconocida | Sondas DS18B20 falsificadas comprometen la identificación por código ROM |
| Comunes | OTA con solo ~7 % de memoria libre en el ESP32; tope de 10 GB por base de SQL Server Express [PENDIENTE verificar] | Lo mismo |

## 5. Lo que vale para las dos opciones

- La asignación de cada sonda a un CERO, cambiable en los dos sentidos y con historial (requisito del diagnóstico, §6), se necesita en A y en B (informe 07, V011).
- Ambas necesitan un estado nuevo, SIN_DATOS o DESCONECTADO, distinto de MANTENIMIENTO, y un latido del dispositivo o del nodo (informes 06 y 07). Sin eso, cualquier corte de red o de batería cierra ciclos falsos.
- Con 40 CEROS por minuto, ambas llenan una base Express en pocos meses (A en ~2–3,5, B en ~1–2). Habría que decidir agregación, menos frecuencia, archivado o licencia [PENDIENTE].
- El umbral de vibración de 4,5 mm/s no aplica de forma directa a un motor de 2 HP en ISO 10816-3 / 20816-3; en ambas opciones haría falta una línea base propia por CERO (informe 03).

## 6. Pendientes que pueden cambiar la comparación

1. Manual técnico del GA500: direcciones de registro, máximo de esclavos, terminación (02, 01).
2. Cuántos inversores no son GA500 y de qué modelos (02, 06).
3. Desglose real del ~1.200.000 COP de A y cotizaciones de B (09).
4. Ensayo de la pinza SCT-013 a la salida de un variador (02).
5. Medición de Wi-Fi en planta y de la atenuación de las cajas; cobertura celular interior (05).
6. Temperatura real del tablero y de la caja; si el GA500 ofrece 24 V auxiliares (04).
7. Con qué frecuencia se trasladan CEROS entre tomas, quién los lava y con qué guantes (06, 08).
8. Si cabe una luz por toma en las cajas (08).
9. Límite real de SQL Server 2025 Express y política de retención de datos (07).
10. Prueba piloto en planta para los criterios que hoy quedan estimados (03, 08).

## Referencias

Informes internos de la Fase 1 (28/11/2026), en `docs/evaluacion-opciones-captura/`: 01 Electrónica y embebidos; 02 Eléctrico y accionamientos; 03 Vibraciones; 04 Alimentación; 05 Conectividad; 06 Mantenimiento y confiabilidad; 07 Base de datos y backend; 08 Experiencia del operario; 09 Costos y abastecimiento. Las fuentes externas de cada cifra están en las referencias APA 7 de cada informe.
