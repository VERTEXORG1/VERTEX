import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { leerSesion } from '../auth/auth.service';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { fechaHoraColombia } from '../consola/fechaColombia';
import { SIN_PERMISO, usePermisos } from '../auth/permisos';
import { guardarTema, useTema } from '../consola/tema';
import { AnilloBateria, AnilloDisco } from './Anillos';
import { PantallaAdmin } from './admin/PantallaAdmin';
import { AdminProvider, tituloSub, useAdmin } from './admin/adminContext';
import { ArbolAdmin } from './admin/ArbolAdmin';
import { ArbolPlanta, ArbolSoloGas } from './ArbolPlanta';
import { BarraGas, PantallaGas, TOQUE_GAS, useGas } from './PantallaGas';
import { CODIGO_PESTANA, PESTANAS } from './pestanas';
import type { ClavePestana } from './pestanas';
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
import { anotarSitio, olvidarSitio, sitioPrevio } from '../../shared/version';
import { PESTANAS_PERIODO_LARGO, SeleccionProvider, textoSeleccion, useSeleccion } from './seleccion';
import styles from './pantallas.module.css';
import './claro.css';

/**
 * Decisión 09/12: Movimiento y los anillos Batería y Disco salen de la barra (más ancho para las pestañas).
 * El código queda; ponga `true` para volver a mostrarlos. Disco ya vive en Señales (fila «Espacio de la base», administrador).
 * Batería: pendiente de que el usuario confirme si hace falta (el nodo hoy se alimenta de 110 V).
 */
const MOSTRAR_EN_BARRA = false;

/** Pestañas que necesitan un CERO elegido */
const NECESITAN_CERO: ClavePestana[] = [];

function esCampo(t: EventTarget | null): boolean {
  const el = t as HTMLElement | null;
  if (!el || !el.tagName) return false;
  return /^(INPUT|SELECT|TEXTAREA)$/.test(el.tagName) || el.isContentEditable;
}

interface PantallasProps {
  onLogout: () => void;
}

export function PantallasPage(props: PantallasProps) {
  usePantallaCompleta();
  const perm = usePermisos();
  const planta = perm.area('LINEAS') !== 'NO' || perm.area('MANTENIMIENTO') !== 'NO';
  if (perm.esAdmin || (planta && PESTANAS.some((p) => p.clave !== 'admin' && perm.ver(CODIGO_PESTANA[p.clave])))) return <PantallasCompletas {...props} />;
  // Sin planta que mostrar: otra página, sin montar ningún hook que pida sus datos (el servidor responde 403)
  const gas = perm.area('INSUMOS_GAS');
  if (gas !== 'NO') return <PantallaSoloGas onLogout={props.onLogout} soloMirar={gas !== 'EDITAR'} />;
  return (
    <div className={styles.root} role="alert">
      <p className={styles.vacioCentro}>Tu usuario no tiene pestañas asignadas.</p>
      <button type="button" className={styles.menuIt} onClick={props.onLogout}>Cerrar sesión</button>
    </div>
  );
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

/** Celular: el árbol y las señales van en un panel que abre ☰ (en computador, el CSS oculta el botón y el velo) */
function useCajon() {
  const [abierto, setAbierto] = useState(false);
  const cerrar = useCallback(() => setAbierto(false), []);
  useEffect(() => {
    if (!abierto) return;
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      e.stopPropagation(); // Escape solo cierra el panel, no limpia la selección
      setAbierto(false);
    };
    window.addEventListener('keydown', alTeclear, true);
    return () => window.removeEventListener('keydown', alTeclear, true);
  }, [abierto]);
  const boton = (
    <button type="button" className={styles.hamb} aria-label="Áreas" aria-expanded={abierto} aria-controls="panel-areas" onClick={() => setAbierto((a) => !a)}>
      <svg viewBox="0 0 20 14" width="20" height="14" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true">
        <path d="M1 1h18M1 7h18M1 13h18" />
      </svg>
    </button>
  );
  const velo = abierto && <div className={styles.velo} onClick={cerrar} />;
  /** Elegir (botón que no despliega nada, o que además lleva a otra pantalla) cierra el panel; abrir o recoger un grupo no */
  const alElegir = (e: React.MouseEvent) => {
    const b = (e.target as HTMLElement).closest('button');
    if (b && (!b.hasAttribute('aria-expanded') || b.hasAttribute('data-elige')) && !b.hasAttribute('aria-disabled')) cerrar();
  };
  return { abierto, boton, velo, alElegir };
}

/**
 * Teléfono acostado: pantalla completa para que Chrome esconda sus barras. Se intenta al girar y, si el navegador
 * pide una acción, en el primer toque. Quien sale con «atrás» se queda fuera hasta volver a girar.
 */
