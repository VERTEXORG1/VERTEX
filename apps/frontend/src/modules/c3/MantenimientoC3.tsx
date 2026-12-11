import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { RespuestaKpi, RespuestaMantenimiento } from '../../contracts/mantenimiento';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { BANCO_DE_GRUPO, ceroPorDefecto, claveMes } from './mantenimiento/datosMant';
import { crearMant, SUBS_MANT } from './mantenimiento/mantSvg';
import { EnFranja } from './franja';
import { fetchKpi, fetchMantenimiento } from './mantenimiento/mant.service';
import { useSeleccion } from './seleccion';
import './mantenimiento/mant.css';

const VACIA: RespuestaMantenimiento = { corte: '', mesCerrado: false, ceros: [], ordenes: [], repuestos: [], personal: [] };
const CLAVES = '[data-toast],[data-mant],[data-kmes],[data-eq]';

/** Índice 0–5 (Jul…Dic) del mes del corte en Colombia; -1 fuera de rango */
function mesDelCorte(corte: string): number {
  const d = Date.parse(corte);
  if (Number.isNaN(d)) return -1;
  const m = new Date(d - 5 * 3600_000).getUTCMonth() + 1;
  return m >= 7 && m <= 12 ? m - 7 : -1;
}

/** Año (hora de Colombia) del corte; 2026 si no hay corte válido */
function anioDelCorte(corte: string): number {
  const d = Date.parse(corte);
  return Number.isNaN(d) ? 2026 : new Date(d - 5 * 3600_000).getUTCFullYear();
}

interface Props {
  datos: RespuestaMantenimiento | null;
  cargando?: boolean;
  /** CERO de la selección global (el que se muestra por defecto) */
  ceroGlobal?: string | null;
  /** Pide la fiabilidad del mes (AAAA-MM); null mientras no hay que pedirla */
  kpi?: RespuestaKpi | 'cargando' | 'error' | null;
  onMes?: (mes: string) => void;
  onIr?: (d: { cero: string; linea: number | null; banco: ReturnType<typeof bancoDe> }) => void;
}
const bancoDe = (g: string) => BANCO_DE_GRUPO[g as keyof typeof BANCO_DE_GRUPO] ?? null;

/**
 * Mantenimiento: reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 con datos de la API.
 * El HTML se genera en un useMemo con dependencias estables.
 */
export function MantenimientoVista({ datos, cargando = false, ceroGlobal = null, kpi = null, onMes, onIr }: Props) {
  const R = datos ?? VACIA;
  const [sub, setSub] = useState('ciclo');
  const [manual, setManual] = useState<string | null>(null);
  const [aviso, setAviso] = useState<string | null>(null);
  const mesCorte = useMemo(() => mesDelCorte(R.corte), [R.corte]);
  const [kmesSel, setKmesSel] = useState<number | null>(null);
  const anio = useMemo(() => anioDelCorte(R.corte), [R.corte]);
  const kmes = kmesSel ?? (mesCorte >= 0 ? mesCorte : 5);
  useEffect(() => { setManual(null); }, [ceroGlobal]);
  useEffect(() => { if (datos) onMes?.(claveMes(kmes, anio)); }, [kmes, anio, !!datos]); // eslint-disable-line react-hooks/exhaustive-deps
  const sel = useMemo(() => (manual && R.ceros.some((c) => c.cero === manual) ? manual : ceroPorDefecto(R.ceros, ceroGlobal)), [manual, R.ceros, ceroGlobal]);
  const { html, cajas } = useMemo(() => {
    const M = crearMant(R, { sub, sel, kmes, mesCorte, kpi, cargando: cargando && !datos });
    return { html: M.vistaMant(), cajas: M.cajasFranja() };
  }, [R, sub, sel, kmes, mesCorte, kpi, cargando, datos]);
  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);
  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as HTMLElement).closest(CLAVES) as HTMLElement | null;
    if (!g || (g as HTMLButtonElement).disabled) return;
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.mant) return setManual(d.mant);
    if (d.kmes != null) return setKmesSel(Number(d.kmes));
    if (d.eq) {
      const c = R.ceros.find((x) => x.cero === d.eq);
      onIr?.({ cero: d.eq, linea: c?.linea ?? null, banco: c ? bancoDe(c.grupo) : null });
    }
  };
  const raiz = useRef<HTMLDivElement>(null);
  // Ancho de las 3 cajas de la franja = ancho de la primera columna del cuerpo (mapa de CEROS); sin ella, 1,45/2,45 del ancho útil menos el espacio entre columnas
  const [anchoCajas, setAnchoCajas] = useState<number | null>(null);
  const medir = useCallback(() => {
    const el = raiz.current;
    if (!el) return;
    const col = el.querySelector('.grid2 > :first-child') as HTMLElement | null;
    let w = col?.getBoundingClientRect().width ?? 0;
    if (!w) {
      const cs = getComputedStyle(el);
      const util = el.clientWidth - parseFloat(cs.paddingLeft || '0') - parseFloat(cs.paddingRight || '0');
      w = util > 0 ? ((util - 16) * 1.45) / 2.45 : 0;
    }
    setAnchoCajas(w > 0 ? Math.round(w) : null);
  }, []);
  useLayoutEffect(() => { medir(); }, [medir, html]);
  useEffect(() => {
    const el = raiz.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(() => medir());
    ro.observe(el);
    return () => ro.disconnect();
  }, [medir]);
  return (
    <div ref={raiz} className="vxMant" data-testid="pestana-contenido" onClick={alClic} role="presentation">
      <EnFranja>
        <div className="mtFranja">
          <div className="mtCajas" style={anchoCajas ? { width: anchoCajas } : undefined}>
            {cajas.map((x) => (
              <div key={x.t} title={`${x.t}: ${x.b} · ${x.i}`}>
                <small>{x.t}</small>
                <b style={x.color ? { color: x.color } : undefined}>{x.b}</b>
                <i>{x.i}</i>
              </div>
            ))}
          </div>
          <div className="mtSubs">
            {SUBS_MANT.map(([k, n]) => (
              <button key={k} type="button" className={`subc ${sub === k ? 'on' : ''}`} onClick={() => setSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <div dangerouslySetInnerHTML={{ __html: html }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

export function MantenimientoC3({ onIrPestana }: { onIrPestana?: (p: 'equipos') => void }) {
  const { seleccion, periodo, elegirCero } = useSeleccion();
  const man = useBackend(`mant|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchMantenimiento(periodo, s));
  const [mes, setMes] = useState<string | null>(null);
  const kp = useBackend(mes ? `kpi|${mes}` : null, (s) => fetchKpi(mes!, s));
  const kpi = !mes ? null : kp.status === 'data' ? kp.data : kp.status === 'error' ? 'error' : 'cargando';
  const ir = (d: { cero: string; linea: number | null; banco: ReturnType<typeof bancoDe> }) => {
    elegirCero(d.cero, d.banco ? { banco: d.banco } : { linea: d.linea });
    onIrPestana?.('equipos');
  };
  return (
    <>
      <MantenimientoVista
        datos={man.status === 'data' ? man.data : null}
        cargando={man.status === 'loading' || man.status === 'idle'}
        ceroGlobal={seleccion.cero}
        kpi={kpi}
        onMes={setMes}
        onIr={ir}
      />
      {man.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {man.message} {man.reintentar && <BotonReintentar onClick={man.reintentar} />}
        </p>
      )}
      {kp.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {kp.message} {kp.reintentar && <BotonReintentar onClick={kp.reintentar} />}
        </p>
      )}
    </>
  );
}
