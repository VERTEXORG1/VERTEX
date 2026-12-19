import { useEffect, useMemo, useRef, useState } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import type { RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../contracts/mantenimiento';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { BANCO_DE_GRUPO, ceroPorDefecto, consultaFia, ymColombia } from './mantenimiento/datosMant';
import type { ConsultaFia, MetricaTend, ModoFia } from './mantenimiento/datosMant';
import { CargaSap } from './mantenimiento/CargaSap';
import { CargaRepuestos } from './mantenimiento/CargaRepuestos';
import { usePermisos } from '../auth/permisos';
import { leerSesion } from '../auth/auth.service';
import { crearMant, SUBS_MANT } from './mantenimiento/mantSvg';
import { useMotores } from './motores';
import { EnFranja } from './franja';
import { Desplegable } from './desplegable';
import { useCierraAfuera } from './useCierraAfuera';
import { BotonFechas } from './BotonFechas';
import { fetchKpi, fetchMantenimiento, fetchTendencia } from './mantenimiento/mant.service';
import { useSeleccion } from './seleccion';
import './mantenimiento/mant.css';

const VACIA: RespuestaMantenimiento = { corte: '', mesCerrado: false, ceros: [], ordenes: [], repuestos: [], personal: [] };
const CLAVES = '[data-mant],[data-kmes],[data-kmodo],[data-tmet],[data-eq]';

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

const TABLEROS = [['tab', 'Órdenes'], ['sap', 'SAP contra VERTEX']] as const;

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
  /** Período (UTC) de la pestaña: lo muestra el botón de fechas */
  periodo?: PeriodoUtc | null;
  /** Elegir días en el botón de fechas de la franja (cambia el rango propio de la pestaña) */
  onRango?: (desde: string, hasta: string) => void;
  /** Recarga los datos de la pestaña (tras guardar órdenes de SAP) */
  onRecargar?: () => void;
  onIr?: (d: { cero: string; linea: number | null; banco: ReturnType<typeof bancoDe> }) => void;
}
const bancoDe = (g: string) => BANCO_DE_GRUPO[g as keyof typeof BANCO_DE_GRUPO] ?? null;

/**
 * Mantenimiento: reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 con datos de la API.
 * El HTML se genera en un useMemo con dependencias estables.
 */
