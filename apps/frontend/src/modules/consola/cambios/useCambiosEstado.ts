import { useCallback, useEffect, useState } from 'react';
import { leerCambios } from './cambiosEstado.service';
import type { ListaCambios } from './cambiosEstado.service';

const CINCO_MIN = 5 * 60 * 1000;

/** Lista de cambios de estado: se lee al abrir la consola, cada 5 min y con `recargar` */
export function useCambiosEstado() {
  const [lista, setLista] = useState<ListaCambios | null>(null);
  const [error, setError] = useState('');
  const [vuelta, setVuelta] = useState(0);
  const recargar = useCallback(() => setVuelta((v) => v + 1), []);

  useEffect(() => {
    let vigente = true;
    leerCambios().then(
      (l) => {
        if (!vigente) return;
        setLista(l);
        setError('');
      },
      (err: unknown) => vigente && setError(err instanceof Error ? err.message : 'No se pudo cargar la lista.'),
    );
    const t = setTimeout(recargar, CINCO_MIN);
    return () => {
      vigente = false;
      clearTimeout(t);
    };
  }, [vuelta, recargar]);

  return { lista, error, recargar };
}
