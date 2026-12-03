import { useEffect, useMemo, useState } from 'react';
import type { RefObject } from 'react';
import emblema from '../../../assets/vertex-emblema.jpg';
import { Ico } from '../Iconos';
import type { NombreIcono } from '../Iconos';
import type { Caja, LineaPlanta } from '../planta.types';
import { balizasDe, nodoCompleto, totalBalizas } from './balizas';
import type { Baliza } from './balizas';
import styles from './marcoL.module.css';

/** Los tres avisos de la Distribución (antes en el riel sobre las líneas): llegan en la Etapa 3 */
const AVISOS: { clave: string; texto: string; corto: string; icono: NombreIcono; color: string }[] = [
  { clave: 'baliza', texto: 'Baliza encendida', corto: 'Baliza', icono: 'baliza', color: '#FF6B61' },
  { clave: 'huer', texto: 'Sesiones huérfanas', corto: 'Huérfanas', icono: 'huer', color: '#B48CFF' },
  { clave: 'alerta', texto: 'Avisos de 24 h', corto: 'Avisos 24 h', icono: 'alerta', color: '#FFB547' },
];
const PENDIENTE = 'Pendiente · llega en la Etapa 3';

/** Cajas activas, cajas y CEROS conectados de una línea */
export function resumenLinea(l: LineaPlanta) {
  return {
    activas: l.cajas.filter((c) => c.activa).length,
    cajas: l.cajas.length,
    ceros: l.cajas.reduce((n, c) => n + c.tomas.filter((t) => !!t.cero).length, 0),
  };
}

/** Línea que está arriba en el área que desplaza (la que se está viendo) */
function useLineaVisible(contenedor: RefObject<HTMLElement | null>, lineas: LineaPlanta[]) {
  const [visible, setVisible] = useState<number | null>(lineas[0]?.linea ?? null);
  useEffect(() => {
    const el = contenedor.current;
    if (!el) return;
    const medir = () => {
      const tope = el.getBoundingClientRect().top + 90;
      let actual = lineas[0]?.linea ?? null;
      for (const l of lineas) {
        const fila = document.getElementById(`vx-linea-${l.linea}`);
        if (fila && fila.getBoundingClientRect().top <= tope) actual = l.linea;
      }
      setVisible(actual);
    };
    medir();
    el.addEventListener('scroll', medir, { passive: true });
    return () => el.removeEventListener('scroll', medir);
  }, [contenedor, lineas]);
  return visible;
}

interface ColumnaDistribucionProps {
  lineas: LineaPlanta[];
  disponibles: number;
  /** Área que desplaza las líneas (para saber cuál se está viendo) */
  contenedor: RefObject<HTMLElement | null>;
  onLogout: () => void;
  /** Clic en un nodo o toma con baliza: abre la vista de esa caja */
  onAbrir: (caja: Caja) => void;
}

/** Lista desplegada de la baliza, como el árbol: un nodo con una toma va en una fila («L2-C02 · T1»); con todas, el nodo completo y sus tomas debajo */
function ListaBalizas({ balizas, onAbrir }: { balizas: Baliza[]; onAbrir: (caja: Caja) => void }) {
  if (!balizas.length) {
    return (
      <p id="vx-lista-balizas" className={styles.balizaVacia}>
        <Ico n="ok" size={11} /> Ningún nodo con señal sin sonda
      </p>
    );
  }
  return (
    <ul id="vx-lista-balizas" className={styles.balizas} aria-label="Nodos con baliza encendida">
      {balizas.map((b) => {
        const completo = nodoCompleto(b);
        const abrir = () => onAbrir(b.caja);
        if (!completo) {
          return b.tomas.map((t) => (
            <li key={`${b.caja.caja}-${t}`}>
              <button type="button" className={styles.balizaFila} onClick={abrir} title={`Abrir la vista de ${b.caja.caja}: la toma T${t} recibe señal del inversor sin sonda`}>
                <span className={styles.balizaPunto} aria-hidden="true" />
                <Ico n="chip" size={13} />
                <span className={styles.balizaNodo}>{b.caja.caja}</span>
                <span className={styles.balizaToma}>T{t}</span>
              </button>
            </li>
          ));
        }
        return (
          <li key={b.caja.caja}>
            <button type="button" className={styles.balizaFila} onClick={abrir} title={`Abrir la vista de ${b.caja.caja}: todas sus tomas reciben señal sin sonda`}>
              <span className={styles.balizaPunto} aria-hidden="true" />
              <Ico n="chip" size={13} />
              <span className={styles.balizaNodo}>{b.caja.caja}</span>
              <small>nodo completo</small>
            </button>
            <ul className={styles.balizaHijos}>
              {b.tomas.map((t) => (
                <li key={t}>
                  <button type="button" className={styles.balizaFila} onClick={abrir} title={`Abrir la vista de ${b.caja.caja}: la toma T${t} recibe señal del inversor sin sonda`}>
                    <Ico n="inv" size={12} />
                    <span className={styles.balizaToma}>T{t}</span>
                    <small>sin sonda</small>
                  </button>
                </li>
              ))}
            </ul>
          </li>
        );
      })}
    </ul>
  );
}

