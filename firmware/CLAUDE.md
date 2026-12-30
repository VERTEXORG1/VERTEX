# VERTEX · Firmware del dispositivo

> Detalle técnico de esta carpeta, movido desde el `CLAUDE.md` raíz el 28/11/2026. Claude Code lo carga solo al trabajar aquí; lo general (reglas, fases, servidor) está en el `CLAUDE.md` raíz.

## Firmware del dispositivo (`firmware/`, 23–24/11/2026)
- Montaje provisional en protoboard: ESP32 DevKit de 30 pines (USB CP2102, **COM5** en el portátil), RTC DS3231 (SDA → D21, SCL → D22) y sonda DS18B20 (datos → D4, resistencia de 4,7 kΩ a 3V3). Todo a 3V3, nunca VIN. Diagrama: `firmware/conexiones.svg`; guía paso a paso: `firmware/README.md`.
- `vertex_prueba_envio/vertex_prueba_envio.ino`, por etapas (`#define ETAPA`): 1 hora del RTC; 2 Wi-Fi + NTP (ajusta el RTC en UTC si difiere > 2 s); 3 una lectura por minuto del RTC y lote cada 5 min en el monitor; **4 (la actual)** envío real a `VX_URL/api/captura/lotes`.
  - `event_time` = minuto exacto del DS3231. Cola circular de 1 440 lecturas (24 h; si se llena, se descarta la más antigua) y lotes de hasta 60; solo se borra un lote con 2xx (un 400 lo descarta para no bloquear la cola).
  - Equipo `CERO-011` (prueba, para no mezclar con la demo del CERO-010). `CORRIENTE_MOTOR` va en 0: todavía no hay sensor de corriente.
  - Dos redes con `WiFiMulti` (`WIFI_SSID` y opcional `WIFI_SSID_2`, la zona Wi-Fi del celular): usa la de mejor señal y reintenta cada 30 s. Solo 2,4 GHz y los nombres distinguen mayúsculas.
  - HTTPS con `useBuiltinCACertBundle()` (certificados raíz de Mozilla); `http://` solo para pruebas con el backend del PC en la misma red. Ocupa el 93 % de la memoria de programa.
- `vertex_prueba_envio/secrets.h` (fuera de git, `.gitignore`): `WIFI_*`, `VX_URL`, `VX_DISPOSITIVO` y `VX_CLAVE`. Plantilla: `secrets.h.example`. Hoy `VX_URL = https://vertex.sinerbyte.com`.
- `firmware/wokwi/`: el mismo programa en ETAPA 3 para el simulador Wokwi (RTC DS1307, red `Wokwi-GUEST`); no tiene los cambios de la ETAPA 4.
- Compilar y subir: Arduino IDE 2.3.11 (placa **ESP32 Dev Module**, paquete esp32 4.0.0; bibliotecas RTClib, OneWire y DallasTemperature en `Documents\Arduino\libraries`) o su `arduino-cli` (`resources\app\lib\backend\resources\arduino-cli.exe`, `compile --fqbn esp32:esp32:esp32 --upload -p COM5`). Con el monitor serie abierto el COM5 está ocupado.
  - Claude ve su `AppData` redirigido (carpeta del paquete de Claude): lo que instale con `arduino-cli` no lo ve el IDE del usuario. Los paquetes se instalan desde el IDE.
- Pendiente: cortar el diodo de carga del DS3231 antes de usarlo con batería. Las lecturas del CERO-011 ya se ven en la tendencia (Temperatura), con el complemento PRUEBA-CERO011.

## Alarma de lecturas sin identificar (F07 · S3)

- El nodo recibe `alarma` en la respuesta del envío de lotes (`POST /api/captura/lotes`): lista de `{ inversor_en_caja, punto_en_caja, desde, ventanas }`.
- Si trae filas, enciende la baliza/sirena de la caja indicando `inversor_en_caja` (el número que programó el administrador; si no lo programó, el de la entrada del ESP32). Vacía, la apaga.
- Cada entrada del ESP32 es un punto de la caja (`Inversores.posicion_en_caja` 1–4). Solo se anota el contrato: el firmware aún no lo implementa.

## Cambios por fase

Una línea por fase que toque esta carpeta: código de fase, fecha, archivos y qué cambió. Para corregir una fase, leer solo su línea y esos archivos.

| Fase | Fecha | Archivos | Cambio |
|---|---|---|---|
| E0 | hasta 30/11/2026 | (toda la carpeta) | Versión entregada y sustentada en el semestre; punto de partida. |
| F07 | 10/12/2026 | `CLAUDE.md` | S3: contrato de la alarma de lecturas sin identificar (el nodo recibe `alarma` en la respuesta y enciende/apaga la baliza indicando `inversor_en_caja`); sin código |
