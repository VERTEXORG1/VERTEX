# Cuadro comparativo: estudios E1 a E5 (Programa de producción y Manual/Automático)

Todos son estudios en papel (01/12/2026): no se tocó código ni base. Los cinco responden casi lo mismo; las diferencias están en cifras y detalles.

## 1. Tabla comparativa por tema

| Tema | E1 | E2 | E3 | E4 | E5 |
|---|---|---|---|---|---|
| Tablas propuestas | Formatos, Productos, ProgramaCargas, ProgramaProduccion, ProduccionResultado | Productos, CargasPrograma, ProgramaProduccion, ProduccionCierre | Productos, ProgramaProduccion, ProgramaCargas, Resumen (opcional) | Productos, ProgramaCargas, ProgramaProduccion, ProgramaResultados | Productos, ProgramaProduccion, ProduccionCargas, ProduccionResultado |
| ¿Independiente de Mediciones? | Sí, enlace por consulta | Sí | Sí | Sí | Sí |
| Horas de trabajo | Minutos ENCENDIDO por CERO en la intersección con la toma; suma de CEROS (y tiempo de reloj) | Igual; horas-CERO y horas de línea | Igual; pregunta cuál quiere el usuario | Suma horas-motor y guarda nº de CEROS | Dos cifras: horas-CERO y horas de línea |
| Corriente | A·h = valor x 5/60 | A·h; kWh opcional | A·h; kWh requiere tensión | A·h; kWh después | A·h y kWh si hay potencia |
| Piezas y m² sensor | Piezas x área (41 280 x 0,36) | Igual | Igual | Igual | Igual |
| Cuadre / tolerancia | sensor frente a primera+segunda+rotura; rojo sobre 1 % | Ámbar sobre 2 % (ajustable) | Residuo sin explicar; 2 %; no bloquea | Ámbar sobre 2 % del sensor | Color sobre 2 % (ajustable) |
| Carga Excel | Servidor, vista previa con mapeo, entran las filas buenas, hash | Igual; exceljs, evitar xlsx por avisos de seguridad | Igual; recuerda el mapeo | Igual; una transacción; rechazadas descargables | Igual; sin línea se guarda pero no calcula |
| Obligatorios | Producto, m², fecha inicio, línea 1-6 | Producto, m², fecha; línea obligatoria en base | Producto, m², fecha; sin línea queda "falta línea" | Los tres + línea (la propone obligatoria) | Producto, m², fecha; línea necesaria para calcular |
| Selector Manual/Auto | Por valor + atajo por página | Por valor + atajo "todo en Automático" | Por valor + atajo y contador "3 en Manual" | Por valor como verdad + interruptor de página que bloquea o permite editar | Por valor + atajo por página |
| Nota obligatoria | Sí, mín. 15 caracteres, validada en backend | Sí, mín. 10 + lista de motivos | Sí, ~15 + lista | Sí al guardar (no al pasar a Manual), mín. 10 | Sí, ~10, no acepta "ok" |
| Columnas nuevas en Auditoria | origen, motivo, area, categoria, parametro_clave | origen, motivo, area, categoria | origen (incl. SISTEMA), motivo, area, categoria | origen, motivo, area, categoria (CHECK motivo >= 10) | origen, motivo, area, categoria |
| Tabla de ajustes para entrenar | ParametrosModo (+ contexto en Auditoria) | ParametrosModo + AjustesManuales | AjustesParametros | AjustesValor | ParametroModo + AjustesParametro |
| Método del umbral | Mediana + 3 MAD (o P99,5), 30 días | P99 x 1,05, 14 días, suavizado, tope 5 % | P99 x 1,05, 14 días, tope 5 % | P99 + 5 %, 30 días, tope 5 % | Promedio + 3 desviaciones, 30 días, tope 5 %, topes de norma |
| Mínimo de datos | 2 000 lecturas | 500 | 500 | 7 días o 2 000 | 7 días y 2 000 |

