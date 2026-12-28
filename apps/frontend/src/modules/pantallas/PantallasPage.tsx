import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { leerSesion } from '../auth/auth.service';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { fechaHoraColombia } from '../consola/fechaColombia';
import { usePermisos } from '../auth/permisos';
import { guardarTema, useTema } from '../consola/tema';
import { AnilloBateria, AnilloDisco } from './Anillos';
import { PantallaAdmin } from './admin/PantallaAdmin';
import { AdminProvider, hayVolverAUsuarios, tituloSub, useAdmin } from './admin/adminContext';
import { ArbolAdmin } from './admin/ArbolAdmin';
import { ArbolPlanta, ArbolSoloGas } from './ArbolPlanta';
import { BarraGas, PantallaGas, useGas } from './PantallaGas';
import { DashCabecera } from './DashCabecera';
import { PantallaDashboard } from './PantallaDashboard';
import { PantallaBandeja } from './PantallaBandeja';
import { PantallaMantenimiento } from './PantallaMantenimiento';
import { PantallaEnergia } from './PantallaEnergia';
import { PantallaRed } from './PantallaRed';
import { GraficasConsola, GraficasCol, GraficasProvider } from './GraficasConsola';
import { PantallaEquipos } from './PantallaEquipos';
import { FranjaProvider, RanuraFranja } from './franja';
import { PantallaPlanta } from './PantallaPlanta';
import { PantallaProduccion } from './PantallaProduccion';
import { useDashEstado } from './dashEstado';
import { fetchArbol } from './arbol.service';
import type { ArbolData } from '../../contracts/arbol';
import { finExclusivoUtc, inicioDiaUtc, ultimoMes } from './dash.service';
import { PESTANAS_PERIODO_LARGO, SeleccionProvider, textoSeleccion, useSeleccion } from './seleccion';
import styles from './pantallas.module.css';
import './claro.css';

export type ClavePestana = 'planta' | 'dash' | 'equipos' | 'graf' | 'bandeja' | 'mant' | 'prod' | 'energia' | 'red' | 'admin';

/** Nombres del boceto C3; Planta va antes de Producción desde el 27/12/2026 (las teclas 1–9 siguen este orden; Administración va al final, con ⚙) */
export const PESTANAS: { clave: ClavePestana; num: string; texto: string }[] = [
  { clave: 'dash', num: '01', texto: 'Dashboard' },
  { clave: 'equipos', num: '02', texto: 'Equipos' },
  { clave: 'bandeja', num: '03', texto: 'Bandeja' },
  { clave: 'mant', num: '04', texto: 'Mantenimiento' },
  { clave: 'planta', num: '05', texto: 'Planta' },
  { clave: 'prod', num: '06', texto: 'Producción' },
  { clave: 'energia', num: '07', texto: 'Energía y costos' },
  { clave: 'red', num: '08', texto: 'Red y nodos' },
  { clave: 'graf', num: '09', texto: 'Gráficas' },
  { clave: 'admin', num: '⚙', texto: 'Administración' },
];

/**
 * Decisión 09/12: Movimiento y los anillos Batería y Disco salen de la barra (más ancho para las pestañas).
 * El código queda; ponga `true` para volver a mostrarlos. Disco ya vive en Señales (fila «Espacio de la base», administrador).
 * Batería: pendiente de que el usuario confirme si hace falta (el nodo hoy se alimenta de 110 V).
 */
const MOSTRAR_EN_BARRA = false;

/** Código de la matriz de permisos de cada pestaña */
export const CODIGO_PESTANA: Record<ClavePestana, string> = {
  dash: 'DASHBOARD', planta: 'PLANTA', equipos: 'EQUIPOS', bandeja: 'BANDEJA', mant: 'MANTENIMIENTO', prod: 'PRODUCCION',
  energia: 'ENERGIA', red: 'RED', graf: 'GRAFICAS', admin: 'ADMINISTRACION',
};

/** Pestañas que necesitan un CERO elegido */
const NECESITAN_CERO: ClavePestana[] = [];

function esCampo(t: EventTarget | null): boolean {
  const el = t as HTMLElement | null;
  if (!el || !el.tagName) return false;
  return /^(INPUT|SELECT|TEXTAREA)$/.test(el.tagName) || el.isContentEditable;
}

interface PantallasProps {
  onLogout: () => void;
  onUsuarios?: () => void;
}

