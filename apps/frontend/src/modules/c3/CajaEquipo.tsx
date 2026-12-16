import { Fragment, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { KeyboardEvent } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento } from '../../contracts/momento';
import { CalendarioArbol } from './CalendarioArbol';
import { diaColombia } from './dash.service';
import { NOMBRE_EQUIPO, partesRuta, useSeleccion } from './seleccion';
import type { TipoEquipo } from './seleccion';
import { marcaM, useMotores } from './motores';
import { useCierraAfuera } from './useCierraAfuera';
import styles from './dash.module.css';
import c3 from './c3.module.css';

interface Opcion {
  clave: string;
  /** Caja corta (C01) */
  caja: string;
  texto: string;
  activo: boolean;
  elegir: () => void;
  elegida: boolean;
}

const cajaCorta = (c: string | null | undefined) => (c ? c.split('-').pop()! : '');
/** «CERO-027» → «CERO 027» */
const verCero = (codigo: string) => codigo.replace('-', ' ');
/** ¿El momento es del período que muestra el árbol? (instantes comparados como fecha, no como texto) */
const mismoInstante = (a: string, b: string) => Date.parse(a) === Date.parse(b);

const TIPOS: TipoEquipo[] = ['CEROS', 'TRAMOS'];

/** Contenedor de fechas › línea › equipo (CERO o Tramo, y su número): calendario de varios meses (fechas locales), selección automática del primer CERO que trabajó.
 * Lo usan el Dashboard y Equipos, del mismo tamaño y letra */