function usePantallaCompleta() {
  useEffect(() => {
    const raiz = document.documentElement;
    if (typeof window.matchMedia !== 'function' || !raiz.requestFullscreen) return;
    // abierto desde el icono no hay barras de Chrome que esconder, y así no sale su aviso
    if (window.matchMedia('(display-mode: standalone)').matches) return;
    const acostado = window.matchMedia('(orientation: landscape) and (max-height: 500px) and (pointer: coarse)');
    const vertical = window.matchMedia('(orientation: portrait)');
    let salio = false;
    const entrar = () => {
      if (!acostado.matches || salio || document.fullscreenElement) return;
      raiz.requestFullscreen({ navigationUI: 'show' }).catch(() => undefined);
    };
    const salir = () => {
      if (document.fullscreenElement) document.exitFullscreen().catch(() => undefined);
    };
    const alGirar = () => {
      if (!vertical.matches) return;
      salio = false;
      salir();
    };
    const alCambiar = () => {
      if (!document.fullscreenElement && !vertical.matches) salio = true;
    };
    acostado.addEventListener('change', entrar);
    vertical.addEventListener('change', alGirar);
    document.addEventListener('fullscreenchange', alCambiar);
    window.addEventListener('click', entrar);
    window.addEventListener(TOQUE_GAS, entrar);
    return () => {
      acostado.removeEventListener('change', entrar);
      vertical.removeEventListener('change', alGirar);
      document.removeEventListener('fullscreenchange', alCambiar);
      window.removeEventListener('click', entrar);
      window.removeEventListener(TOQUE_GAS, entrar);
      salir();
    };
  }, []);
}

/** En gas el 3D se queda con los gestos: una página ampliada no se podría reducir y la barra se pierde */
function useSinAmpliar(activo: boolean) {
  useEffect(() => {
    const meta = activo ? document.querySelector('meta[name="viewport"]') : null;
    if (!meta) return;
    const antes = meta.getAttribute('content') ?? '';
    meta.setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=1.0');
    return () => meta.setAttribute('content', antes);
  }, [activo]);
}

/** La pestaña activa se lleva a la vista cuando la fila se desliza */
function useActivaALaVista(clave: string) {
  const barra = useRef<HTMLElement>(null);
  useEffect(() => {
    barra.current?.querySelector('[aria-current="page"]')?.scrollIntoView?.({ block: 'nearest', inline: 'center' });
    document.documentElement.scrollTop = 0; // acostado se desplaza la página entera
  }, [clave]);
  return barra;
}

