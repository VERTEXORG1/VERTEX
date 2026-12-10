import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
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
import { crearBandeja } from './bandeja/bandejaSvg';
import { filtrarCasos } from './bandeja/datosBandeja';
import { fetchBandeja, fetchSerieCaso } from './bandeja/bandeja.service';
import { useSeleccion } from './seleccion';
import './bandeja/bandeja.css';

type Destino = 'equipos' | 'planta';

interface Props {
  arbol: ArbolData;
  planta?: LineaPlanta[] | null;
  equipos?: EquipoArbol[] | null;
  /** Línea elegida en el árbol (filtra la lista) */
  linea?: number | null;
  /** GET /api/bandeja; null mientras carga o si falló */
  datos: RespuestaBandeja | null;
  cargando?: boolean;
  /** Serie del caso elegido: 'cargando', 'error' o la serie */
  serie?: SerieCaso | 'cargando' | 'error' | null;
  /** Avisa qué caso se está mostrando (para pedir su serie) */
  onCaso?: (id: string | null) => void;
  /** «Ver equipo →» / «Ver caja →» */
  onIr?: (destino: Destino, d: { cero?: string | null; linea?: number | null }) => void;
}

const VACIA: RespuestaBandeja = { periodo: { desde: null, hasta: null }, causas: [], casos: [], pareto: [] };
const CLAVES = '[data-toast],[data-band],[data-bjsub],[data-bjf],[data-eq],[data-caja]';

/**
 * Bandeja: reproducción fiel de la pestaña del boceto C3 («03 · Bandeja»): lista de casos con ícono por tipo,
 * caso con dibujo, gráfica de la serie real, «De la señal al costo», causa y acciones; Pendientes / Historial / Pareto.
 */
export function BandejaVista({ arbol, planta = null, equipos = null, linea = null, datos, cargando = false, serie = null, onCaso, onIr }: Props) {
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
  const items = filtrarCasos(R.casos, { sub, bfil, linea });
  const efectivo = sub === 'pareto' ? null : (items.find((c) => c.id === band) ?? items[0])?.id ?? null;
  useEffect(() => { onCaso?.(efectivo); }, [efectivo]); // eslint-disable-line react-hooks/exhaustive-deps
  const html = useMemo(() => {
    const B = crearBandeja(D, { ...R, cargando: cargando && !datos }, { sub, bfil, linea, band: efectivo, causaSel, frecMot, serie, ahora });
    return B.vistaBandeja();
  }, [D, R, cargando, datos, sub, bfil, linea, efectivo, causaSel, frecMot, serie, ahora]);

  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);

  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as HTMLElement).closest(CLAVES) as HTMLElement | null;
    if (!g) return;
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.bjsub) return setSub(d.bjsub);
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
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

export function BandejaC3({ arbol, onIrPestana }: { arbol: ArbolData; onIrPestana?: (p: Destino) => void }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const { seleccion, periodo, elegirCero, irA } = useSeleccion();
  const planta = useBackend(admin ? 'planta-c3' : null, () => leerPlanta());
  const eq = useBackend('equipos-c3', (s) => fetchEquipos(s));
  const lin = seleccion.linea;
  const ban = useBackend(`bandeja|${lin ?? ''}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchBandeja(lin, periodo, s));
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
        datos={ban.status === 'data' ? ban.data : null}
        cargando={ban.status === 'loading' || ban.status === 'idle'}
        serie={serie}
        onCaso={setCaso}
        onIr={ir}
      />
      {ban.status === 'error' && (
        <p className="nota" role="alert" style={{ margin: '4px 12px' }}>
          {ban.message} {ban.reintentar && <BotonReintentar onClick={ban.reintentar} />}
        </p>
      )}
    </>
  );
}
