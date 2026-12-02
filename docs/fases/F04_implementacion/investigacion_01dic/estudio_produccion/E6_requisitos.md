# E6 · Programa de producción: requisitos acordados con el usuario (01/12/2026)

Base elegida: **`E3_produccion.html`**. Se conserva su estilo y el **fondo de cuadrícula**. Todo es boceto con datos inventados (HTML único, sin dependencias, SVG/CSS puros, en español, horas de Colombia UTC−5).

## 1. Qué se quita de E3
- El "Atajo de página" (Todo manual / Todo automático).
- La sección entera "Parámetros con modo propio (Manual / Automático por valor)" y su ventana de ajuste.

## 2. Tabla principal (lo único visible al 100 %)
Columnas, en este orden: **Producto** (solo el nombre, sin formato) · **Formato** (solo "60×60", sin "0,36 m²") · **Línea** · **Estado** · **Inicio programado** · **Fin programado**.
- Junto al producto, pequeño, el **código único de lote** (p. ej. `L3-2612-007`).
- Se dejan los filtros de E3: "Todas las líneas" y "Todos los estados".
- Las demás cifras (piezas, m², horas, corriente) **no** van en columnas: van en el detalle y en los recuadros de arriba.

## 3. Carga de Excel
- Captura solo: producto, formato, línea, inicio programado, fin programado y m² programados. Se conserva la vista previa de E3 (filas válidas, avisos, rechazadas, Confirmar / Cancelar).
- Cada fila cargada entra como **PROGRAMADO** y recibe un **código único de lote**.

## 4. Lote, tramos y estados
- Cada fila del programa = un **lote** con código único. Un lote puede tener **varios tramos** reales (se arranca, se para, se vuelve a arrancar otro día).
- Estados: **PROGRAMADO** → **EN PROCESO** (Iniciar) → **DETENIDO** (Detener: se paró sin acabar, p. ej. producto no conforme, falta de insumo, se desmonta) → **EN PROCESO** otra vez (Reanudar = **tramo nuevo**) → **TERMINADO** (Finalizar). También **CANCELADO** si se desmonta para no volver.
- **Orden libre:** cualquier lote programado se puede iniciar en cualquier momento (p. ej. se adelanta el siguiente porque falta un insumo del anterior); la nota explica la salvedad.
- **Iniciar, Detener, Reanudar y Finalizar** piden **clave** y **nota obligatoria** (mínimo 10 caracteres). No hay sesión de clave de 10/30 min: se pide en cada cambio de estado.
- Finalizar o Detener completan el **mismo tramo**; solo Reanudar crea un tramo nuevo.
- Cada tramo grabado es **inalterable** (incorruptible): guarda quién lo inició, quién lo cerró y sus notas. Más adelante el administrador podrá borrar errores (no se dibuja ahora).
- Rol que lo hace: **Supervisor** (rol nuevo), además del ADMINISTRADOR. En el boceto solo se muestra (p. ej. "Sesión: supervisor.l3").

## 5. La hora de inicio y fin
- La hora que manda es la del **reloj del ESP32** (reloj propio con batería dentro del prototipo; no usa internet). El **inicio real** es la hora del **primer paquete** de cualquier ESP32 de esa línea que llegue después del clic; igual para Detener, Reanudar y Finalizar.
- Se guarda también la **hora del clic** (para la auditoría: quién y cuándo lo pidió).
- Si el servidor está caído: la página guarda el clic en el equipo y lo envía al volver la red; el ESP32 guarda sus paquetes y los envía después; el tramo se arma con la hora de esos paquetes. (Diseño técnico para después; en el boceto basta un aviso del tipo "Pendiente de confirmar: esperando el primer paquete de la línea 3".)

## 6. Detalle del lote (se abre al tocar la fila, **sin clave**)
- Encabezado del lote: código, producto, formato, línea, estado, m² programados.
- **KPI programado frente a real:** atraso del inicio y del fin (p. ej. "inició 2 d 4 h tarde").
- Por **cada tramo**: inicio real, fin real, quién inició / quién cerró, notas, y una **tabla de los CEROS** que trabajaron en esa línea en ese lapso: caja, CERO, horas encendido, corriente (A·h); con total. Además: piezas del sensor, m² según sensor (= piezas × área del formato), horas, A·h.
- **Total del lote** sumando los tramos.
- **m² de primera, segunda y rotura:** casillas para digitarlos, **sin clave ni nota** (más adelante vendrán solos del sistema de la compañía). Se guardan en el tramo vigente sin crear fila nueva; si se crea un tramo nuevo y no estaban digitados, aviso "Faltan m² de primera, segunda y rotura".
- Botones de estado según corresponda (Iniciar / Detener / Reanudar / Finalizar / Cancelar), cada uno abre la ventana de **clave + nota**.

## 7. Recuadros de arriba
- **m² programados** (del Excel).
- Lo demás se calcula solo, con los tramos reales (EN PROCESO o TERMINADO): piezas, m² según sensor, m² de primera / segunda / rotura, horas, corriente (A·h).

## 8. Sensor de piezas (contexto; no existe aún en la base)
- El ESP32 enviará el **conteo de piezas** y el **tiempo activo** del sensor. Un cambio sostenido del tiempo activo indicará **cambio de formato** (el cambio de producto sigue siendo manual con Iniciar). En el boceto los datos son inventados.
- La base y el firmware del sensor son trabajo posterior.

