import { createContext, useCallback, useContext, useMemo, useState } from 'react';
import type { ReactNode } from 'react';
import { useRegistro } from '../../consola/registro/useRegistro';

export type SubAdmin = 'cierres' | 'espacio' | 'modelos' | 'usuarios' | 'roles' | 'registro' | 'minado' | 'tablas';

/** Orden del árbol de Administración (boceto C3) más «Errores del minado» tras Registros */
export const SUBVISTAS: { clave: SubAdmin; texto: string }[] = [
  { clave: 'cierres', texto: 'Cierres mensuales' },
  { clave: 'espacio', texto: 'Espacio (copias de seguridad)' },
  { clave: 'modelos', texto: 'Modelos' },
  { clave: 'usuarios', texto: 'Usuarios' },
  { clave: 'roles', texto: 'Roles' },
  { clave: 'registro', texto: 'Registros' },
  { clave: 'minado', texto: 'Errores del minado' },
  { clave: 'tablas', texto: 'Tablas' },
];

interface Ctx {
  sub: SubAdmin;
  setSub: (s: SubAdmin) => void;
  /** Registro de cambios compartido entre el árbol (áreas, fechas) y la subvista Registros */
  registro: ReturnType<typeof useRegistro>;
  /** Se llama al abrir la pestaña: desde entonces el registro se pide (una vez) */
  abrir: () => void;
}
const AdminCtx = createContext<Ctx | null>(null);

/** Estado de la pestaña Administración; el registro solo se pide mientras la pestaña está abierta */
export function AdminProvider({ children }: { children: ReactNode }) {
  const [sub, setSub] = useState<SubAdmin>('cierres');
  const [activo, setActivo] = useState(false);
  const registro = useRegistro(activo);
  const abrir = useCallback(() => setActivo(true), []);
  const valor = useMemo(() => ({ sub, setSub, registro, abrir }), [sub, registro, abrir]);
  return <AdminCtx.Provider value={valor}>{children}</AdminCtx.Provider>;
}

export function useAdmin(): Ctx {
  const v = useContext(AdminCtx);
  if (!v) throw new Error('useAdmin fuera de AdminProvider');
  return v;
}

export const tituloSub = (s: SubAdmin) => SUBVISTAS.find((x) => x.clave === s)!.texto;
