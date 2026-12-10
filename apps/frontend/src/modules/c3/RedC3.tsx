import { useMemo, useState } from 'react';
import type { MouseEvent } from 'react';
import type { RespuestaRedC3 } from '../../contracts/red';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { VACIA } from './red/datosRed';
import { crearRed } from './red/redSvg';
import { fetchRed } from './red/red.service';
import { useSeleccion } from './seleccion';
import './red/red.css';

interface Props {
  datos: RespuestaRedC3 | null;
  cargando?: boolean;
  /** Selección global */
  linea?: number | null;
  /** Caja donde está el CERO elegido (null si no hay CERO o no se sabe) */
  cajaCero?: string | null;
}

/** Red y nodos: reproducción fiel de la pestaña «07 · RED Y NODOS» del boceto C3 con datos de la API. */
export function RedVista({ datos, cargando = false, linea = null, cajaCero = null }: Props) {
  const [sel, setSel] = useState<number | null>(null);
  const html = useMemo(
    () => crearRed(datos ?? VACIA, { linea, cajaCero, sel, cargando: cargando && !datos }).vista(),
    [datos, linea, cajaCero, sel, cargando],
  );
  const alClic = (ev: MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as Element).closest('[data-red]') as HTMLElement | SVGElement | null;
    if (!g) return;
    const n = Number((g as HTMLElement).dataset.red);
    if (!Number.isNaN(n)) setSel((a) => (a === n ? null : n));
  };
  return (
    <div className="vxRed" data-testid="pestana-contenido" onClick={alClic} role="presentation">
      <div dangerouslySetInnerHTML={{ __html: html }} />
    </div>
  );
}

export function RedC3() {
  const { seleccion, periodo, momento } = useSeleccion();
  const est = useBackend(`red|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchRed(periodo, s));
  const datos = est.status === 'data' ? est.data : null;
  // Caja del CERO elegido: del momento de la línea elegida (si no hay CERO o no está en el momento, no se resalta caja)
  const cajaCero = seleccion.cero ? (momento?.ceros.find((c) => c.codigo === seleccion.cero)?.cajaCodigo ?? null) : null;
  return (
    <>
      <RedVista datos={datos} cargando={est.status === 'loading' || est.status === 'idle'} linea={seleccion.linea} cajaCero={cajaCero} />
      {est.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
