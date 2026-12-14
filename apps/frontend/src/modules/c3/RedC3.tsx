import { useEffect, useMemo, useRef, useState } from 'react';
import type { MouseEvent } from 'react';
import type { NodoRed, RespuestaRedC3 } from '../../contracts/red';
import { RSSI_META } from '../../contracts/red';
import { fechaHoraColombia } from '../consola/fechaColombia';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { VACIA, lineaApagada, nodosEncendidos } from './red/datosRed';
import { cajasRed, crearRed } from './red/redSvg';
import { fetchRed } from './red/red.service';
import { EnFranja } from './franja';
import { useCierraAfuera } from './useCierraAfuera';
import { useSeleccion } from './seleccion';
import './red/red.css';

interface Props {
  datos: RespuestaRedC3 | null;
  cargando?: boolean;
  /** Selección global */
  linea?: number | null;
  /** Caja donde está el CERO elegido (null si no hay CERO o no se sabe) */
  cajaCero?: string | null;
  /** Caja del TRAMO elegido en el árbol */
  cajaTramo?: string | null;
  /** Nodo resaltado (nodoNum). Si no se pasa, la vista lo guarda ella misma */
  sel?: number | null;
  onSel?: (n: number | null) => void;
}

const dato = (v: number | string | null | undefined, u = ''): string => (v == null || v === '' ? '—' : `${typeof v === 'number' ? v.toLocaleString('es-CO') : v}${u}`);

/** Ficha lateral «Ficha · nodo ESP32» (boceto fichaNodo); lo que el contrato no trae sale «—» */
function FichaNodo({ k, apagada = false, onCerrar }: { k: NodoRed; apagada?: boolean; onCerrar: () => void }) {
  const sin = k.estado === 'sin';
  const color = apagada ? 'var(--mute)' : sin ? 'var(--err)' : k.estado === 'debil' ? 'var(--warn)' : 'var(--ok)';
  const texto = apagada ? 'línea apagada' : sin ? 'sin señal' : k.estado === 'debil' ? 'señal débil' : 'con señal';
  return (
    <aside className="rdDrawer" aria-label="Ficha del nodo" data-testid="ficha-nodo">
      <div className="fh">
        <small>Ficha · nodo ESP32</small>
        <h2>{k.nombre}</h2>
        <button type="button" className="fx" aria-label="Cerrar" title="Cerrar (Esc)" onClick={onCerrar}>×</button>
      </div>
      <div className="fb">
        <div className="es">
          <div className="in"><b>ENTRA</b>Respuestas de inversores (RS-485), sondas (1-Wire) y balizas BLE</div>
          <div className="out"><b>SALE</b>Un paquete por ventana de 5 min por Wi-Fi (con número de secuencia)</div>
        </div>
        <dl className="kv">
          <dt>Caja</dt><dd>{dato(k.caja)}</dd>
          <dt>Estado</dt><dd style={{ color }}>{texto}</dd>
          <dt>Última lectura</dt><dd>{k.ultimaLectura ? fechaHoraColombia(k.ultimaLectura) : '—'}</dd>
          <dt>RSSI</dt><dd>{k.rssiAhora == null ? '—' : `${k.rssiAhora} dBm`} (meta {String(RSSI_META).replace('-', '−')})</dd>
          <dt>RSSI mínimo</dt><dd>{dato(k.rssiMin, ' dBm')}</dd>
          <dt>Firmware</dt><dd>—</dd>
          <dt>Ventanas</dt><dd>{k.ventanasRecibidas == null || k.ventanasEsperadas == null ? '—' : `${k.ventanasRecibidas} / ${k.ventanasEsperadas}`}</dd>
          <dt>En memoria flash</dt><dd>{k.cola == null ? '—' : `${k.cola} ventanas`}</dd>
          <dt>Reconexiones</dt><dd>{dato(k.reconexiones)}</dd>
          <dt>Reinicios</dt><dd>{dato(k.reinicios)} · último: —</dd>
          <dt>Errores Modbus</dt><dd>—</dd>
          <dt>Paquetes recibidos</dt><dd>—</dd>
        </dl>
        <section className="plano" data-pend="el contrato de Red aún no trae el diagnóstico del nodo (LecturasNodo5min)">
          <div className="plt"><span>Diagnóstico</span><span>LecturasNodo5min</span></div>
          <dl className="kv">
            <dt>Canal Wi-Fi</dt><dd>—</dd>
            <dt>Memoria libre</dt><dd>—</dd>
            <dt>Temperatura</dt><dd>—</dd>
            <dt>Latencia</dt><dd>—</dd>
            <dt>Fuente 110→5 V</dt><dd>—</dd>
          </dl>
        </section>
        <div className="row" style={{ marginTop: 12 }}>
          <button type="button" className="btn" disabled title="Pendiente: Planta no abre una caja por código">Ver la caja</button>
          <button type="button" className="btn" disabled title="Pendiente: sin ruta en el backend">Programar nodo</button>
        </div>
      </div>
    </aside>
  );
}

