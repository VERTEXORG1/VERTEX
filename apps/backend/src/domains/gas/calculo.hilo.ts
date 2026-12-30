/* El cálculo, fuera del hilo que atiende las pantallas. Un hilo por cálculo: así el motor se lee siempre del archivo vigente. */
import { pathToFileURL } from 'node:url';
import { parentPort, workerData } from 'node:worker_threads';
import { calcular, type Entrada } from './calculo.motor';

async function principal() {
  const { rutaMotor, version, entrada } = workerData as { rutaMotor: string; version: number; entrada: Entrada };
  const motor = await import(pathToFileURL(rutaMotor).href);
  if (Number(motor.VERSION) !== version) throw new Error(`El motor es la versión ${motor.VERSION} y la página la ${version}`);
  return calcular(motor, entrada);
}

principal().then(
  (salida) => parentPort!.postMessage({ salida }),
  (err: unknown) => parentPort!.postMessage({ error: err instanceof Error ? (err.stack ?? err.message) : String(err) }),
);
