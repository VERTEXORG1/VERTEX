import { useState } from 'react';
import { AuthFlow } from './modules/auth/AuthFlow';
import { leerSesion, logout } from './modules/auth/auth.service';
import { PantallasPage } from './modules/pantallas/PantallasPage';
import { ProveedorPermisos } from './modules/auth/permisos';

type View = 'login' | 'cambiar' | 'pantallas';

/** A valid token of this tab (e.g. after F5) skips the login; a temporary password goes to the change */
function vistaInicial(): View {
  const sesion = leerSesion();
  if (!sesion) return 'login';
  return sesion.debeCambiar ? 'cambiar' : 'pantallas';
}

function App() {
  // A new tab or window always starts at the login
  const [view, setView] = useState<View>(vistaInicial);
  function salir() {
    logout();
    setView('login');
  }

  if (view === 'login' || view === 'cambiar') {
    // auth.service already stored the token in sessionStorage (vx_token)
    return <AuthFlow cambioPendiente={view === 'cambiar'} onSuccess={() => setView('pantallas')} onSalir={salir} />;
  }

  return (
    <ProveedorPermisos>
      <PantallasPage onLogout={salir} />
    </ProveedorPermisos>
  );
}

export default App;
