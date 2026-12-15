import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import './desplegable.css';

/**
 * Botón de la franja con panel desplegable (común a Energía y Producción). `.hd` recorta lo que se sale (overflow:hidden),
 * así que el panel va en position:fixed calculada desde el botón: se queda dentro de la ventana y se recoloca al cambiar su tamaño.
 */
export function Desplegable({ abierto, onAbrir, etiqueta, vista, rotulo, clase, children }: { abierto: boolean; onAbrir: () => void; etiqueta: string; /** Cómo se pinta la etiqueta en el botón (por defecto, el texto) */ vista?: ReactNode; rotulo?: string; clase?: string; children: ReactNode }) {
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
      <button ref={btn} type="button" className={clase ? `enBtn ${clase}` : 'enBtn'} aria-haspopup="true" aria-expanded={abierto} aria-label={rotulo ? `${rotulo}: ${etiqueta}` : undefined} onClick={onAbrir}>{vista ?? etiqueta} ▾</button>
      {abierto && (
        <div ref={pan} className="enDrop" role="menu" aria-label={etiqueta} style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH, minWidth: pos.minW } : { left: 0, top: 0, visibility: 'hidden' }}>
          {children}
        </div>
      )}
    </span>
  );
}

/** Lista abierta bajo la caja de una línea del dibujo (posición en pantalla de la caja) */
export interface CajaAbierta { n: number; left: number; minW: number; /** borde de arriba y de abajo de la caja en pantalla */ t: number; b: number }

/** Posición de la lista según el espacio: abajo si cabe, si no arriba, si no el lado más amplio con scroll propio */
export function posicionLista(caja: CajaAbierta, alto: number, ventana: number): { top: number; maxH: number } {
  const H = alto + 2, aba = ventana - caja.b - 12, arr = caja.t - 12;
  if (H <= aba) return { top: caja.b + 4, maxH: aba - 4 };
  if (H <= arr) return { top: caja.t - H - 4, maxH: arr - 4 };
  if (aba >= arr) return { top: caja.b + 4, maxH: Math.max(120, aba - 4) };
  const maxH = Math.max(120, arr - 4);
  return { top: caja.t - 4 - maxH, maxH };
}

/** Lista flotante de la flecha ▾ de una caja de línea (data-encaja: el cierre «afuera» la reconoce); `dep` recalcula al cambiar el contenido */
export function ListaFlotante({ caja, etiqueta, dep, children }: { caja: CajaAbierta; etiqueta: string; dep: number; children: ReactNode }) {
  const pan = useRef<HTMLDivElement>(null);
  const [cpos, setCpos] = useState<{ top: number; maxH: number } | null>(null);
  useLayoutEffect(() => {
    const el = pan.current;
    if (!el) return;
    const n = posicionLista(caja, el.scrollHeight, window.innerHeight);
    setCpos((a) => (a && a.top === n.top && a.maxH === n.maxH ? a : n));
  }, [caja, dep]);
  return (
    <div ref={pan} className="enDrop" data-encaja="1" role="menu" aria-label={etiqueta} style={{ left: caja.left, top: cpos?.top ?? 0, maxHeight: cpos?.maxH, minWidth: Math.max(caja.minW, 300), visibility: cpos ? undefined : 'hidden' }}>
      {children}
    </div>
  );
}
