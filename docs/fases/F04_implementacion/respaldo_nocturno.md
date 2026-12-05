# VERTEX · Respaldo nocturno y copia semanal a Google Drive

> Estado: **preparado, NO activado.** Los scripts están en el repositorio; en el servidor aún no se ha copiado nada ni existe ninguna tarea programada.

## Qué hace

1. **Cada noche (02:30, hora de Colombia)** `respaldo_nocturno.sh` saca una copia completa de `VERTEX_DEMO` y de `VERTEX_REAL` en la carpeta del servidor `/var/opt/mssql/backup`, comprueba que la copia se puede leer (`RESTORE VERIFYONLY`) y conserva solo las **7 más recientes de cada base**. `VERTEX_ENSAYO` no se respalda.
2. **Cada domingo (04:00)** `copia_semanal_drive.sh` sube la última copia de cada base a tu Google Drive (carpeta `VERTEX-respaldos`) y borra de Drive lo que tenga más de 35 días (quedan unas 5 semanas).
3. Todo queda escrito en `/var/log/vertex-respaldo.log`. Si algo falla, el script termina con error y lo dice en el log.

Detalles técnicos: **SQL Server Express no incluye la compresión de respaldos ni SQL Server Agent** (Microsoft, 2025), por eso los respaldos van sin comprimir y la programación usa `cron`. La clave de `sa` se lee de `/root/.vertex-sql-sa` sin mostrarse.

## Espacio que ocuparán

Medido en el servidor (29/11/2026):

| Concepto | Tamaño |
|---|---|
| Disco del servidor | 38 GB, 27 GB libres |
| `VERTEX_DEMO` (datos + registro) | 456 MB + 136 MB |
| `VERTEX_REAL` | 8 MB + 8 MB |
| Último respaldo real de `VERTEX_DEMO` (24/11, sin comprimir) | 433 MB |

- Cada noche: ~0,45 GB. **Siete respaldos: ~3,2 GB** (el 12 % de lo libre). `VERTEX_REAL` suma menos de 0,1 GB mientras esté casi vacía; crecerá con los datos reales.
- Drive (5 semanas): ~2,3 GB de los 15 GB gratuitos.
- El script se niega a correr si quedan menos de 3 GB libres.
- Cuando `VERTEX_REAL` crezca (hasta el límite operativo de 10 GB por base), revisar este cálculo.

## Cómo activarlo (cuando lo apruebes)

Todo se hace en el servidor como `root` (por SSH). Los pasos 1 y 2 los puede hacer Claude con tu aprobación.

**1. Copiar los scripts** desde el repositorio a `/opt/vertex/scripts/` (con `scp` o pegándolos en un editor) y dar permisos:

```bash
mkdir -p /opt/vertex/scripts
# (copiar aquí respaldo_nocturno.sh y copia_semanal_drive.sh)
chown root:root /opt/vertex/scripts/*.sh
chmod 700 /opt/vertex/scripts/*.sh
```

Si los copiaste desde Windows y dan error de `\r`, quitar los finales de línea de Windows: `sed -i 's/\r$//' /opt/vertex/scripts/*.sh`.

**2. Probar el respaldo a mano una vez** (tarda un minuto) y mirar el resultado:

```bash
/opt/vertex/scripts/respaldo_nocturno.sh; echo "código: $?"
tail -n 20 /var/log/vertex-respaldo.log
ls -lh /var/opt/mssql/backup
```
Debe decir `código: 0` y mostrar dos archivos `…-nocturno-AAAAMMDD-HHMM.bak`.

**3. Programar las dos tareas.** El servidor ya está en hora de Colombia (`America/Bogota`, UTC−5), así que cron usa esa hora directamente. Crear `/etc/cron.d/vertex-respaldo` con:

```
30 2 * * *  root  /opt/vertex/scripts/respaldo_nocturno.sh
0  4 * * 0  root  /opt/vertex/scripts/copia_semanal_drive.sh
```
(Primera línea: todos los días 02:30. Segunda: domingos 04:00, ya con el respaldo de la noche hecho.) Comprobar la zona con `timedatectl`; si algún día cambia a UTC, sumar 5 horas (07:30 y 09:00).

