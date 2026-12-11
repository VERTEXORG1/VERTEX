import { useCierraAfuera } from './useCierraAfuera';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento } from '../../contracts/momento';
import { DEMO_MODE } from '../../shared/api';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { fetchEquipos } from '../dashboard/equipos.service';
import type { EquipoArbol } from '../dashboard/equipos.service';
import { useBackend } from '../dashboard/useBackend';
import { leerPlanta } from '../consola/planta.service';
import type { LineaPlanta } from '../consola/planta.types';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { BANCO_DE, construirDatos } from './planta/datosPlanta';
import { DEFS_PLANTA, crearPlanta } from './planta/plantaSvg';
import type { EstadoPlanta } from './planta/plantaSvg';
import { fetchMomentos } from './momento.service';
import { useSeleccion } from './seleccion';
import { EnFranja } from './franja';
import './planta/planta.css';
import styles from './pestanas.module.css';

interface Props {
  arbol: ArbolData;
  /** Planta completa (solo la lee el administrador); null: se arma con lo que trae el árbol */
  planta: LineaPlanta[] | null;
  /** Toma de cada CERO (GET /api/equipos); null si no llegó */
  equipos?: EquipoArbol[] | null;
  /** GET /api/periodo/momento de cada línea (calendario, CEROS y cajas activos en el período); null: sin dato */
  momentos?: Record<number, Momento> | null;
  /** «Ficha completa y vida →» y «Resolver en la Bandeja →» cambian de pestaña */
  onIrPestana?: (pestana: 'equipos' | 'bandeja') => void;
}

const CLAVES = '[data-toast],[data-cerrar],[data-pz],[data-ficha],[data-tab],[data-eq],[data-guia],[data-caja],[data-linea],[data-go]';

/**
 * Planta: reproducción fiel de la pestaña del boceto C3 (strip, vista general con líneas y bancos, vista de línea,
 * vista de banco y vista de caja con el dibujo oficial), alimentada con datos reales (datosPlanta.ts).
 */
