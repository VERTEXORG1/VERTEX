# F07 · Implementación del modelo nuevo (F05 base de datos y F06 gestión)

**Estado:** abierta el 03/12/2026, tras aprobar F04 (marca `fase-F04`).

> Aquí solo lo vigente. Todo lo anterior está en `ESTADO_HISTORICO.md`: buscar el título, nunca leerlo completo.
> Al cerrar una conversación, la sección ya cumplida se mueve al historial.

## Siguiente conversación (16/12/2026) · plan del bloque 4: push, corte de base y despliegue
- **Hecho (15/12), todo en commit local sin push (hasta `afd5fcf`):** bloques 1, 2 y 3; fallas de línea completa sumadas a su línea; historial separado.
- **Falta que el usuario lo vea en pantalla:** Mantenimiento por línea y árbol de Planta, con el período de septiembre.
- **Tarea:** presentar el plan del bloque 4, sin ejecutar nada. El plan aceptado en lo general está en `ESTADO_HISTORICO.md`, título «Siguiente (34.ª,
  14/12/2026)», punto «Corte (plan aceptado en lo general»: leer solo ese punto. Cada paso lleva su propio «sí».
- **Ojo:** ese plan llama V085 al guion del corte, pero V085 ya es el parámetro `SOBRECARGA_CORTE_MIN`: usar el siguiente número libre.
  V085 está solo en `VERTEX_V2` local y debe llegar al servidor.
- **Permisos:** push con permiso expreso; en producción, respaldo verificado y confirmación justo antes.
- **Regla del usuario (15/12):** solo se corrigen errores de cálculo; los errores de minado se dejan así (p. ej. 7 correctivos sin hora de regreso).
- **Mejoras anotadas:** horas paradas por línea en Mantenimiento; comprobar que el registro real de un paro pida el equipo o tramo que lo causó; «Anotar
  causa» de la Bandeja solo avisa, no guarda; la gráfica de un caso en un CERO doble mezcla los dos motores.
- **Por decidir:** qué mide el contador general de cada línea; el detalle del lote muestra m² y avance del lote completo y la fila solo los del mes; D-01 y D-08.
- **Arranque local:** `INICIAR_VERTEX.cmd` (servidor 3100, página 5173, base `VERTEX_V2`).
- **Archivos a leer:** solo esta sección y el punto indicado del historial.
