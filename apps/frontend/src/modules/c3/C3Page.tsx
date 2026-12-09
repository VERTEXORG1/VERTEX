import { useEffect, useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { leerSesion } from '../auth/auth.service';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { ConsolaPage } from '../consola/ConsolaPage';
import { fechaHoraColombia } from '../consola/fechaColombia';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { guardarTema, useTema } from '../consola/tema';
import { AnilloBateria, AnilloDisco } from './Anillos';
import { ArbolC3 } from './ArbolC3';
import { DashCabecera } from './DashCabecera';
import { DashboardC3 } from './DashboardC3';
import { useDashEstado } from './dashEstado';
import { fetchArbol } from './arbol.service';
import { SeleccionProvider, textoSeleccion, useSeleccion } from './seleccion';
import styles from './c3.module.css';

export type ClavePestana = 'planta' | 'dash' | 'equipos' | 'graf' | 'bandeja' | 'mant' | 'prod' | 'energia' | 'red' | 'admin';

/** Orden y nombres del boceto C3 (las teclas 1–9 siguen este orden; Administración va al final, con ⚙) */
export const PESTANAS: { clave: ClavePestana; num: string; texto: string }[] = [
  { clave: 'dash', num: '01', texto: 'Dashboard' },
  { clave: 'planta', num: '02', texto: 'Planta' },
  { clave: 'equipos', num: '03', texto: 'Equipos' },
  { clave: 'bandeja', num: '04', texto: 'Bandeja' },
  { clave: 'mant', num: '05', texto: 'Mantenimiento' },
  { clave: 'prod', num: '06', texto: 'Producción' },
  { clave: 'energia', num: '07', texto: 'Energía y costos' },
  { clave: 'red', num: '08', texto: 'Red y nodos' },
  { clave: 'graf', num: '09', texto: 'Gráficas' },
  { clave: 'admin', num: '⚙', texto: 'Administración' },
];

/** Pestañas que necesitan un CERO elegido */
const NECESITAN_CERO: ClavePestana[] = ['equipos'];

function esCampo(t: EventTarget | null): boolean {
  const el = t as HTMLElement | null;
  if (!el || !el.tagName) return false;
  return /^(INPUT|SELECT|TEXTAREA)$/.test(el.tagName) || el.isContentEditable;
}

interface C3Props {
  onLogout: () => void;
  onUsuarios?: () => void;
}

export function C3Page(props: C3Props) {
  return (
    <SeleccionProvider>
      <C3Interior {...props} />
    </SeleccionProvider>
  );
}

function C3Interior({ onLogout, onUsuarios }: C3Props) {
  // Entrada siempre en Planta; nada se recuerda entre sesiones
  const [pestana, setPestana] = useState<ClavePestana>('planta');
  const { seleccion, limpiar } = useSeleccion();
  const arbol = useBackend('arbol', fetchArbol);
  const dash = useDashEstado();
  const sesion = leerSesion();
  const claro = useTema() === 'claro';
  // Movimiento: arranca apagado si el sistema pide menos animación; no se recuerda entre sesiones
  const [quieto, setQuieto] = useState(() => typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  const esAdmin = puedeVerConsola();
  const visibles = PESTANAS.filter((p) => (p.clave === 'admin' || p.clave === 'graf' ? esAdmin : true));

  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.ctrlKey || e.metaKey || e.altKey || esCampo(e.target)) return;
      if (document.querySelector('[role="dialog"]')) return;
      if (e.key === 'Escape') return limpiar();
      if (/^[1-9]$/.test(e.key)) {
        const p = visibles[Number(e.key) - 1];
        if (p && p.clave !== 'admin') setPestana(p.clave);
      }
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [limpiar, visibles]);

  const enAdmin = pestana === 'admin' && esAdmin;
  const actual = PESTANAS.find((p) => p.clave === pestana)!;
  const texto = textoSeleccion(seleccion);

  let contenido: React.ReactNode;
  if (enAdmin) {
    contenido = <ConsolaPage embebida onVolver={() => setPestana('planta')} onLogout={onLogout} />;
  } else if (pestana === 'dash') {
    contenido = <DashboardC3 d={dash} arbol={arbol.status === 'data' ? arbol.data : null} />;
  } else if (NECESITAN_CERO.includes(pestana) && !seleccion.cero) {
    contenido = <p className={styles.vacioCentro}>Elige un CERO en el árbol.</p>;
  } else {
    contenido = (
      <div className={styles.construccion} data-testid="pestana-contenido">
        <h2>{actual.texto}</h2>
        <p>En construcción (S4)</p>
        <p className={styles.nota}>Selección: {texto || 'Todas las líneas, sin selección'}</p>
      </div>
    );
  }

  return (
    <div className={`${styles.root} ${claro ? `${styles.claro} c3claro` : ''} ${quieto ? styles.quieto : ''} ${enAdmin ? styles.admin : ''}`} data-tema={claro ? 'claro' : 'oscuro'} data-movimiento={quieto ? 'quieto' : 'activo'}>
      <div className={styles.logo} aria-label="VERTEX · Monitoreo de planta">
        <span className={styles.emb}>
          <img src={emblema} alt="" />
        </span>
        <span className={styles.nom}>
          <b>VERTEX</b>
          <small>Monitoreo de planta</small>
        </span>
      </div>
      <header className={styles.top}>
        <nav className={styles.tabs} aria-label="Pestañas">
          {visibles.map((p) => (
            <button
              key={p.clave}
              type="button"
              className={`${styles.tab} ${pestana === p.clave ? styles.tabOn : ''}`}
              aria-current={pestana === p.clave ? 'page' : undefined}
              onClick={() => setPestana(p.clave)}
            >
              <i>{p.num}</i>
              {p.texto}
            </button>
          ))}
        </nav>
        <div className={styles.dere}>
          {esAdmin && pestana === 'dash' && <AnilloBateria b={dash.bateria} />}
          {esAdmin && <AnilloDisco />}
          <div className={styles.tgls}>
            <button type="button" id="mov" className={`${styles.tgl} ${quieto ? '' : styles.tglOn}`} aria-pressed={!quieto} title="Encender o apagar el movimiento" onClick={() => setQuieto((q) => !q)}>
              Movimiento
            </button>
            <button type="button" id="tema" className={styles.tgl} title="Cambiar entre modo oscuro y claro" onClick={() => guardarTema(claro ? 'oscuro' : 'claro')}>
              {claro ? '☀ Claro' : '☾ Oscuro'}
            </button>
          </div>
          {onUsuarios && (
            <button type="button" className={styles.tgl} onClick={onUsuarios}>
              Usuarios
            </button>
          )}
          <span className={styles.usr}>{sesion?.username ?? ''}</span>
          <button type="button" className={styles.tgl} onClick={onLogout}>
            Cerrar sesión
          </button>
        </div>
      </header>
      <div className={styles.hd}>
        {pestana === 'dash' ? (
          <DashCabecera d={dash} necesitaCero={!seleccion.cero} />
        ) : (
          <>
            <h1>{actual.texto}</h1>
            <span className={styles.ruta}>{texto || 'Todas las líneas'}</span>
          </>
        )}
        {pestana !== 'dash' && arbol.status === 'data' && arbol.data.actualizado && (
          <span className={styles.actualizado}>Actualizado {fechaHoraColombia(arbol.data.actualizado)}</span>
        )}
      </div>
      {!enAdmin && (
        <aside className={styles.col} aria-label="Árbol de la planta">
          {arbol.status === 'data' ? (
            <ArbolC3 arbol={arbol.data} />
          ) : arbol.status === 'error' ? (
            <div className={styles.estado} role="alert">
              <p>{arbol.message}</p>
              {arbol.reintentar && <BotonReintentar onClick={arbol.reintentar} />}
            </div>
          ) : (
            <p className={styles.estado}>Cargando…</p>
          )}
        </aside>
      )}
      <main className={styles.main}>{contenido}</main>
    </div>
  );
}
