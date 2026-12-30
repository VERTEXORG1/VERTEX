import { useEffect, useMemo, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { useRefresco } from '../dashboard/useRefresco';
import { DashDona } from './DashDona';
import { DashResumen, DashUbicacion } from './DashResumen';
import { DashTendencia } from './DashTendencia';
import { fetchResumen, fetchSeries, horaColombia, sumarDias } from './dash.service';
import { DIAS_DETALLE } from './DashTendencia';
import type { DashEstado } from './dashEstado';
import { useSeleccion } from './seleccion';
import styles from './dash.module.css';

/** Pestaña 01 · Dashboard del boceto C3: dona, tendencia, resumen del período y ubicación de equipos */
export function PantallaDashboard({ d, arbol }: { d: DashEstado; arbol: ArbolData | null }) {
  const { seleccion, equipo } = useSeleccion();
  const tramos = equipo === 'TRAMOS';
  // El dashboard aún no tiene datos de tramos: ni se pide ni se pinta nada del CERO
  const cero = tramos ? null : seleccion.cero;
  const refresco = useRefresco();
  const resumen = useBackend(cero ? `res|${cero}|${d.desde}|${d.hasta}` : null, (s) => fetchResumen({ cero: cero!, desde: d.desde, hasta: d.hasta }, s), refresco);
  // Detalle pide solo los últimos 14 días del período (el backend da puntos de 15 min, o de 5 min si son ≤ 3 días)
  const ventana = useMemo(() => {
    if (d.modo !== 'detalle') return { desde: d.desde, hasta: d.hasta };
    const ini = sumarDias(d.hasta, -(DIAS_DETALLE - 1));
    return { desde: ini > d.desde ? ini : d.desde, hasta: d.hasta };
  }, [d.modo, d.desde, d.hasta]);
  const series = useBackend(
    cero ? `ser|${cero}|${ventana.desde}|${ventana.hasta}|${d.variable}|${d.punto ?? ''}` : null,
    (s) => fetchSeries({ cero: cero!, desde: ventana.desde, hasta: ventana.hasta, variable: d.variable, punto: d.punto }, s),
    refresco,
  );
  const [actualizado, setActualizado] = useState(() => horaColombia(new Date()));
  const { setCiclo } = d;
  useEffect(() => { if (resumen.status === 'data') setActualizado(horaColombia(new Date())); }, [resumen.status, refresco]);
  useEffect(() => { setCiclo(null); }, [cero, setCiclo]);

  const r = resumen.status === 'data' ? resumen.data : null;
  // Batería para el anillo de la barra: null del backend = «no aplica»; sin CERO o sin respuesta = «pendiente»
  const { setBateria } = d;
  const bat = r?.info.bateria;
  const caja = r?.info.caja_codigo;
  useEffect(() => {
    if (!cero || !r) setBateria({ tipo: 'pendiente' });
    else if (bat && bat.pct !== null && bat.pct !== undefined) setBateria({ tipo: 'valor', pct: bat.pct, instante: bat.instante });
    else setBateria({ tipo: 'noaplica', motivo: caja ? `El ESP32 de ${caja} se alimenta de la fuente 110→5 V de la caja: solo el prototipo de L1-C01 envía NIVEL_BATERIA.` : 'El CERO no está en una caja.' });
  }, [cero, r, bat, caja, setBateria]);
  if (tramos) {
    return (
      <div className={styles.pagina} data-testid="dashboard-pantallas">
        <p className={styles.dbtr}>El dashboard aún no tiene datos de tramos</p>
      </div>
    );
  }
  return (
    <div className={styles.pagina} data-testid="dashboard-pantallas">
      <div className={styles.dbx}>
        <div className={styles.dbcol}>
          <DashDona cero={cero} r={r} d={d} />
          <DashResumen cero={cero} r={r} d={d} />
        </div>
        <div className={styles.dbcol}>
          <DashTendencia cero={cero} estado={series} d={d} rango={ventana} bloques={r?.bloques ?? []} />
          <DashUbicacion arbol={arbol} cero={cero} r={r} />
        </div>
      </div>
      {cero && resumen.status === 'error' && (
        <div className={styles.err} role="alert" style={{ position: 'absolute', left: 16, bottom: 14, background: 'var(--pan)', padding: '6px 12px', border: '1px solid var(--err)', borderRadius: 4 }}>
          {resumen.message}
          {resumen.reintentar && <BotonReintentar onClick={resumen.reintentar} />}
        </div>
      )}
      <span className={styles.dbact} title="El tablero se actualiza solo cada 5 minutos">Actualizado {actualizado}</span>
    </div>
  );
}
