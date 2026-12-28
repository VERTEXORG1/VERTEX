import type { ReactNode } from 'react';
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { GestionarCaso, RespuestaBandeja, RespuestaGestionar, SerieCaso } from '../../contracts/bandeja';
import { DEMO_MODE } from '../../shared/api';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { fetchEquipos } from '../dashboard/equipos.service';
import type { EquipoArbol } from '../dashboard/equipos.service';
import { useBackend } from '../dashboard/useBackend';
import { leerPlanta } from '../consola/planta.service';
import type { LineaPlanta } from '../consola/planta.types';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { usePermisos } from '../auth/permisos';
import { construirDatos } from './planta/datosPlanta';
import { DEFS_PLANTA } from './planta/plantaSvg';
import { crearBandeja, grafCaso, SUBS_BJ } from './bandeja/bandejaSvg';
import { EnFranja } from './franja';
import { mesDeTab } from './recorrido';
import { CajaEquipo } from './CajaEquipo';
import { contarCasos, filtrarCasos } from './bandeja/datosBandeja';
import { fetchBandeja, fetchSerieCaso, gestionarCaso } from './bandeja/bandeja.service';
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
  /** Error al leer la Bandeja: se muestra en lugar de «No hay anomalías» */
  error?: string | null;
  /** Serie del caso elegido: 'cargando', 'error' o la serie */
  serie?: SerieCaso | 'cargando' | 'error' | null;
  /** Avisa qué caso se está mostrando (para pedir su serie) */
  onCaso?: (id: string | null) => void;
  /** «Ver equipo →» / «Ver caja →» */
  onIr?: (destino: Destino, d: { cero?: string | null; linea?: number | null }) => void;
  /** Fechas (dd/mm a dd/mm) cuando el período no es un mes completo */
  texto?: string;
  /** Contenedor de fechas › línea › equipo de la franja (CajaEquipo); sin él (pruebas) no se dibuja */
  caja?: ReactNode;
  /** Cómo se nombra el equipo elegido en los textos (p. ej. «Tramo 3»); por defecto, el código del CERO */
  nombreEq?: string | null;
  /** Clic en el fondo vacío: quita el equipo elegido (la línea se queda) */
  onQuitarEquipo?: () => void;
  /** Si el usuario puede guardar (por defecto según su rol) */
  puedeGuardar?: boolean;
  /** Guarda la gestión del caso (por defecto POST /api/bandeja/caso/:id/gestionar) */
  guardar?: (id: string, cuerpo: GestionarCaso) => Promise<RespuestaGestionar>;
  /** Tras guardar bien: volver a consultar la Bandeja */
  onGuardado?: () => void;
}

type Borrador = { motivo?: string; nota?: string; destino?: string; notaAnot?: string };
type FormCaso = 'DESCARTAR' | 'REVISION' | 'ASIGNAR';

const CELULAR = '(max-width:767px), (orientation:landscape) and (max-height:500px)';
const VACIA: RespuestaBandeja = { periodo: { desde: null, hasta: null }, causas: [], casos: [], pareto: [], verCostos: false };
const CLAVES = '[data-toast],[data-bjamp],[data-bjflotx],[data-bjflot],[data-bjg],[data-band],[data-bjf],[data-eq],[data-caja]';

/**
 * Bandeja: reproducción fiel de la pestaña del boceto C3 («03 · Bandeja»): lista de casos con ícono por tipo,
 * caso con dibujo, gráfica de la serie real, «De la señal al costo», causa y acciones; Pendientes / Historial / Pareto.
 */