export function PantallasPage(props: PantallasProps) {
  // Solo GLP: otra página, sin montar ningún hook que pida datos de la planta
  return usePermisos().soloGas ? <PantallaSoloGas onLogout={props.onLogout} /> : <PantallasCompletas {...props} />;
}

function Logo() {
  return (
    <div className={styles.logo} aria-label="VERTEX · Monitoreo de planta">
      <span className={styles.emb}>
        <img src={emblema} alt="" />
      </span>
      <span className={styles.nom}>
        <b>VERTEX</b>
        <small>Monitoreo de planta</small>
      </span>
    </div>
  );
}

/** Usuario de consulta de GLP: el mismo marco de gas, abierto al entrar y sin salida */
function PantallaSoloGas({ onLogout }: { onLogout: () => void }) {
  const gas = useGas(true);
  const sesion = leerSesion();
  const claro = useTema() === 'claro';
  return (
    <div className={`${styles.root} ${claro ? `${styles.claro} temaClaro` : ''} ${styles.gas}`} data-tema={claro ? 'claro' : 'oscuro'}>
      <Logo />
      <header className={styles.top}>
        <BarraGas gas={gas} soloGas />
        <div className={styles.dere}>
          <MenuUsuario
            nombre={sesion?.nombre || sesion?.username || ''}
            correo={(sesion as { email?: string } | null)?.email}
            claro={claro}
            onTema={() => guardarTema(claro ? 'oscuro' : 'claro')}
            onLogout={onLogout}
          />
        </div>
      </header>
      <div className={styles.hd} />
      <aside className={styles.col} aria-label="Árbol de la planta">
        <ArbolSoloGas gas={gas} />
      </aside>
      <main className={styles.main}>
        <PantallaGas gas={gas} />
      </main>
    </div>
  );
}

function PantallasCompletas(props: PantallasProps) {
  // Entra con el último mes con datos: el árbol sin fecha trae la última lectura. Sin respuesta, el mes en curso
  const ultimo = useBackend('arbol-ultimo', (s) => fetchArbol(s));
  const lectura = ultimo.status === 'data' ? ultimo.data.datosHasta : null;
  const rangoInicial = useMemo(() => ultimoMes(lectura ?? new Date().toISOString()), [lectura]);
  const sinFecha = ultimo.status === 'loading' || ultimo.status === 'idle';
  return (
    <SeleccionProvider rangoInicial={rangoInicial}>
      <FranjaProvider>
        <VistaAdmin {...props} sinFecha={sinFecha} />
      </FranjaProvider>
    </SeleccionProvider>
  );
}

/** Estado de Administración (subvista y registro de cambios) vive fuera de PantallasInterior para no perderse al cambiar de pestaña */
function VistaAdmin(props: PantallasProps & { sinFecha: boolean }) {
  return (
    <AdminProvider>
      <PantallasInterior {...props} />
    </AdminProvider>
  );
}

/** Menú de usuario: botón con silueta; abre nombre, fecha de los datos («Actualizado»), modo claro/oscuro y cierre de sesión */
function MenuUsuario({ nombre, correo, actualizado, claro, onTema, onLogout }: { nombre: string; correo?: string; actualizado?: string | null; claro: boolean; onTema: () => void; onLogout: () => void }) {
  const [abierto, setAbierto] = useState(false);
  const caja = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!abierto) return;
    const alClic = (e: MouseEvent) => {
      if (caja.current && !caja.current.contains(e.target as Node)) setAbierto(false);
    };
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        setAbierto(false);
      }
    };
    document.addEventListener('mousedown', alClic);
    window.addEventListener('keydown', alTeclear, true);
    return () => {
      document.removeEventListener('mousedown', alClic);
      window.removeEventListener('keydown', alTeclear, true);
    };
  }, [abierto]);
  return (
    <div className={styles.menuU} ref={caja}>
      <button type="button" className={styles.menuBtn} aria-label="Menú de usuario" aria-haspopup="menu" aria-expanded={abierto} onClick={() => setAbierto((a) => !a)}>
        <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true">
          <circle cx="12" cy="8.5" r="3.6" />
          <path d="M4.8 20c.6-3.7 3.5-5.8 7.2-5.8s6.6 2.1 7.2 5.8" />
        </svg>
        <svg viewBox="0 0 10 6" width="9" height="6" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          <path d="M1 1l4 4 4-4" />
        </svg>
      </button>
      {abierto && (
        <div className={styles.menuPop} role="menu" aria-label="Menú de usuario">
          <div className={styles.menuCab}>
            <span className={styles.menuNom} data-testid="usuario-sesion">{nombre}</span>
            {correo && <span className={styles.menuCorreo}>{correo}</span>}
            {actualizado && <span className={styles.menuAct} data-testid="actualizado">Actualizado {fechaHoraColombia(actualizado)}</span>}
          </div>
          <button type="button" role="menuitem" className={styles.menuIt} onClick={() => { onTema(); setAbierto(false); }}>
            {claro ? 'Modo oscuro' : 'Modo claro'}
          </button>
          <button type="button" role="menuitem" className={styles.menuIt} onClick={() => { setAbierto(false); onLogout(); }}>
            Cerrar sesión
          </button>
        </div>
      )}
    </div>
  );
}

