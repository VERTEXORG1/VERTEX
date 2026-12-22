import * as repo from './vista.repository';
import type { LecturasPeriodo } from './vista.repository';

/*
 * kWh y CEROS de los meses ya terminados, en memoria: la consulta relee ~700 000 lecturas (2,5 s en el servidor) y su resultado no cambia.
 * Se vuelve a calcular si cambia un lote o una corrida que toque el período (la huella forma parte de la clave) y a los 10 minutos,
 * por si llegan lecturas atrasadas. Un período que no ha terminado se lee siempre de la base.
 */
const VIGENCIA_MS = 10 * 60_000;
const MAXIMO = 24;

interface Guardado { en: number; datos: Promise<LecturasPeriodo> }
const memoria = new Map<string, Guardado>();

/** Vacía la memoria (pruebas) */
export const vaciarLecturas = () => memoria.clear();

/** `renovar`: calcula de nuevo aunque lo guardado siga vigente; mientras tanto se sirve lo anterior */
export async function lecturasPeriodo(desde: Date, hasta: Date, ahora: Date, loteIds: number[], renovar = false): Promise<LecturasPeriodo> {
  if (hasta.getTime() > ahora.getTime()) return repo.leerLecturasPeriodo(desde, hasta, ahora, loteIds);
  const ids = [...new Set(loteIds)].sort((a, b) => a - b);
  const clave = `${desde.toISOString()}|${hasta.toISOString()}|${ids.join(',')}|${await repo.leerHuellaLotes(desde, hasta)}`;
  const previo = memoria.get(clave);
  if (previo && !renovar && Date.now() - previo.en < VIGENCIA_MS) return previo.datos;

  const nuevo: Guardado = { en: Date.now(), datos: repo.leerLecturasPeriodo(desde, hasta, ahora, loteIds) };
  const guardar = () => {
    memoria.delete(clave);
    while (memoria.size >= MAXIMO) memoria.delete(memoria.keys().next().value as string);
    memoria.set(clave, nuevo);
  };
  if (previo && renovar) {
    const datos = await nuevo.datos; // si falla, queda lo anterior
    guardar();
    return datos;
  }
  // Se guarda la promesa: dos visitas a la vez hacen una sola consulta
  guardar();
  nuevo.datos.catch(() => { if (memoria.get(clave) === nuevo) memoria.delete(clave); });
  return nuevo.datos;
}