export function BandejaVista({ arbol, planta = null, equipos = null, linea = null, cero = null, datos, cargando = false, error = null, serie = null, onCaso, onIr, texto = '', caja = null, nombreEq = null, onQuitarEquipo, puedeGuardar, guardar = gestionarCaso, onGuardado }: Props) {
  const permisos = usePermisos();
  // En demo se muestran los botones, pero no se llama al servidor
  const puede = puedeGuardar ?? (DEMO_MODE || permisos.editar('BANDEJA'));
  const [sub] = useState('anom');
  const [form, setForm] = useState<FormCaso | null>(null);
  const [corrigiendo, setCorrigiendo] = useState<string | null>(null);
  const [guardando, setGuardando] = useState(false);
  const [errGuardar, setErrGuardar] = useState<string | null>(null);
  const borrador = useRef<Borrador>({});
  const enCurso = useRef(false);
  const [bfilE, setBfil] = useState<string | null>(null);
  const bfil = bfilE;
  const [band, setBand] = useState<string | null>(null);
  /** Ventana flotante de la causa: caso y posición (fija, junto a su «por revisar») */
  const [flot, setFlot] = useState<{ id: string; x: number; y: number } | null>(null);
  /** Historial de cerradas ampliado a todo el caso */
  const [ampliado, setAmpliado] = useState(false);
  useEffect(() => {
    if (!ampliado) return;
    const tecla = (ev: KeyboardEvent) => { if (ev.key === 'Escape') setAmpliado(false); };
    document.addEventListener('keydown', tecla);
    return () => document.removeEventListener('keydown', tecla);
  }, [ampliado]);
  const [causaSel, setCausaSel] = useState<Record<string, number>>({});
  const [aviso, setAviso] = useState<string | null>(null);
  const raiz = useRef<HTMLDivElement>(null);
  const ahora = useMemo(() => Date.now(), [datos]); // eslint-disable-line react-hooks/exhaustive-deps
  const D = useMemo(() => construirDatos(arbol, planta, equipos, null), [arbol, planta, equipos]);
  const R = datos ?? VACIA;
  const items = filtrarCasos(R.casos, { sub, bfil, linea, cero });
  const efectivo = (items.find((c) => c.id === band) ?? items[0])?.id ?? null;
  const cn = contarCasos(R.casos, { sub, linea, cero });
  useEffect(() => { onCaso?.(efectivo); }, [efectivo]); // eslint-disable-line react-hooks/exhaustive-deps
  // Al cambiar de equipo el filtro de tipo vuelve a «Todos los tipos»
  useEffect(() => { setBfil(null); }, [cero]);
  const ceros = useMemo(() => Object.keys(D.CEROS).sort(), [D]);
  // Al cambiar de caso o de subpestaña se cierra el formulario y se limpia lo escrito
  useEffect(() => { setForm(null); setCorrigiendo(null); setErrGuardar(null); borrador.current = {}; }, [efectivo, sub]);
  const franja = useRef<HTMLDivElement>(null);
  const mes = useMemo(() => {
    // Período que no es un mes completo (p. ej. del 1 al 15): se nombra con sus fechas, no con el mes de inicio
    if (texto) return `las fechas ${texto}`;
    const ms = R.periodo.desde ? new Date(R.periodo.desde).getTime() : ahora;
    return new Date(Number.isFinite(ms) ? ms : ahora).toLocaleDateString('es-CO', { month: 'long', timeZone: 'America/Bogota' });
  }, [R.periodo.desde, ahora, texto]);
  const motores = useMotores();
  const html = useMemo(() => {
    const B = crearBandeja(D, { ...R, cargando: cargando && !datos, error: datos ? null : error }, { sub, bfil, linea, cero, nombreEq, band: efectivo, causaSel, serie, ahora, mes, form, corrigiendo, guardando, errGuardar, puede, ceros, borrador: borrador.current, flot, ampliado });
    return B.vistaBandeja();
  }, [D, R, cargando, error, datos, sub, bfil, linea, cero, nombreEq, efectivo, causaSel, serie, ahora, mes, motores, form, corrigiendo, guardando, errGuardar, puede, ceros, flot, ampliado]);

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
    // Celular (una columna, lo fija el CSS): sin ajuste de columnas, la gráfica con alto propio
    if (window.matchMedia?.(CELULAR).matches) {
      cg.style.gridTemplateColumns = '';
      e.style.maxHeight = '';
      const ancho = cd.getBoundingClientRect().width;
      const gc = serie === 'cargando' ? '' : grafCaso(itemEf, serie && typeof serie === 'object' ? serie : null, Math.max(240, Math.round((520 * 260) / Math.max(1, ancho))));
      if (!gc) return;
      cd.innerHTML = gc;
      const s = cd.querySelector('svg');
      if (s) { s.style.height = '260px'; s.style.width = '100%'; }
      return;
    }
    const orig = cd.innerHTML;
    cd.innerHTML = '';
    const vb = e.viewBox?.baseVal;
    if (!vb || !vb.height) { cd.innerHTML = orig; return; }
    // Sin barra de scroll mientras se mide: al aparecer quita ancho, parte los botones en dos renglones y el tanque se encoge de más
    const antes = v.style.overflowY;
    v.style.overflowY = 'hidden';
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
    v.style.overflowY = antes;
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

  // Una sola fila: Todos/Advertencias/Paros sobre la lista (su ancho); Anomalías termina en el borde derecho del detalle
  const alinear = useCallback(() => {
    const f = franja.current, r = raiz.current;
    if (!f || !r) return;
    if (window.matchMedia?.(CELULAR).matches) {
      const grupo = f.querySelector('.bjFilG') as HTMLElement | null;
      if (grupo) grupo.style.width = '';
      f.style.paddingRight = '';
      return;
    }
    const dcha = r.querySelector('.bjgrid > .lcol') as HTMLElement | null;
    // Todos/Advertencias/Paros: el mismo ancho del contenedor de las alarmas
    const g = f.querySelector('.bjFilG') as HTMLElement | null;
    if (g) g.style.width = dcha ? `${Math.round(dcha.getBoundingClientRect().width)}px` : '';
    let borde = dcha ? dcha.getBoundingClientRect().right : r.getBoundingClientRect().right - parseFloat(getComputedStyle(r).paddingRight || '0');
    f.style.paddingRight = '0px';
    const fr = f.getBoundingClientRect().right;
    if (borde > 0 && fr > 0) f.style.paddingRight = Math.max(0, Math.round(fr - borde)) + 'px';
  }, []);
  useLayoutEffect(() => { alinear(); }, [alinear, html, sub]);
  useEffect(() => {
    window.addEventListener('resize', alinear);
    return () => window.removeEventListener('resize', alinear);
  }, [alinear]);

  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);

  const cerrarFlot = useCallback(() => { setFlot(null); setForm(null); setErrGuardar(null); borrador.current = {}; }, []);
  // La ventana flotante se cierra con Esc o con un clic fuera de ella
  useEffect(() => {
    if (!flot) return;
    const fuera = (ev: MouseEvent) => { const t = ev.target as HTMLElement; if (!t.closest?.('.bjFlot') && !t.closest?.('[data-bjflot]')) cerrarFlot(); };
    const tecla = (ev: KeyboardEvent) => { if (ev.key === 'Escape') cerrarFlot(); };
    document.addEventListener('mousedown', fuera);
    document.addEventListener('keydown', tecla);
    return () => { document.removeEventListener('mousedown', fuera); document.removeEventListener('keydown', tecla); };
  }, [flot, cerrarFlot]);
  const cerrarForm = () => { setForm(null); setCorrigiendo(null); setErrGuardar(null); borrador.current = {}; };
  const accion = (a: string) => {
    if (enCurso.current) return;
    const it = items.find((c) => c.id === efectivo);
    if (!it) return;
    if (a === 'cancelar') return cerrarForm();
    if (a === 'corregir') { setErrGuardar(null); return setCorrigiendo(it.id); }
    if (a === 'descartar' || a === 'revision' || a === 'asignar') { borrador.current = {}; setErrGuardar(null); return setForm(a.toUpperCase() as FormCaso); }
    const b = borrador.current;
    let cuerpo: GestionarCaso;
    if (a === 'anotar') {
      const causaId = causaSel[it.id] ?? it.causaId ?? it.causaSugeridaId ?? null;
      if (causaId == null) return mostrarAviso('Elige una causa');
      cuerpo = causaId === -1 ? { accion: 'DESCARTAR', nota: 'Descartada desde la Bandeja' } : { accion: 'ANOTAR', causaId };
      if (b.notaAnot?.trim()) cuerpo.nota = b.notaAnot.trim();
    } else if (form === 'DESCARTAR') {
      const motivo = (b.motivo ?? '').trim();
      if (motivo.length < 10) return mostrarAviso('El motivo debe tener al menos 10 caracteres');
      cuerpo = { accion: 'DESCARTAR', nota: motivo };
    } else if (form === 'ASIGNAR') {
      if (!b.destino) return mostrarAviso('Elige el CERO destino');
      cuerpo = { accion: 'ASIGNAR', ceroDestino: b.destino };
    } else if (form === 'REVISION') {
      cuerpo = { accion: 'REVISION' };
      if (b.nota?.trim()) cuerpo.nota = b.nota.trim();
    } else return;
    if (DEMO_MODE) return mostrarAviso('Es una demostración: no se guarda');
    if (it.ultimaLectura) cuerpo.hasta = it.ultimaLectura;
    enCurso.current = true;
    setGuardando(true);
    setErrGuardar(null);
    guardar(it.id, cuerpo).then(() => {
      setCausaSel((m) => { const n = { ...m }; delete n[it.id]; return n; });
      cerrarForm();
      setFlot(null);
      mostrarAviso('Guardado');
      onGuardado?.();
    }, (e: unknown) => {
      setErrGuardar(e instanceof Error && e.message ? e.message : 'No se pudo guardar el caso');
    }).finally(() => { enCurso.current = false; setGuardando(false); });
  };
  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const t = ev.target as HTMLElement;
    const g = t.closest(CLAVES) as HTMLElement | null;
    if (!g) {
      // Fondo vacío (la raíz, el cuerpo o la rejilla, no lo de adentro) sin formulario abierto: quita el equipo
      if (!form && !corrigiendo && (t === ev.currentTarget || t.classList.contains('bjCuerpo') || t.classList.contains('bjgrid'))) onQuitarEquipo?.();
      return;
    }
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.bjflotx) return cerrarFlot();
    if (d.bjamp) return setAmpliado((a) => !a);
    if (d.bjflot) {
      // A la izquierda del «por revisar», sin salirse de la ventana
      const r = g.getBoundingClientRect(), ancho = 420;
      setForm(null); setErrGuardar(null); borrador.current = {};
      setBand(d.bjflot);
      return setFlot({ id: d.bjflot, x: Math.max(8, Math.round(r.left - ancho - 12)), y: Math.max(8, Math.min(Math.round(r.top - 8), window.innerHeight - 180)) });
    }
    if (d.bjg) return accion(d.bjg);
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
        // «Descartar» es una opción más: se guarda con el disquete (-1 = descartar)
        const v = t.value === 'descartar' ? -1 : Number(t.value);
        setCausaSel((m) => {
          const n = { ...m };
          if (v) n[efectivo] = v;
          else delete n[efectivo];
          return n;
        });
      }
    };
    // Lo escrito en los campos del formulario se guarda aparte (sin repintar, para no perder el foco)
    const alEscribir = (ev: Event) => {
      const t = ev.target as HTMLInputElement;
      const k = ({ bjMotivo: 'motivo', bjNota: 'nota', bjDestino: 'destino', bjNotaAnot: 'notaAnot' } as Record<string, keyof Borrador>)[t.id];
      if (k) borrador.current[k] = t.value;
    };
    el.addEventListener('change', alCambiar);
    el.addEventListener('input', alEscribir);
    el.addEventListener('change', alEscribir);
    return () => { el.removeEventListener('change', alCambiar); el.removeEventListener('input', alEscribir); el.removeEventListener('change', alEscribir); };
  }, [efectivo, items]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <div ref={raiz} className="vxBandeja" data-testid="pestana-contenido" onClick={alClic} onKeyDown={(e) => { if (e.key === 'Escape' && (form || corrigiendo) && !enCurso.current) cerrarForm(); }} role="presentation">
      <EnFranja>
        <div className="bjFranja frFila" ref={franja}>
          {caja && <div className="bjCaja">{caja}</div>}
          <div className="frSubs">
            {SUBS_BJ.map(([k, n]) => (
              <button key={k} type="button" className={`frSub ${sub === k ? 'on' : ''}`}>{n}</button>
            ))}
            <span className="bjFilG" aria-label="Filtro por tipo">
            {([['', `Todos · ${cn.todos}`], ['adv', `Advertencias · ${cn.adv}`], ['paro', `Paros · ${cn.paro}`]] as const).map(([k, n]) => (
              <button key={`f${k}`} type="button" className={`frSub bjFil ${sub !== 'hist' && (bfil ?? '') === k ? 'on' : ''}`} disabled={sub === 'hist'} data-bjf={k}
                title={sub === 'hist' ? 'Solo lectura en Historial' : undefined}>{n}</button>
            ))}
            </span>
          </div>
        </div>
      </EnFranja>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div className="bjCuerpo" dangerouslySetInnerHTML={{ __html: html }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

/** Sin código de equipo el tramo no casa con ningún caso: lista vacía, no la de toda la línea */
const SIN_CODIGO = 'SIN-CODIGO';

export function PantallaBandeja({ arbol, onIrPestana }: { arbol: ArbolData; onIrPestana?: (p: Destino) => void; /** Sin uso: el cambio de fechas lo hace CajaEquipo */ onRango?: (desde: string, hasta: string) => void }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, periodo, elegirCero, elegirTramo, irA } = useSeleccion();
  const lin = seleccion.linea;
  const tramo = seleccion.tramo;
  // El motor de un tramo es un equipo MT-xxx: sus anomalías traen ese código como «cero»
  const codTramo = tramo ? arbol.lineas.find((l) => l.numero === lin)?.tramos.find((t) => t.numero === tramo)?.equipo_codigo ?? null : null;
  const cero = tramo ? codTramo ?? SIN_CODIGO : seleccion.cero;
  const planta = useBackend(admin ? 'planta-pantallas' : null, () => leerPlanta());
  const eq = useBackend('equipos-pantallas', (s) => fetchEquipos(s));
  const [refresco, setRefresco] = useState(0);
  const ban = useBackend(`bandeja|${lin ?? ''}|${cero ?? ''}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchBandeja(lin, periodo, s, cero), refresco);
  const [caso, setCaso] = useState<string | null>(null);
  const ser = useBackend(caso ? `serie|${caso}` : null, (s) => fetchSerieCaso(caso!, s));
  const serie = !caso ? null : ser.status === 'data' ? ser.data : ser.status === 'error' ? 'error' : 'cargando';
  const ir = (destino: Destino, d: { cero?: string | null; linea?: number | null }) => {
    if (destino === 'equipos' && d.cero) {
      // Un MT-xxx es un tramo: se busca en el árbol; si no está, se trata como CERO
      const l = arbol.lineas.find((x) => x.tramos.some((t) => t.equipo_codigo === d.cero));
      const t = l?.tramos.find((x) => x.equipo_codigo === d.cero);
      if (l && t) elegirTramo(t.numero, l.numero);
      else elegirCero(d.cero, { linea: d.linea ?? null });
    } else irA({ linea: d.linea ?? null });
    onIrPestana?.(destino);
  };
  const quitarEquipo = () => { if (tramo) elegirTramo(null); else if (seleccion.cero) elegirCero(null); };
  return (
    <>
      <BandejaVista
        arbol={arbol}
        planta={planta.status === 'data' ? planta.data : null}
        equipos={eq.status === 'data' ? eq.data : null}
        linea={lin}
        cero={cero}
        nombreEq={tramo ? `Tramo ${tramo}` : null}
        datos={ban.status === 'data' ? ban.data : null}
        cargando={ban.status === 'loading' || ban.status === 'idle'}
        error={ban.status === 'error' ? ban.message : null}
        serie={serie}
        onGuardado={() => setRefresco((n) => n + 1)}
        onCaso={setCaso}
        onIr={ir}
        texto={mesDeTab(periodo).ym ? '' : mesDeTab(periodo).texto}
        caja={<CajaEquipo arbol={arbol} sinAuto permiteLargo />}
        onQuitarEquipo={quitarEquipo}
      />
      {ban.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {ban.message} {ban.reintentar && <BotonReintentar onClick={ban.reintentar} />}
        </p>
      )}
    </>
  );
}