/**
 * Avisos de 24 h desplegado (02/12/2026): disponibilidad de la red. Con señal / Sin señal, y debajo de cada uno
 * los tramos de tiempo («lun 01/12 · 08:10–09:45»). Por ahora sin datos: el procedimiento que detecta la pérdida
 * de señal por los paquetes que el ESP32 deja de enviar llega en una tarea aparte.
 */
const GRUPOS_SENAL = [
  { clave: 'con', texto: 'Con señal', emoji: '📶', title: 'Tramos en que los nodos enviaron paquetes a tiempo' },
  { clave: 'sin', texto: 'Sin señal', emoji: '📵', title: 'Tramos en que los nodos dejaron de enviar paquetes (se perdió la red)' },
];

function ListaSenal() {
  return (
    <ul id="vx-lista-senal" className={styles.balizas} aria-label="Disponibilidad de la red">
      {GRUPOS_SENAL.map((g) => (
        <li key={g.clave}>
          <div className={styles.senalGrupo} title={g.title}>
            <span className={styles.senalEmoji} aria-hidden="true">
              {g.emoji}
            </span>
            <span className={styles.balizaNodo}>{g.texto}</span>
            <small>—</small>
          </div>
          <p className={styles.senalVacia}>Sin registros todavía</p>
        </li>
      ))}
    </ul>
  );
}

const irA = (id: string) => {
  const quieto = typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  document.getElementById(id)?.scrollIntoView?.({ block: 'start', behavior: quieto ? 'auto' : 'smooth' });
};

/**
 * Columna izquierda del recuadro en «L» en la Distribución (02/12/2026): el logo como en el dashboard,
 * los avisos (Baliza, Huérfanas, Avisos de 24 h) y las líneas con sus cajas y CEROS; clic baja a la línea.
 */
