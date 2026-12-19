import { useEffect, useRef } from 'react';

/**
 * Cierre común de emergentes (boceto C3, B:3284-3300): con `activo`, un clic en cualquier parte de la pantalla
 * (fase de captura, antes de que el clic haga lo suyo) o Esc llama a `onCerrar`, salvo si el clic cae dentro de la
 * emergente o sobre su disparador (`dentro`: selector CSS o elemento); el disparador alterna abrir/cerrar por su cuenta.
 */
export function useCierraAfuera(activo: boolean, onCerrar: () => void, dentro: string | (() => Element | null)) {
  const cierre = useRef(onCerrar);
  const zona = useRef(dentro);
  cierre.current = onCerrar;
  zona.current = dentro;
  useEffect(() => {
    if (!activo) return;
    const alClic = (e: MouseEvent) => {
      const t = e.target as Element | null;
      if (!t || !t.closest) return;
      const z = zona.current;
      if (typeof z === 'string' ? t.closest(z) : z()?.contains(t)) return;
      cierre.current();
    };
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        cierre.current();
      }
    };
    document.addEventListener('click', alClic, true);
    window.addEventListener('keydown', alTeclear, true);
    return () => {
      document.removeEventListener('click', alClic, true);
      window.removeEventListener('keydown', alTeclear, true);
    };
  }, [activo]);
}
