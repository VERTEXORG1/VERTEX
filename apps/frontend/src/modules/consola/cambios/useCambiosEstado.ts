import { useCallback, useEffect, useState } from 'react';
import { useRefresco } from '../../dashboard/useRefresco';
import { leerCambios } from './cambiosEstado.service';
import type { ListaCambios } from './cambiosEstado.service';

/**
 * Lista de cambios de estado: se lee al abrir la consola, cada 5 min con la pestaña visible
 * (`useRefresco`: en segundo plano se pausa y al volver se actualiza si ya pasaron 5 min) y con `recargar`.
 * `actualizado` es la hora (del navegador) en que llegó la última lista.
 */
export function useCambiosEstado() {
  const [lista, setLista] = useState<ListaCambios | null>(null);
  const [error, setError] = useState('');
  const [actualizado, setActualizado] = useState<Date | null>(null);
  const [vuelta, setVuelta] = useState(0);
  const recargar = useCallback(() => setVuelta((v) => v + 1), []);
  const refresco = useRefresco();

  useEffect(() => {
    let vigente = true;
    leerCambios().then(
      (l) => {
        if (!vigente) return;
        setLista(l);
        setActualizado(new Date());
        setError('');
      },
      (err: unknown) => vigente && setError(err instanceof Error ? err.message : 'No se pudo cargar la lista.'),
    );
    return () => {
      vigente = false;
    };
  }, [vuelta, refresco]);

  return { lista, error, recargar, actualizado };
}
