import { useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';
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
import { extraEquipo, textoFechas, lugaresDe } from './equipos/datosEquipos';
import { fetchFicha } from './equipos/ficha.service';
import { crearEquipos } from './equipos/equiposSvg';
import type { EstadoEq } from './equipos/equiposSvg';
import { useMotores } from './motores';
import type { PeriodoCero } from '../../contracts/periodoCero';
import { fetchPeriodoCero } from './momento.service';
import { NOMBRE_BANCO, useSeleccion } from './seleccion';
import type { RangoDias } from './seleccion';
import { EnFranja } from './franja';
import { CajaEquipo } from './CajaEquipo';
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
  /** Línea y tramo elegidos (la selección global) */
  linea?: number | null;
  tramo?: number | null;
  /** Aviso en lugar de la ficha (CERO sin caja que no trabajó en el período); 'cargando' mientras se averigua */
  aviso?: Aviso | null;
  /** Contenedor de fechas › línea › equipo de la franja (CajaEquipo); sin él (pruebas) no se dibuja */
  caja?: ReactNode;
  /** Días elegidos (AAAA-MM-DD): se muestran en «Rol» */
  rango?: RangoDias | null;
}

/** Aviso de un CERO que no trabajó en el período: la frase y dónde está. `conexion`: su caja según el historial (el árbol oculta las cajas de una línea apagada);
 * null = sin caja; undefined = no se pudo saber */
export function avisoSinCaja(cero: string, rango: RangoDias, enPeriodo: PeriodoCero['enPeriodo'], conexion?: { caja: string; apagada: boolean } | null): { titulo: string; lugar: string } {
  const quien = `El CERO ${Number(cero.replace(/\D/g, ''))}`;
  const titulo = `${quien} ${conexion === null ? 'no tiene caja asignada' : 'no trabajó'} ${textoFechas(rango)}.`;
  if (conexion) {
    const n = /^L(\d+)-/i.exec(conexion.caja)?.[1];
    return { titulo, lugar: `Está conectado en la caja ${conexion.caja}${n ? (conexion.apagada ? `, pero la línea ${Number(n)} estaba apagada` : `, de la línea ${Number(n)}`) : ''}.` };
  }
  const banco = enPeriodo?.banco ?? null;
  let lugar = 'No hay una ubicación registrada en esas fechas.';
  if (enPeriodo?.lugarLinea != null) lugar = `Está ubicado en la línea ${enPeriodo.lugarLinea}${conexion === null ? ', sin conectar' : ''}.`;
  else if (banco === 'BANCO_1' || banco === 'BANCO_2') lugar = `Está en el ${NOMBRE_BANCO[banco]}, en mantenimiento.`;
  else if (banco === 'DISPONIBLES') lugar = `Está en ${NOMBRE_BANCO[banco]}, fuera de línea.`;
  return { titulo, lugar };
}

/** ¿El CERO no tiene caja en el árbol? (sin caja_codigo o fuera de las líneas) */
function sinCajaEnArbol(arbol: ArbolData, cero: string): boolean {
  for (const l of arbol.lineas) {
    const c = l.ceros.find((x) => x.codigo === cero);
    if (c) return !c.caja_codigo;
  }
  return arbol.fuera.some((f) => f.ceros.some((x) => x.codigo === cero));
}

type Aviso = { titulo: string; lugar: string | null } | 'cargando';

const CLAVES = '[data-pz],[data-pzcerrar],[data-eqsub],[data-elegir]';

/**
 * Equipos: reproducción fiel de la pestaña del boceto C3 («02 · Equipos»): imagen interactiva del CERO elegido
 * (piezas clicables → ficha de la pieza) y subpestañas Resumen / Componentes / Motores y sondas / Baliza, rol y lugar.
 */
