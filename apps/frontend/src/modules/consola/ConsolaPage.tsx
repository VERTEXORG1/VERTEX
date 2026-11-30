import { useCallback, useState } from 'react';
import { leerSesion } from '../auth/auth.service';
import { CajaPage } from './caja/CajaPage';
import { Cabecera, CabeceraCelular } from './comun';
import { Simbolos } from './Iconos';
import { DistribucionPage } from './distribucion/DistribucionPage';
import type { Caja } from './planta.types';
import { RequiereAdmin } from './RequiereAdmin';
import { useCelular } from './useCelular';
import { usePlanta } from './usePlanta';
import styles from './d4.module.css';

interface ConsolaPageProps {
  onVolver: () => void;
  onLogout: () => void;
  /** Solo para la vista previa de desarrollo: abre directo la vista de esta caja */
  cajaInicial?: string | null;
}

/**
 * Consola de administrador, copia fiel del boceto D4: "Dashboard" vuelve a VERTEX y "Distribución" muestra el plano de la planta.
 * Un clic en una caja abre SOLO esa caja (árbol, figura y ficha); la barra muestra entonces "Detalle" y un botón "← Volver" regresa a la Distribución. Nunca se ve en la demo.
 */
export function ConsolaPage({ onVolver, onLogout, cajaInicial = null }: ConsolaPageProps) {
  const [codigo, setCodigo] = useState<string | null>(cajaInicial);
  const [foco, setFoco] = useState<number | null>(null);
  const [activar, setActivar] = useState(false);
  const [version, setVersion] = useState(0);
  const alCambiar = useCallback(() => setVersion((v) => v + 1), []);
  const { planta, error } = usePlanta(version);
  const celular = useCelular();

  const abrirCaja = (c: Caja, conActivacion = false) => {
    setFoco(null);
    setActivar(conActivacion);
    setCodigo(c.caja);
  };
  const aDistribucion = (linea?: number) => {
    setFoco(linea ?? null);
    setActivar(false);
    setCodigo(null);
  };

  const sesion = leerSesion();
  const rol = `Administrador${sesion?.username ? ` · ${sesion.username}` : ''}`;
  const caja = codigo && planta ? planta.lineas.flatMap((l) => l.cajas).find((c) => c.caja === codigo) : undefined;

  const enDetalle = !!(planta && codigo && caja);
  let cuerpo;
  if (!planta) {
    cuerpo = (
      <p className={styles.nota} style={{ padding: 16 }} role={error ? 'alert' : undefined}>
        {error || 'Cargando…'}
      </p>
    );
  } else if (codigo && caja) {
    cuerpo = <CajaPage key={caja.caja} caja={caja} planta={planta} version={version} onCambio={alCambiar} onDistribucion={aDistribucion} celular={celular} activarInicial={activar} />;
  } else {
    cuerpo = <DistribucionPage lineas={planta.lineas} onAbrir={abrirCaja} foco={foco} celular={celular} />;
  }

  return (
    <RequiereAdmin>
      <div className={`${styles.root} ${celular ? styles.movil : ''}`}>
        <Simbolos />
        {celular ? (
          <CabeceraCelular onVolver={onVolver} onDistribucion={() => aDistribucion()} onLogout={onLogout} detalle={enDetalle} />
        ) : (
          <Cabecera rol={rol} onVolver={onVolver} onDistribucion={() => aDistribucion()} onLogout={onLogout} detalle={enDetalle} />
        )}
        {cuerpo}
      </div>
    </RequiereAdmin>
  );
}
