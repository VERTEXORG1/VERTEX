# Encargo de diseño: marco en «L» del dashboard de VERTEX

Eres diseñador sénior de interfaces para software industrial y empresarial. Otros diseñadores trabajan en paralelo en el mismo encargo, sin verse entre sí: propón tu propia dirección, atrevida, moderna y de nivel empresarial, no la solución obvia. Tienes libertad total en forma, tipografía, profundidad, íconos, organización y lenguaje visual.

## El producto
VERTEX es un sistema de monitoreo industrial: horas de operación, estados, eventos y mantenimiento de motores (llamados CEROS) en una planta cerámica. Lo usa un administrador en un computador de escritorio (típico 1366×768) y a veces en pantallas de unos 800 px de ancho. Interfaz en español.

## Qué hay que diseñar
El marco en «L» que rodea el contenido: una barra superior y una columna izquierda que juntas enmarcan el área de trabajo. Más adelante será igual en todas las pantallas.

Elementos que existen hoy (todos deben estar):
- Emblema de la marca (imagen cuadrada) y la palabra «VERTEX».
- Árbol de equipos: áreas Semielaborados, Prensas, Línea de esmaltado, Hornos de cocción, Selección y empaque. Dentro de Línea de esmaltado: Línea 1…6, cada una con sus CEROS (CERO-001…), una fila «Buscar» con una casilla para escribir el número de CERO, y un grupo «Disponibles». Se abre y cierra por niveles; el equipo elegido se resalta.
- Abajo de la columna: «Usuarios» y «Cerrar sesión».
- Pestañas de navegación: Dashboard (la actual), Distribución, Cambios de estado (con un contador de pendientes), Registro de cambios, Producción.
- Indicador de espacio en disco (porcentaje usado) y el rol «Administrador · usuario».
- El contenido de ejemplo: título «Resumen operativo», «Actualizado 17:21» y cuatro tarjetas (Ciclos entre mantenimientos, Tendencia, Resumen del período, Ubicación de equipos). Hoy el fondo del contenido es una cuadrícula tenue tipo papel milimetrado; puedes conservarla o no.

## Condiciones del usuario
1. El logo algo más grande que hoy (hoy 40 px), sin pasar la línea divisoria que tiene debajo.
2. El borde inferior de la barra superior debe quedar a la misma altura que esa línea bajo «VERTEX».
3. La barra y la columna del mismo azul. Muestra las dos opciones: (A) #1F3864 y (B) #0A2F3C.

## Problemas que vio el usuario en la versión actual
- Las pestañas quedan pegadas al borde del área de contenido y la pestaña activa deja un reborde entre blanco y azul que se ve mal.
- Con poco ancho, «Cambios de estado» y «Registro de cambios» se parten en varias líneas.

## Entrega
- Un solo archivo HTML autónomo (CSS y SVG en línea, sin librerías ni internet). Incrusta el emblema en base64 (data URI) desde `apps/frontend/src/assets/vertex-emblema.jpg`.
- Muestra la variante A y la B, cada una a 1366 px y a 800 px de ancho.
- Arriba, un nombre para tu propuesta y 3–4 líneas en español explicando la idea.
- Antes de entregar, renderízalo con Chrome o Edge headless (p. ej. `--headless --screenshot --window-size=1400,2400` con un `--user-data-dir` temporal propio), mira la captura y corrige lo que se vea mal. Cierra solo los procesos del navegador que abriste tú (los de tu perfil temporal); nunca cierres el navegador del usuario.
- No toques nada fuera de tu archivo (y tus capturas en tu carpeta temporal).
