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
import { EnFranja } from './franja';
import { RecorridoC3, mesDeTab } from './recorrido';
import type { GrupoRec } from './recorrido';
import type { PeriodoUtc } from '../../contracts/momento';
import { fetchProduccionC3 } from './produccion/prod.service';
import { diaCol, nombreYm, rangoMes } from './energia/datosEnergia';
import type { ClaveBanco } from '../../contracts/arbol';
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
  /** Recorrido (mes, línea, equipo): la selección global y el mes de la pestaña */
  linea?: number | null;
  tramo?: number | null;
  periodo?: PeriodoUtc | null;
  /** Líneas activas en el mes (null: aún no se sabe, se ofrecen todas) */
  lineasActivas?: Set<number> | null;
  onMes?: (ym: string) => void;
  onLinea?: (n: number | null) => void;
  onCero?: (codigo: string, ubicacion: { linea?: number | null; banco?: ClaveBanco | null }) => void;
  onTramo?: (n: number) => void;
}

const CLAVES = '[data-pz],[data-pzcerrar],[data-eqsub]';

/**
 * Equipos: reproducción fiel de la pestaña del boceto C3 («02 · Equipos»): imagen interactiva del CERO elegido
 * (piezas clicables → ficha de la pieza) y subpestañas Resumen / Componentes / Motores y sondas / Toma, rol y lugar.
 */
export function EquiposVista({ arbol, cero, planta = null, equipos = null, momento = null, ficha = null, linea = null, tramo = null, periodo = null, lineasActivas = null, onMes, onLinea, onCero, onTramo }: Props) {
  const [sub, setSub] = useState('resumen');
  const [pieza, setPieza] = useState<string | null>(null);
  const raiz = useRef<HTMLDivElement>(null);
  const franja = useRef<HTMLDivElement | null>(null);
  const [franjaLista, setFranjaLista] = useState<HTMLDivElement | null>(null);
  const refFranja = (el: HTMLDivElement | null) => {
    franja.current = el;
    setFranjaLista((a) => (a === el ? a : el));
  };

  useEffect(() => {
    setSub('resumen');
    setPieza(null);
  }, [cero]);

  const datos = useMemo(() => construirDatos(arbol, planta, equipos, momento ? { [momento.linea.codigo ? Number(momento.linea.codigo.replace(/\D/g, '')) : 0]: momento } : null), [arbol, planta, equipos, momento]);
  const estado: EstadoEq = { eq: cero && datos.CEROS[cero] ? cero : null, sub, pieza };
  const E = useMemo(() => crearEquipos(datos, estado, extraEquipo(estado.eq, momento, ficha)), [datos, cero, sub, pieza, momento, ficha]); // eslint-disable-line react-hooks/exhaustive-deps
  const fit = !!estado.eq && (!!pieza || sub !== 'resumen');
  const encabezado = E.encabezado();
  const html = tramo != null && !estado.eq
    ? `<div class="marco eqvacio"><p class="nota" style="margin:0">No hay ficha para tramos: esta pestaña solo muestra la ficha de un CERO. Tramo ${tramo}${linea ? ` de la línea ${linea}` : ''}.</p></div>`
    : E.vistaEquipos();
  // Recorrido: Mes → Línea → Equipo (CEROS o Tramos)
  const mes = mesDeTab(periodo);
  const lineasOfrecidas = arbol.lineas.map((l) => l.numero).filter((n) => !lineasActivas || lineasActivas.has(n));
  const lineaArbol = linea != null ? arbol.lineas.find((l) => l.numero === linea) ?? null : null;
  const delMes = momento?.linea.codigo ? new Map(momento.ceros.map((c) => [c.codigo, c.activoEnPeriodo])) : null;
  const inactivo = (codigo: string) => !!delMes && delMes.get(codigo) !== true;
  const ceroOp = (codigo: string, ub: { linea?: number | null; banco?: ClaveBanco | null }, gris: boolean, nota?: string) => ({
    clave: codigo, texto: codigo.replace('-', ' '), gris, nota, marcada: codigo === cero, onElegir: () => onCero?.(codigo, ub),
  });
  const opCeros = lineaArbol
    ? lineaArbol.ceros.map((c) => ceroOp(c.codigo, { linea: lineaArbol.numero }, inactivo(c.codigo), delMes ? (inactivo(c.codigo) ? 'inactivo' : 'activo') : undefined))
    : [
      ...arbol.lineas.flatMap((l) => l.ceros.map((c) => ceroOp(c.codigo, { linea: l.numero }, !!lineasActivas && !lineasActivas.has(l.numero)))),
      ...arbol.fuera.flatMap((f) => f.ceros.map((c) => ceroOp(c.codigo, { banco: f.clave }, false))),
    ];
  const grupos: GrupoRec[] = [
    { clave: 'ceros', etiqueta: 'CEROS', opciones: opCeros },
    { clave: 'tramos', etiqueta: 'Tramos', bloqueada: !lineaArbol, opciones: (lineaArbol?.tramos ?? []).map((t) => ({ clave: String(t.numero), texto: `Tramo ${t.numero}`, marcada: t.numero === tramo && !cero, onElegir: () => onTramo?.(t.numero) })) },
  ];
  const valorEq = cero ? cero.replace('-', ' ') : tramo != null ? `Tramo ${tramo}` : null;
  const resumen = `${linea ? `Línea ${linea}` : 'Selecciona'} → ${valorEq ?? 'Selecciona'} → ${mes.ym ? nombreYm(mes.ym).toLowerCase() : mes.texto || '—'}`;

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

  /* ajustarEqHd del boceto (B:3232-3245): franja de piezas hasta el borde del dibujo, subpestañas sobre la columna derecha,
     letra de la tarjeta (zoom 1 → 0,62) hasta que quepa sin desplazamiento y letrero «Clic en una pieza» a la altura del motor */
  useEffect(() => {
    const ajustar = () => {
      const r = raiz.current;
      if (!r) return;
      const q = (sel: string) => r.querySelector(sel) as HTMLElement | null;
      const f = franja.current;
      const sb = f && (f.querySelector('.subs') as HTMLElement | null), iz = q('.eqizq'), de = q('.eqder');
      if (!sb || !iz || !de) return;
      sb.style.marginLeft = '0';
      const rd = de.getBoundingClientRect();
      sb.style.marginLeft = Math.max(0, rd.left - sb.getBoundingClientRect().left) + 'px';
      sb.style.width = rd.width + 'px';
      const cd = q('.eqgrid.fit #eqcard');
      if (cd) {
        cd.style.setProperty('zoom', '1');
        for (let z = 1; z > 0.62 && cd.scrollHeight > cd.clientHeight + 1; z -= 0.03) cd.style.setProperty('zoom', z.toFixed(2));
      }
    };
    ajustar();
    window.addEventListener('resize', ajustar);
    return () => window.removeEventListener('resize', ajustar);
  }, [E, html, pieza, franjaLista]);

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
    <div ref={raiz} className={'vxEquipos' + (fit ? ' fit' : '')} data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclear} role="presentation">
      <EnFranja>
        <div ref={refFranja} className="vxEquipos eqFranja">
          <RecorridoC3 resumen={resumen} ym={mes.ym} onMes={onMes} linea={linea} lineas={lineasOfrecidas} onLinea={onLinea} tercero={{ titulo: 'Equipo', valor: valorEq, grupos }} />
          <div className="eqSubsHost" dangerouslySetInnerHTML={{ __html: encabezado }} />
        </div>
      </EnFranja>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
    </div>
  );
}