/** Usuario que solo puede ver la estación de GLP: el mismo marco de gas, abierto al entrar y sin salida */
function PantallaSoloGas({ onLogout, soloMirar }: { onLogout: () => void; soloMirar: boolean }) {
  const gas = useGas(true, soloMirar);
  useSinAmpliar(true);
  const sesion = leerSesion();
  const claro = useTema() === 'claro';
  const cajon = useCajon();
  return (
    <div className={`${styles.root} ${claro ? `${styles.claro} temaClaro` : ''} ${styles.gas}`} data-tema={claro ? 'claro' : 'oscuro'} data-panel={cajon.abierto || undefined}>
      <Logo />
      {cajon.boton}
      {cajon.velo}
      <header className={styles.top}>
        <BarraGas gas={gas} soloMirar={soloMirar} />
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
      <aside id="panel-areas" className={styles.col} aria-label="Árbol de la planta" onClick={cajon.alElegir}>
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
function PantallasInterior({ onLogout, sinFecha }: PantallasProps & { sinFecha: boolean }) {
  // Entrada siempre en Dashboard; nada se recuerda entre sesiones. Solo la recarga por versión nueva vuelve a donde estaba
  const [pestanaE, setPestanaE] = useState<ClavePestana>(() => PESTANAS.find((p) => p.clave === sitioPrevio()?.pestana)?.clave ?? 'dash');
  // La barra muestra todas (las que no tiene, en gris); Administración, solo al administrador. Si la actual no se puede abrir, va la primera permitida
  const perm = usePermisos();
  const esAdmin = perm.esAdmin;
  const enBarra = useMemo(() => PESTANAS.filter((p) => p.clave !== 'admin' || esAdmin), [esAdmin]);
  const visibles = useMemo(() => enBarra.filter((p) => p.clave === 'admin' || perm.ver(CODIGO_PESTANA[p.clave])), [enBarra, perm]);
  const conLineas = perm.area('LINEAS') !== 'NO';
  const nivelGas = perm.area('INSUMOS_GAS');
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
  const [gasPrevio] = useState(() => nivelGas !== 'NO' && !!sitioPrevio()?.gas);
  const gas = useGas(gasPrevio, nivelGas !== 'EDITAR');
  // Le quitaron el área con la estación abierta: vuelve a su pestaña
  const { abierto: gasAbierto, salir: salirGas } = gas;
  useEffect(() => {
    if (gasAbierto && nivelGas === 'NO') salirGas();
  }, [gasAbierto, nivelGas, salirGas]);
  useEffect(() => olvidarSitio(), []);
  useEffect(() => {
    anotarSitio({ pestana, gas: gasAbierto });
    return () => anotarSitio(null);
  }, [pestana, gasAbierto]);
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
      if (!conLineas) {
        const b = arbolDatos.fuera.find((x) => x.ceros.length) ?? arbolDatos.fuera[0];
        if (b) irA({ banco: b.clave });
        return;
      }
      const l = arbolDatos.lineas.find((x) => !x.apagada && x.ceros.length) ?? arbolDatos.lineas.find((x) => x.ceros.length) ?? arbolDatos.lineas[0];
      if (l) irA({ linea: l.numero });
    } else if (seleccion.linea && !seleccion.cero && !seleccion.tramo) {
      const c = [...(arbolDatos.lineas.find((x) => x.numero === seleccion.linea)?.ceros ?? [])].sort((a, b) => (a.caja_codigo ?? '~').localeCompare(b.caja_codigo ?? '~') || a.codigo.localeCompare(b.codigo))[0];
      if (c) elegirCero(c.codigo);
    }
  }, [periodoLargo, arbolDatos, conLineas, seleccion.linea, seleccion.banco, seleccion.cero, seleccion.tramo, irA, elegirCero]);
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
        const p = enBarra[Number(e.key) - 1]; // el número es el lugar en la barra; setPestana no abre las grises
        if (p && p.clave !== 'admin') setPestana(p.clave);
      }
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [limpiar, enBarra, setPestana, gas.abierto]);

  const enAdmin = pestana === 'admin' && esAdmin;
  const enGraf = pestana === 'graf';
  const cajon = useCajon();
  const barra = useActivaALaVista(gas.abierto ? 'gas' : pestana);
  useSinAmpliar(gas.abierto);
  const { sub: subAdmin, abrir: abrirAdmin } = useAdmin();
  useEffect(() => {
    if (enAdmin) abrirAdmin();
  }, [enAdmin, abrirAdmin]);
  // Los botones de salto a una pestaña prohibida se ocultan por CSS (claro.css, [data-sin])
  const sinAcceso = PESTANAS.filter((p) => !visibles.some((v) => v.clave === p.clave)).map((p) => p.clave).join(' ') || undefined;
  const actual = PESTANAS.find((p) => p.clave === pestana)!;
  const texto = textoSeleccion(seleccion);

  let contenido: React.ReactNode;
  if (gas.abierto) {
    contenido = <PantallaGas gas={gas} />;
  } else if (enAdmin) {
    contenido = <PantallaAdmin onLogout={onLogout} />;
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
    <div className={`${styles.root} ${claro ? `${styles.claro} temaClaro` : ''} ${quieto ? styles.quieto : ''} ${gas.abierto ? styles.gas : ''}`} data-sin={sinAcceso} data-tema={claro ? 'claro' : 'oscuro'} data-pestana={pestana} data-movimiento={quieto ? 'quieto' : 'activo'} data-panel={cajon.abierto || undefined}>
      <Logo />
      {cajon.boton}
      {cajon.velo}
      <header ref={barra} className={styles.top}>
        {gas.abierto ? <BarraGas gas={gas} pestana={actual.texto} soloMirar={nivelGas !== 'EDITAR'} /> : (
        <nav className={styles.tabs} aria-label="Pestañas" style={{ gridTemplateColumns: `repeat(${enBarra.length}, minmax(0, 1fr))` }}>
          {enBarra.map((p) => {
            // Sin permiso va con aria-disabled y no con disabled: así recibe el foco y muestra el motivo
            const sin = !visibles.includes(p);
            return (
              <button
                key={p.clave}
                type="button"
                className={`${styles.tab} ${pestana === p.clave ? styles.tabOn : ''} ${sin ? styles.sinPer : ''}`}
                aria-current={pestana === p.clave ? 'page' : undefined}
                aria-disabled={sin || undefined}
                disabled={!sin && bloqueada(p.clave)}
                title={sin ? SIN_PERMISO : bloqueada(p.clave) ? 'Solo con periodos de hasta 62 días' : undefined}
                onClick={() => setPestana(p.clave)}
              >
                {p.texto}
              </button>
            );
          })}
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
        <aside id="panel-areas" className={styles.col} aria-label="Administración" onClick={cajon.alElegir}>
          <ArbolAdmin />
        </aside>
      ) : enGraf ? (
        <aside id="panel-areas" className={styles.col} aria-label="Variables de las gráficas">
          <div className={styles.colsc}><GraficasCol /></div>
        </aside>
      ) : (
        <aside id="panel-areas" className={styles.col} aria-label="Árbol de la planta" onClick={cajon.alElegir}>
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
