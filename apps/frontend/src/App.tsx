import { useState } from 'react';
import { AuthFlow } from './modules/auth/AuthFlow';
import { leerSesion, logout, ROLES_ADMIN_USUARIOS } from './modules/auth/auth.service';
import { UsersRolesPage } from './modules/admin/UsersRolesPage';
import { ConsolaPage } from './modules/consola/ConsolaPage';
import { puedeVerConsola } from './modules/consola/puedeVerConsola';
import type { SeccionConsola } from './modules/consola/BarraConsola';
import { DashboardPage } from './modules/dashboard/DashboardPage';
import { DEMO_MODE } from './shared/api';

type View = 'login' | 'cambiar' | 'dashboard' | 'usuarios' | 'consola';

/** A valid token of this tab (e.g. after F5) skips the login; a temporary password goes to the change */
function vistaInicial(): View {
  const sesion = leerSesion();
  if (!sesion) return 'login';
  return sesion.debeCambiar ? 'cambiar' : 'dashboard';
}

function App() {
  // A new tab or window always starts at the login
  const [view, setView] = useState<View>(vistaInicial);
  // Sección con la que se abre la consola (botones del dashboard)
  const [seccion, setSeccion] = useState<SeccionConsola>('distribucion');
  const abrirConsola = (s: SeccionConsola) => {
    setSeccion(s);
    setView('consola');
  };

  function salir() {
    logout();
    setView('login');
  }

  if (view === 'login' || view === 'cambiar') {
    // auth.service already stored the token in sessionStorage (vx_token)
    return <AuthFlow cambioPendiente={view === 'cambiar'} onSuccess={() => setView('dashboard')} onSalir={salir} />;
  }

  // Demo mode (Netlify) has no users to manage
  const puedeAdministrar = !DEMO_MODE && !!leerSesion()?.rol.some((r) => ROLES_ADMIN_USUARIOS.includes(r));

  if (view === 'usuarios' && puedeAdministrar) {
    return <UsersRolesPage onVolver={() => setView('dashboard')} onLogout={salir} />;
  }

  // The console is for the Administrador only (the demo site shows it with simulated data)
  const puedeConsola = puedeVerConsola();

  if (view === 'consola' && puedeConsola) {
    return <ConsolaPage onVolver={() => setView('dashboard')} onLogout={salir} seccionInicial={seccion} />;
  }

  return (
    <DashboardPage
      onLogout={salir}
      onUsuarios={puedeAdministrar ? () => setView('usuarios') : undefined}
      onSeccion={puedeConsola ? abrirConsola : undefined}
    />
  );
}

export default App;