## Autorizar Google Drive (lo haces tú, con tu cuenta)

El servidor ya tiene `rclone`, con remotos de otro servicio que **no se tocan**. Se crea uno nuevo llamado `vertex-drive`. Como el servidor no tiene navegador, **la autorización se hace desde tu PC** (rclone, 2025):

1. En tu PC instala rclone (https://rclone.org/downloads/) y en una terminal ejecuta `rclone authorize "drive"`. Se abre el navegador: inicia sesión con tu cuenta de Google y acepta. La terminal imprime un bloque de texto (el "token"). **Cópialo y no lo compartas ni lo guardes en el repositorio.**
2. En el servidor ejecuta `rclone config` y responde: `n` (nuevo remoto) → nombre `vertex-drive` → tipo `drive` → deja en blanco ID y secreto de cliente → `scope`: `3` (solo archivos creados por rclone, la opción más limitada) → resto por defecto → "Use auto config?" **`n`** → pega el token del paso 1 → "Configure as team drive?" `n` → confirmar.
3. Comprobar: `rclone lsd vertex-drive:` (no debe dar error).
4. Probar la copia a mano: `/opt/vertex/scripts/copia_semanal_drive.sh; echo "código: $?"` y ver que aparece la carpeta `VERTEX-respaldos` en tu Drive.

## Cómo comprobar que funciona

- Cada mañana: `tail -n 15 /var/log/vertex-respaldo.log` debe terminar en `Fin correcto`.
- `ls -lh /var/opt/mssql/backup` debe mostrar archivos de fecha reciente y nunca más de 7 por base.
- Los domingos, revisa la carpeta `VERTEX-respaldos` en Drive.
- Si falla: el log dice qué base y por qué (poco espacio, clave ilegible, base caída). Sin `cron` no hay aviso por correo; conviene mirar el log al menos una vez por semana.
- Cada cierto tiempo, prueba una restauración (abajo) en un nombre de base distinto para estar seguro de que el respaldo sirve.

## Cómo restaurar

**Restaurar como base de prueba (no toca nada en producción):**

```bash
SQLCMDPASSWORD="$(cat /root/.vertex-sql-sa)" /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -Q \
"RESTORE FILELISTONLY FROM DISK = N'/var/opt/mssql/backup/ARCHIVO.bak'"
```
Con los nombres lógicos que muestre (normalmente `VERTEX_DEMO` y `VERTEX_DEMO_log`):

```sql
RESTORE DATABASE VERTEX_DEMO_PRUEBA
  FROM DISK = N'/var/opt/mssql/backup/ARCHIVO.bak'
  WITH MOVE 'VERTEX_DEMO'     TO '/var/opt/mssql/data/VERTEX_DEMO_PRUEBA.mdf',
       MOVE 'VERTEX_DEMO_log' TO '/var/opt/mssql/data/VERTEX_DEMO_PRUEBA_log.ldf';
```

**Recuperar la base real tras un desastre** (sobrescribe la actual; hacerlo con la API parada):

```bash
systemctl stop vertex
# en sqlcmd:  RESTORE DATABASE VERTEX_DEMO FROM DISK = N'/var/opt/mssql/backup/ARCHIVO.bak' WITH REPLACE;
systemctl start vertex
```
Los usuarios de acceso (`app_demo_user`, `app_real_user`) viven en el servidor y se conservan; si el servidor es nuevo, hay que volver a crearlos (ver `docs/OPERACION.md`). Si el archivo viene de Drive, bajarlo antes con `rclone copy vertex-drive:VERTEX-respaldos/VERTEX_DEMO/ARCHIVO.bak /var/opt/mssql/backup/`.

## Referencias

Microsoft. (2025). *Editions and supported features of SQL Server 2025*. Microsoft Learn. https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2025

rclone. (2025). *Remote setup (configuring rclone on a remote / headless machine)*. https://rclone.org/remote_setup/
