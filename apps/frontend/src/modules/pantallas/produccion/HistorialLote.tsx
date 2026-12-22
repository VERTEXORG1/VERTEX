import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { KeyboardEvent, ReactNode } from 'react';
import type { FilaPrograma, HistorialEvento } from '../../../contracts/produccion';
import { formatearFechaHora } from '../../../shared/hora/horaColombia';
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import { CeldaFecha, CeldaProducto } from './celdas';
import { calcM2, fx, nm, textoPct } from './datosProd';
import { fetchHistorial } from './prod.service';

/** Columnas de «Programa del mes» (con Historial) */
const COLUMNAS = 13;
/** Eventos que cargan el lote: ahí línea, producto y formato cuentan como cargados */
const DE_CARGA = ['Programa cargado', 'Lote agregado al programa'];
/** No cambia ningún dato del lote: no se muestra */
const OCULTOS = ['Venció sin cierre'];

type Fija = Pick<FilaPrograma, 'loteId' | 'linea' | 'producto' | 'formato'>;

const num = (v: string | null | undefined): number | null => (v == null || v === '' || !Number.isFinite(Number(v)) ? null : Number(v));

/** Datos del lote tal como quedaron después de un cambio; `mod` = columnas que ese cambio modificó */
interface Foto {
  e: HistorialEvento;
  linea: string | null; producto: string | null; formato: string | null;
  ini: string | null; iniReal: string | null; fin: string | null; finReal: string | null;
  req: string; p1: string; proy: string; reales: string; dif: string;
  mod: Set<string>;
}

/**
 * Recibe los eventos del más viejo al más nuevo. Los datos se acumulan con «despues»; línea, producto y formato
 * parten del valor actual de la fila y retroceden con los «antes». Lo que no se conoce queda en «—».
 */
function fotos(eventos: HistorialEvento[], fila: Fija): Foto[] {
  const de = (e: HistorialEvento, campo: string) => e.detalle.find((d) => d.campo === campo);
  let linea: string | null = String(fila.linea), producto: string | null = fila.producto, formato: string | null = fila.formato;
  const fijos = new Array<Pick<Foto, 'linea' | 'producto' | 'formato'>>(eventos.length);
  for (let i = eventos.length - 1; i >= 0; i--) {
    const l = de(eventos[i], 'Línea'), p = de(eventos[i], 'Producto'), f = de(eventos[i], 'Formato');
    fijos[i] = { linea: l ? l.despues : linea, producto: p ? p.despues : producto, formato: f ? f.despues : formato };
    if (l) linea = l.antes;
    if (p) producto = p.antes;
    if (f) formato = f.antes;
  }
  const v = new Map<string, string | null>();
  let previo = { proy: '—', reales: '—', dif: '—' };
  return eventos.map((e, i) => {
    for (const d of e.detalle) v.set(d.campo, d.despues);
    const de2 = (campo: string) => v.get(campo) ?? null;
    const req = num(de2('m² requeridos')), umbral = num(de2('Umbral'));
    const c = calcM2(req, umbral ?? 0, num(de2('m² 1.ª')), num(de2('m² 2.ª')), num(de2('m² rotura')));
    const derivadas = {
      // Sin umbral conocido no se calcula el proyectado
      proy: c.proy == null || umbral == null ? '—' : nm(c.proy),
      reales: c.reales == null ? '—' : nm(c.reales),
      dif: c.pct == null ? '—' : textoPct(c.pct),
    };
    const mod = new Set(e.detalle.map((d) => d.campo));
    if (DE_CARGA.includes(e.cambio)) for (const k of ['Línea', 'Producto', 'Formato']) mod.add(k);
    if (mod.has('Umbral') || derivadas.proy !== previo.proy) mod.add('proy');
    if (mod.has('m² 2.ª') || mod.has('m² rotura') || derivadas.reales !== previo.reales) mod.add('reales');
    if (derivadas.dif !== previo.dif) mod.add('dif');
    previo = derivadas;
    return {
      e, ...fijos[i], ...derivadas, mod,
      ini: de2('Inicio programado'), iniReal: de2('Inicio real'), fin: de2('Fin programado'), finReal: de2('Fin real'),
      req: fx(req), p1: num(de2('m² 1.ª')) == null ? '—' : nm(num(de2('m² 1.ª')) as number),
    };
  });
}

