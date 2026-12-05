# Dashboard del boceto C3 · ronda 1 (04/12/2026 noche) · pendiente del «aprobado»
Copia previa: `boceto_antes_dashboard_ronda1_04dic.html` (esta carpeta). Copia fija aprobada sin tocar: `boceto_aprobado_04dic.html`.

- Pestaña Dashboard rehecha como el original (una pantalla, sin scroll): fila Desde→Hasta | 7 botones de variable F05
  (Corriente, Frecuencia, Potencia, Voltaje, Temperatura, Sobrecarga, RSSI); izquierda dona (Período I/II/III/Todo, Producto/Estado/Línea/Sonda,
  Unidad en radios, leyenda Encend./Apagado/Evento/Mtto.) y «Resumen del período (N)» con 7/15/30 días/Todo y tabla;
  derecha tendencia (Resumen|Detalle, T1/T2 en dobles, línea roja «Nominal») y «Ubicación de equipos» (plano: lados del banco 1 y 2,
  cajas con sus CEROS, Banco 1/2/Disponibles; clic en un punto elige el CERO).
- Sin aro SAP, sin texto de ciclo, sin tarjetas de inversor/nodo/batería en el centro.
- Al abrir (#dash) no hay CERO elegido: aviso «Elige un CERO en el árbol» en los 4 recuadros. Cabecera: «Resumen operativo» + CERO en pequeño.
- Árbol del Dashboard: Zona de esmaltado › Líneas › CEROS con punto de estado (colPunto); Fuera de línea; sin «Otros equipos».
- Barra: anillos BATERÍA (solo Dashboard; 68 % en L1-C01, «no aplica» en las demás, «pendiente» sin CERO) y DISCO (Dashboard y Administración).
- Modo claro completado: cuadrícula del original en #main, tarjetas blancas; los dibujos técnicos conservan fondo oscuro de lámina.
- Corrección general: `body[data-tab]` hacía que un clic suelto navegara a la pestaña raíz (perdía el CERO). Se ignora `body` en el manejador.
- Verificado: 1920×1080 y 1366×768 sin scroll ni desborde, sin errores de consola, `node --check` OK.
