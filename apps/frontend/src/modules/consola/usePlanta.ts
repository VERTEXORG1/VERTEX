import { useEffect, useState } from 'react';
import { listarSondas } from './consola.service';
import type { Sonda } from './consola.service';
import { leerPlanta } from './planta.service';
import type { LineaPlanta } from './planta.types';

export interface Planta {
  lineas: LineaPlanta[];
  /** Sondas por ROM (de ahí sale la fecha de asignación) */
  sondas: Map<string, Sonda>;
}

/** Lee la planta y las sondas; se vuelve a leer cuando cambia `version` */
export function usePlanta(version: number): { planta: Planta | null; error: string } {
  const [estado, setEstado] = useState<{ version: number; planta: Planta | null; error: string } | null>(null);

  useEffect(() => {
    let vigente = true;
    Promise.all([leerPlanta(), listarSondas()]).then(
      ([lineas, sondas]) => vigente && setEstado({ version, planta: { lineas, sondas: new Map(sondas.map((s) => [s.rom, s])) }, error: '' }),
      (err: unknown) => vigente && setEstado({ version, planta: null, error: err instanceof Error ? err.message : 'No se pudo cargar la planta.' }),
    );
    return () => {
      vigente = false;
    };
  }, [version]);

  // Mientras llega una lectura nueva se sigue mostrando la anterior
  return { planta: estado?.planta ?? null, error: estado?.error ?? '' };
}