const IcoPersona = () => (
  <svg width="11" height="11" viewBox="0 0 16 16" role="img" aria-label="Usuario" fill="none" stroke="currentColor" strokeWidth="1.6">
    <circle cx="8" cy="5" r="3" /><path d="M2.5 14.5c.5-3.2 2.7-4.8 5.5-4.8s5 1.6 5.5 4.8" />
  </svg>
);

/** Lo cambiado ya está en verde; solo el umbral, que no tiene columna, dice su valor */
function accion(e: HistorialEvento): string {
  const u = e.cambio === 'Umbral' ? num(e.detalle.find((d) => d.campo === 'Umbral')?.despues) : null;
  if (e.cambio === 'm² requeridos') return 'Cambio de m² requeridos';
  return u == null ? e.cambio : `Cambio de umbral a ${String(u).replace('.', ',')} %`;
}

/** Ventanita pegada debajo de su renglón (encima si no cabe), a la izquierda. Sigue al renglón y se cierra si deja de verse */
function Ventanita({ e, onCerrar }: { e: HistorialEvento; onCerrar: () => void }) {
  const caja = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState({ x: 0, y: 0 });
  const cerrar = useRef(onCerrar);
  cerrar.current = onCerrar;
  const colocar = useRef(() => {
    const el = caja.current, fila = el?.closest('tr');
    if (!el || !fila) return;
    const f = fila.getBoundingClientRect(), marco = fila.closest('.prd-scroll')?.getBoundingClientRect();
    const y = f.bottom + el.offsetHeight + 2 > window.innerHeight ? f.top - el.offsetHeight - 2 : f.bottom + 2;
    const x = Math.max(f.left, marco?.left ?? 0) + 14;
    setPos((p) => (p.x === x && p.y === y ? p : { x, y }));
  });
  // En cada dibujo: la tabla pudo cambiar de alto al refrescarse
  useLayoutEffect(() => colocar.current());
  useEffect(() => {
    const alMover = () => {
      const fila = caja.current?.closest('tr'), tabla = fila?.closest('table'), marco = fila?.closest('.prd-scroll')?.getBoundingClientRect();
      if (!fila || !marco) return;
      const f = fila.getBoundingClientRect(), titulos = tabla?.tHead?.getBoundingClientRect().height ?? 0;
      if (f.bottom < marco.top + titulos || f.top > marco.bottom) cerrar.current();
      else colocar.current();
    };
    const alPulsar = (ev: MouseEvent) => { if (!(ev.target as Element | null)?.closest?.('tr.prd-hist-foto')) cerrar.current(); };
    // El primer Escape cierra solo la ventanita; el siguiente, el historial
    const alTeclear = (ev: globalThis.KeyboardEvent) => {
      if (ev.key !== 'Escape' || (ev.target as Element | null)?.closest?.('[role="dialog"]')) return;
      ev.stopImmediatePropagation();
      cerrar.current();
    };
    window.addEventListener('scroll', alMover, true);
    window.addEventListener('resize', alMover);
    document.addEventListener('mousedown', alPulsar);
    window.addEventListener('keydown', alTeclear, true);
    return () => {
      window.removeEventListener('scroll', alMover, true);
      window.removeEventListener('resize', alMover);
      document.removeEventListener('mousedown', alPulsar);
      window.removeEventListener('keydown', alTeclear, true);
    };
  }, []);
  return (
    <div ref={caja} className="prd-hist-ven" role="status" style={{ left: pos.x, top: pos.y }} onClick={(ev) => ev.stopPropagation()}>
      <b>{accion(e)}</b>
      <span>{formatearFechaHora(e.cuando)}</span>
      <span><IcoPersona /> {e.quien || '—'}</span>
    </div>
  );
}

const marca = <span className="prd-vo"> modificado</span>;

