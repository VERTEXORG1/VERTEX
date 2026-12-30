/*
 * Cuándo y cómo se calcula: al anotar algo (pedirCalculo) y cada 5 minutos; de a uno. Si falla, queda lo último bueno.
 * Importar este módulo no arranca nada.
 */
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { Worker } from 'node:worker_threads';
import type { Entrada, Salida } from './calculo.motor';
import * as repo from './calculo.repository';
import { serieDe, traerClima } from './clima.service';
import { HTML, leerArchivo } from './gas.service';

const MOTOR = 'ESTACION_MOTOR.mjs';
const CADA = 5 * 60_000;
const CADA_CLIMA = 60 * 60_000;
const TOPE_HILO = 120_000;
/** Una escritura que aún no confirmaba al leer puede tener hora anterior a la marca: se rehace de más */
const HOLGURA = 30_000;

export interface Situacion {
  calculadoEn: string | null;
  motorVersion: string | null;
  fallo: { desde: string; mensaje: string } | null;
  actual: Salida['actual'];
  avisos: Salida['avisos'];
  proyeccion: Salida['proyeccion'];
  /** Solo se entrega si se pide (vista=1) */
  vista: Salida['vista'];
}

let situacion: Situacion = { calculadoEn: null, motorVersion: null, fallo: null, actual: null, avisos: [], proyeccion: [], vista: null };
export const leerSituacion = () => situacion;

/** De a uno; lo que se pida mientras tanto se junta en una vuelta más */
export function deAUno(tarea: () => Promise<void>): () => void {
  let corriendo = false;
  let otra = false;
  return () => {
    if (corriendo) {
      otra = true;
      return;
    }
    corriendo = true;
    void (async () => {
      do {
        otra = false;
        await tarea().catch((err: unknown) => console.error('Cálculo de GLP:', err instanceof Error ? err.message : err));
      } while (otra);
      corriendo = false;
    })();
  };
}

export function enHilo(datos: { rutaMotor: string; version: number; entrada: Entrada }): Promise<Salida> {
  const archivo = path.join(__dirname, `calculo.hilo${path.extname(__filename)}`);
  return new Promise((resolver, rechazar) => {
    // Sin compilar (tsx), el hilo necesita registrar el cargador de TypeScript
    const hilo = archivo.endsWith('.ts')
      ? new Worker(`require('tsx/cjs'); require(${JSON.stringify(archivo)});`, { eval: true, workerData: datos })
      : new Worker(archivo, { workerData: datos });
    const tope = setTimeout(() => terminar(new Error('El cálculo pasó del tiempo máximo')), TOPE_HILO);
    const terminar = (err: Error | null, salida?: Salida) => {
      clearTimeout(tope);
      void hilo.terminate();
      if (err) rechazar(err);
      else resolver(salida!);
    };
    hilo.once('message', (m: { salida?: Salida; error?: string }) => (m.error ? terminar(new Error(m.error)) : terminar(null, m.salida)));
    hilo.once('error', (err) => terminar(err as Error));
    hilo.once('exit', (codigo) => terminar(new Error(`El hilo de cálculo terminó sin resultado (${codigo})`)));
  });
}

let avisado = false;

/** El motor listo para usarse, o null si no está configurado */
async function motorDisponible() {
  const carpeta = process.env.GLP_DIR;
  const ruta = carpeta ? path.join(carpeta, MOTOR) : null;
  const texto = ruta ? await readFile(ruta).catch(() => null) : null;
  if (!ruta || !texto) {
    if (!avisado) console.warn(`Cálculo de GLP apagado: falta GLP_DIR o ${MOTOR}.`);
    avisado = true;
    return null;
  }
  avisado = false;
  const version = (await leerArchivo(HTML)).numero;
  const huella = createHash('sha256').update(texto).digest('hex').slice(0, 12);
  return { ruta, version, motorVersion: `${version}-${huella}` };
}

export interface Dependencias {
  repo: Pick<typeof repo, 'leerMarcas' | 'primerCambio' | 'leerPartida' | 'leerDatos' | 'guardarCalculo'>;
  motor: () => Promise<{ ruta: string; version: number; motorVersion: string } | null>;
  calcular: (d: { rutaMotor: string; version: number; entrada: Entrada }) => Promise<Salida>;
}

/** reloj de la base cuando empezó el último cálculo bueno; tras reiniciar se usa calculado_en */
let marca: Date | null = null;

export async function calcularUnaVez(d: Dependencias = { repo, motor: motorDisponible, calcular: enHilo }): Promise<void> {
  try {
    const motor = await d.motor();
    if (!motor) return;
    const m = await d.repo.leerMarcas();
    const ultima = marca ?? m.ultimoCalculo;
    const cambio = ultima ? await d.repo.primerCambio(new Date(ultima.getTime() - HOLGURA)) : null;
    // Sin datos nuevos solo se agrega después de lo guardado; sin nada guardado, desde el principio
    let desde = m.guardadoHasta && ultima ? m.guardadoHasta.getTime() + 1000 : 0;
    // En segundos enteros, como lo guarda la base
    if (cambio) desde = Math.min(desde, Math.floor(cambio.getTime() / 1000) * 1000);
    const partida = await d.repo.leerPartida(new Date(desde));
    const { filas, clima } = await d.repo.leerDatos(new Date(desde), !partida.puntos.length);
    const entrada: Entrada = {
      filas, clima: serieDe(clima), desde, partida, motorVersion: motor.motorVersion,
      ahora: Math.floor(m.ahora.getTime() / 1000) * 1000,
    };
    const salida = await d.calcular({ rutaMotor: motor.ruta, version: motor.version, entrada });
    // Con un cambio se guarda aunque no salga nada: hay que borrar lo que ya no vale
    if (cambio || salida.ajustes.length || salida.calculos.length) await d.repo.guardarCalculo(new Date(desde), salida.ajustes, salida.calculos);
    marca = m.ahora;
    situacion = {
      calculadoEn: m.ahora.toISOString(), motorVersion: motor.motorVersion, fallo: null,
      actual: salida.actual, avisos: salida.avisos, proyeccion: salida.proyeccion,
      vista: salida.vista ?? null,
    };
  } catch (err) {
    console.error('Cálculo de GLP:', err instanceof Error ? err.message : err);
    situacion = {
      ...situacion,
      fallo: { desde: situacion.fallo?.desde ?? new Date().toISOString(), mensaje: 'No se pudo calcular. Se muestra el último resultado disponible.' },
    };
  }
}

const pedir = deAUno(() => calcularUnaVez());

/** No espera ni lanza */
export function pedirCalculo(): void {
  pedir();
}

export function iniciarCalculoGas(): void {
  let climaEn = 0;
  const vuelta = async () => {
    if (process.env.GLP_DIR && Date.now() - climaEn >= CADA_CLIMA - 60_000) {
      climaEn = Date.now();
      await traerClima();
    }
    pedirCalculo();
  };
  void vuelta();
  setInterval(() => void vuelta(), CADA).unref();
}
