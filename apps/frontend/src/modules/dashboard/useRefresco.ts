import { useEffect, useState } from 'react';

/** Automatic refresh of the dashboard: every 5 minutes */
export const REFRESCO_MS = 5 * 60 * 1000;

/**
 * Counter that goes up every `ms` while the tab is visible. With the tab in
 * the background it pauses; on coming back, if `ms` already passed since the
 * last refresh it goes up at once, otherwise it waits what is left.
 * Pass it to `useBackend` as `refresco` to load the same data again.
 */
export function useRefresco(ms = REFRESCO_MS): number {
  const [vuelta, setVuelta] = useState(0);

  useEffect(() => {
    let ultima = Date.now();
    let timer: ReturnType<typeof setTimeout> | undefined;
    const programar = (espera: number) => {
      clearTimeout(timer);
      timer = setTimeout(tocar, espera);
    };
    function tocar() {
      // Hidden tab: stop until it is visible again
      if (document.visibilityState === 'hidden') return;
      ultima = Date.now();
      setVuelta((v) => v + 1);
      programar(ms);
    }
    const alCambiarVisibilidad = () => {
      if (document.visibilityState !== 'visible') return;
      const pasado = Date.now() - ultima;
      if (pasado >= ms) tocar();
      else programar(ms - pasado);
    };
    programar(ms);
    document.addEventListener('visibilitychange', alCambiarVisibilidad);
    return () => {
      clearTimeout(timer);
      document.removeEventListener('visibilitychange', alCambiarVisibilidad);
    };
  }, [ms]);

  return vuelta;
}
