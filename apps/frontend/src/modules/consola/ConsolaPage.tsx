import { useEffect, useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { DEMO_MODE } from '../../shared/api';
import { LogoutIcon } from '../dashboard/LogoutIcon';
import { leerOpcion, listarSondas } from './consola.service';
import type { OpcionActiva, Sonda } from './consola.service';
import { RequiereAdmin } from './RequiereAdmin';
import { SelectorOpcion } from './SelectorOpcion';
import styles from './consola.module.css';

interface ConsolaPageProps {
  onVolver: () => void;
  onLogout: () => void;
}

type Pestana = 'distribucion' | 'detalle';

/** dd/mm/aaaa hh:mm UTC, as the rest of the dashboard */
function fechaUtc(iso: string | null): string {
  if (!iso) return '—';
  const d = new Date(iso);
  const dos = (n: number) => String(n).padStart(2, '0');
  return `${dos(d.getUTCDate())}/${dos(d.getUTCMonth() + 1)}/${d.getUTCFullYear()} ${dos(d.getUTCHours())}:${dos(d.getUTCMinutes())} UTC`;
}

function Detalle() {
  const [sondas, setSondas] = useState<Sonda[] | null>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    let vigente = true;
    listarSondas().then(
      (s) => vigente && setSondas(s),
      (err: unknown) => vigente && setError(err instanceof Error ? err.message : 'No se pudo cargar la lista de sondas.'),
    );
    return () => {
      vigente = false;
    };
  }, []);

  if (error)
    return (
      <p className={styles.error} role="alert">
        {error}
      </p>
    );
  if (!sondas) return <p className={styles.vacio}>Cargando…</p>;
  if (sondas.length === 0) return <p className={styles.vacio}>No hay sondas registradas.</p>;

  return (
    <div className={styles.tablaCaja}>
      <table className={styles.tabla}>
        <thead>
          <tr>
            <th>ROM</th>
            <th>Alias</th>
            <th>Estado</th>
            <th>CERO asignado</th>
            <th>Desde</th>
          </tr>
        </thead>
        <tbody>
          {sondas.map((s) => (
            <tr key={s.rom}>
              <td className={styles.rom}>{s.rom}</td>
              <td>{s.alias ?? '—'}</td>
              <td>
                <span className={s.estado === 'activa' ? styles.estadoActiva : styles.estadoBaja}>
                  {s.estado === 'activa' ? 'Activa' : 'Baja'}
                </span>
              </td>
              <td>{s.cero ?? 'Sin asignar'}</td>
              <td>{fechaUtc(s.desde)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** Administrator console (F04 stage 1): capture option selector and probe list; the plant layout comes in stage 2 */
export function ConsolaPage({ onVolver, onLogout }: ConsolaPageProps) {
  const [opcion, setOpcion] = useState<OpcionActiva | null>(null);
  const [errorOpcion, setErrorOpcion] = useState('');
  const [pestana, setPestana] = useState<Pestana>('distribucion');

  useEffect(() => {
    let vigente = true;
    leerOpcion().then(
      (o) => vigente && setOpcion(o),
      (err: unknown) => vigente && setErrorOpcion(err instanceof Error ? err.message : 'No se pudo leer la opción.'),
    );
    return () => {
      vigente = false;
    };
  }, []);

  return (
    <RequiereAdmin>
      <div className={styles.page}>
        <header className={styles.header}>
          <button type="button" className={styles.volver} onClick={onVolver} aria-label="Volver al dashboard" title="Volver al dashboard">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
              <path d="M15 5l-7 7 7 7" />
            </svg>
          </button>
          <div className={styles.logoMark}>
            <img src={emblema} alt="" />
          </div>
          <h1 className={styles.titulo}>Consola</h1>
          <button type="button" className={styles.volver} onClick={onLogout} aria-label="Cerrar sesión" title="Cerrar sesión">
            <LogoutIcon />
          </button>
        </header>

        <main className={styles.contenido}>
          {errorOpcion && (
            <p className={styles.error} role="alert">
              {errorOpcion}
            </p>
          )}
          {opcion && <SelectorOpcion actual={opcion} soloLectura={DEMO_MODE} onCambio={setOpcion} />}

          <div className={styles.pestanas} role="tablist" aria-label="Secciones de la consola">
            {(['distribucion', 'detalle'] as const).map((p) => (
              <button
                key={p}
                type="button"
                role="tab"
                aria-selected={pestana === p}
                className={`${styles.pestana} ${pestana === p ? styles.pestanaActiva : ''}`}
                onClick={() => setPestana(p)}
              >
                {p === 'distribucion' ? 'Distribución' : 'Detalle'}
              </button>
            ))}
          </div>

          <div role="tabpanel">
            {pestana === 'distribucion' ? <p className={styles.marcador}>Se construye en la Etapa 2</p> : <Detalle />}
          </div>
        </main>
      </div>
    </RequiereAdmin>
  );
}
