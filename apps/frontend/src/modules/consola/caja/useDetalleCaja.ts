import { useEffect, useState } from 'react';
import { leerCaja } from '../planta.service';
import type { DetalleCaja } from '../planta.types';

/** Lee el detalle de la caja (ubicación, nodo y su historial); se vuelve a leer cuando cambia `version` */
export function useDetalleCaja(codigo: string, version: number): { detalle: DetalleCaja | null; error: string } {
  const clave = `${codigo}|${version}`;
  const [lectura, setLectura] = useState<{ clave: string; detalle: DetalleCaja | null; error: string } | null>(null);

  useEffect(() => {
    let vigente = true;
    leerCaja(codigo).then(
      (d) => vigente && setLectura({ clave, detalle: d, error: '' }),
      (err: unknown) => vigente && setLectura({ clave, detalle: null, error: err instanceof Error ? err.message : 'No se pudo leer la caja.' }),
    );
    return () => {
      vigente = false;
    };
  }, [codigo, clave]);

  const actual = lectura?.clave === clave ? lectura : null;
  return { detalle: actual?.detalle ?? null, error: actual?.error ?? '' };
}
