import { execFile } from 'node:child_process';
import { huella } from './archivo-formato';

/*
 * Copia real a Google Drive con rclone (sin shell: argumentos en arreglo).
 * `rclone copyto <local> <REMOTO>/<mes>/<nombre>` y verificación leyendo de vuelta con
 * `rclone cat` para calcular el SHA-256 con la misma función huella() del archivo mensual.
 */

const TIEMPO_MAX_MS = 30 * 60 * 1000;
const BUFFER_MAX = 1024 * 1024 * 1024;

export const remotoDrive = () => (process.env.RCLONE_REMOTO || 'vertex-drive:VERTEX_cierres').replace(/\/+$/, '');
const binario = () => process.env.RCLONE_BIN || 'rclone';

function rclone(args: string[]): Promise<Buffer> {
  return new Promise((resolver, rechazar) => {
    execFile(binario(), args, { encoding: 'buffer', timeout: TIEMPO_MAX_MS, maxBuffer: BUFFER_MAX, windowsHide: true }, (err, stdout, stderr) => {
      if (!err) return resolver(stdout);
      const e = err as NodeJS.ErrnoException & { killed?: boolean };
      if (e.code === 'ENOENT') return rechazar(new Error(`No se encontró rclone («${binario()}»): instálalo o ajusta RCLONE_BIN`));
      if (e.killed) return rechazar(new Error('rclone superó los 30 minutos y se canceló'));
      const detalle = (stderr?.toString('utf8') || e.message).trim().slice(0, 300);
      rechazar(new Error(`rclone falló: ${detalle}`));
    });
  });
}

/** Copia el archivo a Drive y devuelve si la huella leída de vuelta coincide con la esperada */
export async function copiarADrive(rutaLocal: string, nombre: string, mes: string, huellaEsperada: Buffer): Promise<{ destino: 'DRIVE'; huellaOk: boolean }> {
  const remoto = `${remotoDrive()}/${mes}/${nombre}`;
  await rclone(['copyto', rutaLocal, remoto]);
  // Drive no guarda SHA-256: --download lo calcula bajando el archivo en flujo (sin cargarlo entero en memoria)
  const salida = (await rclone(['hashsum', 'sha256', '--download', remoto])).toString('utf8').trim();
  const hex = salida.split(/\s+/)[0] ?? '';
  if (!/^[0-9a-f]{64}$/i.test(hex)) throw new Error(`rclone no devolvió un SHA-256 válido para ${nombre}`);
  return { destino: 'DRIVE', huellaOk: Buffer.from(hex, 'hex').equals(huellaEsperada) };
}
