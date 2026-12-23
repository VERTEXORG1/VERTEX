import { useState } from 'react';
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import type { BackendState } from '../../dashboard/useBackend';
import { ConsolaPage } from '../../consola/ConsolaPage';
import { RegistroCambiosPage } from '../../consola/registro/RegistroCambiosPage';
import { fetchCierres, fetchEspacioAdmin, fetchModelos, fetchRoles, fetchUsuarios } from './pantallaAdmin.service';
import { Cierres } from './Cierres';
import { GraficasMes } from './GraficasMes';
import { EspacioVista } from './EspacioAdmin';
import { Modelos } from './Modelos';
import { Roles } from './Roles';
import { Tablas } from './Tablas';
import { Usuarios } from './Usuarios';
import { useAdmin } from './adminContext';
import a from './admin.module.css';

/** Muestra «Cargando…», el error con Reintentar o el contenido */
function Carga<T>({ estado, hijos }: { estado: BackendState<T>; hijos: (d: T) => React.ReactNode }) {
  if (estado.status === 'data') return <>{hijos(estado.data)}</>;
  if (estado.status === 'error') {
    return (
      <div className={a.err} role="alert">
        <span>{estado.message}</span>
        {estado.reintentar && <BotonReintentar onClick={estado.reintentar} />}
      </div>
    );
  }
  return <p className={a.nota}>Cargando…</p>;
}

const soloContenido = (_columna: React.ReactNode, cuerpo: React.ReactNode) => cuerpo;

function VistaCierres() {
  const [recarga, setRecarga] = useState(0);
  const cierres = useBackend('adm|cierres', () => fetchCierres(), recarga);
  return (
    <Carga estado={cierres} hijos={(c) => (
      <>
        <Cierres cierres={c} onCambio={() => setRecarga((n) => n + 1)} />
        <GraficasMes />
      </>
    )} />
  );
}

function VistaEspacio() {
  const e = useBackend('adm|espacio', () => fetchEspacioAdmin());
  const c = useBackend('adm|cierres', () => fetchCierres());
  return (
    <Carga estado={e} hijos={(esp) => (c.status === 'data' ? <EspacioVista e={esp} cierres={c.data.filter((x) => x.compilado)} /> : <Carga estado={c} hijos={() => null} />)} />
  );
}

/** Pestaña ⚙ Administración de las pantallas (solo ADMINISTRADOR): la subvista elegida en el árbol */
export function PantallaAdmin({ onUsuarios, onLogout }: { onUsuarios?: () => void; onLogout?: () => void }) {
  const { sub, registro } = useAdmin();
  const modelos = useBackend(sub === 'modelos' ? 'adm|modelos' : null, () => fetchModelos());
  const usuarios = useBackend(sub === 'usuarios' ? 'adm|usuarios' : null, () => fetchUsuarios());
  const roles = useBackend(sub === 'roles' ? 'adm|roles' : null, () => fetchRoles());
  let cuerpo: React.ReactNode;
  switch (sub) {
    case 'cierres': cuerpo = <VistaCierres />; break;
    case 'espacio': cuerpo = <VistaEspacio />; break;
    case 'modelos': cuerpo = <Carga estado={modelos} hijos={(m) => <Modelos modelos={m} />} />; break;
    case 'usuarios': cuerpo = <Carga estado={usuarios} hijos={(u) => <Usuarios usuarios={u} onUsuarios={onUsuarios} />} />; break;
    case 'roles': cuerpo = <Carga estado={roles} hijos={(r) => <Roles datos={r} />} />; break;
    case 'tablas': cuerpo = <Tablas />; break;
    case 'planta': cuerpo = <ConsolaPage embebida onVolver={() => undefined} onLogout={onLogout ?? (() => undefined)} />; break;
    case 'registro': cuerpo = <div className={`${a.hoja} ${a.hojaLlena}`}><RegistroCambiosPage marco={soloContenido} registro={registro} embebido /></div>; break;
  }
  return <div className={`${a.pag} ${sub === 'registro' ? a.pagLlena : ''}`} data-testid={`admin-${sub}`}>{cuerpo}</div>;
}
