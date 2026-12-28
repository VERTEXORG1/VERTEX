import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import { DEMO_MODE } from '../../shared/api';
import { apiFetch, leerSesion } from './auth.service';

export type NivelPermiso = 'NO' | 'VER' | 'EDITAR';

export interface RespuestaPermisos {
  esAdmin: boolean;
  verCostos: boolean;
  /** Acción CARGAR_ORDENES_MANT (puede faltar en respuestas viejas) */
  cargarOrdenes?: boolean;
  /** Niveles efectivos por pestaña: el menor entre el del usuario y el de su área */
  niveles: Record<string, NivelPermiso>;
  /** Áreas del árbol que da el rol; sin dato, NO */
  areas?: Record<string, NivelPermiso>;
}

export interface Permisos {
  ver: (pestana: string) => boolean;
  editar: (pestana: string) => boolean;
  verCostos: boolean;
  /** Puede subir órdenes de mantenimiento (SAP) aunque no edite la pestaña */
  cargarOrdenes: boolean;
  esAdmin: boolean;
  /** Nivel del área del árbol (código de planta.Secciones) */
  area: (codigo: string) => NivelPermiso;
}

/** Letrero único de todo lo que sale con candado (dictado por el usuario, 16/12/2026) */
export const SIN_PERMISO = 'Tu rol no tiene los permisos necesarios para acceder a esta información.';

/** Pestañas de la matriz (el demo no tiene usuarios: todo abierto salvo Gráficas y Administración, como antes) */
const DEMO: Permisos = {
  ver: (p) => p !== 'GRAFICAS' && p !== 'ADMINISTRACION',
  editar: (p) => p !== 'GRAFICAS' && p !== 'ADMINISTRACION',
  verCostos: true,
  cargarOrdenes: true,
  esAdmin: false,
  area: () => 'EDITAR',
};

export function construirPermisos(r: RespuestaPermisos): Permisos {
  return {
    ver: (p) => (r.niveles[p] ?? 'NO') !== 'NO',
    editar: (p) => r.niveles[p] === 'EDITAR',
    verCostos: r.verCostos === true,
    cargarOrdenes: r.cargarOrdenes === true || r.esAdmin === true,
    esAdmin: r.esAdmin === true,
    area: (a) => (r.esAdmin === true ? 'EDITAR' : (r.areas?.[a] ?? 'NO')),
  };
}

/** Sin proveedor (solo componentes sueltos en pruebas) se comporta como el demo; en la app el proveedor siempre envuelve */
export const ContextoPermisos = createContext<Permisos>(DEMO);
export const usePermisos = (): Permisos => useContext(ContextoPermisos);

const REFRESCO_MS = 60_000;

/** Pide los permisos de la sesión; hasta tenerlos no muestra nada de la app y, si fallan, ofrece reintentar (nunca todo abierto) */
export function ProveedorPermisos({ children }: { children: ReactNode }) {
  if (DEMO_MODE) return <ContextoPermisos.Provider value={DEMO}>{children}</ContextoPermisos.Provider>;
  // Otro usuario = otro estado desde cero
  return <Cargador key={leerSesion()?.userId ?? ''}>{children}</Cargador>;
}

function Cargador({ children }: { children: ReactNode }) {
  const [datos, setDatos] = useState<RespuestaPermisos | null>(null);
  const [error, setError] = useState<string | null>(null);
  const ultimo = useRef(0);
  const vivo = useRef(true);

  const pedir = useCallback(async (silencioso: boolean) => {
    ultimo.current = Date.now();
    if (!silencioso) setError(null);
    try {
      const r = await apiFetch<RespuestaPermisos>('/api/identity/permisos');
      if (vivo.current) { setDatos(r); setError(null); }
    } catch (e) {
      // Si ya había permisos, un fallo del refresco no los quita
      if (vivo.current && !silencioso) setError(e instanceof Error ? e.message : 'No se pudieron cargar los permisos.');
    }
  }, []);

  useEffect(() => {
    vivo.current = true;
    void pedir(false);
    const alFoco = () => {
      if (Date.now() - ultimo.current >= REFRESCO_MS) void pedir(true);
    };
    window.addEventListener('focus', alFoco);
    return () => {
      vivo.current = false;
      window.removeEventListener('focus', alFoco);
    };
  }, [pedir]);

  const valor = useMemo(() => (datos ? construirPermisos(datos) : null), [datos]);
  if (!valor) {
    if (error) {
      return (
        <div role="alert" style={{ padding: 24, textAlign: 'center' }}>
          <p>{error}</p>
          <button type="button" onClick={() => void pedir(false)}>Reintentar</button>
        </div>
      );
    }
    return <p style={{ padding: 24, textAlign: 'center' }}>Cargando…</p>;
  }
  return <ContextoPermisos.Provider value={valor}>{children}</ContextoPermisos.Provider>;
}
