import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import type { BackendState } from '../../dashboard/useBackend';
import { ErroresMinadoPage } from '../../admin/ErroresMinadoPage';
import { ConsolaPage } from '../../consola/ConsolaPage';
import { RegistroCambiosPage } from '../../consola/registro/RegistroCambiosPage';
import { fetchCierres, fetchCompilaciones, fetchEspacioAdmin, fetchModelos, fetchRoles, fetchUsuarios } from './adminC3.service';
import { Cierres } from './Cierres';
import { EspacioVista } from './EspacioAdmin';
import { Modelos } from './Modelos';
import { Roles } from './Roles';
import { Tablas } from './Tablas';
import { Usuarios } from './Usuarios';
import { useAdmin } from './adminContext';
import { fechaHoraColombia } from '../../consola/fechaColombia';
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
  const cierres = useBackend('adm|cierres', () => fetchCierres());
  const comp = useBackend('adm|compilaciones', () => fetchCompilaciones());
  return (
    <Carga estado={cierres} hijos={(c) => (
      <>
        <Cierres cierres={c} />
        <div className={a.sec}>Gráfica guardada del mes</div>
        <div className={a.lista}>
          <table className={a.tabla}>
            <thead><tr><th>Mes</th><th>Estado</th><th>Compilado</th><th>Líneas con gráfica</th></tr></thead>
            <tbody>
              {comp.status !== 'data' || comp.data.length === 0 ? (
                <tr><td colSpan={4} className={a.mute}>{comp.status === 'error' ? comp.message : comp.status === 'data' ? 'Sin compilaciones todavía' : 'Cargando…'}</td></tr>
              ) : (
                comp.data.map((x) => (
                  <tr key={x.mes}><td>{x.mes}</td><td>{x.estado}</td><td>{fechaHoraColombia(x.compiladoUtc)}</td><td>{x.lineasConGrafica.join(', ') || '—'}</td></tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </>
    )} />
  );
}

function VistaEspacio() {
  const e = useBackend('adm|espacio', () => fetchEspacioAdmin());
  const c = useBackend('adm|cierres', () => fetchCierres());
  return (
    <Carga estado={e} hijos={(esp) => (c.status === 'data' ? <EspacioVista e={esp} cierres={c.data} /> : <Carga estado={c} hijos={() => null} />)} />
  );
}

/** Pestaña ⚙ Administración del C3 (solo ADMINISTRADOR): la subvista elegida en el árbol */
export function AdminC3({ onUsuarios, onLogout }: { onUsuarios?: () => void; onLogout?: () => void }) {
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
    case 'registro': cuerpo = <div className={a.hoja}><RegistroCambiosPage marco={soloContenido} registro={registro} /></div>; break;
    case 'minado': cuerpo = <div className={a.hoja}><ErroresMinadoPage marco={soloContenido} /></div>; break;
  }
  return <div className={a.pag} data-testid={`admin-${sub}`}>{cuerpo}</div>;
}