## 2. En qué coinciden (5 de 5)
- Tablas propias para el programa, unidas a las mediciones solo por línea (1-6) y rango de fechas, sin llaves hacia Mediciones. Migración tentativa V014.
- Catálogo `Productos` con área calculada (ancho x alto): 60x60 = 0,36 m².
- Horas, corriente y m² del sensor se calculan desde las mediciones (no se escriben a mano) y se guarda una copia al cerrar (E3 la deja opcional). Los CEROS salen de `TomaInversorHistorial` con la intersección de vigencia y rango real.
- m² sensor = piezas x área; variable nueva PRODUCCION; cuadre = sensor frente a primera + segunda + rotura.
- Excel en dos pasos (subir, vista previa con filas buenas y rechazadas, confirmar); columnas por encabezado con sinónimos; lo no obligatorio queda vacío; nada se inventa; hash para no repetir.
- Selector Manual/Automático por valor, con atajo por página.
- Nota obligatoria validada en el servidor; columnas `origen`, `motivo`, `area`, `categoria` en Auditoria; los cambios automáticos también se anotan.
- Umbral automático simple, solo con el CERO encendido, sin mantenimiento ni evento, con tope de cambio (5 %, E1 10 %) y mínimo de datos.
- Riesgos comunes: contar piezas en un solo punto por línea, acumulado frente a por paquete, solape de programas, Excel real sin ver, zona horaria (UTC-5), quién edita (rol).

## 3. En qué difieren
- **Tabla de formatos aparte:** solo E1; los demás guardan ancho y alto en `Productos`.
- **Línea obligatoria en el Excel:** E1 y E4 sí; E2, E3 y E5 aceptan la fila sin línea y se completa a mano.
- **Horas:** E1 y E4 suman horas-motor; E2, E3 y E5 ofrecen también horas de línea sin doble conteo.
- **Tolerancia del cuadre:** 1 % (E1) frente a 2 % (E2 a E5).
- **Nota:** mínimo 10 (E2, E4, E5) o 15 caracteres (E1, E3). E4 no pide nota al pasar a Manual, solo al guardar.
- **Selector:** E4 hace que el interruptor de página bloquee o habilite la edición; los otros lo tratan solo como atajo.
- **Umbral:** ventana de 14 días (E2, E3) o 30 (E1, E4, E5); P99 + 5 % (E2, E3, E4), MAD (E1), promedio + 3σ (E5); E2 suaviza 0,8/0,2.
- **Mínimo de lecturas:** 500 (E2, E3) frente a 2 000 (E1, E4, E5).
- **En Manual:** E2 sigue calculando el valor automático y lo muestra como "sugerido"; E4 deja de tocarlo hasta "Volver a automático".
- **Cambios automáticos en el registro:** solo si cambian más de 1 % (E2, E4) o solo si cambian (E5).
- **Inicio/fin real automático:** E2 y E5 lo proponen desde el primer y último paquete con piezas; E1, E3 y E4 lo mencionan menos.

## 4. Decisiones pendientes para el usuario
1. ¿Las horas por producto son la suma de CEROS, las de la línea, o se muestran ambas?
2. ¿El sensor de piezas manda lo del paquete de 5 min o un contador acumulado?
3. ¿Qué toma o CERO cuenta las piezas de cada línea (uno por línea)? ¿Dónde está el sensor respecto a rotura y segunda?
4. ¿Puedes enviar un Excel real de ejemplo para fijar los encabezados?
5. ¿La línea es obligatoria en el Excel o se completa a mano?
6. ¿Un producto puede tener varios formatos o es un producto por formato?
7. ¿Quién llena m² de primera, segunda y rotura, y cuándo?
8. ¿Tolerancia del cuadre: 1 % o 2 %? ¿Nota mínima: 10 o 15 caracteres?
9. ¿Pasar a Manual pide nota o solo guardar el valor cambiado?
10. ¿Solo ADMINISTRADOR edita el programa o se crea un rol de Producción?
11. ¿Se permite que dos programas se solapen en una línea? ¿Un producto se puede partir en tramos?
12. ¿Basta corriente en A·h o se quiere kWh (hace falta potencia fiable)?
13. ¿Umbral automático: 14 o 30 días, y cuál método (P99 + 5 %, MAD o promedio + 3σ)? ¿Arranca solo con corriente, temperatura y vibración?
14. ¿Mínimo de lecturas (500 o 2 000) y recálculo diario o semanal?
15. ¿En Manual se sigue mostrando el valor automático "sugerido"?
16. ¿El inicio/fin real automático se acepta como propuesta con confirmación?
17. ¿Orden de migraciones: columnas nuevas de Auditoria primero (sirven al Registro de cambios), luego producción?