export function ColumnaDistribucion({ lineas, disponibles, contenedor, onLogout, onAbrir }: ColumnaDistribucionProps) {
  const visible = useLineaVisible(contenedor, lineas);
  const balizas = useMemo(() => balizasDe(lineas), [lineas]);
  const nBalizas = totalBalizas(balizas);
  const [balizaAbierta, setBalizaAbierta] = useState(false);
  const [senalAbierta, setSenalAbierta] = useState(false);
  const totalCeros = lineas.reduce((n, l) => n + resumenLinea(l).ceros, 0);
  return (
    <aside className={styles.col} aria-label="Líneas y avisos">
      <div className={styles.logo}>
        <span className={styles.marca}>
          <img src={emblema} alt="" />
        </span>
        <span className={styles.nombre}>
          <b>VERTEX</b>
          <small>Monitoreo de planta</small>
        </span>
      </div>

      <div className={styles.cab}>Avisos</div>
      <ul className={styles.avisos}>
        {AVISOS.map((a) =>
          a.clave === 'baliza' ? (
            <li key={a.clave} style={{ ['--c' as string]: a.color }}>
              <button
                type="button"
                className={`${styles.aviso} ${styles.avisoBoton} ${balizaAbierta ? styles.abierto : ''}`}
                aria-expanded={balizaAbierta}
                aria-controls="vx-lista-balizas"
                onClick={() => setBalizaAbierta((v) => !v)}
                title="Nodo que recibe corriente o voltaje del inversor en una toma sin sonda (no se sabe de qué CERO son los datos)"
              >
                <Ico n="chev" size={10} className={styles.chev} />
                <Ico n={a.icono} size={13} />
                <span>{a.texto}</span>
                <b className={nBalizas > 0 ? styles.alerta : undefined}>{nBalizas}</b>
              </button>
              {balizaAbierta && <ListaBalizas balizas={balizas} onAbrir={onAbrir} />}
            </li>
          ) : a.clave === 'alerta' ? (
            <li key={a.clave} style={{ ['--c' as string]: a.color }}>
              <button
                type="button"
                className={`${styles.aviso} ${styles.avisoBoton} ${senalAbierta ? styles.abierto : ''}`}
                aria-expanded={senalAbierta}
                aria-controls="vx-lista-senal"
                onClick={() => setSenalAbierta((v) => !v)}
                title="Disponibilidad de la red: tramos con señal y sin señal de los nodos"
              >
                <Ico n="chev" size={10} className={styles.chev} />
                <Ico n={a.icono} size={13} />
                <span>{a.texto}</span>
                <b>—</b>
              </button>
              {senalAbierta && <ListaSenal />}
            </li>
          ) : (
            <li key={a.clave} className={styles.aviso} style={{ ['--c' as string]: a.color }} title={`${a.texto}: ${PENDIENTE}`}>
              <Ico n={a.icono} size={13} />
              <span>{a.texto}</span>
              <b>—</b>
            </li>
          ),
        )}
      </ul>

      <div className={styles.cab}>
        Líneas
        <span>{totalCeros} CEROS</span>
      </div>
      <nav className={styles.lineas} aria-label="Líneas">
        {lineas.map((l) => {
          const r = resumenLinea(l);
          const activa = visible === l.linea;
          return (
            <button key={l.linea} type="button" className={`${styles.linea} ${activa ? styles.elegida : ''}`} aria-current={activa ? 'location' : undefined} onClick={() => irA(`vx-linea-${l.linea}`)}>
              <span className={styles.lineaNombre}>
                <svg viewBox="0 0 16 16" aria-hidden="true">
                  <path d="M2 5h12M2 11h12" />
                  <circle cx="5" cy="5" r="1.4" />
                  <circle cx="11" cy="11" r="1.4" />
                </svg>
                Línea {l.linea}
                <small>{r.ceros} CEROS</small>
              </span>
              <span className={styles.lineaMeta}>
                {r.activas}/{r.cajas} cajas activas
              </span>
              <span className={styles.lineaAvisos}>
                {AVISOS.map((a) => {
                  const n = a.clave === 'baliza' ? totalBalizas(balizas.filter((b) => b.caja.linea === l.linea)) : null;
                  return (
                    <i key={a.clave} style={{ ['--c' as string]: a.color }} className={n ? styles.hay : undefined} aria-label={`${a.corto}: ${n ?? 'pendiente'}`} title={n === null ? `${a.texto}: ${PENDIENTE}` : `${a.texto}: ${n}`}>
                      <Ico n={a.icono} size={10} />
                      {n ?? '—'}
                    </i>
                  );
                })}
              </span>
            </button>
          );
        })}
        <button type="button" className={styles.linea} onClick={() => irA('vx-disponibles')}>
          <span className={styles.lineaNombre}>
            <svg viewBox="0 0 16 16" aria-hidden="true">
              <rect x="2.5" y="3" width="11" height="10" rx="1.5" />
              <path d="M5.5 8h5" />
            </svg>
            Disponibles
            <small>{disponibles}</small>
          </span>
        </button>
      </nav>

      <div className={styles.pie}>
        <button type="button" className={styles.salir} onClick={onLogout}>
          <Ico n="salir" size={16} />
          Cerrar sesión
        </button>
      </div>
    </aside>
  );
}