/** El árbol medido al cierre de `hasta` (null: no pide nada); mientras carga otro corte se conserva el anterior */
function useArbolCorte(hasta: string | null, desde: string | null) {
  const nuevo = useBackend(hasta ? `arbol|${desde ?? ''}|${hasta}` : null, (s) => fetchArbol(s, hasta!, desde));
  const [previo, setPrevio] = useState<ArbolData | null>(null);
  if (nuevo.status === 'data' && nuevo.data !== previo) setPrevio(nuevo.data);
  const e: typeof nuevo = nuevo.status === 'loading' && previo ? { status: 'data', data: previo } : nuevo;
  return e;
}

/** `sinFecha`: aún no se sabe el último mes con datos; la barra ya funciona, pero no se pide nada con fecha */
function PantallasInterior({ onLogout, onUsuarios, sinFecha }: PantallasProps & { sinFecha: boolean }) {
  // Entrada siempre en Dashboard; nada se recuerda entre sesiones
  const [pestanaE, setPestanaE] = useState<ClavePestana>(() => (hayVolverAUsuarios() ? 'admin' : 'dash'));
  // Solo las pestañas permitidas; Administración, solo el administrador. Si la actual no lo es, va la primera visible
  const perm = usePermisos();
  const esAdmin = perm.esAdmin;
  const visibles = useMemo(() => PESTANAS.filter((p) => (p.clave === 'admin' ? esAdmin : perm.ver(CODIGO_PESTANA[p.clave]))), [perm, esAdmin]);
  const pestana: ClavePestana = visibles.some((p) => p.clave === pestanaE) ? pestanaE : (visibles[0]?.clave ?? 'dash');
  const { seleccion, limpiar, rango, rangoArbol, setRangoLocal, cambiarPestana, periodo, setPeriodo, periodoLargo, irA, elegirCero } = useSeleccion();
  // Con periodo largo (> 62 días) solo valen Dashboard, Bandeja y Mantenimiento (y Administración, que no depende de fechas)
  const bloqueada = useCallback((c: ClavePestana) => periodoLargo && c !== 'admin' && !PESTANAS_PERIODO_LARGO.includes(c), [periodoLargo]);
  // Cambiar de pestaña borra la fecha local en el mismo paso (la nueva pestaña ya ve la del árbol); pulsar la abierta no la borra
  const pestanaAct = useRef(pestana);
  pestanaAct.current = pestana;
  // `conservar` (saltos «Ver equipo» / «Ver caja»): deja la selección local recién puesta y borra solo la fecha
  const setPestana = useCallback((p: ClavePestana, conservar = false) => {
    if (!visibles.some((v) => v.clave === p) || bloqueada(p)) return;
    if (p !== pestanaAct.current) cambiarPestana(p === 'dash', conservar && p !== 'dash');
    setPestanaE(p);
  }, [cambiarPestana, visibles, bloqueada]);
  const irPestana = useCallback((p: ClavePestana) => setPestana(p, true), [setPestana]);
  const dash = useDashEstado();
  const gas = useGas();
  // Fechas de la pestaña: las del árbol o, si se eligieron en la pestaña, las locales (temporales)
  const perDesde = inicioDiaUtc(rango.desde), perHasta = finExclusivoUtc(rango.hasta);
  // El árbol mide la señal al cierre del período; el panel del árbol y las señales siguen la fecha del árbol, y las pestañas la efectiva (un solo pedido si coinciden)
  const hastaArbol = finExclusivoUtc(rangoArbol.hasta);
  const arbolDelArbol = useArbolCorte(sinFecha ? null : hastaArbol, inicioDiaUtc(rangoArbol.desde));
  const arbolLocal = useArbolCorte(perHasta === hastaArbol ? null : perHasta, perDesde);
  const arbol = perHasta === hastaArbol ? arbolDelArbol : arbolLocal;
  // Periodo largo sin línea elegida: norma de siempre, la primera línea activa (no apagada) y en ella su primer CERO. Con periodo largo siempre hay CERO elegido
  const arbolDatos = arbolDelArbol.status === 'data' ? arbolDelArbol.data : null;
  useEffect(() => {
    if (!periodoLargo || !arbolDatos) return;
    if (!seleccion.linea && !seleccion.banco) {
      const l = arbolDatos.lineas.find((x) => !x.apagada && x.ceros.length) ?? arbolDatos.lineas.find((x) => x.ceros.length) ?? arbolDatos.lineas[0];
      if (l) irA({ linea: l.numero });
    } else if (seleccion.linea && !seleccion.cero && !seleccion.tramo) {
      const c = [...(arbolDatos.lineas.find((x) => x.numero === seleccion.linea)?.ceros ?? [])].sort((a, b) => (a.caja_codigo ?? '~').localeCompare(b.caja_codigo ?? '~') || a.codigo.localeCompare(b.codigo))[0];
      if (c) elegirCero(c.codigo);
    }
  }, [periodoLargo, arbolDatos, seleccion.linea, seleccion.banco, seleccion.cero, seleccion.tramo, irA, elegirCero]);
  // El contenido espera a que el período (UTC) corresponda a las fechas efectivas
  useEffect(() => setPeriodo({ desde: perDesde, hasta: perHasta }), [perDesde, perHasta, setPeriodo]);
  const esperando = sinFecha || periodo?.desde !== perDesde || periodo?.hasta !== perHasta;
  const sesion = leerSesion();
  const claro = useTema() === 'claro';
  // Movimiento: arranca apagado si el sistema pide menos animación; no se recuerda entre sesiones
  const [quieto, setQuieto] = useState(() => typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches);

  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.ctrlKey || e.metaKey || e.altKey || esCampo(e.target)) return;
      if (document.querySelector('[role="dialog"]')) return;
      if (gas.abierto) return; // en gas no hay pestañas ni se toca la selección
      if (e.key === 'Escape') return limpiar();
      if (/^[1-9]$/.test(e.key)) {
        const p = visibles[Number(e.key) - 1];
        if (p && p.clave !== 'admin') setPestana(p.clave);
      }
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [limpiar, visibles, setPestana, gas.abierto]);

  const enAdmin = pestana === 'admin' && esAdmin;
  const enGraf = pestana === 'graf';
  const { sub: subAdmin, abrir: abrirAdmin } = useAdmin();
  useEffect(() => {
    if (enAdmin) abrirAdmin();
  }, [enAdmin, abrirAdmin]);
  if (visibles.length === 0) {
    return (
      <div className={styles.root} role="alert">
        <p className={styles.vacioCentro}>Tu usuario no tiene pestañas asignadas.</p>
        <button type="button" className={styles.menuIt} onClick={onLogout}>Cerrar sesión</button>
      </div>
    );
  }
  // Los botones de salto a una pestaña prohibida se ocultan por CSS (claro.css, [data-sin])
  const sinAcceso = PESTANAS.filter((p) => !visibles.some((v) => v.clave === p.clave)).map((p) => p.clave).join(' ') || undefined;
  const actual = PESTANAS.find((p) => p.clave === pestana)!;
  const texto = textoSeleccion(seleccion);

  let contenido: React.ReactNode;
  if (gas.abierto) {
    contenido = <PantallaGas gas={gas} />;
  } else if (enAdmin) {
    contenido = <PantallaAdmin onUsuarios={onUsuarios} onLogout={onLogout} />;
  } else if (esperando && pestana !== 'graf') {
    contenido = <p className={styles.vacioCentro}>Cargando…</p>;
  } else if (pestana === 'dash') {
    contenido = <PantallaDashboard d={dash} arbol={arbol.status === 'data' ? arbol.data : null} />;
  } else if (pestana === 'prod') {
    contenido = <PantallaProduccion onRango={setRangoLocal} />;
  } else if (pestana === 'planta' && arbol.status === 'data') {
    contenido = <PantallaPlanta arbol={arbol.data} onIrPestana={irPestana} />;
  } else if (pestana === 'equipos' && arbol.status === 'data') {
    contenido = <PantallaEquipos arbol={arbol.data} />;
  } else if (pestana === 'bandeja' && arbol.status === 'data') {
    contenido = <PantallaBandeja arbol={arbol.data} onIrPestana={irPestana} onRango={setRangoLocal} />;
  } else if (pestana === 'energia') {
    contenido = <PantallaEnergia onRango={setRangoLocal} />;
  } else if (pestana === 'red') {
    contenido = <PantallaRed onRango={setRangoLocal} />;
  } else if (pestana === 'graf') {
    contenido = <GraficasConsola />;
  } else if (pestana === 'mant') {
    contenido = <PantallaMantenimiento arbol={arbol.status === 'data' ? arbol.data : null} onIrPestana={irPestana} />;
  } else if ((pestana === 'planta' || pestana === 'equipos' || pestana === 'bandeja') && arbol.status !== 'error') {
    contenido = <p className={styles.vacioCentro}>Cargando…</p>;
  } else if (NECESITAN_CERO.includes(pestana) && !seleccion.cero) {
    contenido = <p className={styles.vacioCentro}>Elige un equipo.</p>;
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
    <div className={`${styles.root} ${claro ? `${styles.claro} temaClaro` : ''} ${quieto ? styles.quieto : ''} ${gas.abierto ? styles.gas : ''}`} data-sin={sinAcceso} data-tema={claro ? 'claro' : 'oscuro'} data-pestana={pestana} data-movimiento={quieto ? 'quieto' : 'activo'}>
      <Logo />
      <header className={styles.top}>
        {gas.abierto ? <BarraGas gas={gas} pestana={actual.texto} /> : (
        <nav className={styles.tabs} aria-label="Pestañas" style={{ gridTemplateColumns: `repeat(${visibles.length}, minmax(0, 1fr))` }}>
          {visibles.map((p) => (
            <button
              key={p.clave}
              type="button"
              className={`${styles.tab} ${pestana === p.clave ? styles.tabOn : ''}`}
              aria-current={pestana === p.clave ? 'page' : undefined}
              disabled={bloqueada(p.clave)}
              title={bloqueada(p.clave) ? 'Solo con periodos de hasta 62 días' : undefined}
              onClick={() => setPestana(p.clave)}
            >
              {p.texto}
            </button>
          ))}
        </nav>
        )}
        <div className={styles.dere}>
          {MOSTRAR_EN_BARRA && esAdmin && pestana === 'dash' && <AnilloBateria b={dash.bateria} />}
          {MOSTRAR_EN_BARRA && esAdmin && <AnilloDisco />}
          {MOSTRAR_EN_BARRA && (
            <button type="button" id="mov" className={`${styles.tgl} ${quieto ? '' : styles.tglOn}`} aria-pressed={!quieto} title="Encender o apagar el movimiento" onClick={() => setQuieto((q) => !q)}>
              Movimiento
            </button>
          )}
          <MenuUsuario
            nombre={sesion?.nombre || sesion?.username || ''}
            correo={(sesion as { email?: string } | null)?.email}
            actualizado={arbolDelArbol.status === 'data' ? arbolDelArbol.data.actualizado : null}
            claro={claro}
            onTema={() => guardarTema(claro ? 'oscuro' : 'claro')}
            onLogout={onLogout}
          />
        </div>
      </header>
      <div className={styles.hd}>
        {pestana === 'dash' ? (
          <DashCabecera d={dash} arbol={arbol.status === 'data' ? arbol.data : null} />
        ) : (
          (enGraf || (enAdmin && subAdmin !== 'registro')) && (
            <>
              <h1>{actual.texto}</h1>
              <span className={styles.ruta}>{enAdmin ? tituloSub(subAdmin) : texto || 'Todas las líneas'}</span>
            </>
          )
        )}
        <RanuraFranja />
      </div>
      <GraficasProvider activo={enGraf}>
      {enAdmin ? (
        <aside className={styles.col} aria-label="Administración">
          <ArbolAdmin />
        </aside>
      ) : enGraf ? (
        <aside className={styles.col} aria-label="Variables de las gráficas">
          <div className={styles.colsc}><GraficasCol /></div>
        </aside>
      ) : (
        <aside className={styles.col} aria-label="Árbol de la planta">
          {arbolDelArbol.status === 'data' ? (
            <ArbolPlanta arbol={arbolDelArbol.data} gas={gas} />
          ) : arbolDelArbol.status === 'error' ? (
            <div className={styles.estado} role="alert">
              <p>{arbolDelArbol.message}</p>
              {arbolDelArbol.reintentar && <BotonReintentar onClick={arbolDelArbol.reintentar} />}
            </div>
          ) : (
            <p className={styles.estado}>Cargando…</p>
          )}
        </aside>
      )}
      <main className={styles.main}>{contenido}</main>
      </GraficasProvider>
    </div>
  );
}