export function EquiposVista({ arbol, cero, planta = null, equipos = null, momento = null, ficha = null, linea = null, tramo = null, aviso = null, caja = null, rango = null }: Props) {
  useMotores(); // «1M» / «2M»: vuelve a dibujar al llegar el dato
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

  if (aviso) cero = null;
  const datos = useMemo(() => construirDatos(arbol, planta, equipos, momento ? { [momento.linea.codigo ? Number(momento.linea.codigo.replace(/\D/g, '')) : 0]: momento } : null), [arbol, planta, equipos, momento]);
  const estado: EstadoEq = { eq: cero && datos.CEROS[cero] ? cero : null, sub, pieza };
  const E = useMemo(() => crearEquipos(datos, estado, extraEquipo(estado.eq, momento, ficha, rango)), [datos, cero, sub, pieza, momento, ficha, rango]); // eslint-disable-line react-hooks/exhaustive-deps
  const fit = !!estado.eq && (!!pieza || sub !== 'resumen');
  const encabezado = E.encabezado();
  const html = tramo != null && !estado.eq
    ? `<div class="marco eqvacio"><p class="nota" style="margin:0">No hay ficha para tramos: esta pestaña solo muestra la ficha de un CERO. Tramo ${tramo}${linea ? ` de la línea ${linea}` : ''}.</p></div>`
    : E.vistaEquipos();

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
    if (d.elegir) return franja.current?.querySelector<HTMLElement>('[data-abrir]')?.click(); // abre el selector de arriba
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
          {caja && <div className="eqCaja">{caja}</div>}
          <div className="eqSubsHost" dangerouslySetInnerHTML={{ __html: encabezado }} />
        </div>
      </EnFranja>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      {aviso ? (
        <div className="marco eqvacio">
          {aviso === 'cargando' ? (
            <p className="eqaviso">Cargando…</p>
          ) : (
            <>
              <p className="eqaviso">{aviso.titulo}</p>
              {aviso.lugar && <p className="eqaviso lugar">{aviso.lugar}</p>}
              <button type="button" className="eqselecciona" data-elegir="1">Selecciona un equipo</button>
            </>
          )}
        </div>
      ) : (
        <div dangerouslySetInnerHTML={{ __html: html }} />
      )}
    </div>
  );
}

export function EquiposC3({ arbol }: { arbol: ArbolData }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, momento, periodo, rango, ceroFijado } = useSeleccion();
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const eq = useBackend('equipos-c3', (s) => fetchEquipos(s));
  const cz = seleccion.cero;
  const ficha = useBackend(cz ? `ficha|${cz}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchFicha(cz!, periodo, s));
  // Sin caja y sin trabajo en el período: aviso en vez de ficha (se pregunta solo cuando hace falta)
  const revisar = !!cz && sinCajaEnArbol(arbol, cz) && (ceroFijado === cz || seleccion.linea != null);
  const lugar = useBackend(revisar ? `aviso|${cz}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}` : null, (s) => fetchPeriodoCero(cz!, periodo, s));
  let aviso: Aviso | null = null;
  if (revisar) {
    if (lugar.status === 'error') aviso = { titulo: `No se pudo consultar dónde estuvo el CERO ${Number(cz!.replace(/\D/g, ''))} ${textoFechas(rango)}.`, lugar: null };
    else if (lugar.status !== 'data') aviso = 'cargando';
    else if (lugar.data?.enPeriodo?.linea == null) {
      if (ficha.status === 'data') {
        const v = lugaresDe(ficha.data, periodo?.hasta ?? new Date().toISOString()).vigente;
        const n = v?.tipo === 'caja' ? Number(/^L(\d+)-/i.exec(v.nombre)?.[1]) : null;
        aviso = avisoSinCaja(cz!, rango, lugar.data?.enPeriodo ?? null, v?.tipo === 'caja' ? { caja: v.nombre, apagada: arbol.lineas.find((l) => l.numero === n)?.apagada === true } : null);
      } else aviso = ficha.status === 'error' ? avisoSinCaja(cz!, rango, lugar.data?.enPeriodo ?? null) : 'cargando';
    }
  }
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
        aviso={aviso}
        rango={rango}
        caja={<CajaEquipo arbol={arbol} />}
      />
      {ficha.status === 'error' && !aviso && <p className="nota" role="status" style={{ margin: '4px 12px' }}>Ficha del equipo no disponible: se muestra «—».</p>}
      {eq.status === 'error' && eq.reintentar && <BotonReintentar onClick={eq.reintentar} />}
    </>
  );
}
