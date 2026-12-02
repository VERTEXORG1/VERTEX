import { useSyncExternalStore } from 'react';

/*
 * Modo claro u oscuro (F04, 02/12/2026). La pantalla inicia en claro y luego sigue la
 * elección del usuario. Fase 1: solo la pestaña Producción.
 * La clave NO lleva el prefijo "vx_": logout() borra esas claves y la preferencia es del
 * equipo, no de la sesión.
 */

export type Tema = 'claro' | 'oscuro';

export const CLAVE_TEMA = 'tema_vertex';
const EVENTO = 'vertex-tema';

export function leerTema(): Tema {
  try {
    return localStorage.getItem(CLAVE_TEMA) === 'oscuro' ? 'oscuro' : 'claro';
  } catch {
    return 'claro';
  }
}

export function guardarTema(t: Tema): void {
  try {
    localStorage.setItem(CLAVE_TEMA, t);
  } catch {
    // almacenamiento bloqueado: el cambio vale mientras la página siga abierta
    memoria = t;
  }
  window.dispatchEvent(new Event(EVENTO));
}

let memoria: Tema | null = null;

function suscribir(aviso: () => void) {
  window.addEventListener(EVENTO, aviso);
  window.addEventListener('storage', aviso);
  return () => {
    window.removeEventListener(EVENTO, aviso);
    window.removeEventListener('storage', aviso);
  };
}

/** Tema actual; se actualiza en todas las partes que lo usan al cambiarlo */
export function useTema(): Tema {
  return useSyncExternalStore(suscribir, () => memoria ?? leerTema(), () => 'claro');
}