/** Red y nodos: reproducción fiel de la pestaña «07 · RED Y NODOS» del boceto C3 con datos de la API. */
export function RedVista({ datos, cargando = false, linea = null, cajaCero = null, cajaTramo = null, sel: selProp, onSel }: Props) {
  const [selLocal, setSelLocal] = useState<number | null>(null);
  const sel = selProp !== undefined ? selProp : selLocal;
  const fijar = (n: number | null) => (onSel ? onSel(n) : setSelLocal(n));
  const [ficha, setFicha] = useState<number | null>(null);
  const R = datos ?? VACIA;
  const html = useMemo(
    () => crearRed(R, { linea, cajaCero, cajaTramo, sel, cargando: cargando && !datos }).vista(),
    [R, datos, linea, cajaCero, cajaTramo, sel, cargando],
  );
  const cajas = useMemo(() => cajasRed(R), [R]);
  const raiz = useRef<HTMLDivElement>(null);
  const nodoFicha = ficha != null ? R.nodos.find((k) => k.nodoNum === ficha) ?? null : null;
  const nodoSel = sel != null ? R.nodos.find((k) => k.nodoNum === sel) ?? null : null;

  useCierraAfuera(!!nodoFicha, () => setFicha(null), '.rdDrawer,g.tm');

  // El foco se lleva al centro de la vista (sin animación si el sistema pide menos movimiento)
  useEffect(() => {
    if (sel == null) return;
    const el = raiz.current?.querySelector(`rect[data-foco="${sel}"]`) ?? raiz.current?.querySelector(`tr[data-red="${sel}"]`);
    const quieto = typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    (el as Element | null)?.scrollIntoView?.({ block: 'center', behavior: quieto ? 'auto' : 'smooth' });
  }, [sel, html]);

  const alClic = (ev: MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as Element).closest('[data-red]') as HTMLElement | SVGElement | null;
    if (!g) return;
    const n = Number((g as HTMLElement).dataset.red);
    if (Number.isNaN(n)) return;
    fijar(n); // fija el resaltado; solo «quitar» lo limpia
    if (g.classList.contains('tm')) setFicha(n);
  };
  return (
    <div ref={raiz} className="vxRed" data-testid="pestana-contenido" onClick={alClic} role="presentation">
      <EnFranja>
        <div className="rdFranja">
          <div className="rdCajas">
            {cajas.map((x) => (
              <div key={x.t} title={`${x.t}: ${x.b}${x.i ? ' ' + x.i : ''}`}>
                <small>{x.t}</small>
                <b style={x.color ? { color: x.color } : undefined}>{x.b}</b>
                {x.i && <i>{x.i}</i>}
              </div>
            ))}
          </div>
          {nodoSel && (
            <span className="rdRes">
              resaltado: {nodoSel.nombre} ·{' '}
              <button type="button" className="rdQuitar" onClick={() => fijar(null)}>quitar</button>
            </span>
          )}
        </div>
      </EnFranja>
      <div dangerouslySetInnerHTML={{ __html: html }} />
      {nodoFicha && (
        <div className="rdDrawerHost">
          <FichaNodo k={nodoFicha} apagada={lineaApagada(R, nodoFicha.linea)} onCerrar={() => setFicha(null)} />
        </div>
      )}
    </div>
  );
}

export function RedC3() {
  const { seleccion, periodo, momento, redSel, setRedSel, setRedNodos, cajaTramo } = useSeleccion();
  const est = useBackend(`red|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchRed(periodo, s));
  const datos = est.status === 'data' ? est.data : null;
  // Caja del CERO elegido: del momento de la línea elegida (si no hay CERO o no está en el momento, no se resalta caja)
  const cajaCero = seleccion.cero ? (momento?.ceros.find((c) => c.codigo === seleccion.cero)?.cajaCodigo ?? null) : null;

  // El árbol (panel «Atención») ve los nodos solo mientras esta pestaña está abierta; al salir se limpia
  // (sin los de líneas apagadas: no cuentan como atención)
  const nodos = useMemo(() => (datos ? nodosEncendidos(datos) : null), [datos]);
  useEffect(() => {
    setRedNodos(nodos ?? []);
  }, [nodos, setRedNodos]);
  useEffect(() => () => { setRedNodos(null); setRedSel(null); }, [setRedNodos, setRedSel]);
  // Cambiar la línea o el CERO global limpia el resaltado
  const primera = useRef(true);
  useEffect(() => {
    if (primera.current) { primera.current = false; return; }
    setRedSel(null);
  }, [seleccion.linea, seleccion.banco, seleccion.cero, setRedSel]);

  return (
    <>
      <RedVista datos={datos} cargando={est.status === 'loading' || est.status === 'idle'} linea={seleccion.linea} cajaCero={cajaCero} cajaTramo={cajaTramo} sel={redSel} onSel={setRedSel} />
      {est.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
