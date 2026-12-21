import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { topeFechas } from './BotonFechas';
import type { ChangeEvent, KeyboardEvent } from 'react';
import type { ClaveBanco } from '../../contracts/arbol';
import type { NodoRed } from '../../contracts/red';
import { CalendarioArbol } from './CalendarioArbol';
import { diaColombia } from './dash.service';
import { MAX_DIAS_COMUN, NOMBRE_BANCO, SIN_SELECCION, partesRuta } from './seleccion';
import type { RangoDias } from './seleccion';
import { useCierraAfuera } from './useCierraAfuera';
import styles from './dash.module.css';
import estilosPantallas from './pantallas.module.css';

export type DestinoLinea = { linea?: number | null; banco?: ClaveBanco | null };

/** Resultado de leer lo escrito en la cajetilla del nodo */
export type LecturaNodo =
  | { tipo: 'vacio' }
  | { tipo: 'espera' }
  | { tipo: 'error'; msg: string }
  | { tipo: 'ok'; linea: number; pos: number; completo: boolean };

export const MAX_LINEA = 6;
export const MAX_NODO = 10;
const dos = (n: number) => String(n).padStart(2, '0');
/** Código de caja: línea 1–6, número 1–10 */
export const codigoCaja = (linea: number, pos: number) => `L${linea}-C${dos(pos)}`;

/**
 * Lee lo escrito en la cajetilla. `linea`: la línea elegida (null: «Todas las líneas» o un banco).
 * Con línea se escribe solo el número del nodo («8», «08»; «1» ya es C01 y con «0» pasa a C10; «0» solo espera);
 * sin línea, línea+nodo («608», «61»; «60» espera). Con línea, 3 cifras («608») saltan a esa línea.
 * También vale el código entero («L6-C08», «l6c08»).
 */
export function leerNodo(texto: string, linea: number | null): LecturaNodo {
  const t = texto.replace(/\s/g, '');
  if (!t) return { tipo: 'vacio' };
  const lin = (n: number): LecturaNodo | null => (n >= 1 && n <= MAX_LINEA ? null : { tipo: 'error', msg: `No existe la línea ${n}` });
  const nodo = (l: number, p: number, completo: boolean): LecturaNodo =>
    p >= 1 && p <= MAX_NODO ? { tipo: 'ok', linea: l, pos: p, completo } : { tipo: 'error', msg: `No existe el nodo L${l}-C${dos(p)}` };
  const completo = /^L(\d)-?C(\d{1,2})$/i.exec(t);
  if (completo) {
    const l = Number(completo[1]);
    const e = lin(l);
    if (e) return e;
    if (completo[2] === '0') return { tipo: 'espera' };
    return nodo(l, Number(completo[2]), true);
  }
  // Código a medias («L», «L6», «L6-», «L6-C»)
  if (/^L(\d)?-?C?$/i.test(t)) {
    const m = /^L(\d)/i.exec(t);
    return m ? lin(Number(m[1])) ?? { tipo: 'espera' } : { tipo: 'espera' };
  }
  if (!/^\d+$/.test(t)) return { tipo: 'error', msg: 'Escribe el número del nodo' };
  const d0 = Number(t[0]);
  if (linea != null) {
    if (t.length === 1) return d0 === 0 ? { tipo: 'espera' } : nodo(linea, d0, false);
    if (t.length === 2) return Number(t) === 0 ? { tipo: 'error', msg: `No existe el nodo L${linea}-C00` } : nodo(linea, Number(t), false);
    if (t.length === 3) {
      if (d0 === 0) return Number(t) === 0 ? { tipo: 'error', msg: `No existe el nodo L${linea}-C00` } : nodo(linea, Number(t), true);
      return lin(d0) ?? nodo(d0, Number(t.slice(1)), true);
    }
    return { tipo: 'error', msg: 'Escribe el número del nodo' };
  }
  if (t.length > 3) return { tipo: 'error', msg: 'Escribe línea y nodo: 608' };
  const e = lin(d0);
  if (e) return e;
  if (t.length === 1) return { tipo: 'espera' };
  const p = Number(t.slice(1));
  if (t.length === 2 && p === 0) return { tipo: 'espera' };
  return nodo(d0, p, true);
}