function Renglon({ f, sel, onElegir, onCerrar }: { f: Foto; sel: boolean; onElegir: () => void; onCerrar: () => void }) {
  /** Clase y texto oculto de una columna según si el cambio la modificó */
  const m = (k: string, cls = '') => (f.mod.has(k) ? { cls: `${cls} prd-mod`.trim(), marca } : { cls, marca: undefined });
  const celda = (k: string, v: ReactNode, cls = '') => {
    const x = m(k, cls);
    return <td className={x.cls || undefined}>{v}{x.marca}</td>;
  };
  const teclado = (ev: KeyboardEvent<HTMLTableRowElement>) => {
    if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); onElegir(); return; }
    if (ev.key !== 'ArrowUp' && ev.key !== 'ArrowDown') return;
    ev.preventDefault();
    const otro = ev.key === 'ArrowUp' ? ev.currentTarget.previousElementSibling : ev.currentTarget.nextElementSibling;
    if (otro?.classList.contains('prd-hist-foto')) (otro as HTMLElement).focus();
  };
  return (
    <tr className={`prd-hist prd-hist-foto${sel ? ' prd-hist-sel' : ''}`} tabIndex={0} aria-expanded={sel} onClick={onElegir} onKeyDown={teclado}>
      {celda('Línea', <>{f.linea == null ? '—' : `L${f.linea.replace(/^L/, '')}`}{sel && <Ventanita e={f.e} onCerrar={onCerrar} />}</>)}
      <CeldaProducto nombre={f.producto ?? '—'} {...m('Producto')} />
      {celda('Formato', f.formato ?? '—')}
      <CeldaFecha v={f.ini} {...m('Inicio programado')} />
      <CeldaFecha v={f.iniReal} {...m('Inicio real')} />
      <CeldaFecha v={f.fin} {...m('Fin programado')} />
      <CeldaFecha v={f.finReal} {...m('Fin real')} />
      {celda('m² requeridos', f.req, 'prd-r')}
      {celda('m² 1.ª', f.p1, 'prd-r')}
      {celda('proy', f.proy, 'prd-r')}
      {celda('reales', f.reales, 'prd-r')}
      {celda('dif', f.dif, 'prd-r')}
      <td className="prd-c prd-acc" />
    </tr>
  );
}

const Aviso = ({ children }: { children: ReactNode }) => <tr className="prd-hist"><td colSpan={COLUMNAS}>{children}</td></tr>;

/** Cambios de un lote como renglones debajo de su fila, el más reciente arriba. Se monta al abrir: siempre consulta de nuevo */
export function FilasHistorial({ fila }: { fila: Fija }) {
  const { loteId } = fila;
  const est = useBackend(`prodhist|${loteId}`, (s) => fetchHistorial(loteId, s));
  /** Renglón con la ventanita abierta (0 = el más reciente); null = ninguno, como al abrir */
  const [sel, setSel] = useState<number | null>(null);
  const ancla = useRef<HTMLTableRowElement>(null);
  // Desplaza lo mínimo: primero el último renglón y luego la fila del lote, que tiene prioridad
  useEffect(() => {
    const primero = ancla.current?.nextElementSibling;
    if (!primero) return;
    let ultimo = primero;
    while (ultimo.nextElementSibling?.classList.contains('prd-hist')) ultimo = ultimo.nextElementSibling;
    ultimo.scrollIntoView?.({ block: 'nearest' });
    ancla.current?.previousElementSibling?.scrollIntoView?.({ block: 'nearest' });
  }, [est.status]);
  let cuerpo;
  if (est.status === 'error') cuerpo = <Aviso><span className="prd-err" role="alert">{est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}</span></Aviso>;
  else if (est.status !== 'data') cuerpo = <Aviso><span role="status">Cargando…</span></Aviso>;
  else {
    // El servicio entrega el más reciente primero: las fotos se arman del más viejo al más nuevo y se muestran al revés
    const lista = fotos(est.data.filter((e) => !OCULTOS.includes(e.cambio)).reverse(), fila).reverse();
    cuerpo = !lista.length ? <Aviso>Sin cambios</Aviso> : lista.map((f, i) => (
      <Renglon key={i} f={f} sel={sel === i} onElegir={() => setSel(sel === i ? null : i)} onCerrar={() => setSel(null)} />
    ));
  }
  return <><tr ref={ancla} hidden />{cuerpo}</>;
}