export function MantenimientoVista({ datos, cargando = false, ceroGlobal = null, kpi = null, tend = null, onConsulta, mesBase = null, onIr, periodo = null, onRango, onRecargar }: Props) {
  const R = datos ?? VACIA;
  const [sub, setSub] = useState('ciclo');
  const [manual, setManual] = useState<string | null>(null);
  const [modo, setModo] = useState<ModoFia>('mes');
  const [causa, setCausa] = useState<string | null>(null);
  const [tmet, setTmet] = useState<MetricaTend>('mtbf');
  const [ordenSel, setOrdenSel] = useState<number | null>(null);
  const [vOrd, setVOrd] = useState<'tab' | 'sap'>('tab');
  const [carga, setCarga] = useState(false);
  const [cargaRep, setCargaRep] = useState(false);
  const [tablero, setTablero] = useState(false); // lista del botón «Tablero»
  const [repAb, setRepAb] = useState(false); // lista del botón «Repuestos» (ver / cargar hoja)
  useCierraAfuera(tablero, () => setTablero(false), '[data-endrop]');
  useCierraAfuera(repAb, () => setRepAb(false), '[data-endrop]');
  const [causas, setCausas] = useState<RespuestaKpi['causas']>([]);
  const permisos = usePermisos();
  const puedeCargar = permisos.editar('MANTENIMIENTO');
  const puedeCargarOrdenes = puedeCargar || permisos.cargarOrdenes;
  // Cargar hoja de repuestos: también los ingenieros de mantenimiento mecánico y eléctrico (el backend lo vuelve a verificar)
  const puedeCargarRep = puedeCargar || (leerSesion()?.rol ?? []).some((r) => r === 'ING_MANT_MECANICO' || r === 'ING_MANT_ELECTRICO');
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
  const motoresV = useMotores(); // «1M» / «2M»: rehace el HTML al llegar el dato
  const { html, cajas } = useMemo(() => {
    const M = crearMant(R, { sub, sel, kmes, mesCorte, anio, kpi, tend, modo, causa, causas, tmet, ordenSel, vOrd, cargando: cargando && !datos });
    return { html: M.vistaMant(), cajas: M.cajasFranja() };
  }, [R, sub, sel, kmes, mesCorte, anio, kpi, tend, modo, causa, causas, tmet, ordenSel, vOrd, cargando, datos, motoresV]);
  const accion = (g: HTMLElement) => {
    const d = g.dataset;
    if (d.mant) return setManual(d.mant);
    if (d.kmes != null) return setKmesSel(Number(d.kmes));
    if (d.kmodo) return setModo(d.kmodo as ModoFia);
    if (d.tmet) return setTmet(d.tmet as MetricaTend);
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
  return (
    <div ref={raiz} className={`vxMant ${sub === 'ciclo' ? '' : 'alto'}`} data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclado} role="presentation">
      <EnFranja>
        <div className="mtFranja frFila">
          <div className="mtCajas">
            <div title={`${cajas.t}${cajas.sap ? `: ${cajas.sap} vs ${cajas.vertex}` : ''}`}>
              {cajas.sap ? <b>{cajas.sap} <em>vs</em> {cajas.vertex}</b> : <i className="mtSin">Selecciona un equipo</i>}
            </div>
          </div>
          <div className="mtFecha"><BotonFechas periodo={periodo} ymAlt={mesBase} onRango={(d, h) => { setKmesSel(null); onRango?.(d, h); }} /></div>
          <div className="frSubs">
            {SUBS_MANT.map(([k, n]) => (
              k === 'ordenes' ? (
                <Desplegable key={k} abierto={tablero} onAbrir={() => { setRepAb(false); setTablero((v) => !v); }} etiqueta={n} clase={`frSub ${sub === k ? 'on' : ''}`}>
                  {puedeCargarOrdenes && <button type="button" role="menuitem" className="enIt" data-carga="1" onClick={() => { setTablero(false); setCarga(true); }}>Cargar Excel</button>}
                  {TABLEROS.map(([v, t]) => {
                    const x = sub === k && vOrd === v;
                    return <button key={v} type="button" role="menuitem" className={`enIt${x ? ' x' : ''}`} onClick={() => { setVOrd(v); setSub(k); setTablero(false); }}>{x ? '✓ ' : ''}{t}</button>;
                  })}
                </Desplegable>
              ) : k === 'rep' && puedeCargarRep ? (
                <Desplegable key={k} abierto={repAb} onAbrir={() => { setTablero(false); setRepAb((v) => !v); }} etiqueta={n} clase={`frSub ${sub === k ? 'on' : ''}`}>
                  <button type="button" role="menuitem" className={`enIt${sub === k ? ' x' : ''}`} onClick={() => { setSub(k); setRepAb(false); }}>{sub === k ? '✓ ' : ''}Ver repuestos</button>
                  <button type="button" role="menuitem" className="enIt" data-carga="1" onClick={() => { setRepAb(false); setCargaRep(true); }}>Cargar hoja de repuestos</button>
                </Desplegable>
              ) : <button key={k} type="button" className={`frSub ${sub === k ? 'on' : ''}`} onClick={() => setSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <div className="mtCuerpo" dangerouslySetInnerHTML={{ __html: html }} />
      {cargaRep && <CargaRepuestos onCerrar={() => setCargaRep(false)} onGuardado={() => onRecargar?.()} />}
      {carga && <CargaSap onCerrar={() => setCarga(false)} onGuardado={() => onRecargar?.()} />}
    </div>
  );
}

export function PantallaMantenimiento({ onIrPestana, onRango }: { onIrPestana?: (p: 'equipos') => void; onRango?: (desde: string, hasta: string) => void }) {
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
        periodo={periodo}
        onRango={onRango}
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