/** Lo que se ve en la cajetilla para una caja: solo el número si es de la línea elegida; si no, el código entero */
export const textoDeCaja = (caja: string, linea: number | null) => (linea != null && caja.startsWith(`L${linea}-C`) ? caja.slice(-2) : caja);

interface Props {
  /** Fechas de la pestaña (null: sin botón de fechas) */
  rango?: RangoDias | null;
  onRango?: (desde: string, hasta: string) => void;
  linea: number | null;
  banco?: ClaveBanco | null;
  /** Líneas que se ofrecen en la lista (las de los datos) */
  lineas: number[];
  onIrA?: (d: DestinoLinea) => void;
  /** Nodos de la respuesta (null mientras carga) */
  nodos: NodoRed[] | null;
  /** Nodo resaltado (nodoNum) y cómo cambiarlo */
  sel: number | null;
  onSel: (n: number | null) => void;
  /** Caja del CERO o tramo elegido en el Dashboard (null si no hay o ya se quitó) */
  cajaExt?: string | null;
  /** Quita el resaltado de la caja del CERO o tramo (solo en esta pestaña) */
  onDescartar?: () => void;
  /** Sube cuando un clic en vacío del dibujo quita el nodo */
  limpiarN?: number;
}

/** Contenedor «fecha › línea › nodo» de la franja de Red y nodos: mismo tamaño y letra que el del Dashboard (CajaEquipo) */
export function CajaNodo({ rango = null, onRango, linea, banco = null, lineas, onIrA, nodos, sel, onSel, cajaExt = null, onDescartar, limpiarN = 0 }: Props) {
  // Fechas (calendario flotante, como el de CajaEquipo)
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

  // Lista de líneas
  const [abierta, setAbierta] = useState(false);
  const btn = useRef<HTMLButtonElement>(null);
  const lista = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);
  const cerrar = () => {
    if (lista.current?.contains(document.activeElement)) btn.current?.focus({ preventScroll: true });
    setAbierta(false);
  };
  useCierraAfuera(abierta, cerrar, '[data-lineanodo]');
  useLayoutEffect(() => {
    if (!abierta) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = lista.current?.offsetWidth ?? 200;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 6, maxH: Math.max(120, window.innerHeight - b.bottom - 20) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  useEffect(() => {
    if (!abierta) return;
    const o = lista.current?.querySelector<HTMLElement>('[aria-selected="true"]') ?? lista.current?.querySelector<HTMLElement>('[role="option"]');
    o?.focus({ preventScroll: true });
  }, [abierta]);

  // Cajetilla del nodo. `texto` null: sin tocar (se ve la caja del CERO o tramo, si hay); `cod`: el código que guarda
  const [texto, setTexto] = useState<string | null>(null);
  const [cod, setCod] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const entrada = useRef<HTMLInputElement>(null);
  const campo = useRef<HTMLDivElement>(null);
  const [posAv, setPosAv] = useState<{ left: number; top: number } | null>(null);
  const selRef = useRef(sel);
  selRef.current = sel;
  const onSelRef = useRef(onSel);
  onSelRef.current = onSel;
  // Un cambio de selección hecho por la propia cajetilla no se toma como «cambio de afuera»
  const propio = useRef(false);
  const quitarSel = () => {
    if (selRef.current != null) propio.current = true;
    onSelRef.current(null);
  };

  const ctxLinea = banco ? null : linea;
  const derivado = cajaExt ? textoDeCaja(cajaExt, ctxLinea) : '';
  const visto = texto ?? derivado;
  const prefijo = ctxLinea != null && /^\d*$/.test(visto) ? `L${ctxLinea}-C` : '';
  const hayAlgo = visto !== '' || cod != null || sel != null;

  useLayoutEffect(() => {
    if (!error) return;
    const b = campo.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 248)), top: b.bottom + 6 };
    setPosAv((a) => (a && a.left === n.left && a.top === n.top ? a : n));
  }, [error, texto]);

  // Resuelve el código guardado contra los nodos (también cuando llegan los datos o cambia la fecha)
  useEffect(() => {
    if (!cod || !nodos) return;
    const k = nodos.find((n) => n.caja === cod);
    if (!k) {
      setError(`No existe el nodo ${cod}`);
      return;
    }
    setError(null);
    if (selRef.current !== k.nodoNum) onSelRef.current(k.nodoNum);
  }, [cod, nodos]);

  // Lo que cambia afuera (clic en el dibujo, panel «Atención», cambio de línea) se refleja en la cajetilla
  const selPrev = useRef(sel);
  useEffect(() => {
    const antes = selPrev.current;
    selPrev.current = sel;
    if (sel != null) {
      const k = nodos?.find((n) => n.nodoNum === sel);
      if (k?.caja && k.caja !== cod) {
        setCod(k.caja);
        setTexto(textoDeCaja(k.caja, ctxLinea));
        setError(null);
      }
    } else if (antes != null) {
      if (propio.current) propio.current = false;
      else {
        setCod(null);
        setTexto('');
        setError(null);
      }
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sel, nodos]);

  // Clic en vacío del dibujo
  const limpiarPrev = useRef(limpiarN);
  useEffect(() => {
    if (limpiarPrev.current === limpiarN) return;
    limpiarPrev.current = limpiarN;
    setCod(null);
    setTexto('');
    setError(null);
  }, [limpiarN]);

  const alEscribir = (e: ChangeEvent<HTMLInputElement>) => {
    let v = e.target.value;
    if (texto === null && derivado && v.startsWith(derivado)) v = v.slice(derivado.length);
    setTexto(v);
    onDescartar?.();
    const r = leerNodo(v, ctxLinea);
    if (r.tipo === 'ok') {
      const c = codigoCaja(r.linea, r.pos);
      const salta = ctxLinea !== r.linea;
      setError(null);
      setCod(c);
      if (salta) {
        // La línea pasa a ser esa; el texto queda solo con el número (con el foco puesto)
        setTexto(dos(r.pos));
        onIrA?.({ linea: r.linea });
      } else if (r.completo) setTexto(dos(r.pos));
      return;
    }
    // Vacío, a medias o inexistente: no queda un nodo anterior seleccionado
    setCod(null);
    quitarSel();
    setError(r.tipo === 'error' ? r.msg : null);
  };
  const quitar = () => {
    setCod(null);
    setTexto('');
    setError(null);
    quitarSel();
    onDescartar?.();
    entrada.current?.focus({ preventScroll: true });
  };

  const elegirLinea = (d: DestinoLinea) => {
    // Cambiar de línea en la lista suelta el nodo
    quitarSel();
    setCod(null);
    setTexto('');
    setError(null);
    onDescartar?.();
    onIrA?.(d);
    cerrar();
  };
  const mover = (e: KeyboardEvent) => {
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    e.preventDefault();
    const todos = Array.from(lista.current?.querySelectorAll<HTMLElement>('[role="option"]') ?? []);
    if (!todos.length) return;
    const i = todos.indexOf(document.activeElement as HTMLElement);
    todos[(i + (e.key === 'ArrowDown' ? 1 : -1) + todos.length) % todos.length].focus({ preventScroll: true });
  };

  const [curso, setCurso] = useState<string | null>(null);
  const textoCurso = (id: string) => `${id.slice(8, 10)}/${id.slice(5, 7)} → …`;
  const partes = partesRuta(rango ?? { desde: '', hasta: '' }, SIN_SELECCION);
  const etqLinea = banco ? NOMBRE_BANCO[banco] : linea ? `Línea ${linea}` : 'Todas las líneas';
  const opciones = Array.from(new Set([...lineas, ...(linea ? [linea] : [])])).sort((a, b) => a - b);
  const ruta = [rango ? partes[0] : null, etqLinea].filter(Boolean).join(' › ');

  return (
    <div className={styles.dbper} data-testid="caja-nodo" data-curso={curso ? '1' : undefined} title={ruta}>
      <div className={styles.rt} aria-label={`Ruta: ${ruta}`}>
        {rango && (
          <>
            <button ref={btnCal} type="button" className={styles.fbtn} data-fechas="1" aria-haspopup="dialog" aria-expanded={!!cal} aria-label={`Fechas: ${curso ? textoCurso(curso) : partes[0]}`} aria-disabled={!!curso} tabIndex={curso ? -1 : undefined} onClick={curso ? undefined : () => setCal((c) => (c ? null : { anio: Number(rango.desde.slice(0, 4)), mes: Number(rango.desde.slice(5, 7)) - 1 }))}>
              <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
                <rect x="1.5" y="2.5" width="13" height="12" rx="1.5" fill="none" stroke="currentColor" />
                <path d="M1.5 6h13M5 1v3M11 1v3" stroke="currentColor" />
              </svg>
              <span>{curso ? textoCurso(curso) : partes[0]}</span>
            </button>
            <b className={styles.sp}>›</b>
          </>
        )}
        <div className={styles.cerow} data-lineanodo="1">
          <button
            ref={btn}
            type="button"
            className={`${styles.cbtn} rdLin`}
            aria-haspopup="listbox"
            aria-expanded={abierta}
            aria-label={`Línea elegida: ${etqLinea}`}
            data-abrir="1"
            onClick={() => setAbierta((a) => !a)}
          >
            {etqLinea} <i>▾</i>
          </button>
          {abierta && (
            <div ref={lista} className={styles.lista} role="listbox" aria-label="Líneas" onKeyDown={mover} style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}>
              {[{ clave: 'todas', texto: 'Todas las líneas', activa: !linea && !banco, d: {} as DestinoLinea }, ...opciones.map((n) => ({ clave: `L${n}`, texto: `Línea ${n}`, activa: linea === n && !banco, d: { linea: n } as DestinoLinea }))].map((o) => (
                <button key={o.clave} type="button" className={styles.opc} role="option" aria-selected={o.activa} onClick={() => elegirLinea(o.d)}>
                  <span>{o.texto}</span>
                </button>
              ))}
            </div>
          )}
        </div>
      </div>
      <b className={styles.sp}>›</b>
      <div className={styles.cerow}>
        <div ref={campo} className={`rdNodo${error ? ' err' : ''}`} title={error ?? undefined} data-testid="nodo-campo">
          {prefijo && <span className="rdPre" aria-hidden="true">{prefijo}</span>}
          <input
            ref={entrada}
            type="text"
            inputMode="text"
            autoComplete="off"
            spellCheck={false}
            placeholder="Nodo"
            aria-label="Nodo"
            aria-invalid={error ? true : undefined}
            value={visto}
            onChange={alEscribir}
            onFocus={(e) => e.target.select()}
          />
          {hayAlgo ? (
            <button type="button" className="rdX" aria-label="Quitar nodo" title="Quitar nodo" onClick={quitar}>×</button>
          ) : (
            <svg className="rdLupa" width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
              <circle cx="7" cy="7" r="4.5" fill="none" stroke="currentColor" strokeWidth="1.6" />
              <path d="M10.5 10.5 14 14" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
            </svg>
          )}
        </div>
        {error && <p className="rdAviso" role="alert" style={posAv ? { left: posAv.left, top: posAv.top } : { left: 0, top: 0, visibility: 'hidden' }}>{error}</p>}
      </div>
      {cal && rango && (
        <div className={estilosPantallas.calFlota} style={posCal ? { left: posCal.left, top: posCal.top } : { left: 0, top: 0, visibility: 'hidden' }}>
          <CalendarioArbol
            anio={cal.anio}
            mes={cal.mes}
            rango={rango}
            hoy={diaColombia(new Date().toISOString())}
            tope={topeFechas(diaColombia(new Date().toISOString()))}
            maxDias={MAX_DIAS_COMUN}
            onMes={(anio, mes) => setCal({ anio, mes })}
            onCurso={setCurso}
            onElegir={(d, h) => onRango?.(d, h)}
            onCerrar={(volver) => {
              setCal(null);
              if (volver) btnCal.current?.focus({ preventScroll: true });
            }}
          />
        </div>
      )}
    </div>
  );
}