export function CajaEquipo({ arbol }: { arbol: ArbolData | null }) {
  const { rango, rangoLocal, setRangoLocal, seleccion, equipo, momento, periodo, elegirCero, elegirTramo, elegirEquipo } = useSeleccion();
  const { linea, banco, cero, tramo } = seleccion;
  useMotores();
  const [abierta, setAbierta] = useState(false);
  const btn = useRef<HTMLButtonElement>(null);
  const lista = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);

  // Momento válido: de la línea elegida y del período que se muestra (no el de otra línea o fecha)
  const lineaArbol = arbol && linea ? arbol.lineas.find((l) => l.numero === linea) ?? null : null;
  const mom: Momento | null = useMemo(() => {
    if (!momento || !linea) return null;
    if (periodo && (!mismoInstante(momento.periodo.desde, periodo.desde) || !mismoInstante(momento.periodo.hasta, periodo.hasta))) return null;
    if (lineaArbol && lineaArbol.ceros.length && momento.ceros.length && !momento.ceros.some((c) => lineaArbol.ceros.some((x) => x.codigo === c.codigo))) return null;
    return momento;
  }, [momento, linea, periodo, lineaArbol]);

  const opciones: Opcion[] = useMemo(() => {
    if (equipo === 'CEROS' && linea) {
      if (mom) {
        const orden = new Map(mom.cajas.map((c) => [c.codigo, c.orden ?? 9999]));
        return [...mom.ceros]
          .sort((a, b) => (orden.get(a.cajaCodigo ?? '') ?? 99999) - (orden.get(b.cajaCodigo ?? '') ?? 99999) || a.codigo.localeCompare(b.codigo))
          .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.cajaCodigo), texto: verCero(c.codigo), activo: c.activoEnPeriodo, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
      }
      // Sin momento todavía: los CEROS del árbol, sin saber cuáles trabajaron (la elección automática espera)
      return [...(lineaArbol?.ceros ?? [])]
        .sort((a, b) => (a.caja_codigo ?? '~').localeCompare(b.caja_codigo ?? '~') || a.codigo.localeCompare(b.codigo))
        .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.caja_codigo), texto: verCero(c.codigo), activo: true, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
    }
    if (equipo === 'CEROS' && banco) {
      const f = arbol?.fuera.find((x) => x.clave === banco);
      return [...(f?.ceros ?? [])]
        .sort((a, b) => a.codigo.localeCompare(b.codigo))
        .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.caja_codigo), texto: verCero(c.codigo), activo: true, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
    }
    if (equipo === 'TRAMOS' && linea) {
      return [...(lineaArbol?.tramos ?? [])]
        .sort((a, b) => a.numero - b.numero)
        .map((t) => ({ clave: `T${t.numero}`, caja: cajaCorta(t.caja_codigo), texto: `Tramo ${t.numero}`, activo: t.activo, elegida: t.numero === tramo, elegir: () => elegirTramo(t.numero) }));
    }
    return [];
  }, [equipo, linea, banco, mom, lineaArbol, arbol, cero, tramo, elegirCero, elegirTramo]);

  // ¿Ya se sabe qué equipos trabajaron? (línea: hace falta el momento; banco y tramos: el árbol basta)
  const listo = equipo === 'CEROS' ? (linea ? !!mom : !!banco && !!arbol) : equipo === 'TRAMOS' ? !!lineaArbol : false;
  const activos = opciones.filter((o) => o.activo);
  const sinActivos = listo && activos.length === 0;

  // Selección automática (en el Dashboard y en Equipos): el primero activo en el orden de cajas
  const primero = activos[0]?.clave ?? null;
  const elegidaActiva = activos.some((o) => o.elegida);
  useEffect(() => {
    if (!listo || elegidaActiva) return;
    // Con fecha local se sigue mirando el mismo CERO, aunque en esas fechas ya no figure en la línea
    if (rangoLocal && equipo === 'CEROS' && cero) return;
    if (equipo === 'CEROS') {
      if (!linea) {
        // Banco: solo si no hay ninguno elegido
        if (!cero && primero) elegirCero(primero);
      } else if (primero) elegirCero(primero);
      else if (cero) elegirCero(null);
    } else if (equipo === 'TRAMOS' && primero) {
      elegirTramo(Number(primero.slice(1)));
    }
  }, [listo, elegidaActiva, primero, equipo, cero, linea, rangoLocal, elegirCero, elegirTramo]);

  const cerrar = () => setAbierta(false);
  useCierraAfuera(abierta, cerrar, '[data-dashlista]');
  useLayoutEffect(() => {
    if (!abierta) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = lista.current?.offsetWidth ?? 258;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 6, maxH: Math.max(120, window.innerHeight - b.bottom - 20) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  useEffect(() => {
    if (!abierta) return;
    const o = lista.current?.querySelector<HTMLElement>('[aria-selected="true"]:not(:disabled)') ?? lista.current?.querySelector<HTMLElement>('[role="option"]:not(:disabled)');
    o?.focus();
  }, [abierta]);

  // Calendario de fechas de esta pestaña (locales y temporales): panel fijo colocado desde el botón; abre en el mes del día inicial
  const [cal, setCal] = useState<{ anio: number; mes: number } | null>(null);
  const [posCal, setPosCal] = useState<{ left: number; top: number } | null>(null);
  const btnCal = useRef<HTMLButtonElement>(null);
  useLayoutEffect(() => {
    if (!cal) return;
    const b = btnCal.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 278)), top: b.bottom + 6 };
    setPosCal((a) => (a && a.left === n.left && a.top === n.top ? a : n));
  });
  const alternarCal = () => setCal((c) => (c ? null : { anio: Number(rango.desde.slice(0, 4)), mes: Number(rango.desde.slice(5, 7)) - 1 }));

  const mover = (e: KeyboardEvent) => {
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    e.preventDefault();
    const todos = Array.from(lista.current?.querySelectorAll<HTMLElement>('[role="option"]:not(:disabled)') ?? []);
    if (!todos.length) return;
    const i = todos.indexOf(document.activeElement as HTMLElement);
    todos[(i + (e.key === 'ArrowDown' ? 1 : -1) + todos.length) % todos.length].focus();
  };

  const partes = partesRuta(rango, seleccion);
  const conEquipo = !!(linea || banco);
  const tramos = equipo === 'TRAMOS';
  const elegido = tramos ? (tramo ? `Tramo ${tramo}` : '') : cero ? verCero(cero) : '';
  const etiqueta = elegido || (sinActivos ? (tramos ? 'Ningún tramo activo' : 'Ningún CERO trabajó en estas fechas') : '—');
  const titulo = tramos ? 'Tramos de la línea' : linea ? `CEROS de la Línea ${linea} · caja` : 'CEROS del banco';

  return (
    <div className={styles.dbper} data-testid="caja-equipo" title={partes.join(' › ')}>
      <div className={styles.rt} aria-label={`Ruta: ${partes.join(', ')}`}>
        {partes.map((t, k) => (
          <Fragment key={k}>
            {k > 0 && <b className={styles.sp}>›</b>}
            {k === 0 ? (
              <button ref={btnCal} type="button" className={styles.fbtn} data-fechas="1" aria-haspopup="dialog" aria-expanded={!!cal} aria-label={`Fechas: ${t}`} onClick={alternarCal}>
                <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
                  <rect x="1.5" y="2.5" width="13" height="12" rx="1.5" fill="none" stroke="currentColor" />
                  <path d="M1.5 6h13M5 1v3M11 1v3" stroke="currentColor" />
                </svg>
                <span>{t}</span>
              </button>
            ) : (
              <span>{t}</span>
            )}
          </Fragment>
        ))}
        {!conEquipo && (
          <>
            <b className={styles.sp}>›</b>
            <span className={styles.falta}>Elige una línea</span>
          </>
        )}
      </div>
      {cal && (
        <div className={c3.calFlota} style={posCal ? { left: posCal.left, top: posCal.top } : { left: 0, top: 0, visibility: 'hidden' }}>
          <CalendarioArbol
            anio={cal.anio}
            mes={cal.mes}
            rango={rango}
            hoy={diaColombia(new Date().toISOString())}
            onMes={(anio, mes) => setCal({ anio, mes })}
            onElegir={setRangoLocal}
            onCerrar={(volver) => {
              setCal(null);
              if (volver) btnCal.current?.focus();
            }}
          />
        </div>
      )}
      {conEquipo && (
        <>
          <b className={styles.sp}>›</b>
          <div className={styles.cerow} data-dashlista="1">
            <button
              ref={btn}
              type="button"
              className={styles.cbtn}
              aria-haspopup="dialog"
              aria-expanded={abierta}
              aria-label={sinActivos && !elegido ? etiqueta : `${NOMBRE_EQUIPO[equipo]} elegido: ${etiqueta}`}
              onClick={() => setAbierta((a) => !a)}
            >
              {etiqueta}{!tramos && marcaM(cero) && <span className={styles.motM}>{marcaM(cero)}</span>} <i>▼</i>
            </button>
            {abierta && (
              <div
                ref={lista}
                className={styles.lista}
                role="dialog"
                aria-label="Elegir equipo"
                onKeyDown={mover}
                style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}
              >
                {linea && (
                  <div className={styles.tipos} role="group" aria-label="Tipo de equipo">
                    {TIPOS.map((t) => (
                      <button key={t} type="button" aria-pressed={equipo === t} onClick={() => equipo !== t && elegirEquipo(t)}>
                        {NOMBRE_EQUIPO[t]}
                      </button>
                    ))}
                  </div>
                )}
                <ul role="listbox" aria-label={titulo}>
                  <li className={styles.lh} role="presentation">{titulo}</li>
                  {opciones.map((o) => (
                    <li key={o.clave} role="presentation">
                      <button
                        type="button"
                        className={styles.opc}
                        role="option"
                        aria-selected={o.elegida}
                        disabled={!o.activo}
                        aria-disabled={!o.activo}
                        onClick={() => {
                          o.elegir();
                          cerrar();
                          btn.current?.focus();
                        }}
                      >
                        <b>{o.caja}</b>
                        <span>{o.texto}</span>
                        {marcaM(o.clave) && <i className={styles.motM}>{marcaM(o.clave)}</i>}
                        {!o.activo && <em>sin trabajo</em>}
                      </button>
                    </li>
                  ))}
                </ul>
              </div>
            )}
          </div>
        </>
      )}
    </div>
  );
}
