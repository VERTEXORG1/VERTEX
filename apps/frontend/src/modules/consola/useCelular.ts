import { useEffect, useState } from 'react';

const CONSULTA = '(max-width: 767px)';

/** True en pantallas de teléfono (hasta 767 px): la consola cambia a los cuadros C y D del boceto */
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