## 8b. Elegido y ajustado con el usuario (02/12/2026): **E6c** (base de trabajo; E6a y E6b quedan de referencia)
- Tabla principal: columna propia **Lote** (primera), luego Producto, Formato, Línea, Estado, Inicio y Fin programados. En la base habrá tabla de **lotes** (código único) y tabla de **tramos** enlazada.
- Recuadros de arriba: 8, en dos filas de 4 a todo el ancho.
- Detalle: cabecera "Producto Formato · Línea N · ESTADO" (sin código, que ya va en su recuadro). En cada tramo: "Inicio real" con "Inició: supervisor" al lado; debajo "Fin real" con "Cerró: supervisor" al lado.
- Cada caja tiene su **sensor de piezas**: la tabla de CEROS lleva Caja, CERO, Piezas, m², **Pérdida** (piezas de la primera caja de la línea menos las de esa caja), Horas encendido, Corriente. Total del tramo: piezas y m² = **promedio** de las cajas; pérdida = la de la última caja; horas y A·h = suma. Los recuadros de arriba usan ese promedio.
- Cada tramo guarda, **inalterables**, el **formato** y el **tiempo que el sensor queda obstruido por pieza** (por caja y promedio del tramo): es la huella del formato para detectar después un cambio de formato. Columna "Obstruido (s/pieza)" en la tabla de CEROS y dato "Formato del tramo · Sensor obstruido por pieza (promedio)".
- Sin recuadro verde "Total del lote" (ya está en los recuadros de arriba). Sin textos de ayuda bajo la tabla.
- m² de primera, segunda y rotura: tres casillas con el nombre dentro a la izquierda, solo números, sin flechitas, y botón "Guardar m²".

## 8c. Cálculo real del sensor de piezas (obligatorio en firmware, base y procedimientos)
En el boceto los números son inventados; en la implementación se calculan así:

**En el ESP32 (temporizador por interrupción, reloj propio con batería):**
- El sensor da una señal mientras la pieza lo tapa. En el flanco de "se tapa" se guarda `t_ini = micros()`; en el flanco de "se destapa" se calcula `t_obs = micros() − t_ini` (tiempo obstruido de esa pieza, en µs) y se cuenta **1 pieza**.
- Antirrebote: se ignoran tapadas menores a un mínimo (p. ej. 20 ms) y separaciones menores a un mínimo entre piezas.
- Por cada paquete de 5 min se envía: `piezas` (n), `obs_suma_ms` (Σ t_obs), `obs_min_ms`, `obs_max_ms`, `activo_ms` (tiempo total tapado en el paquete = Σ t_obs) y la hora del reloj del ESP32. Con suma y conteo el servidor rearma cualquier promedio sin perder exactitud.

**En la base (procedimiento del tramo, por caja y por tramo):**
- Piezas de la caja en el tramo = Σ `piezas` de sus paquetes entre inicio real y fin real (hora del ESP32).
- **Obstruido por pieza (caja)** = Σ `obs_suma_ms` ÷ Σ `piezas` (promedio ponderado, en segundos).
- **Obstruido por pieza (tramo)** = promedio de las cajas (igual que piezas y m²).
- m² de la caja = piezas × área del formato; piezas y m² del tramo = promedio de las cajas; pérdida = piezas de la primera caja − piezas de esa caja.
- Al cerrar el tramo se **graban** (inalterables) el formato y el obstruido por pieza de cada caja y del tramo: es la **huella** del formato.

**Detección de cambio de formato (después):**
- Se compara el obstruido por pieza de cada paquete con la huella del tramo vigente. Si se aparta más de una tolerancia (p. ej. ±8 %) durante varios paquetes seguidos (p. ej. 3 = 15 min), se avisa "posible cambio de formato".
- Cuidado: t_obs = largo de la pieza ÷ velocidad de la banda. Si cambia la velocidad, cambia el tiempo sin cambiar el formato. Para separarlo se puede usar también el tiempo entre piezas (de un flanco al siguiente) o la relación tapado/destapado; se decide al estudiar el sensor (≥3 agentes).

**Umbral regulable (pedido del usuario, 02/12/2026):**
- La **huella del formato** = promedio del obstruido por pieza de sus tramos grabados (p. ej. tramos de 25, 20 y 30 s → huella 25 s).
- El administrador fija desde la consola un **porcentaje por encima y por debajo** (p. ej. ±15 % → normal entre 21,25 y 28,75 s). Si el obstruido se sale del rango durante varios paquetes seguidos (cantidad también ajustable), se avisa "posible cambio de formato".
- Objetivo adicional: **estandarizar las líneas** (mismo esmalte, una línea a 80 Hz y otra a 90 Hz): comparar por línea y formato el obstruido, las piezas, la pérdida, las horas y los A·h.
- Propuesta a estudiar: si se conoce la **frecuencia de la banda (Hz)** de cada línea (del variador o digitada), guardar también el **obstruido normalizado = obstruido × Hz**, que depende solo del largo de la pieza y no de la velocidad; así un cambio de velocidad no se confunde con un cambio de formato. Se decide al estudiar el sensor (≥3 agentes).

## 9. Datos inventados que debe traer el boceto
- Diciembre de 2026, líneas 1–6, CEROS con nombre `CERO-0xx` en cajas `L3-C05` etc.
- Al menos: un lote TERMINADO de un solo tramo; un lote que se **detuvo y se reanudó** (dos tramos); un lote **adelantado** (inició antes que el que tocaba, con nota); uno EN PROCESO; varios PROGRAMADOS; uno CANCELADO; uno sin m² de primera/segunda/rotura con el aviso.
