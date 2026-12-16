import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../contracts/mantenimiento';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { BANCO_DE_GRUPO, ceroPorDefecto, claveMes, consultaFia, ymColombia } from './mantenimiento/datosMant';
import type { ConsultaFia, MetricaTend, ModoFia } from './mantenimiento/datosMant';
import { CargaSap } from './mantenimiento/CargaSap';
import { leerSesion } from '../auth/auth.service';
import { crearMant, SUBS_MANT } from './mantenimiento/mantSvg';
import { useMotores } from './motores';
import { EnFranja } from './franja';
import { SelectorMes, mesDeTab } from './recorrido';
import { fetchKpi, fetchMantenimiento, fetchTendencia } from './mantenimiento/mant.service';
import { useSeleccion } from './seleccion';
import { diaCol, rangoMes } from './energia/datosEnergia';
import './mantenimiento/mant.css';

const VACIA: RespuestaMantenimiento = { corte: '', mesCerrado: false, ceros: [], ordenes: [], repuestos: [], personal: [] };
const CLAVES = '[data-mant],[data-kmes],[data-kmodo],[data-tmet],[data-vord],[data-carga],[data-eq]';
const ROLES_CARGA = ['ADMINISTRADOR', 'ING_MANTENIMIENTO'];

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
  /** Fiabilidad del rango que la vista pide con `onConsulta`; null mientras no hay que pedirla */
  kpi?: RespuestaKpi | 'cargando' | 'error' | null;
  tend?: RespuestaTendencia | 'cargando' | 'error' | null;
  /** La vista dice qué rango, tipo de falla y tendencia necesita; quien la usa los pide */
  onConsulta?: (c: ConsultaFia) => void;
  /** Mes (AAAA-MM) que contiene el final del período de la pestaña: el mes que se muestra al abrir */
  mesBase?: string | null;
  /** Mes (AAAA-MM) de la pestaña; sin él se toma el del corte */
  ym?: string | null;
  /** Fechas (dd/mm a dd/mm) cuando el período no es un mes completo */
  texto?: string;
  /** Elegir mes en el recuadro de la franja (cambia el rango propio de la pestaña) */
  onElegirMes?: (ym: string) => void;
  /** Recarga los datos de la pestaña (tras guardar órdenes de SAP) */
  onRecargar?: () => void;
  onIr?: (d: { cero: string; linea: number | null; banco: ReturnType<typeof bancoDe> }) => void;
}
const bancoDe = (g: string) => BANCO_DE_GRUPO[g as keyof typeof BANCO_DE_GRUPO] ?? null;

/**
 * Mantenimiento: reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 con datos de la API.
 * El HTML se genera en un useMemo con dependencias estables.
 */
