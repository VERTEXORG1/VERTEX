import { useEffect, useMemo, useRef, useState } from 'react';
import type { ChangeEvent, MouseEvent } from 'react';
import type { LoteOpcion, RespuestaEnergiaC3 } from '../../contracts/energia';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { SUBS_ENERGIA, VACIA } from './energia/datosEnergia';
import { crearEnergia } from './energia/energiaSvg';
import { fetchEnergia } from './energia/energia.service';
import { EnFranja } from './franja';
import { useSeleccion } from './seleccion';
import './energia/energia.css';

const CLAVES = '[data-enmodo],[data-cero],[data-emenu],[data-eopen],[data-etipo],[data-eeq]';

/** Agrega o quita una clave de un conjunto (sin mutar) */
const alternar = (c: ReadonlySet<string>, k: string): Set<string> => { const n = new Set(c); if (!n.delete(k)) n.add(k); return n; };

interface Props {
  datos: RespuestaEnergiaC3 | null;
  cargando?: boolean;
  modo: 'mes' | 'lote';
  loteSel: number | null;
  lotes: LoteOpcion[];
  /** Selección global */
  linea?: number | null;
  cero?: string | null;
  onModo?: (m: 'mes' | 'lote') => void;
  onLote?: (id: number) => void;
  onCero?: (cero: string, linea: number | null) => void;
}

/** Energía y costos: reproducción fiel de la pestaña «06 · ENERGÍA Y COSTOS» del boceto C3 con datos de la API. */
export function EnergiaVista({ datos, cargando = false, modo, loteSel, lotes, linea = null, cero = null, onModo, onLote, onCero }: Props) {
  const [sub, setSub] = useState('flujo');
  const [off, setOff] = useState<ReadonlySet<string>>(new Set());
  const [abiertos, setAbiertos] = useState<ReadonlySet<string>>(new Set());
  const [menu, setMenu] = useState(false);
  const r = useMemo(
    () => crearEnergia(datos ?? VACIA, { sub, modo, loteSel, lotes, linea, cero, cargando: cargando && !datos, off, abiertos, menu }),
    [datos, sub, modo, loteSel, lotes, linea, cero, cargando, off, abiertos, menu],
  );
  // El menú «Agregar equipos» se cierra con un clic fuera de él
  useEffect(() => {
    if (!menu) return;
    // composedPath: el nodo pulsado puede haberse reemplazado ya al repintar el HTML
    const fuera = (e: Event) => { if (!e.composedPath().some((n) => (n as Element).classList?.contains('enmenu'))) setMenu(false); };
    document.addEventListener('click', fuera);
    return () => document.removeEventListener('click', fuera);
  }, [menu]);
  const alClic = (ev: MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as Element).closest(CLAVES) as HTMLElement | SVGElement | null;
    if (!g) return;
    const d = (g as HTMLElement).dataset;
    if (d.emenu) return setMenu((m) => !m);
    if (d.eopen) return setAbiertos((a) => alternar(a, d.eopen as string));
    if (d.etipo) return setOff((o) => alternar(o, `t:${d.etipo}`));
    if (d.eeq) return setOff((o) => alternar(o, d.eeq as string));
    if (d.enmodo) return onModo?.(d.enmodo === 'lote' ? 'lote' : 'mes');
    if (d.cero) onCero?.(d.cero, d.linea ? Number(d.linea) : null);
  };
  const alCambio = (ev: ChangeEvent<HTMLDivElement>) => {
    const t = ev.target as unknown as HTMLSelectElement;
    if (t.dataset?.enlote) onLote?.(Number(t.value));
  };
  return (
    <>
      <EnFranja>
        <div className="enFranja">
          {r.cajas.length > 0 && (
            <div className="enCajas">
              {r.cajas.map((x) => (
                <div key={x.t} title={`${x.t}: ${x.b}${x.i ? ` · ${x.i}` : ''}`}>
                  <small>{x.t}</small>
                  <b style={x.color ? { color: x.color } : undefined}>{x.b}</b>
                  {x.i && <i>{x.i}</i>}
                </div>
              ))}
            </div>
          )}
          <div className="enSubs">
            {SUBS_ENERGIA.map(([k, n]) => (
              <button key={k} type="button" className={`subc ${sub === k ? 'on' : ''}`} onClick={() => setSub(k)}>{n}</button>
            ))}
          </div>
        </div>
      </EnFranja>
      <div className="vxEne" data-testid="pestana-contenido" onClick={alClic} onChange={alCambio} role="presentation">
        <div dangerouslySetInnerHTML={{ __html: r.cuerpo }} />
      </div>
    </>
  );
}

export function EnergiaC3() {
  const { seleccion, periodo, elegirCero } = useSeleccion();
  const [modo, setModo] = useState<'mes' | 'lote'>('mes');
  const [loteId, setLoteId] = useState<number | null>(null);
  const lotesRef = useRef<LoteOpcion[]>([]);
  const lotes = lotesRef.current;
  const loteEf = modo === 'lote' ? (loteId != null && lotes.some((l) => l.loteId === loteId) ? loteId : (lotes[0]?.loteId ?? null)) : null;
  const est = useBackend(`ene|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}|${loteEf ?? ''}`, (s) => fetchEnergia(periodo, loteEf, s));
  const datos = est.status === 'data' ? est.data : null;
  if (datos && datos.lotes.length) lotesRef.current = datos.lotes;
  return (
    <>
      <EnergiaVista
        datos={datos}
        cargando={est.status === 'loading' || est.status === 'idle'}
        modo={modo}
        loteSel={loteEf}
        lotes={lotesRef.current}
        linea={seleccion.linea}
        cero={seleccion.cero}
        onModo={setModo}
        onLote={setLoteId}
        onCero={(c, l) => elegirCero(c, { linea: l })}
      />
      {est.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