export function PlantaVista({ arbol, planta, equipos = null, momentos = null, onIrPestana }: Props) {
  const { seleccion, irA, elegirCero } = useSeleccion();
  const datos = useMemo(() => construirDatos(arbol, planta, equipos, momentos), [arbol, planta, equipos, momentos]);

  const [caja, setCaja] = useState<string | null>(null);
  const [guia, setGuia] = useState(-1);
  const [ficha, setFicha] = useState<string | null>(null);
  const [aviso, setAviso] = useState<string | null>(null);
  // La caja o el CERO elegido parpadea 3 s (también al entrar a Planta desde otra pestaña) y queda resaltado
  const [flash, setFlash] = useState(() => !!seleccion.cero);
  const raiz = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setCaja(null);
    setGuia(-1);
    setFicha(null);
    if (!seleccion.cero) return;
    setFlash(true);
    const t = setTimeout(() => setFlash(false), 3000);
    return () => clearTimeout(t);
  }, [seleccion.linea, seleccion.banco, seleccion.cero]);
  useEffect(() => {
    if (!flash) return;
    const t = setTimeout(() => setFlash(false), 3000);
    return () => clearTimeout(t);
  }, [flash]);

  // Qué se muestra: caja abierta, línea (del CERO o elegida), banco (del CERO o elegido) o la planta completa
  const cz = seleccion.cero ? datos.CEROS[seleccion.cero] : null;
  const estado: EstadoPlanta = {
    caja: caja && datos.CAJA[caja] ? caja : null,
    linea: cz ? cz.linea : seleccion.linea,
    fuera: cz ? (cz.linea ? null : cz.banco ? BANCO_DE[cz.banco] : null) : seleccion.banco ? BANCO_DE[seleccion.banco] : null,
    guia, ficha, sel: { cero: seleccion.cero }, flash,
  };
  if (estado.linea && !datos.LINEAS.some((l) => l.n === estado.linea)) estado.linea = null;
  // El dibujo lee el estado de un objeto único que se actualiza antes de dibujar (como el objeto S del boceto)
  const estadoRef = useRef<EstadoPlanta>(estado);
  Object.assign(estadoRef.current, estado);
  const P = useMemo(() => crearPlanta(datos, estadoRef.current), [datos]);
  const html = P.encabezado() + `<div class="plVista">${P.vistaPlanta()}</div>`;
  const fichaHtml = P.fichaHtml();
  const infoFranja = P.infoFranja();

  // Escenas animadas del dibujo oficial: se montan cuando cambia el dibujo; un solo bucle de animación
  useEffect(() => {
    P.iniciarAnim();
    return () => P.detenerAnim();
  }, [P]);
  useEffect(() => {
    if (!raiz.current) return;
    try {
      P.montarEscenas(raiz.current);
    } catch {
      /* sin SVG animable (p. ej. pruebas): el dibujo queda fijo */
    }
    if (guia >= 0) {
      const g = P.GUIA[guia][0];
      raiz.current.querySelectorAll('.esc .pz').forEach((p) => p.classList.toggle('foco', (p as HTMLElement).dataset.k === g));
    }
  }, [P, html, guia]);

  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);

  // Ficha lateral: clic en cualquier parte fuera de ella y de su disparador (data-pz / data-ficha) o Esc la cierra (B:3284)
  useCierraAfuera(!!ficha, () => setFicha(null), '.plDrawer,[data-ficha],[data-pz]');

  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const t = ev.target as HTMLElement;
    if (t.closest('[data-nada]')) return; // toma sin CERO: el clic no lleva a ningún lado
    const g = t.closest(CLAVES) as HTMLElement | null;
    if (!g) return;
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.cerrar) return setFicha(null);
    if (d.pz != null) {
      const clave = 'pz:' + d.pz + ':' + (d.c || '');
      return setFicha((f) => (f === clave ? null : clave));
    }
    if (d.ficha) return setFicha((f) => (f === d.ficha ? null : d.ficha!));
    if (d.tab) return onIrPestana?.(d.tab as 'bandeja');
    if (d.eq) {
      const c = datos.CEROS[d.eq];
      elegirCero(d.eq, { linea: c?.linea ?? null, banco: c?.banco ?? null });
      return onIrPestana?.('equipos');
    }
    if (d.guia != null) return setGuia(d.guia === 'fin' ? -1 : Number(d.guia));
    if (d.caja) {
      const cj = datos.CAJA[d.caja];
      if (!cj || !cj.tomas.some((t) => t.cero && datos.CEROS[t.cero])) return;
      setCaja(d.caja);
      setGuia(-1);
      return setFicha(null);
    }
    if (d.linea) {
      setCaja(null);
      setFicha(null);
      return irA({ linea: Number(d.linea) });
    }
    if (d.go) {
      setCaja(null);
      setFicha(null);
      return irA({});
    }
  };
  const alTeclear = (ev: React.KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = (ev.target as HTMLElement).closest('[role=button]') as HTMLElement | null;
    if (el && el !== ev.target) return;
    if (el) {
      ev.preventDefault();
      el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  };

  return (
    <div ref={raiz} className={'vxPlanta' + (fichaHtml ? ' conFicha' : '')} data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclear} role="presentation">
      {infoFranja && (
        <EnFranja>
          <span className="plFranja" dangerouslySetInnerHTML={{ __html: infoFranja }} />
        </EnFranja>
      )}
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
      <aside className="plDrawer" aria-label="Ficha" dangerouslySetInnerHTML={{ __html: fichaHtml }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

export function PlantaC3({ arbol, onIrPestana }: { arbol: ArbolData; onIrPestana?: Props['onIrPestana'] }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const equipos = useBackend('equipos-c3', (s) => fetchEquipos(s));
  // Planta dibuja las seis líneas: el momento de cada una en el período global (sin período: «ahora»)
  const { periodo } = useSeleccion();
  const momentos = useBackend(`mom-planta|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchMomentos(arbol.lineas.map((l) => l.numero), periodo, s));
  if (momentos.status === 'loading') return <p className={styles.nota}>Cargando…</p>;
  if (momentos.status === 'error')
    return (
      <div role="alert" className={styles.wrap}>
        <p>{momentos.message}</p>
        {momentos.reintentar && <BotonReintentar onClick={momentos.reintentar} />}
      </div>
    );
  if (admin && planta.status === 'loading') return <p className={styles.nota}>Cargando…</p>;
  if (planta.status === 'error')
    return (
      <div role="alert" className={styles.wrap}>
        <p>{planta.message}</p>
        {planta.reintentar && <BotonReintentar onClick={planta.reintentar} />}
      </div>
    );
  return <PlantaVista arbol={arbol} planta={planta.status === 'data' ? planta.data : null} equipos={equipos.status === 'data' ? equipos.data : null} momentos={momentos.status === 'data' ? momentos.data : null} onIrPestana={onIrPestana} />;
}