export function MantenimientoVista({ datos, cargando = false, ceroGlobal = null, kpi = null, tend = null, onConsulta, mesBase = null, onIr, ym = null, texto = '', onElegirMes, onRecargar }: Props) {
  const R = datos ?? VACIA;
  const [sub, setSub] = useState('ciclo');
  const [manual, setManual] = useState<string | null>(null);
  const [modo, setModo] = useState<ModoFia>('mes');
  const [causa, setCausa] = useState<string | null>(null);
  const [tmet, setTmet] = useState<MetricaTend>('mtbf');
  const [ordenSel, setOrdenSel] = useState<number | null>(null);
  const [vOrd, setVOrd] = useState<'tab' | 'sap'>('tab');
  const [carga, setCarga] = useState(false);
  const [causas, setCausas] = useState<RespuestaKpi['causas']>([]);
  const puedeCargar = useMemo(() => !!leerSesion()?.rol.some((r) => ROLES_CARGA.includes(r)), []);
  const mesCorte = useMemo(() => mesDelCorte(R.corte), [R.corte]);
  const [kmesSel, setKmesSel] = useState<number | null>(null);
  const anio = useMemo(() => (mesBase ? Number(mesBase.slice(0, 4)) : anioDelCorte(R.corte)), [mesBase, R.corte]);
  const mBase = mesBase ? Number(mesBase.slice(5, 7)) : 0;
  const kmes = kmesSel ?? (mBase >= 7 && mBase <= 12 ? mBase - 7 : mesCorte >= 0 ? mesCorte : 5);
  useEffect(() => { setManual(null); }, [ceroGlobal]);
  useEffect(() => { setKmesSel(null); }, [mesBase]);
  const sel = useMemo(() => (manual && R.ceros.some((c) => c.cero === manual) ? manual : ceroPorDefecto(R.ceros, ceroGlobal)), [manual, R.ceros, ceroGlobal]);
  useEffect(() => { setOrdenSel(null); }, [sel]);
  const cSel = useMemo(() => R.ceros.find((c) => c.cero === sel) ?? null, [R.ceros, sel]);
  // Lo que se pide al servidor no espera al mantenimiento: sale del período de la pestaña
  const consulta = useMemo(() => consultaFia(modo, kmes, anio, causa, cSel?.vertexInicio ?? null, R.corte), [modo, kmes, anio, causa, cSel, R.corte]);
  const claveConsulta = JSON.stringify(consulta);
  useEffect(() => { onConsulta?.(consulta); }, [claveConsulta]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (kpi && kpi !== 'cargando' && kpi !== 'error') setCausas(kpi.causas); }, [kpi]);
  // Con fechas parciales no se inventa un mes: el selector muestra las fechas
  const ymSel = ym ?? (texto ? null : mesCorte >= 0 ? claveMes(mesCorte, anio) : null);
  const motoresV = useMotores(); // «1M» / «2M»: rehace el HTML al llegar el dato
  const { html, cajas } = useMemo(() => {
    const M = crearMant(R, { sub, sel, kmes, mesCorte, anio, kpi, tend, modo, causa, causas, tmet, ordenSel, vOrd, puedeCargar, cargando: cargando && !datos });
    return { html: M.vistaMant(), cajas: M.cajasFranja() };
  }, [R, sub, sel, kmes, mesCorte, anio, kpi, tend, modo, causa, causas, tmet, ordenSel, vOrd, puedeCargar, cargando, datos, motoresV]);
  const accion = (g: HTMLElement) => {
    const d = g.dataset;
    if (d.mant) return setManual(d.mant);
    if (d.kmes != null) return setKmesSel(Number(d.kmes));
    if (d.kmodo) return setModo(d.kmodo as ModoFia);
    if (d.tmet) return setTmet(d.tmet as MetricaTend);
    if (d.vord) return setVOrd(d.vord as 'tab' | 'sap');
    if (d.carga) return setCarga(true);
    if (d.eq) {
      const c = R.ceros.find((x) => x.cero === d.eq);
      onIr?.({ cero: d.eq, linea: c?.linea ?? null, banco: c ? bancoDe(c.grupo) : null });
    }
  };
  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as HTMLElement).closest(CLAVES) as HTMLElement | null;
    if (!g || (g as HTMLButtonElement).disabled) return;
    accion(g);
  };
  const alTeclado = (ev: React.KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const g = (ev.target as HTMLElement).closest('[data-eq]') as HTMLElement | null;
    if (!g) return;
    ev.preventDefault();
    accion(g);
  };
  const raiz = useRef<HTMLDivElement>(null);
  // Evento nativo: React no entrega el onChange de un <select> que entra como HTML
  useEffect(() => {
    const el = raiz.current;
    if (!el) return;
    const alCambiar = (ev: Event) => {
      const t = ev.target as HTMLSelectElement;
      if (t.dataset.sel === 'causa') setCausa(t.value || null);
      else if (t.dataset.sel === 'orden') setOrdenSel(Number(t.value));
    };
    el.addEventListener('change', alCambiar);
    return () => el.removeEventListener('change', alCambiar);
  }, []);
  // Ancho de las 3 cajas de la franja = ancho de la primera columna del cuerpo (mapa de CEROS); sin ella, 1,8/2,8 del ancho útil menos el espacio entre columnas
  const [anchoCajas, setAnchoCajas] = useState<number | null>(null);
  const franjaSubs = useRef<HTMLDivElement>(null);
  const medir = useCallback(() => {
    const el = raiz.current;
    if (!el) return;
    const col = el.querySelector('.grid2 > :first-child') as HTMLElement | null;
    let w = col?.getBoundingClientRect().width ?? 0;
    if (!w) {
      const cs = getComputedStyle(el);
      const util = el.clientWidth - parseFloat(cs.paddingLeft || '0') - parseFloat(cs.paddingRight || '0');
      w = util > 0 ? ((util - 16) * 1.8) / 2.8 : 0;
    }
    // El recuadro toma el ancho de su contenido, sin pasar de la primera columna (mapa de CEROS)
    setAnchoCajas(w > 0 ? Math.round(w) : null);
    // Los tres botones se reparten exactamente el ancho del contenedor «calendario SAP contra horas reales» (segunda columna)
    const sb = franjaSubs.current, der = el.querySelector('.grid2 > :nth-child(2)') as HTMLElement | null;
    if (sb && der) {
      sb.style.marginLeft = '0';
      const r = der.getBoundingClientRect();
      sb.style.marginLeft = Math.max(0, r.left - sb.getBoundingClientRect().left) + 'px';
      sb.style.width = r.width + 'px';
    }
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
    <div ref={raiz} className="vxMant" data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclado} role="presentation">
      <EnFranja>
        <div className="mtFranja">
          <div className="mtCajas" style={anchoCajas ? { maxWidth: anchoCajas } : undefined}>
            <div title={`${cajas.t}${cajas.sap ? `: ${cajas.sap} · ${cajas.vertex}` : ''}`}>
              <small>{cajas.t}</small>
              {cajas.sap ? <><b>{cajas.sap}</b><b>{cajas.vertex}</b></> : <i className="mtSin">Selecciona un equipo</i>}
              <div className="mtMes"><SelectorMes ym={ymSel} texto={texto} onMes={(m) => { setKmesSel(null); onElegirMes?.(m); }} /></div>
            </div>
          </div>
          <div className="mtSubs" ref={franjaSubs}>
            {SUBS_MANT.map(([k, n]) => (
              <button key={k} type="button" className={`subc ${sub === k ? 'on' : ''}`} onClick={() => setSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <div dangerouslySetInnerHTML={{ __html: html }} />
      {carga && <CargaSap onCerrar={() => setCarga(false)} onGuardado={() => onRecargar?.()} />}
    </div>
  );
}

export function MantenimientoC3({ onIrPestana, onRango }: { onIrPestana?: (p: 'equipos') => void; onRango?: (desde: string, hasta: string) => void }) {
  const { seleccion, periodo, elegirCero } = useSeleccion();
  const [refresco, setRefresco] = useState(0);
  const man = useBackend(`mant|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchMantenimiento(periodo, s), refresco);
  const [consulta, setConsulta] = useState<ConsultaFia | null>(null);
  const q = consulta?.kpi ?? null;
  const kp = useBackend(q ? `kpi|${q.desde}|${q.hasta}|${q.causa ?? ''}` : null, (s) => fetchKpi(q!.desde, q!.hasta, q!.causa, s));
  const tn = consulta?.tend ?? null;
  // La tendencia (6 meses) espera a que la pestaña haya cargado, para no frenar la entrada
  const tp = useBackend(tn && (man.status === 'data' || man.status === 'error') ? `tend|${tn.hasta}|${tn.causa ?? ''}` : null, (s) => fetchTendencia(tn!.hasta, tn!.causa, s));
  const kpi = !q ? null : kp.status === 'data' ? kp.data : kp.status === 'error' ? 'error' : 'cargando';
  const tend = !tn ? null : tp.status === 'data' ? tp.data : tp.status === 'error' ? 'error' : 'cargando';
  // Mes que contiene el final del período (final − 1 ms, hora de Colombia); sin período, el de hoy
  const mesBase = useMemo(() => ymColombia(periodo ? Date.parse(periodo.hasta) - 1 : Date.now()), [periodo]);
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
        tend={tend}
        onConsulta={setConsulta}
        mesBase={mesBase}
        onRecargar={() => setRefresco((n) => n + 1)}
        ym={mesDeTab(periodo).ym}
        texto={mesDeTab(periodo).texto}
        onElegirMes={(m) => { const g = rangoMes(m, diaCol(Date.now())); onRango?.(g.desde, g.hasta); }}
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
      {tp.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {tp.message} {tp.reintentar && <BotonReintentar onClick={tp.reintentar} />}
        </p>
      )}
    </>
  );
}
