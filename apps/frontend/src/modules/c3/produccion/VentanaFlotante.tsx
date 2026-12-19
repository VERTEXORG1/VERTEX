import { useRef, useState } from 'react';
import type { PointerEvent, ReactNode } from 'react';

const MIN_W = 280, MIN_H = 160;

/** Ventana flotante genérica dentro de su contenedor (el padre debe ser position:relative): se arrastra por la barra y se redimensiona desde la esquina inferior derecha */
export function VentanaFlotante({ titulo, onCerrar, children }: { titulo: string; onCerrar: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [g, setG] = useState({ x: 40, y: 40, w: 460, h: 260 });
  const lim = () => ref.current?.parentElement?.getBoundingClientRect();
  const arrastrar = (ev: PointerEvent<HTMLDivElement>) => {
    if ((ev.target as Element).closest('button')) return;
    const p = lim(), x0 = ev.clientX, y0 = ev.clientY, o = g;
    ev.currentTarget.setPointerCapture?.(ev.pointerId);
    const mover = (e: globalThis.PointerEvent) => {
      const mx = Math.max(0, (p?.width ?? 9999) - o.w), my = Math.max(0, (p?.height ?? 9999) - o.h);
      setG({ ...o, x: Math.min(mx, Math.max(0, o.x + e.clientX - x0)), y: Math.min(my, Math.max(0, o.y + e.clientY - y0)) });
    };
    const soltar = () => { window.removeEventListener('pointermove', mover); window.removeEventListener('pointerup', soltar); };
    window.addEventListener('pointermove', mover); window.addEventListener('pointerup', soltar);
  };
  const redimensionar = (ev: PointerEvent<HTMLDivElement>) => {
    ev.stopPropagation();
    const p = lim(), x0 = ev.clientX, y0 = ev.clientY, o = g;
    const mover = (e: globalThis.PointerEvent) => {
      const maxW = p ? Math.max(MIN_W, p.width - o.x) : 9999, maxH = p ? Math.max(MIN_H, p.height - o.y) : 9999;
      setG({ ...o, w: Math.min(maxW, Math.max(MIN_W, o.w + e.clientX - x0)), h: Math.min(maxH, Math.max(MIN_H, o.h + e.clientY - y0)) });
    };
    const soltar = () => { window.removeEventListener('pointermove', mover); window.removeEventListener('pointerup', soltar); };
    window.addEventListener('pointermove', mover); window.addEventListener('pointerup', soltar);
  };
  return (
    <div ref={ref} className="prd-vf" role="dialog" aria-label={titulo} style={{ left: g.x, top: g.y, width: g.w, height: g.h }}>
      <div className="prd-vf-bar" onPointerDown={arrastrar}>
        <b>{titulo}</b>
        <button type="button" className="prd-vf-x" aria-label="Cerrar" onClick={onCerrar}>×</button>
      </div>
      <div className="prd-vf-cu">{children}</div>
      <div className="prd-vf-asa" onPointerDown={redimensionar} aria-hidden="true" />
    </div>
  );
}
