import { useEffect, useState } from 'react';

/**
 * «Celular» = teléfono en vertical (hasta 767 px). Acostado (`landscape` y alto ≤ 500 px, como el dashboard)
 * ya no cuenta: ahí la consola usa el recuadro en «L» con la columna angosta.
 */
const CONSULTA = '(max-width: 767px) and not ((orientation: landscape) and (max-height: 500px))';

/** True en teléfono vertical: la consola cambia a los cuadros C y D del boceto */
export function useCelular(): boolean {
  const [celular, setCelular] = useState(() => (typeof window.matchMedia === 'function' ? window.matchMedia(CONSULTA).matches : false));
  useEffect(() => {
    if (typeof window.matchMedia !== 'function') return;
    const m = window.matchMedia(CONSULTA);
    const alCambiar = () => setCelular(m.matches);
    m.addEventListener('change', alCambiar);
    return () => m.removeEventListener('change', alCambiar);
  }, []);
  return celular;
}
