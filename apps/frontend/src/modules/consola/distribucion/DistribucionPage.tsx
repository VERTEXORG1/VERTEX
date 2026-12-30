import { useCallback, useEffect, useState } from 'react';
import { Ico } from '../Iconos';
import { LeyendaMarcas, Pill, RielAvisos } from '../comun';
import { MARCAS } from '../marcas';
import type { Caja, LineaPlanta, Punto } from '../planta.types';
import { GloboPendientes } from './GloboPendientes';
import type { GloboAbierto } from './GloboPendientes';
import { LineaDesk } from './LineaDesk';
import { Disponibles } from './Disponibles';
import { LineaMovil } from './LineaMovil';
import { exportarDistribucion } from './utilidades';
import styles from '../d4.module.css';
import l from './marcoL.module.css';

interface DistribucionPageProps {
  lineas: LineaPlanta[];
  /** Clic (o Enter) en una caja activa: abre su vista. "Activar" en una caja deshabilitada la abre con el formulario de activación (activar = true) */
  onAbrir: (caja: Caja, activar?: boolean) => void;
  /** Línea a la que se vuelve desde una miga del camino */
  foco?: number | null;
  celular?: boolean;
  /** CEROS sin punto (banco de mecánicos), al final de la Distribución */
  disponibles?: string[];
  /** Dentro del recuadro en «L»: los avisos (Baliza, Huérfanas, 24 h) están en la columna */
  marcoL?: boolean;
}

/** Baja hasta la línea de la miga a la que se volvió */
function useIrALinea(foco: number | null | undefined) {
  useEffect(() => {
    if (foco) document.getElementById(`vx-linea-${foco}`)?.scrollIntoView?.({ block: 'start' });
  }, [foco]);
}

/** Cuadro A del boceto D4: leyenda arriba, riel de avisos, Exportar lista y las líneas */
export function DistribucionPage({ lineas, onAbrir, foco, celular = false, disponibles = [], marcoL = false }: DistribucionPageProps) {
  useIrALinea(foco);
  const [globo, setGlobo] = useState<GloboAbierto | null>(null);
  const cerrarGlobo = useCallback(() => setGlobo(null), []);
  const abrirGlobo = useCallback((caja: Caja, punto: Punto, el: Element) => {
    setGlobo((g) => (g && g.caja.caja === caja.caja && g.punto.punto === punto.punto ? null : { caja, punto, el }));
  }, []);
  const globoVista = globo && <GloboPendientes key={`${globo.caja.caja}-${globo.punto.punto}`} abierto={globo} onCerrar={cerrarGlobo} />;

  if (celular) {
    return (
      <>
        <div className={styles.pleg}>
          <h4>CÓMO LEER LAS MARCAS · color + ícono + texto</h4>
          <div className={styles.chips}>
            {MARCAS.map((m) => (
              <Pill key={m.nombre} fondo={m.fondo} tinta={m.tinta} icono={m.icono}>
                {m.nombre}
              </Pill>
            ))}
          </div>
        </div>
        <div className={styles.prail}>
          <span className={`${styles.mc} ${styles.r}`}>
            <b>—</b> Baliza
          </span>
          <span className={`${styles.mc} ${styles.v}`}>
            <b>—</b> Huérfana
          </span>
          <span className={`${styles.mc} ${styles.o}`}>
            <b>—</b> Avisos 24 h
          </span>
        </div>
        <div className={styles.pln}>
          {lineas.map((l) => (
            <LineaMovil key={l.linea} linea={l} onAbrir={onAbrir} onPendientes={abrirGlobo} />
          ))}
        </div>
        <Disponibles ceros={disponibles} />
        {globoVista}
      </>
    );
  }

  const exportar = (
    <button type="button" className={`${styles.btn} ${styles.exp}`} onClick={() => exportarDistribucion(lineas)}>
      <Ico n="down" />
      Exportar lista
    </button>
  );
  return (
    <>
      {marcoL ? (
        // Recuadro en «L»: los avisos están en la columna; sin «Cómo leer las marcas» (pedido del usuario, 02/12/2026)
        <div className={`${l.cabecera} ${l.soloExportar}`}>
          {exportar}
        </div>
      ) : (
        <>
          <LeyendaMarcas />
          <div className={styles.rail}>
            <RielAvisos />
            {exportar}
          </div>
        </>
      )}
      <div className={styles.lines}>
        {lineas.map((l, i) => (
          <LineaDesk key={l.linea} linea={l} indice={i} total={lineas.length} onAbrir={onAbrir} onPendientes={abrirGlobo} />
        ))}
      </div>
      <Disponibles ceros={disponibles} />
      {globoVista}
    </>
  );
}
