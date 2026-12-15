import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { MouseEvent, ReactNode } from 'react';
import type { LoteOpcion, RespuestaEnergiaC3 } from '../../contracts/energia';
import type { PeriodoUtc } from '../../contracts/momento';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { SUBS_ENERGIA, VACIA, diaCol, diaMes, mesDePeriodo, mesesLista, nombreYm, rangoMes } from './energia/datosEnergia';
import { crearEnergia } from './energia/energiaSvg';
import { fetchEnergia } from './energia/energia.service';
import { EnFranja } from './franja';
import { useSeleccion } from './seleccion';
import { useCierraAfuera } from './useCierraAfuera';
import './energia/energia.css';

/** Agrega o quita una clave de un conjunto (sin mutar) */
const alternar = (c: ReadonlySet<string>, k: string): Set<string> => { const n = new Set(c); if (!n.delete(k)) n.add(k); return n; };

type Menu = 'e' | 'm' | 'l' | null;

/**
 * Botón de la franja con panel desplegable. `.hd` recorta lo que se sale (overflow:hidden), así que el panel va
 * en position:fixed calculada desde el botón: se queda dentro de la ventana y se recoloca al cambiar su tamaño.
 */
function Desplegable({ abierto, onAbrir, etiqueta, rotulo, vacio, activo, children }: { abierto: boolean; onAbrir: () => void; etiqueta: string; rotulo?: string; vacio?: boolean; activo?: boolean; children: ReactNode }) {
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
      <button ref={btn} type="button" className={`enBtn${activo ? ' on' : ''}${vacio ? ' vacio' : ''}`} aria-haspopup="true" aria-expanded={abierto} aria-label={rotulo ? `${rotulo}: ${etiqueta}` : undefined} onClick={onAbrir}>{etiqueta} ▾</button>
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
  /** Selección global */
  linea?: number | null;
  cero?: string | null;
  /** Período global (UTC); null: el que devolvió el backend */
  periodo?: PeriodoUtc | null;
  onMes?: (ym: string) => void;
  onLote?: (id: number) => void;
  onCero?: (cero: string, linea: number | null) => void;
}

