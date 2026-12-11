import { useEffect, useState } from 'react';
import type { DashEstado } from './dashEstado';
import { DVAR } from './dashComun';
import { diaColombia } from './dash.service';
import styles from './dash.module.css';

/** Cabecera de la pestaña Dashboard: Desde → Hasta y los 7 botones de variable (boceto C3) */
export function DashCabecera({ d, necesitaCero }: { d: DashEstado; necesitaCero: boolean }) {
  const [a, setA] = useState(d.desde);
  const [b, setB] = useState(d.hasta);
  const [msg, setMsg] = useState('');
  useEffect(() => {
    setA(d.desde);
    setB(d.hasta);
    setMsg('');
  }, [d.desde, d.hasta]);

  // Rango con datos: del primer dato del CERO a hoy (días de Colombia)
  const min = necesitaCero ? '' : d.primerDia ?? '';
  const max = diaColombia(new Date().toISOString());
  const dma = (x: string) => x.split('-').reverse().join('/');
  const cambiar = (na: string, nb: string, campo: 'a' | 'b') => {
    setA(na);
    setB(nb);
    if (!na || !nb) return;
    if (na > nb) return setMsg('«Hasta» debe ser igual o posterior a «Desde».');
    const x = campo === 'a' ? na : nb;
    if (min && (x < min || x > max)) return setMsg(`Fuera del rango con datos (${dma(min)} – ${dma(max)}).`);
    setMsg('');
    d.setRango(na, nb);
  };

  return (
    <div className={styles.dbtop}>
      <div className={styles.dbperw}>
        <div className={`${styles.dbper} ${msg ? styles.mal : ''}`} title={necesitaCero ? 'Elige un CERO en el árbol' : min ? `Rango con datos: ${dma(min)} – ${dma(max)}` : 'Rango de consulta (días de Colombia)'}>
          <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
            <rect x="1.5" y="2.5" width="13" height="12" rx="1.5" fill="none" stroke="currentColor" />
            <path d="M1.5 6h13M5 1v3M11 1v3" stroke="currentColor" />
          </svg>
          <span>Desde</span>
          <input type="date" aria-label="Desde" value={a} disabled={necesitaCero} min={min || undefined} max={max} onChange={(e) => cambiar(e.target.value, b, 'a')} />
          <span className={styles.dbar}>→</span>
          <span>Hasta</span>
          <input type="date" aria-label="Hasta" value={b} disabled={necesitaCero} min={min || undefined} max={max} onChange={(e) => cambiar(a, e.target.value, 'b')} />
        </div>
        <div className={styles.dbmsg} role="alert">{msg}</div>
      </div>
      <div className={styles.dbvars} role="radiogroup" aria-label="Variable de la tendencia">
        {DVAR.map((x) => (
          <button
            key={x.id}
            type="button"
            role="radio"
            aria-checked={x.id === d.variable}
            className={`${styles.dbvb} ${x.id === d.variable ? styles.on : ''}`}
            title={`${x.n} (${x.u})`}
            onClick={() => d.setVariable(x.id)}
          >
            <i />
            <span>{x.corto}</span>
          </button>
        ))}
      </div>
    </div>
  );
}
