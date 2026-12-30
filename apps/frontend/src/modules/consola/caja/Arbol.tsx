import { useState } from 'react';
import { Ico } from '../Iconos';
import type { NombreIcono } from '../Iconos';
import type { Caja } from '../planta.types';
import { mismaSeleccion } from './seleccion';
import type { Seleccion } from './seleccion';
import styles from '../d4.module.css';

interface ArbolProps {
  caja: Caja;
  sel: Seleccion;
  onSel: (s: Seleccion) => void;
  celular?: boolean;
}

interface FilaProps {
  icono: NombreIcono;
  texto: string;
  vacio?: boolean;
  activa: boolean;
  onElegir: () => void;
}

function Fila({ icono, texto, vacio = false, activa, onElegir }: FilaProps) {
  return (
    <button type="button" className={`${styles.tn} ${activa ? styles.on : ''} ${vacio ? styles.vacio : ''}`} aria-current={activa ? 'true' : undefined} onClick={onElegir}>
      <Ico n={icono} />
      {texto}
    </button>
  );
}

/** Árbol de la caja, solo con nombres: Nodo ESP32 y, por cada punto, Inversor, CERO (motor) y Sonda */
export function Arbol({ caja, sel, onSel, celular = false }: ArbolProps) {
  const [cerradas, setCerradas] = useState<Set<number>>(() => new Set());
  const [plegado, setPlegado] = useState(celular);
  const alternar = (n: number) =>
    setCerradas((actual) => {
      const nuevo = new Set(actual);
      if (!nuevo.delete(n)) nuevo.add(n);
      return nuevo;
    });

  return (
    <aside className={styles.tree} aria-label={`Árbol de la caja ${caja.caja}`}>
      {celular ? (
        <button type="button" className={styles.plegar} aria-expanded={!plegado} onClick={() => setPlegado((p) => !p)}>
          {`CAJA ${caja.caja}`}
          <Ico n="chev" size={12} className={`${styles.cv} ${plegado ? '' : styles.o}`} />
        </button>
      ) : (
        <h5>{`CAJA ${caja.caja}`}</h5>
      )}
      {!plegado && (
        <>
          <button type="button" className={`${styles.tn} ${styles.rt} ${mismaSeleccion(sel, { tipo: 'caja' }) ? styles.on : ''}`} onClick={() => onSel({ tipo: 'caja' })}>
            <Ico n="box" />
            {caja.caja}
          </button>
          {caja.activa && (
            <div className={styles.tg}>
              <Fila icono="chip" texto="Nodo ESP32" vacio={!caja.nodo} activa={mismaSeleccion(sel, { tipo: 'nodo' })} onElegir={() => onSel({ tipo: 'nodo' })} />
              {caja.puntos.map((t) => {
                const abierta = !cerradas.has(t.punto);
                return (
                  <div key={t.punto}>
                    <button type="button" className={`${styles.tn} ${styles.rt2}`} aria-expanded={abierta} onClick={() => alternar(t.punto)}>
                      <Ico n="chev" size={12} className={`${styles.cv} ${abierta ? styles.o : ''}`} />
                      {`Punto ${t.punto}`}
                    </button>
                    {abierta && (
                      <div className={styles.tg}>
                        <Fila
                          icono="inv"
                          texto={t.inversor ? `Inversor ${t.inversor.modelo}` : 'Sin inversor'}
                          vacio={!t.inversor}
                          activa={mismaSeleccion(sel, { tipo: 'inversor', punto: t.punto })}
                          onElegir={() => onSel({ tipo: 'inversor', punto: t.punto })}
                        />
                        <Fila
                          icono="motor"
                          texto={t.cero ? `${t.cero} (motor)` : 'Sin CERO'}
                          vacio={!t.cero}
                          activa={mismaSeleccion(sel, { tipo: 'cero', punto: t.punto })}
                          onElegir={() => onSel({ tipo: 'cero', punto: t.punto })}
                        />
                        <Fila
                          icono="sonda"
                          texto={t.sonda ? 'Sonda' : 'Sin sonda'}
                          vacio={!t.sonda}
                          activa={mismaSeleccion(sel, { tipo: 'sonda', punto: t.punto })}
                          onElegir={() => onSel({ tipo: 'sonda', punto: t.punto })}
                        />
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </>
      )}
    </aside>
  );
}
