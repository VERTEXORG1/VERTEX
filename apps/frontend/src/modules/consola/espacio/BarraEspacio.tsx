import { useState } from 'react';
import { DialogoEspacio } from './DialogoEspacio';
import { nivelEspacio, pct, resumenEspacio } from './formato';
import { useEspacio } from './useEspacio';
import styles from './espacio.module.css';

/**
 * Barra de espacio en disco de la barra superior (Etapa 5). Una sola marca: el umbral de purga
 * (ninguna si es «nunca»). Al hacer clic abre la ventana «Espacio y retención».
 */
export function BarraEspacio() {
  const { espacio, error, recargar } = useEspacio();
  const [abierta, setAbierta] = useState(false);

  const abrir = () => setAbierta(true);
  const nivel = espacio ? nivelEspacio(espacio.porcentaje, espacio.umbralPct) : 'ok';
  const lleno = espacio ? Math.min(100, Math.max(0, espacio.porcentaje)) : 0;
  const titulo = espacio ? resumenEspacio(espacio) : error ? 'No se pudo leer el espacio en disco' : 'Leyendo el espacio en disco…';

  return (
    <>
      <button type="button" className={styles.etiqueta} onClick={abrir} aria-haspopup="dialog" title={`${titulo}. Clic para ver espacio y retención`}>
        ESPACIO · {espacio ? `${pct(espacio.porcentaje)} %` : error ? 'SIN DATO' : '…'}
      </button>
      <span
        className={`${styles.bar} ${styles[nivel]}`}
        role="meter"
        aria-label="Espacio en disco ocupado"
        aria-valuemin={0}
        aria-valuemax={100}
        aria-valuenow={espacio ? espacio.porcentaje : undefined}
        aria-valuetext={titulo}
        title={titulo}
        onClick={abrir}
      >
        <b style={{ width: `${lleno}%` }} />
        {espacio && espacio.umbralPct !== null && <u data-testid="marca-umbral" style={{ left: `${espacio.umbralPct}%` }} />}
      </span>
      {abierta && <DialogoEspacio espacio={espacio} onCerrar={() => setAbierta(false)} onCambio={recargar} />}
    </>
  );
}
