import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { RespuestaBandeja, SerieCaso } from '../../contracts/bandeja';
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
import { crearBandeja, grafCaso, SUBS_BJ } from './bandeja/bandejaSvg';
import { EnFranja } from './franja';
import { SelectorMes, mesDeTab } from './recorrido';
import { diaCol, rangoMes } from './energia/datosEnergia';
import { filtrarCasos } from './bandeja/datosBandeja';
import { fetchBandeja, fetchSerieCaso } from './bandeja/bandeja.service';
import { useMotores } from './motores';
import { useSeleccion } from './seleccion';
import './bandeja/bandeja.css';

type Destino = 'equipos' | 'planta';

interface Props {
  arbol: ArbolData;
  planta?: LineaPlanta[] | null;
  equipos?: EquipoArbol[] | null;
  /** Línea elegida en el árbol (filtra la lista) */
  linea?: number | null;
  /** CERO elegido en el árbol: solo sus casos (null: todos) */
  cero?: string | null;
  /** GET /api/bandeja; null mientras carga o si falló */
  datos: RespuestaBandeja | null;
  cargando?: boolean;
  /** Serie del caso elegido: 'cargando', 'error' o la serie */
  serie?: SerieCaso | 'cargando' | 'error' | null;
  /** Avisa qué caso se está mostrando (para pedir su serie) */
  onCaso?: (id: string | null) => void;
  /** «Ver equipo →» / «Ver caja →» */
  onIr?: (destino: Destino, d: { cero?: string | null; linea?: number | null }) => void;
  /** Mes (AAAA-MM) de la pestaña y su cambio */
  ym?: string | null;
  /** Fechas (dd/mm a dd/mm) cuando el período no es un mes completo */
  texto?: string;
  onMes?: (ym: string) => void;
}

const VACIA: RespuestaBandeja = { periodo: { desde: null, hasta: null }, causas: [], casos: [], pareto: [] };
const CLAVES = '[data-toast],[data-band],[data-bjf],[data-eq],[data-caja]';

/**
 * Bandeja: reproducción fiel de la pestaña del boceto C3 («03 · Bandeja»): lista de casos con ícono por tipo,
 * caso con dibujo, gráfica de la serie real, «De la señal al costo», causa y acciones; Pendientes / Historial / Pareto.
 */
