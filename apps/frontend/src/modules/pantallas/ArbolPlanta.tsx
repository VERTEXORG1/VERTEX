import { useEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { ArbolData, CeroArbol, ClaveBanco } from '../../contracts/arbol';
import { nodosAtencion } from './red/datosRed';
import { Senales } from './Senales';
import { NOMBRE_BANCO, useSeleccion } from './seleccion';
import styles from './pantallas.module.css';

const enMarcha = (c: CeroArbol) => /MARCHA|OPERA/i.test(c.estado ?? '');
/** Clave del nodo (la caja; si no tiene código, la MAC) con la que se completa el tramo elegido */
const nodoDe = (x: { caja_codigo: string | null; nodo_mac: string | null }) => x.caja_codigo ?? x.nodo_mac;

type Destino = { linea: number | null; banco: ClaveBanco | null };

interface NodoProps {
  texto: string;
  nota?: string;
  cuenta?: number | string | null;
  activo: boolean;
  abierto?: boolean;
  /** Muestra aria-expanded (el nodo despliega algo) */
  expande?: boolean;
  /** Nivel interior: más sangría */
  hijo?: boolean;
  icono?: ReactNode;
  mes?: number;
  onClick: () => void;
  desactivado?: boolean;
}
function Nodo({ texto, nota, cuenta, activo, abierto = false, expande = false, hijo = false, icono, mes, onClick, desactivado }: NodoProps) {
  return (
    <button
      type="button"
      className={`${styles.tr} ${hijo ? styles.h2 : ''} ${activo ? styles.on : ''} ${abierto ? styles.op : ''}`}
      onClick={onClick}
      aria-pressed={activo}
      aria-expanded={expande ? abierto : undefined}
      data-mes={mes}
      disabled={desactivado}
    >
      <span className={styles.tw} aria-hidden="true">{icono ?? (expande ? '▶' : null)}</span>
      <span className={styles.lb}>
        {texto}
        {nota && <small>{nota}</small>}
      </span>
      {cuenta != null && <span className={styles.n}>{cuenta}</span>}
    </button>
  );
}

/** Panel «Atención» (solo con la pestaña Red abierta): nodos que requieren atención; el clic los resalta en Red */
function AtencionRed() {
  const { redNodos, redSel, setRedSel } = useSeleccion();
  if (!redNodos) return null;
  const at = nodosAtencion(redNodos);
  return (
    <div data-testid="atencion-red">
      <div className={styles.th}>
        <span>Atención</span>
        <span>{at.length}</span>
      </div>
      <div className={styles.tree}>
        <div className={styles.lin}>
          <button type="button" className={`${styles.tr} ${styles.op}`} aria-expanded="true">
            <span className={styles.tw}>▶</span>
            <span className={styles.lb}>Requieren atención</span>
            <span className={styles.n}>{at.length}</span>
          </button>
          {at.map(({ nodo, motivo }) => (
            <button
              key={nodo.nodoNum}
              type="button"
              className={`${styles.tr} ${redSel === nodo.nodoNum ? styles.on : ''}`}
              style={{ paddingLeft: 30 }}
              aria-pressed={redSel === nodo.nodoNum}
              data-atencion={nodo.nodoNum}
              onClick={() => setRedSel(nodo.nodoNum)}
            >
              <span className={styles.lb}>
                {motivo === 'sin' ? 'Sin señal' : motivo === 'debil' ? 'Señal débil' : 'Reinicios'} · {nodo.nombre}
                {motivo === 'debil' && nodo.rssiAhora != null && <small>{nodo.rssiAhora} dBm</small>}
              </span>
            </button>
          ))}
        </div>
        <button type="button" className={styles.tr} disabled style={{ opacity: 0.45, cursor: 'not-allowed' }} title="Pendiente: sin ruta en el backend">
          <span className={styles.lb}>Informe para TI</span>
        </button>
      </div>
    </div>
  );
}

/** Áreas de la planta (V017, dec. 83); por ahora se despliegan «Líneas de esmaltado» (líneas) y «Mantenimiento» (bancos) */
const AREAS = ['Preparación de pasta', 'Preparación de esmalte', 'Prensas', 'Hornos', 'Selección y empaque', 'Semielaborados', 'Mantenimiento'];

/** Árbol único: áreas de la planta; dentro de «Líneas de esmaltado», las líneas */
export function ArbolPlanta({ arbol }: { arbol: ArbolData }) {
  const [linAb, setLinAb] = useState(true);
  const [mantAb, setMantAb] = useState(false);
  const { seleccion, seleccionArbol, seleccionCompartida: comp, hayLocal, lineaElegida, irAArbol, setCajaTramo } = useSeleccion();
  // Siempre hay fechas (las del botón de fechas), así que la guía solo pide la línea cuando falta
  const guia = !lineaElegida;
  const columna = useRef<HTMLDivElement>(null);
  const grupoLineas = useRef<HTMLDivElement>(null);
  // La caja del tramo elegido se publica para que la pestaña Red resalte su nodo
  const cajaDelTramo = (() => {
    const t = seleccion.linea && seleccion.tramo ? arbol.lineas.find((l) => l.numero === seleccion.linea)?.tramos.find((x) => x.numero === seleccion.tramo) : null;
    return t ? nodoDe(t) : null;
  })();
  useEffect(() => {
    setCajaTramo(cajaDelTramo);
    return () => setCajaTramo(null);
  }, [cajaDelTramo, setCajaTramo]);
  // 20/12: con un CERO elegido en una pestaña, el árbol resalta dónde estaba ese CERO en el período de la pestaña
  // (línea, o banco de Mantenimiento como «Disponibles»). Solo visual: no escribe la selección, así no hay bucle árbol↔pestaña.
  const sigueCero = !!seleccion.cero && (!!seleccion.linea || !!seleccion.banco);
  const lineaSel = sigueCero ? seleccion.linea : seleccionArbol.linea;
  const bancoSel = sigueCero ? seleccion.banco : seleccionArbol.banco;
  const nada = !lineaSel && !bancoSel;
  useEffect(() => {
    if (!sigueCero) return;
    // Abre solo la rama donde estaba el CERO y recoge la otra
    setMantAb(!!bancoSel);
    setLinAb(!!lineaSel);
  }, [sigueCero, lineaSel, bancoSel]);
  const enLineas = arbol.lineas.reduce((n, l) => n + l.ceros.length, 0);
  const totalFuera = arbol.fuera.reduce((n, f) => n + f.ceros.length, 0);

  const ir = (d: Destino) => {
    // Misma línea sin nada local y con la compartida ahí: no hay nada que mover
    if ((d.linea || d.banco) && d.linea === seleccionArbol.linea && d.banco === seleccionArbol.banco && !hayLocal && comp.linea === d.linea && comp.banco === d.banco) return;
    irAArbol(d);
  };

  return (
    <>
      <div className={styles.colsc} ref={columna}>
        <div className={styles.th}>
          <span>Áreas</span>
          <span>Planta</span>
        </div>
        <div className={styles.tree}>
          {AREAS.slice(0, 3).map((n) => <Nodo key={n} texto={n} activo={false} expande onClick={() => {}} />)}
          <Nodo texto="Líneas de esmaltado" cuenta={`${enLineas} CEROS`} activo={false} abierto={linAb} expande onClick={() => setLinAb((v) => !v)} />
        </div>
        {linAb && <>
        <p className={guia ? styles.guia : styles.guiaVacia} role="status">
          {guia && <><i aria-hidden="true">▼</i> Ahora elige una línea</>}
        </p>
        <div className={`${styles.tree} ${guia ? styles.guiado : ''}`} ref={grupoLineas}>
          <Nodo texto="Todas las líneas" nota="vista general" cuenta={enLineas} activo={nada} onClick={() => ir({ linea: null, banco: null })} />
          {arbol.lineas.map((l) => {
            const on = lineaSel === l.numero;
            return (
              <div key={l.numero} className={styles.lin}>
                <Nodo
                  texto={l.nombre || `Línea ${l.numero}`}
                  nota={`${l.ceros.filter(enMarcha).length} en marcha`}
                  cuenta={l.ceros.length}
                  activo={on}
                  onClick={() => ir({ linea: l.numero, banco: null })}
                />
              </div>
            );
          })}
        </div>
        </>}
        <div className={styles.tree}>
          {AREAS.slice(3, 6).map((n) => <Nodo key={n} texto={n} activo={false} expande onClick={() => {}} />)}
          <Nodo texto="Mantenimiento" cuenta={totalFuera} activo={false} abierto={mantAb} expande onClick={() => setMantAb((v) => !v)} />
        </div>
        {mantAb && (
          <div className={styles.tree}>
            {arbol.fuera.map((f) => {
              const on = bancoSel === f.clave;
              return (
                <div key={f.clave} className={styles.lin}>
                  <Nodo texto={f.nombre || NOMBRE_BANCO[f.clave]} cuenta={f.ceros.length} activo={on} onClick={() => ir({ linea: null, banco: f.clave })} />
                </div>
              );
            })}
          </div>
        )}
        <AtencionRed />
      </div>
      <Senales arbol={arbol} />
    </>
  );
}
