import { useCallback, useRef, useState } from 'react';
import { ICONOS_L } from './BarraL';
import type { PestanaL } from './BarraL';
import { ColumnaDistribucion } from './distribucion/ColumnaDistribucion';
import { MarcoL } from './MarcoL';
import type { Marco } from './MarcoL';
import { leerSesion } from '../auth/auth.service';
import { CajaPage } from './caja/CajaPage';
import { CambiosEstadoPage } from './cambios/CambiosEstadoPage';
import { useCambiosEstado } from './cambios/useCambiosEstado';
import { ProduccionPage } from './produccion/ProduccionPage';
import { RegistroCambiosPage } from './registro/RegistroCambiosPage';
import { ErroresMinadoPage } from '../admin/ErroresMinadoPage';
import { Cabecera, CabeceraCelular } from './comun';
import { Simbolos } from './Iconos';
import { DistribucionPage } from './distribucion/DistribucionPage';
import type { Caja } from './planta.types';
import { RequiereAdmin } from './RequiereAdmin';
import { useCelular } from './useCelular';
import type { SeccionConsola } from './BarraConsola';
import { useDisponibles } from './useDisponibles';
import { usePlanta } from './usePlanta';
import styles from './d4.module.css';

interface ConsolaPageProps {
  onVolver: () => void;
  onLogout: () => void;
  /** Solo para la vista previa de desarrollo: abre directo la vista de esta caja */
  cajaInicial?: string | null;
  /** Sección con la que abre (botones de la consola en el dashboard); por defecto Distribución */
  seccionInicial?: SeccionConsola;
  /** Dentro de la pestaña Administración de C3: sin logo ni barra propios (los da C3); solo un selector de sección */
  embebida?: boolean;
  /** Gestión de usuarios (solo administrador): botón en el selector de secciones de la pestaña Administración */
  onUsuarios?: () => void;
}

/**
 * Consola de administrador, copia fiel del boceto D4: "Dashboard" vuelve a VERTEX y "Distribución" muestra el plano de la planta.
 * Un clic en una caja abre SOLO esa caja (árbol, figura y ficha); la barra muestra entonces "Detalle" y un botón "← Volver" regresa a la Distribución. Nunca se ve en la demo.
 */
