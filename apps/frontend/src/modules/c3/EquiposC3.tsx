import { useEffect, useMemo, useRef, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento } from '../../contracts/momento';
import type { FichaEquipo } from '../../contracts/fichaEquipo';
import { DEMO_MODE } from '../../shared/api';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { fetchEquipos } from '../dashboard/equipos.service';
import type { EquipoArbol } from '../dashboard/equipos.service';
import { useBackend } from '../dashboard/useBackend';
import { leerPlanta } from '../consola/planta.service';
import type { LineaPlanta } from '../consola/planta.types';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { construirDatos } from './planta/datosPlanta';
import { DEFS_PLANTA } from './planta/plantaSvg';
import { extraEquipo } from './equipos/datosEquipos';
import { fetchFicha } from './equipos/ficha.service';
import { crearEquipos } from './equipos/equiposSvg';
import type { EstadoEq } from './equipos/equiposSvg';
import { useSeleccion } from './seleccion';
import './equipos/equipos.css';

interface Props {
  arbol: ArbolData;
  /** CERO elegido en el árbol (solo los activos son seleccionables); null: aviso «Elige un CERO en el árbol» */
  cero: string | null;
  /** Planta completa (solo la lee el administrador); null: se arma con lo que trae el árbol */
  planta?: LineaPlanta[] | null;
  /** Toma de cada CERO (GET /api/equipos); null si no llegó */
  equipos?: EquipoArbol[] | null;
  /** GET /api/periodo/momento de la línea del CERO: horas en marcha y lote en el período */
  momento?: Momento | null;
  /** GET /api/equipos/:cero/ficha del CERO elegido; null: todo «—» */
  ficha?: FichaEquipo | null;
}

const CLAVES = '[data-pz],[data-pzcerrar],[data-eqsub]';

/**
 * Equipos: reproducción fiel de la pestaña del boceto C3 («02 · Equipos»): imagen interactiva del CERO elegido
 * (piezas clicables → ficha de la pieza) y subpestañas Resumen / Componentes / Motores y sondas / Toma, rol y lugar.
 */
export function EquiposVista({ arbol, cero, planta = null, equipos = null, momento = null, ficha = null }: Props) {
  const [sub, setSub] = useState('resumen');
  const [pieza, setPieza] = useState<string | null>(null);
  const raiz = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setSub('resumen');
    setPieza(null);
  }, [cero]);

  const datos = useMemo(() => construirDatos(arbol, planta, equipos, momento ? { [momento.linea.codigo ? Number(momento.linea.codigo.replace(/\D/g, '')) : 0]: momento } : null), [arbol, planta, equipos, momento]);
  const estado: EstadoEq = { eq: cero && datos.CEROS[cero] ? cero : null, sub, pieza };
  const E = useMemo(() => crearEquipos(datos, estado, extraEquipo(estado.eq, momento, ficha)), [datos, cero, sub, pieza, momento, ficha]); // eslint-disable-line react-hooks/exhaustive-deps
  const html = E.encabezado() + E.vistaEquipos();

  useEffect(() => {
    E.iniciarAnim();
    return () => E.detenerAnim();
  }, [E]);
  useEffect(() => {
    if (!raiz.current) return;
    try {
      E.montarEscenas(raiz.current);
    } catch {
      /* sin SVG animable (p. ej. pruebas): el dibujo queda fijo */
    }
    raiz.current.querySelectorAll('.esc .pz').forEach((p) => p.classList.toggle('sel', !!pieza && (p as HTMLElement).dataset.pz === pieza));
  }, [E, html, pieza]);

  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as HTMLElement).closest(CLAVES) as HTMLElement | null;
    if (!g) return;
    const d = g.dataset;
    if (d.pzcerrar) return setPieza(null);
    if (d.eqsub) {
      setPieza(null);
      return setSub(d.eqsub);
    }
    if (d.pz != null) return setPieza(d.pz);
  };
  const alTeclear = (ev: React.KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = (ev.target as HTMLElement).closest('[role=button]') as HTMLElement | null;
    if (el && el === ev.target) {
      ev.preventDefault();
      el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  };

  return (
    <div ref={raiz} className="vxEquipos" data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclear} role="presentation">
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
    </div>
  );
}

export function EquiposC3({ arbol }: { arbol: ArbolData }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, momento, periodo } = useSeleccion();
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const eq = useBackend('equipos-c3', (s) => fetchEquipos(s));
  const cz = seleccion.cero;
  const ficha = useBackend(cz ? `ficha|${cz}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchFicha(cz!, periodo, s));
  return (
    <>
      <EquiposVista
        arbol={arbol}
        cero={seleccion.cero}
        planta={planta.status === 'data' ? planta.data : null}
        equipos={eq.status === 'data' ? eq.data : null}
        momento={momento}
        ficha={ficha.status === 'data' ? ficha.data : null}
      />
      {ficha.status === 'error' && <p className="nota" role="status" style={{ margin: '4px 12px' }}>Ficha del equipo no disponible: se muestra «—».</p>}
      {eq.status === 'error' && eq.reintentar && <BotonReintentar onClick={eq.reintentar} />}
    </>
  );
}
