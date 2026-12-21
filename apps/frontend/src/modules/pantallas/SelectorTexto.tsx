import { useLayoutEffect, useRef, useState } from 'react';
import './desplegable.css';
import { useCierraAfuera } from './useCierraAfuera';

export interface OpcionTexto {
  clave: string;
  texto: string;
}

/**
 * Texto que ya estaba en pantalla vuelto seleccionable: al pasar el ratón se resalta con fondo suave y «▾»;
 * clic abre una lista flotante pequeña bajo el texto; elegir aplica y cierra; clic fuera o Esc cierra.
 */
export function SelectorTexto({ texto, opciones, elegida, onElegir, rotulo }: { texto: string; opciones: OpcionTexto[]; elegida: string | null; onElegir: (clave: string) => void; rotulo: string }) {
  const [abierto, setAbierto] = useState(false);
  const btn = useRef<HTMLButtonElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);
  useCierraAfuera(abierto, () => setAbierto(false), '[data-seltxt]');
  useLayoutEffect(() => {
    if (!abierto) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 188)), top: b.bottom + 4, maxH: Math.max(120, window.innerHeight - b.bottom - 16) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  return (
    <span className="selTxt" data-seltxt="1">
      <button ref={btn} type="button" className="selTxtBtn" aria-haspopup="menu" aria-expanded={abierto} aria-label={`${rotulo}: ${texto}`} onClick={() => setAbierto((a) => !a)}>
        <span>{texto}</span>
        <i aria-hidden="true">▾</i>
      </button>
      {abierto && (
        <div className="enDrop selTxtLista" role="menu" aria-label={rotulo} style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}>
          {opciones.map((o) => (
            <button key={o.clave} type="button" role="menuitem" className={`enIt${o.clave === elegida ? ' x' : ''}`} onClick={() => { onElegir(o.clave); setAbierto(false); btn.current?.focus(); }}>
              <span>{o.clave === elegida ? '✓ ' : ''}{o.texto}</span>
            </button>
          ))}
        </div>
      )}
    </span>
  );
}
