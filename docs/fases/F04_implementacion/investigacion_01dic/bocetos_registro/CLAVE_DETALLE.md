# Clave antes de modificar (01/12/2026)

> **Corrección del usuario (01/12, noche):** el Registro de cambios es solo de lectura y **no pide clave**. Esta regla queda para el **próximo formulario, el que sí permite modificar** (Programa de producción / parámetros Manual-Automático). No borrar.


Estudio de 3 agentes independientes (Sonnet 5.5). **Coinciden los 3 en todo:**

- **Cuándo:** la clave se pide una vez, al abrir el primer detalle. Vale **10 minutos** y se renueva con cada detalle que se abra, con un tope de **30 minutos**.
  - No se pide en cada clic: cansa, y la gente termina escribiéndola sin pensar.
  - La validez no depende de la fecha o el rango elegido: el filtro de pantalla no protege nada, y una pantalla abierta con la misma fecha quedaría desbloqueada para siempre.
  - Referencias: el "modo sudo" de GitHub, NIST SP 800-63B (volver a autenticar tras inactividad) y OWASP (volver a autenticar antes de datos sensibles).
- **Backend:**
  - `POST /api/auditoria/elevar {password}` verifica la clave del usuario que ya inició sesión y devuelve un token corto de elevación: JWT aparte, de 10 min, con `jti` único.
  - El token se guarda solo en la memoria del navegador y viaja en el encabezado `X-Elevacion`.
  - El detalle exige ese token; si falta, el backend responde 403 con un código que hace abrir el diálogo.
  - La lista se ve sin clave; solo el detalle la pide.
- **Auditoría:**
  - Se registran `ELEVACION_OK` y `ELEVACION_FALLIDA`, y **una fila `DETALLE_VISTO` por cada detalle abierto**, con su `jti`.
  - Todo cambio hecho durante esa ventana lleva el mismo `jti`, así queda ligado a esa clave.
- **Intentos:** 5 fallos en 15 min bloquean 15 min, con mensaje genérico. Si hay un solo administrador, mejor una espera que crece en vez del bloqueo total.
- **Pantalla:**
  - Diálogo con el texto "Confirma tu contraseña para ver el detalle. Quedará registrado quién lo consulta."
  - Al confirmar, abre directamente la fila elegida.
  - Indicador tenue "Detalle desbloqueado · 9:42" con el botón "Bloquear ahora". Avisa 1 minuto antes de vencer.
- **Matiz:** si algún día la pantalla permite editar o borrar, esas acciones piden la clave otra vez, sin ventana.