export function BandejaVista({ arbol, planta = null, equipos = null, linea = null, cero = null, datos, cargando = false, serie = null, onCaso, onIr, ym = null, texto = '', onMes }: Props) {
  const [sub, setSub] = useState('rev');
  const [bfil, setBfil] = useState<string | null>(null);
  const [band, setBand] = useState<string | null>(null);
  const [causaSel, setCausaSel] = useState<Record<string, number>>({});
  const [frecMot, setFrecMot] = useState<string | null>(null);
  const [aviso, setAviso] = useState<string | null>(null);
  const raiz = useRef<HTMLDivElement>(null);
  const ahora = useMemo(() => Date.now(), [datos]); // eslint-disable-line react-hooks/exhaustive-deps
  const D = useMemo(() => construirDatos(arbol, planta, equipos, null), [arbol, planta, equipos]);
  const R = datos ?? VACIA;
  const items = filtrarCasos(R.casos, { sub, bfil, linea, cero });
  const efectivo = sub === 'pareto' ? null : (items.find((c) => c.id === band) ?? items[0])?.id ?? null;
  useEffect(() => { onCaso?.(efectivo); }, [efectivo]); // eslint-disable-line react-hooks/exhaustive-deps
  // Al cambiar de CERO el filtro de tipo vuelve a «Todos los tipos»
  useEffect(() => { setBfil(null); }, [cero]);
  // Total del mes: todos los tipos (pendientes e historial) de la línea y el CERO elegidos; no cambia con el filtro de tipo
  const totalMes = R.casos.filter((c) => (!linea || c.linea === linea) && (!cero || c.cero === cero)).length;
  const franja = useRef<HTMLDivElement>(null);
  const mes = useMemo(() => {
    // Período que no es un mes completo (p. ej. del 1 al 15): se nombra con sus fechas, no con el mes de inicio
    if (!ym && texto) return `las fechas ${texto}`;
    const ms = R.periodo.desde ? new Date(R.periodo.desde).getTime() : ahora;
    return new Date(Number.isFinite(ms) ? ms : ahora).toLocaleDateString('es-CO', { month: 'long', timeZone: 'America/Bogota' });
  }, [R.periodo.desde, ahora, ym, texto]);
  const motores = useMotores();
  const html = useMemo(() => {
    const B = crearBandeja(D, { ...R, cargando: cargando && !datos }, { sub, bfil, linea, cero, band: efectivo, causaSel, frecMot, serie, ahora, mes });
    return B.vistaBandeja();
  }, [D, R, cargando, datos, sub, bfil, linea, cero, efectivo, causaSel, frecMot, serie, ahora, mes, motores]);

  // Port de ajustarBandeja del boceto: columnas .casog al ancho W que evita el desborde vertical; gráfica del alto del marco
  const itemEf = items.find((c) => c.id === efectivo) ?? null;
  const ajustar = useCallback(() => {
    const raizEl = raiz.current;
    const cg = raizEl?.querySelector('.casog') as HTMLElement | null;
    const e = cg?.querySelector('svg.esc') as SVGSVGElement | null;
    const mk = e?.closest('.marco') as HTMLElement | null;
    const cd = cg?.querySelector('.casod') as HTMLElement | null;
    if (!raizEl || !cg || !e || !mk || !cd || !itemEf || !cg.clientWidth) return;
    let v: HTMLElement | null = raizEl.parentElement;
    while (v && !/(auto|scroll)/.test(getComputedStyle(v).overflowY)) v = v.parentElement;
    if (!v) return;
    const orig = cd.innerHTML;
    cd.innerHTML = '';
    const vb = e.viewBox?.baseVal;
    if (!vb || !vb.height) { cd.innerHTML = orig; return; }
    const asp = vb.width / vb.height, total = cg.clientWidth - 14, minG = Math.max(300, total * 0.42);
    e.style.maxHeight = 'none';
    let W = Math.max(260, total - minG);
    cg.style.gridTemplateColumns = `${W}px minmax(0,1fr)`;
    for (let i = 0; i < 8; i++) {
      const sobra = v.scrollHeight - v.clientHeight;
      if (sobra <= 0) break;
      W = Math.max(260, W - sobra * asp - 2);
      cg.style.gridTemplateColumns = `${W}px minmax(0,1fr)`;
    }
    const w = cd.getBoundingClientRect().width, h = Math.floor(mk.getBoundingClientRect().height - 4);
    const g = serie === 'cargando' ? '' : grafCaso(itemEf, serie && typeof serie === 'object' ? serie : null, Math.max(240, Math.round((520 * h) / Math.max(1, w))));
    if (!g) { cd.innerHTML = orig; return; }
    cd.innerHTML = g;
    const gr = cd.querySelector('svg');
    if (gr) { gr.style.height = `${h}px`; gr.style.width = '100%'; }
  }, [itemEf, serie]);
  useLayoutEffect(() => { ajustar(); }, [ajustar, html]);
  useEffect(() => {
    let t: ReturnType<typeof setTimeout>;
    const alRedim = () => { clearTimeout(t); t = setTimeout(ajustar, 150); };
    window.addEventListener('resize', alRedim);
    return () => { clearTimeout(t); window.removeEventListener('resize', alRedim); };
  }, [ajustar]);

  // El recuadro no pasa del ancho de los tres botones de tipo; Pendientes/Historial/Pareto terminan en el borde derecho de la columna derecha
  const alinear = useCallback(() => {
    const f = franja.current, r = raiz.current;
    if (!f || !r) return;
    const seg = r.querySelector('.seg') as HTMLElement | null, an = f.querySelector('.bjAnom') as HTMLElement | null;
    if (an) an.style.maxWidth = seg ? Math.round(seg.getBoundingClientRect().width) + 'px' : '';
    const dcha = r.querySelector('.bjgrid > :last-child') as HTMLElement | null;
    let borde = dcha ? dcha.getBoundingClientRect().right : r.getBoundingClientRect().right - parseFloat(getComputedStyle(r).paddingRight || '0');
    f.style.paddingRight = '0px';
    const fr = f.getBoundingClientRect().right;
    if (borde > 0 && fr > 0) f.style.paddingRight = Math.max(0, Math.round(fr - borde)) + 'px';
  }, []);
  useLayoutEffect(() => { alinear(); }, [alinear, html, sub, totalMes]);
  useEffect(() => {
    window.addEventListener('resize', alinear);
    return () => window.removeEventListener('resize', alinear);
  }, [alinear]);

  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);

  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as HTMLElement).closest(CLAVES) as HTMLElement | null;
    if (!g) return;
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.bjf != null) return setBfil((a) => (d.bjf === '' || a === d.bjf ? null : d.bjf!));
    if (d.band) return setBand(d.band);
    if (d.eq) {
      const c = R.casos.find((x) => x.id === efectivo);
      return onIr?.('equipos', { cero: d.eq, linea: c?.linea ?? null });
    }
    if (d.caja != null) {
      const c = R.casos.find((x) => x.id === efectivo);
      return onIr?.('planta', { linea: c?.linea ?? null });
    }
  };
  // «change» nativo: los <select> del HTML del boceto no son nodos de React
  useEffect(() => {
    const el = raiz.current;
    if (!el) return;
    const alCambiar = (ev: Event) => {
      const t = ev.target as HTMLSelectElement;
      if (t.id === 'selCausa' && efectivo) {
        const v = Number(t.value);
        setCausaSel((m) => {
          const n = { ...m };
          if (v) n[efectivo] = v;
          else delete n[efectivo];
          return n;
        });
      } else if (t.id === 'frecMot') setFrecMot(t.value);
    };
    el.addEventListener('change', alCambiar);
    return () => el.removeEventListener('change', alCambiar);
  }, [efectivo]);

  return (
    <div ref={raiz} className="vxBandeja" data-testid="pestana-contenido" onClick={alClic} role="presentation">
      <EnFranja>
        <div className="bjFranja" ref={franja}>
          <div className="bjAnom" title={`Número de anomalías en el mes: ${totalMes}`}>
            <b>{totalMes.toLocaleString('es-CO')}</b><span>{totalMes === 1 ? 'anomalía' : 'anomalías'}</span><SelectorMes ym={ym} texto={texto} onMes={onMes} />
          </div>
          <div className="subs">
            {SUBS_BJ.map(([k, n]) => (
              <button key={k} type="button" className={`subc ${sub === k ? 'on' : ''}`} onClick={() => setSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

export function BandejaC3({ arbol, onIrPestana, onRango }: { arbol: ArbolData; onIrPestana?: (p: Destino) => void; onRango?: (desde: string, hasta: string) => void }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, periodo, elegirCero, irA } = useSeleccion();
  const cero = seleccion.cero;
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const eq = useBackend('equipos-c3', (s) => fetchEquipos(s));
  const lin = seleccion.linea;
  const ban = useBackend(`bandeja|${lin ?? ''}|${cero ?? ''}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchBandeja(lin, periodo, s, cero));
  const [caso, setCaso] = useState<string | null>(null);
  const ser = useBackend(caso ? `serie|${caso}` : null, (s) => fetchSerieCaso(caso!, s));
  const serie = !caso ? null : ser.status === 'data' ? ser.data : ser.status === 'error' ? 'error' : 'cargando';
  const ir = (destino: Destino, d: { cero?: string | null; linea?: number | null }) => {
    if (destino === 'equipos' && d.cero) elegirCero(d.cero, { linea: d.linea ?? null });
    else irA({ linea: d.linea ?? null });
    onIrPestana?.(destino);
  };
  return (
    <>
      <BandejaVista
        arbol={arbol}
        planta={planta.status === 'data' ? planta.data : null}
        equipos={eq.status === 'data' ? eq.data : null}
        linea={lin}
        cero={cero}
        datos={ban.status === 'data' ? ban.data : null}
        cargando={ban.status === 'loading' || ban.status === 'idle'}
        serie={serie}
        onCaso={setCaso}
        onIr={ir}
        ym={mesDeTab(periodo).ym}
        texto={mesDeTab(periodo).texto}
        onMes={(m) => { const g = rangoMes(m, diaCol(Date.now())); onRango?.(g.desde, g.hasta); }}
      />
      {ban.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {ban.message} {ban.reintentar && <BotonReintentar onClick={ban.reintentar} />}
        </p>
      )}
    </>
  );
}