export function EquiposC3({ arbol, onRango }: { arbol: ArbolData; onRango?: (desde: string, hasta: string) => void }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, momento, periodo, elegirCero, elegirTramo, irA } = useSeleccion();
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const eq = useBackend('equipos-c3', (s) => fetchEquipos(s));
  const cz = seleccion.cero;
  const ficha = useBackend(cz ? `ficha|${cz}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchFicha(cz!, periodo, s));
  // Líneas activas del mes de la pestaña (calendario de Producción)
  const prod = useBackend(periodo ? `eq-act|${periodo.desde}|${periodo.hasta}` : null, (s) => fetchProduccionC3(periodo, null, s));
  const activas = prod.status === 'data' ? new Set(prod.data.flujo.filas.filter((f) => f.activa).map((f) => f.linea)) : null;
  return (
    <>
      <EquiposVista
        arbol={arbol}
        cero={seleccion.cero}
        planta={planta.status === 'data' ? planta.data : null}
        equipos={eq.status === 'data' ? eq.data : null}
        momento={momento}
        ficha={ficha.status === 'data' ? ficha.data : null}
        linea={seleccion.linea}
        tramo={seleccion.tramo}
        periodo={periodo}
        lineasActivas={activas}
        onMes={(ym) => { const g = rangoMes(ym, diaCol(Date.now())); onRango?.(g.desde, g.hasta); }}
        onLinea={(n) => irA({ linea: n })}
        onCero={(codigo, ub) => { elegirCero(codigo, ub); elegirTramo(null); }}
        onTramo={(n) => { elegirCero(null); elegirTramo(n); }}
      />
      {ficha.status === 'error' && <p className="nota" role="status" style={{ margin: '4px 12px' }}>Ficha del equipo no disponible: se muestra «—».</p>}
      {eq.status === 'error' && eq.reintentar && <BotonReintentar onClick={eq.reintentar} />}
    </>
  );
}
