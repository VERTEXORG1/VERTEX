import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { KeyboardEvent, MouseEvent, ReactNode } from 'react';
import type { LoteOpcion, RespuestaEnergiaC3 } from '../../contracts/energia';
import type { PeriodoUtc } from '../../contracts/momento';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { SUBS_ENERGIA, VACIA, diaCol, mesDePeriodo, mesesLista, nombreYm, rangoMes } from './energia/datosEnergia';
import { crearEnergia } from './energia/energiaSvg';
import { fetchEnergia } from './energia/energia.service';
import { EnFranja } from './franja';
import { useSeleccion } from './seleccion';
import { useCierraAfuera } from './useCierraAfuera';
import './energia/energia.css';

/** Agrega o quita una clave de un conjunto (sin mutar) */
const alternar = (c: ReadonlySet<string>, k: string): Set<string> => { const n = new Set(c); if (!n.delete(k)) n.add(k); return n; };

type Menu = 'e' | 'm' | null;
/** Lista abierta bajo la caja de una línea del dibujo (posición en pantalla de la caja) */
interface CajaAbierta { n: number; left: number; minW: number; /** borde de arriba y de abajo de la caja en pantalla */ t: number; b: number }
const fkw = (n: number | null | undefined): string => (n == null ? '—' : `${n.toLocaleString('es-CO', { minimumFractionDigits: 1, maximumFractionDigits: 1 })} kWh`);

/**
 * Botón de la franja con panel desplegable. `.hd` recorta lo que se sale (overflow:hidden), así que el panel va
 * en position:fixed calculada desde el botón: se queda dentro de la ventana y se recoloca al cambiar su tamaño.
 */
function Desplegable({ abierto, onAbrir, etiqueta, rotulo, children }: { abierto: boolean; onAbrir: () => void; etiqueta: string; rotulo?: string; children: ReactNode }) {
  const btn = useRef<HTMLButtonElement>(null);
  const pan = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number; minW: number } | null>(null);
  const colocar = useCallback(() => {
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = pan.current?.offsetWidth ?? 0;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 4, maxH: Math.max(120, window.innerHeight - b.bottom - 16), minW: b.width };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH && a.minW === n.minW ? a : n));
  }, []);
  useLayoutEffect(() => { if (abierto) colocar(); });
  useEffect(() => {
    if (!abierto) return;
    window.addEventListener('resize', colocar);
    return () => window.removeEventListener('resize', colocar);
  }, [abierto, colocar]);
  return (
    <span className="enDd" data-endrop="1">
      <button ref={btn} type="button" className="enBtn" aria-haspopup="true" aria-expanded={abierto} aria-label={rotulo ? `${rotulo}: ${etiqueta}` : undefined} onClick={onAbrir}>{etiqueta} ▾</button>
      {abierto && (
        <div ref={pan} className="enDrop" role="menu" aria-label={etiqueta} style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH, minWidth: pos.minW } : { left: 0, top: 0, visibility: 'hidden' }}>
          {children}
        </div>
      )}
    </span>
  );
}

interface Props {
  datos: RespuestaEnergiaC3 | null;
  cargando?: boolean;
  modo: 'mes' | 'lote';
  loteSel: number | null;
  /** Lotes del mes (solo de respuestas en modo «mes») */
  lotes: LoteOpcion[];
  /** Última respuesta en modo «mes» (kWh de «Todos» y «Sin lote» de cada lista); por defecto, `datos` si está en modo mes */
  base?: RespuestaEnergiaC3 | null;
  /** Selección global */
  linea?: number | null;
  cero?: string | null;
  /** Período global (UTC); null: el que devolvió el backend */
  periodo?: PeriodoUtc | null;
  onMes?: (ym: string) => void;
  /** Elegir un lote desde la caja de su línea; null = «Todos» (vuelve a modo mes) */
  onLote?: (id: number | null) => void;
  onCero?: (cero: string, linea: number | null) => void;
  /** Elegir línea desde la franja (null: todas); es la misma selección del árbol */
  onLinea?: (linea: number | null) => void;
}