/** Energía y costos: reproducción fiel de la pestaña «06 · ENERGÍA Y COSTOS» del boceto C3 con datos de la API. */
export function EnergiaVista({ datos, cargando = false, modo, loteSel, lotes, linea = null, cero = null, periodo = null, onMes, onLote, onCero }: Props) {
  const [sub, setSub] = useState('flujo');
  const [off, setOff] = useState<ReadonlySet<string>>(new Set());
  const [abiertos, setAbiertos] = useState<ReadonlySet<string>>(new Set());
  const [dd, setDd] = useState<Menu>(null);
  const [rh, setRh] = useState(124);
  const raiz = useRef<HTMLDivElement>(null);
  const r = useMemo(
    () => crearEnergia(datos ?? VACIA, { sub, modo, loteSel, lotes, linea, cero, cargando: cargando && !datos, off, abiertos, rh }),
    [datos, sub, modo, loteSel, lotes, linea, cero, cargando, off, abiertos, rh],
  );
  // Un menú a la vez; se cierran con clic fuera y Escape (el Escape no llega a «limpiar» de C3Page)
  useCierraAfuera(dd != null, () => setDd(null), '[data-endrop]');
  const abrir = (m: Exclude<Menu, null>) => setDd((a) => (a === m ? null : m));
  const cambiarSub = (k: string) => { setSub(k); setDd(null); };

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
    const g = (ev.target as Element).closest('[data-cero]') as HTMLElement | null;
    if (g?.dataset.cero) onCero?.(g.dataset.cero, g.dataset.linea ? Number(g.dataset.linea) : null);
  };
  const alClicPanel = (ev: MouseEvent<HTMLDivElement>) => {
    const d = ((ev.target as Element).closest('[data-eopen],[data-etipo],[data-eeq]') as HTMLElement | null)?.dataset;
    if (!d) return;
    if (d.eopen) setAbiertos((a) => alternar(a, d.eopen as string));
    else if (d.etipo) setOff((o) => alternar(o, `t:${d.etipo}`));
    else if (d.eeq) setOff((o) => alternar(o, d.eeq as string));
  };

  /* Menús de la franja (solo en «Flujo de energía») */
  const hoy = diaCol(Date.now());
  // Sin período global (pruebas aisladas) se toma el mes de la respuesta
  const mp = periodo ? mesDePeriodo(periodo, hoy) : { ym: datos?.desde ? diaCol(Date.parse(datos.desde)).slice(0, 7) : hoy.slice(0, 7), texto: '' };
  const meses = mesesLista(hoy);
  const loteAct = modo === 'lote' && loteSel != null ? lotes.find((l) => l.loteId === loteSel) ?? datos?.lotes.find((l) => l.loteId === loteSel) ?? null : null;
  const delMes = linea ? lotes.filter((l) => l.linea === linea) : lotes;
  const grupos = linea ? [] : Array.from(new Set(delMes.map((l) => l.linea))).sort((a, b) => a - b);
  const fila = (l: LoteOpcion) => (
    <button key={l.loteId} type="button" role="menuitem" className={`enIt${loteAct?.loteId === l.loteId ? ' x' : ''}`} onClick={() => { onLote?.(l.loteId); setDd(null); }}>
      <span>{loteAct?.loteId === l.loteId ? '✓ ' : ''}{l.codigo} · {l.producto} {l.formato}</span>
      <small>{l.hasta ? `${diaMes(l.desde)} a ${diaMes(l.hasta)}` : `${diaMes(l.desde)} · en curso`}</small>
    </button>
  );
  const nomMes = mp.ym ? nombreYm(mp.ym).toLowerCase() : 'este período';

  return (
    <>
      <EnFranja>
        <div className="enFranja">
          {sub === 'flujo' && (
            <div className="enSel">
              <Desplegable abierto={dd === 'e'} onAbrir={() => abrir('e')} etiqueta="Agregar equipos">
                <div className="enpanel" onClick={alClicPanel} dangerouslySetInnerHTML={{ __html: r.panelEq ?? '' }} />
              </Desplegable>
              <Desplegable abierto={dd === 'm'} onAbrir={() => abrir('m')} rotulo="Mes" etiqueta={mp.ym ? nombreYm(mp.ym) : mp.texto} activo={modo !== 'lote'}>
                {meses.map((ym) => (
                  <button key={ym} type="button" role="menuitem" className={`enIt${ym === mp.ym ? ' x' : ''}`} onClick={() => { onMes?.(ym); setDd(null); }}>
                    <span>{ym === mp.ym ? '✓ ' : ''}{nombreYm(ym)}</span>
                    {ym === hoy.slice(0, 7) && <small>en curso</small>}
                  </button>
                ))}
              </Desplegable>
              <span className="enLoteW">
                <Desplegable abierto={dd === 'l'} onAbrir={() => abrir('l')} rotulo="Lote / producto" etiqueta={loteAct ? `${loteAct.codigo} · ${loteAct.producto} ${loteAct.formato}` : 'Lote / producto'} vacio={!loteAct} activo={modo === 'lote'}>
                  {linea && <div className="enCab">{`Línea ${linea} · lotes de ${nomMes}`}</div>}
                  {delMes.length === 0 && <div className="enCab">Sin lotes en este período</div>}
                  {linea ? delMes.map(fila) : grupos.map((n) => (
                    <div key={n}>
                      <div className="enCab">{`Línea ${n}`}</div>
                      {delMes.filter((l) => l.linea === n).map(fila)}
                    </div>
                  ))}
                </Desplegable>
              </span>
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
      <div ref={raiz} className={`vxEne${sub === 'flujo' ? ' enFlujo' : ''}`} data-testid="pestana-contenido" onClick={alClic} role="presentation">
        <div dangerouslySetInnerHTML={{ __html: r.cuerpo }} />
      </div>
    </>
  );
}

export function EnergiaC3({ onRango }: { onRango?: (desde: string, hasta: string) => void } = {}) {
  const { seleccion, periodo, elegirCero } = useSeleccion();
  const [modo, setModo] = useState<'mes' | 'lote'>('mes');
  const [loteId, setLoteId] = useState<number | null>(null);
  const lotesRef = useRef<LoteOpcion[]>([]);
  const loteEf = modo === 'lote' ? loteId : null;
  const est = useBackend(`ene|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}|${loteEf ?? ''}`, (s) => fetchEnergia(periodo, loteEf, s));
  const datos = est.status === 'data' ? est.data : null;
  // La lista de lotes sale solo de respuestas en modo «mes»
  if (datos && datos.modo === 'mes') lotesRef.current = datos.lotes;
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
        linea={seleccion.linea}
        cero={seleccion.cero}
        periodo={periodo}
        onMes={alMes}
        onLote={(id) => { setLoteId(id); setModo('lote'); }}
        onCero={(c, l) => elegirCero(c, { linea: l })}
      />
      {est.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