export function ConsolaPage({ onVolver, onLogout, cajaInicial = null, seccionInicial = 'distribucion', embebida = false, onUsuarios }: ConsolaPageProps) {
  const [codigo, setCodigo] = useState<string | null>(cajaInicial);
  const [foco, setFoco] = useState<number | null>(null);
  const [activar, setActivar] = useState(false);
  const [version, setVersion] = useState(0);
  const alCambiar = useCallback(() => setVersion((v) => v + 1), []);
  const { planta, error } = usePlanta(version);
  const disponibles = useDisponibles(version);
  const celular = useCelular();
  const [enCambios, setEnCambios] = useState(seccionInicial === 'cambios');
  const [enRegistro, setEnRegistro] = useState(seccionInicial === 'registro');
  const [enProduccion, setEnProduccion] = useState(seccionInicial === 'produccion');
  const [enMinado, setEnMinado] = useState(seccionInicial === 'minado');
  const cambios = useCambiosEstado();
  const contenidoRef = useRef<HTMLDivElement>(null);

  const abrirCaja = (c: Caja, conActivacion = false) => {
    setFoco(null);
    setActivar(conActivacion);
    setCodigo(c.caja);
  };
  const aDistribucion = (linea?: number) => {
    setEnCambios(false);
    setEnRegistro(false);
    setEnProduccion(false);
    setEnMinado(false);
    setFoco(linea ?? null);
    setActivar(false);
    setCodigo(null);
  };

  const sesion = leerSesion();
  const rol = `Administrador${sesion?.username ? ` · ${sesion.username}` : ''}`;
  const caja = codigo && planta ? planta.lineas.flatMap((l) => l.cajas).find((c) => c.caja === codigo) : undefined;

  const enDetalle = !enCambios && !enRegistro && !enProduccion && !enMinado && !!(planta && codigo && caja);
  const aCambios = () => {
    setEnCambios(true);
    setEnRegistro(false);
    setEnProduccion(false);
    setEnMinado(false);
    setCodigo(null);
    cambios.recargar();
  };
  const aRegistro = () => {
    setEnRegistro(true);
    setEnCambios(false);
    setEnProduccion(false);
    setEnMinado(false);
    setCodigo(null);
  };
  const aProduccion = () => {
    setEnProduccion(true);
    setEnRegistro(false);
    setEnCambios(false);
    setEnMinado(false);
    setCodigo(null);
  };
  const aMinado = () => {
    setEnMinado(true);
    setEnProduccion(false);
    setEnRegistro(false);
    setEnCambios(false);
    setCodigo(null);
  };
  // Recuadro en «L» (boceto D6, 02/12/2026): Distribución, Cambios de estado, Registro y Producción,
  // en computador y en teléfono acostado. La vista de una caja y el teléfono vertical siguen como antes.
  const enMarco = !embebida && !celular && !enDetalle && (enCambios || enRegistro || enProduccion || enMinado || !!planta);
  const pestanas = (): PestanaL[] => [
    { clave: 'dashboard', texto: 'Dashboard', icono: ICONOS_L.dashboard, onClick: onVolver },
    { clave: 'distribucion', texto: 'Distribución', icono: ICONOS_L.distribucion, activa: !enCambios && !enRegistro && !enProduccion && !enMinado, onClick: () => aDistribucion() },
    { clave: 'cambios', texto: 'Cambios de estado', icono: ICONOS_L.cambios, activa: enCambios, cuenta: cambios.lista?.pendientes_total ?? 0, onClick: aCambios },
    { clave: 'registro', texto: 'Registro de cambios', icono: ICONOS_L.registro, activa: enRegistro, onClick: aRegistro },
    { clave: 'produccion', texto: 'Producción', icono: ICONOS_L.produccion, activa: enProduccion, onClick: aProduccion },
    { clave: 'minado', texto: 'Errores del minado', icono: ICONOS_L.minado, activa: enMinado, onClick: aMinado },
  ];
  // Cada pantalla entrega su columna y su cuerpo; sin marco (celular) solo se pinta el cuerpo
  const marco: Marco = (columna, contenido) =>
    enMarco ? (
      <MarcoL pestanas={pestanas()} usuario={sesion?.username ?? ''} columna={columna} contenidoRef={contenidoRef}>
        {contenido}
      </MarcoL>
    ) : (
      contenido
    );

  let cuerpo;
  if (enMinado) {
    cuerpo = <ErroresMinadoPage marco={marco} onLogout={onLogout} />;
  } else if (enProduccion) {
    cuerpo = <ProduccionPage marco={marco} onLogout={onLogout} />;
  } else if (enRegistro) {
    cuerpo = <RegistroCambiosPage marco={marco} onLogout={onLogout} />;
  } else if (enCambios) {
    cuerpo = <CambiosEstadoPage lista={cambios.lista} error={cambios.error} onRecargar={cambios.recargar} actualizado={cambios.actualizado} marco={marco} onLogout={onLogout} />;
  } else if (!planta) {
    cuerpo = (
      <p className={styles.nota} style={{ padding: 16 }} role={error ? 'alert' : undefined}>
        {error || 'Cargando…'}
      </p>
    );
  } else if (codigo && caja) {
    cuerpo = <CajaPage key={caja.caja} caja={caja} planta={planta} version={version} onCambio={alCambiar} onDistribucion={aDistribucion} celular={celular} activarInicial={activar} />;
  } else {
    cuerpo = <DistribucionPage lineas={planta.lineas} onAbrir={abrirCaja} foco={foco} celular={celular} disponibles={disponibles} marcoL={!celular && !embebida} />;
  }

  if (enMarco) {
    // Distribución: su columna (avisos y líneas) se arma aquí porque necesita la planta y el área que desplaza
    if (!enCambios && !enRegistro && !enProduccion && !enMinado && planta) {
      return marco(<ColumnaDistribucion lineas={planta.lineas} disponibles={disponibles.length} contenedor={contenidoRef} onLogout={onLogout} onAbrir={abrirCaja} />, cuerpo);
    }
    return cuerpo;
  }

  if (embebida) {
    const secciones: { texto: string; activa: boolean; ir: () => void }[] = [
      { texto: 'Distribución', activa: !enCambios && !enRegistro && !enProduccion && !enMinado, ir: () => aDistribucion() },
      { texto: 'Cambios de estado', activa: enCambios, ir: aCambios },
      { texto: 'Registro de cambios', activa: enRegistro, ir: aRegistro },
      { texto: 'Producción', activa: enProduccion, ir: aProduccion },
      { texto: 'Errores del minado', activa: enMinado, ir: aMinado },
    ];
    return (
      <RequiereAdmin>
        <div className={styles.root} style={{ minHeight: 0 }}>
          <Simbolos />
          <nav aria-label="Secciones de la consola" style={{ display: 'flex', gap: 6, padding: '8px 12px', flexWrap: 'wrap' }}>
            {secciones.map((x) => (
              <button key={x.texto} type="button" onClick={x.ir} aria-current={x.activa ? 'page' : undefined} style={{ padding: '5px 11px', cursor: 'pointer', font: 'inherit', fontWeight: x.activa ? 700 : 400 }}>
                {x.texto}
              </button>
            ))}
            {onUsuarios && (
              <button type="button" onClick={onUsuarios} style={{ padding: '5px 11px', cursor: 'pointer', font: 'inherit' }}>
                Usuarios
              </button>
            )}
          </nav>
          {cuerpo}
        </div>
      </RequiereAdmin>
    );
  }

  return (
    <RequiereAdmin>
      <div className={`${styles.root} ${celular ? styles.movil : ''}`}>
        <Simbolos />
        {celular ? (
          <CabeceraCelular onVolver={onVolver} onDistribucion={() => aDistribucion()} onLogout={onLogout} detalle={enDetalle} cambios={enCambios} onCambios={aCambios} registro={enRegistro} onRegistro={aRegistro} produccion={enProduccion} onProduccion={aProduccion} minado={enMinado} onMinado={aMinado} pendientes={cambios.lista?.pendientes_total ?? 0} />
        ) : (
          <Cabecera
            rol={rol}
            onVolver={onVolver}
            onDistribucion={() => aDistribucion()}
            onLogout={onLogout}
            detalle={enDetalle}
            cambios={enCambios}
            onCambios={aCambios}
            registro={enRegistro}
            onRegistro={aRegistro}
            produccion={enProduccion}
            onProduccion={aProduccion}
            minado={enMinado}
            onMinado={aMinado}
            pendientes={cambios.lista?.pendientes_total ?? 0}
          />
        )}
        {cuerpo}
      </div>
    </RequiereAdmin>
  );
}