/** Energía y costos: reproducción fiel de la pestaña «06 · ENERGÍA Y COSTOS» del boceto C3 con datos de la API. */
export function EnergiaVista({ datos, cargando = false, modo, loteSel, lotes, base = null, linea = null, cero = null, periodo = null, onMes, onLote, onCero, onLinea }: Props) {
  const [sub, setSub] = useState('flujo');
  const [off, setOff] = useState<ReadonlySet<string>>(new Set());
  const [abiertos, setAbiertos] = useState<ReadonlySet<string>>(new Set());
  const [dd, setDd] = useState<Menu>(null);
  const [caja, setCaja] = useState<CajaAbierta | null>(null);
  const [cpos, setCpos] = useState<{ top: number; maxH: number } | null>(null);
  const panCaja = useRef<HTMLDivElement>(null);
  const [rh, setRh] = useState(124);
  const raiz = useRef<HTMLDivElement>(null);
  const r = useMemo(
    () => crearEnergia(datos ?? VACIA, { sub, modo, loteSel, lotes, linea, cero, cargando: cargando && !datos, off, abiertos, rh }),
    [datos, sub, modo, loteSel, lotes, linea, cero, cargando, off, abiertos, rh],
  );
  // Un menú a la vez; se cierran con clic fuera y Escape (el Escape no llega a «limpiar» de C3Page)
  useCierraAfuera(dd != null, () => setDd(null), '[data-endrop]');
  useCierraAfuera(caja != null, () => setCaja(null), '[data-encaja],[data-lcaja]');
  const abrir = (m: Exclude<Menu, null>) => { setCaja(null); setDd((a) => (a === m ? null : m)); };
  const cambiarSub = (k: string) => { setSub(k); setDd(null); setCaja(null); };
  useEffect(() => {
    if (!caja) return;
    const c = () => setCaja(null);
    window.addEventListener('resize', c);
    return () => window.removeEventListener('resize', c);
  }, [caja]);

  /* ajustarRH (como ProduccionC3): el alto de cada fila llena el espacio libre sin scroll, 100–160 */
  const ajustar = useCallback(() => {
    const el = raiz.current;
    const sv = el?.querySelector<SVGSVGElement>('svg[data-fit="energia"]');
    if (!el || !sv) return;
    let v: HTMLElement | null = el.parentElement;
    while (v && !/(auto|scroll)/.test(getComputedStyle(v).overflowY)) v = v.parentElement;
    const sc = sv.getBoundingClientRect().width / 1500;
    if (!v || !sc) return;
    const libre = v.getBoundingClientRect().bottom - parseFloat(getComputedStyle(el).paddingBottom || '0') - 12 - sv.getBoundingClientRect().top;
    const nuevo = Math.max(100, Math.min(160, (libre / sc - 14) / 6));
    setRh((a) => (Math.abs(a - nuevo) >= 0.5 ? nuevo : a));
  }, []);
  useLayoutEffect(() => { if (sub === 'flujo') ajustar(); }, [sub, r.cuerpo, ajustar]);
  useLayoutEffect(() => {
    const el = raiz.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    let v: HTMLElement | null = el.parentElement;
    while (v && !/(auto|scroll)/.test(getComputedStyle(v).overflowY)) v = v.parentElement;
    const ro = new ResizeObserver(() => { if (sub === 'flujo') ajustar(); });
    ro.observe(v ?? el);
    return () => ro.disconnect();
  }, [sub, ajustar]);

  const alClic = (ev: MouseEvent<HTMLDivElement>) => {
    const t = ev.target as Element;
    const fl = t.closest('[data-lflecha]') as Element | null;
    const lc = t.closest('[data-lcaja]') as Element | null;
    if (lc) {
      const n = Number(lc.getAttribute('data-lcaja'));
      setDd(null);
      if (fl) {
        // Flecha ▾: abre (o cierra) la lista de lotes; si la línea no estaba elegida, la elige
        const b = lc.getBoundingClientRect();
        if (linea !== n) onLinea?.(n);
        setCaja((a) => (a?.n === n ? null : { n, left: Math.max(8, Math.min(b.left, window.innerWidth - 328)), minW: b.width, t: b.top, b: b.bottom }));
      } else {
        // Resto de la caja: elige la línea y muestra su total (modo mes, «Todos»); no abre la lista
        setCaja(null);
        onLinea?.(n);
        onLote?.(null);
      }
      return;
    }
    const g = t.closest('[data-cero]') as HTMLElement | null;
    if (g?.dataset.cero) return onCero?.(g.dataset.cero, g.dataset.linea ? Number(g.dataset.linea) : null);
    // Clic en una parte vacía del dibujo: vuelve a todas las líneas (y sale del lote)
    if (sub === 'flujo' && (linea != null || modo === 'lote')) { setCaja(null); onLinea?.(null); }
  };
  const alTecla = (ev: KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = (ev.target as Element).closest('[data-lflecha],[data-lcaja]');
    if (!el) return;
    ev.preventDefault();
    el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
  };
  const alClicPanel = (ev: MouseEvent<HTMLDivElement>) => {
    const d = ((ev.target as Element).closest('[data-eopen],[data-etipo],[data-eeq],[data-etodos]') as HTMLElement | null)?.dataset;
    if (!d) return;
    if (d.eopen) setAbiertos((a) => alternar(a, d.eopen as string));
    else if (d.etipo) setOff((o) => alternar(o, `t:${d.etipo}`));
    else if (d.eeq) setOff((o) => alternar(o, d.eeq as string));
    // «Todos»: si alguno está desmarcado, marca todos; si están todos, los desmarca
    else if (d.etodos) {
      const ids = d.etodos.split('|');
      setOff((o) => { const n = new Set(o); if (ids.some((i) => n.has(i))) ids.forEach((i) => n.delete(i)); else ids.forEach((i) => n.add(i)); return n; });
    }
  };

  /* Menús de la franja (solo en «Flujo de energía») */
  const hoy = diaCol(Date.now());
  // Sin período global (pruebas aisladas) se toma el mes de la respuesta
  const mp = periodo ? mesDePeriodo(periodo, hoy) : { ym: datos?.desde ? diaCol(Date.parse(datos.desde)).slice(0, 7) : hoy.slice(0, 7), texto: '' };
  const meses = mesesLista(hoy);
  const mes = base ?? (datos && datos.modo === 'mes' ? datos : null);
  const loteAct = modo === 'lote' && loteSel != null ? loteSel : null;
  const lineaCaja = caja?.n ?? 0;
  const lotesCaja = lotes.filter((l) => l.linea === lineaCaja);
  const kwhSin = mes?.sinLote?.find((x) => x.linea === lineaCaja)?.kwh ?? null;
  useLayoutEffect(() => {
    const el = panCaja.current;
    if (!caja || !el) { setCpos(null); return; }
    const H = el.scrollHeight + 2, aba = window.innerHeight - caja.b - 12, arr = caja.t - 12;
    let top: number, maxH: number;
    if (H <= aba) { top = caja.b + 4; maxH = aba - 4; }
    else if (H <= arr) { top = caja.t - H - 4; maxH = arr - 4; }
    else if (aba >= arr) { maxH = Math.max(120, aba - 4); top = caja.b + 4; }
    else { maxH = Math.max(120, arr - 4); top = caja.t - 4 - maxH; }
    setCpos((a) => (a && a.top === top && a.maxH === maxH ? a : { top, maxH }));
  }, [caja, lotesCaja.length]);
  const elegido = (id: number) => loteAct === id && (lotes.find((l) => l.loteId === id)?.linea === lineaCaja);

  return (
    <>
      <EnFranja>
        <div className="enFranja">
          {sub === 'flujo' && (
            <div className="enSel">
              <Desplegable abierto={dd === 'e'} onAbrir={() => abrir('e')} etiqueta="Agregar equipos">
                <div className="enpanel" onClick={alClicPanel} dangerouslySetInnerHTML={{ __html: r.panelEq ?? '' }} />
              </Desplegable>
              <button type="button" className={`enBtn${linea == null ? ' on' : ''}`} aria-pressed={linea == null} onClick={() => { setDd(null); setCaja(null); onLinea?.(null); }}>Todas las líneas</button>
              <Desplegable abierto={dd === 'm'} onAbrir={() => abrir('m')} rotulo="Mes" etiqueta={mp.ym ? nombreYm(mp.ym) : mp.texto}>
                {meses.map((ym) => (
                  <button key={ym} type="button" role="menuitem" className={`enIt${ym === mp.ym ? ' x' : ''}`} onClick={() => { onMes?.(ym); setDd(null); }}>
                    <span>{ym === mp.ym ? '✓ ' : ''}{nombreYm(ym)}</span>
                    {ym === hoy.slice(0, 7) && <small>en curso</small>}
                  </button>
                ))}
              </Desplegable>
            </div>
          )}
          {r.cajas.length > 0 && (
            <div className="enCajas">
              {r.cajas.map((x) => (
                <div key={x.t} title={`${x.t}: ${x.b}${x.i ? ` · ${x.i}` : ''}`}>
                  <small>{x.t}</small>
                  <b style={x.color ? { color: x.color } : undefined}>{x.b}</b>
                  {x.i && <i>{x.i}</i>}
                </div>
              ))}
            </div>
          )}
          <div className="enSubs">
            {SUBS_ENERGIA.map(([k, n]) => (
              <button key={k} type="button" className={`subc ${sub === k ? 'on' : ''}`} onClick={() => cambiarSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <div ref={raiz} className={`vxEne${sub === 'flujo' ? ' enFlujo' : ''}`} data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTecla} role="presentation">
        <div dangerouslySetInnerHTML={{ __html: r.cuerpo }} />
      </div>
      {caja && (
        <div ref={panCaja} className="enDrop" data-encaja="1" role="menu" aria-label={`Lotes de la línea ${caja.n}`} style={{ left: caja.left, top: cpos?.top ?? 0, maxHeight: cpos?.maxH, minWidth: Math.max(caja.minW, 300), visibility: cpos ? undefined : 'hidden' }}>
          {lotesCaja.map((l) => (
            <button key={l.loteId} type="button" role="menuitem" className={`enIt${elegido(l.loteId) ? ' x' : ''}`} onClick={() => { onLote?.(l.loteId); setCaja(null); }}>
              <span>{elegido(l.loteId) ? '✓ ' : ''}{l.codigo} · {l.producto} {l.formato}</span>
              <b>{fkw(l.kwhPeriodo)}</b>
            </button>
          ))}
          <div className="enIt enSin" role="menuitem" aria-disabled="true">
            <span>Sin lote · cambio de producto</span>
            <b>{fkw(kwhSin)}</b>
          </div>
        </div>
      )}
    </>
  );
}

export function EnergiaC3({ onRango }: { onRango?: (desde: string, hasta: string) => void } = {}) {
  const { seleccion, periodo, elegirCero, irA } = useSeleccion();
  const [modo, setModo] = useState<'mes' | 'lote'>('mes');
  const [loteId, setLoteId] = useState<number | null>(null);
  const lotesRef = useRef<LoteOpcion[]>([]);
  const baseRef = useRef<RespuestaEnergiaC3 | null>(null);
  const loteEf = modo === 'lote' ? loteId : null;
  const est = useBackend(`ene|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}|${loteEf ?? ''}`, (s) => fetchEnergia(periodo, loteEf, s));
  const datos = est.status === 'data' ? est.data : null;
  // La lista de lotes sale solo de respuestas en modo «mes»
  if (datos && datos.modo === 'mes') { lotesRef.current = datos.lotes; baseRef.current = datos; }
  const lotes = lotesRef.current;
  const lineaLote = loteId != null ? lotes.find((l) => l.loteId === loteId)?.linea ?? null : null;
  const aMes = useCallback(() => { setModo('mes'); setLoteId(null); }, []);
  // Si cambia el período global o se elige en el árbol otra línea distinta a la del lote, vuelve a «mes»
  const clave = `${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`;
  useEffect(() => { aMes(); }, [clave, aMes]);
  useEffect(() => { if (modo === 'lote' && seleccion.linea != null && lineaLote != null && lineaLote !== seleccion.linea) aMes(); }, [modo, seleccion.linea, lineaLote, aMes]);
  const alMes = (ym: string) => {
    aMes();
    const g = rangoMes(ym, diaCol(Date.now()));
    onRango?.(g.desde, g.hasta);
  };
  return (
    <>
      <EnergiaVista
        datos={datos}
        cargando={est.status === 'loading' || est.status === 'idle'}
        modo={modo}
        loteSel={loteEf}
        lotes={lotes}
        base={baseRef.current}
        linea={seleccion.linea}
        cero={seleccion.cero}
        periodo={periodo}
        onMes={alMes}
        onLote={(id) => {
          if (id == null) { aMes(); return; }
          setLoteId(id);
          setModo('lote');
          const l = lotes.find((x) => x.loteId === id);
          if (l && seleccion.linea != null && seleccion.linea !== l.linea) irA({ linea: l.linea });
        }}
        onCero={(c, l) => elegirCero(c, { linea: l })}
        onLinea={(l) => {
          // «Todas las líneas» (o cambiar de línea) deja el modo lote: si no, el lote activo mantiene un dibujo de una sola línea
          if (l == null || l !== lineaLote) aMes();
          irA({ linea: l });
        }}
      />
      {est.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
