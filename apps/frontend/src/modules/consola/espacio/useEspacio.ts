import { useCallback, useEffect, useState } from 'react';
import { leerEspacio } from './espacio.service';
import type { Espacio } from './espacio.service';

export const REFRESCO_ESPACIO_MS = 5 * 60_000;

/** Espacio en disco: carga al montar y cada 5 min; conserva el último valor si una consulta falla */
export function useEspacio() {
  const [espacio, setEspacio] = useState<Espacio | null>(null);
  const [error, setError] = useState(false);

  const recargar = useCallback(async () => {
    try {
      setEspacio(await leerEspacio());
      setError(false);
    } catch {
      setError(true);
    }
  }, []);

  useEffect(() => {
    void recargar();
    const t = setInterval(() => void recargar(), REFRESCO_ESPACIO_MS);
    return () => clearInterval(t);
  }, [recargar]);

  return { espacio, error, recargar };
}
