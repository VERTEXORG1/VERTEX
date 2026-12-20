import { useRef, useState } from 'react';
import type { ReactNode } from 'react';

const Svg = ({ children }: { children: ReactNode }) => (
  <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{children}</svg>
);

interface Props {
  /** Texto central cuando no hay archivo */
  texto: string;
  /** Hay archivo elegido (la vista previa va en `children`) */
  hayArchivo: boolean;
  puedeGuardar: boolean;
  guardando?: boolean;
  onArchivo: (f: File | undefined) => void;
  onGuardar: () => void;
  onBorrar: () => void;
  children?: ReactNode;
}

/** Consola de carga compartida: cargar / guardar / borrar y arrastrar y soltar; la vista previa y los errores van dentro */
export function ConsolaCarga({ texto, hayArchivo, puedeGuardar, guardando = false, onArchivo, onGuardar, onBorrar, children }: Props) {
  const [arrastra, setArrastra] = useState(false);
  const entrada = useRef<HTMLInputElement>(null);
  return (
    <div
      className={`mtConsola${arrastra ? ' on' : ''}${hayArchivo || children ? ' lleno' : ''}`}
      data-testid="consola-carga"
      onDragOver={(e) => { e.preventDefault(); setArrastra(true); }}
      onDragLeave={() => setArrastra(false)}
      onDrop={(e) => { e.preventDefault(); setArrastra(false); onArchivo(e.dataTransfer.files[0]); }}
    >
      <div className="mtConIc">
        <button type="button" className="mtIc" title="Cargar archivo" aria-label="Cargar archivo" onClick={() => entrada.current?.click()}>
          <Svg><path d="M12 16V4" /><path d="M7 9l5-5 5 5" /><path d="M4 16v3a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-3" /></Svg>
        </button>
        <button type="button" className="mtIc" title="Guardar" aria-label="Guardar" disabled={!puedeGuardar || guardando} onClick={onGuardar}>
          <Svg><path d="M5 4h11l3 3v13H5z" /><path d="M8 4v5h7V4" /><path d="M8 20v-6h8v6" /></Svg>
        </button>
        <button type="button" className="mtIc" title="Borrar" aria-label="Borrar" disabled={!hayArchivo} onClick={onBorrar}>
          <Svg><path d="M4 7h16" /><path d="M9 7V4h6v3" /><path d="M6 7l1 13h10l1-13" /><path d="M10 11v6M14 11v6" /></Svg>
        </button>
        <input ref={entrada} type="file" accept=".xlsx" hidden data-testid="consola-archivo" onChange={(e) => { onArchivo(e.target.files?.[0]); e.target.value = ''; }} />
      </div>
      {children ? <div className="mtConCuerpo scr">{children}</div> : <div className="mtConTexto">{texto}</div>}
    </div>
  );
}
