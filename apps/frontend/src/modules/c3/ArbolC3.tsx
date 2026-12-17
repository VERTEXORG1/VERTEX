import { useEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { ArbolData, CeroArbol, ClaveBanco } from '../../contracts/arbol';
import { CalendarioArbol, MESES_ARBOL, diasDelMes, idDia } from './CalendarioArbol';
import { diaColombia } from './dash.service';
import { nodosAtencion } from './red/datosRed';
import { Senales } from './Senales';
import { NOMBRE_BANCO, partesRuta, useSeleccion } from './seleccion';
import styles from './c3.module.css';

const enMarcha = (c: CeroArbol) => /MARCHA|OPERA/i.test(c.estado ?? '');
/** Clave del nodo (la caja; si no tiene código, la MAC) con la que se completa el tramo elegido */
const nodoDe = (x: { caja_codigo: string | null; nodo_mac: string | null }) => x.caja_codigo ?? x.nodo_mac;

type Destino = { linea: number | null; banco: ClaveBanco | null };

const SEMESTRES = [
  { id: 1, nombre: 'Primer semestre', meses: [0, 1, 2, 3, 4, 5] },
  { id: 2, nombre: 'Segundo semestre', meses: [6, 7, 8, 9, 10, 11] },
];

const ICONO_CAL = (
  <svg viewBox="0 0 12 12" aria-hidden="true">
    <rect x=".8" y="1.8" width="10.4" height="9.4" rx="1.4" fill="none" stroke="currentColor" />
    <path d="M.8 4.8h10.4M3.5.8v2M8.5.8v2" stroke="currentColor" fill="none" />
  </svg>
);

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

/** Árbol único: Periodo (semestres y meses con calendario) · Líneas · Fuera de línea */
export function ArbolC3({ arbol }: { arbol: ArbolData }) {
  const { seleccion, seleccionArbol, seleccionCompartida: comp, hayLocal, rangoArbol: rango, setRango, lineaElegida, irAArbol, limpiar, enFechaInicial, setCajaTramo } = useSeleccion();
  const [semAbierto, setSemAbierto] = useState<Record<number, boolean>>({ 1: false, 2: false });
  const [calMes, setCalMes] = useState<number | null>(null);
  // Siempre hay fechas (las de la casilla de arriba), así que la guía solo pide la línea cuando falta
  const guia = !lineaElegida && !semAbierto[1] && !semAbierto[2];
  // El foco pasa al paso siguiente solo si el paso anterior se dio en el árbol (no desde una pestaña)
  const llevarFoco = useRef(false);
  const columna = useRef<HTMLDivElement>(null);
  const grupoLineas = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const llevar = llevarFoco.current;
    llevarFoco.current = false;
    if (!llevar || !guia) return;
    const el = grupoLineas.current;
    el?.scrollIntoView?.({ block: 'nearest' });
    (el?.querySelector<HTMLElement>('button[aria-pressed="true"]') ?? el?.querySelector<HTMLElement>('button'))?.focus({ preventScroll: true });
  }, [guia]);

  // Año del período: el del rango elegido. Cuando haya datos de más de un año (2027) habrá que ofrecer el cambio de año aquí
  const anio = Number(rango.desde.slice(0, 4));
  const hoy = diaColombia(new Date().toISOString());

  // La caja del tramo elegido se publica para que la pestaña Red resalte su nodo
  const cajaDelTramo = (() => {
    const t = seleccion.linea && seleccion.tramo ? arbol.lineas.find((l) => l.numero === seleccion.linea)?.tramos.find((x) => x.numero === seleccion.tramo) : null;
    return t ? nodoDe(t) : null;
  })();
  useEffect(() => {
    setCajaTramo(cajaDelTramo);
    return () => setCajaTramo(null);
  }, [cajaDelTramo, setCajaTramo]);
  const lineaSel = seleccionArbol.linea;
  const bancoSel = seleccionArbol.banco;
  const nada = !lineaSel && !bancoSel;
  const hayAlgo = lineaElegida || !enFechaInicial || !!comp.cero || !!comp.tramo;
  const enLineas = arbol.lineas.reduce((n, l) => n + l.ceros.length, 0);
  const totalFuera = arbol.fuera.reduce((n, f) => n + f.ceros.length, 0);

  const ir = (d: Destino) => {
    // Misma línea sin nada local y con la compartida ahí: no hay nada que mover
    if ((d.linea || d.banco) && d.linea === lineaSel && d.banco === bancoSel && !hayLocal && comp.linea === d.linea && comp.banco === d.banco) return;
    irAArbol(d);
  };

  // Fechas elegidas: se recogen el calendario y los meses, y, si falta la línea, la guía la pide
  const alElegirFechas = (desde: string, hasta: string) => {
    setRango(desde, hasta);
    setSemAbierto({ 1: false, 2: false });
    llevarFoco.current = !lineaElegida;
  };
  const cerrarCal = (volver: boolean) => {
    const m = calMes;
    setCalMes(null);
    if (volver && m != null) columna.current?.querySelector<HTMLElement>(`[data-mes="${m}"]`)?.focus();
  };
  const textoMes = (m: number): string | null => {
    const lo = rango.desde > idDia(anio, m, 1) ? rango.desde : idDia(anio, m, 1);
    const fin = idDia(anio, m, diasDelMes(anio, m));
    const hi = rango.hasta < fin ? rango.hasta : fin;
    if (lo > hi) return null;
    const a = Number(lo.slice(8));
    const b = Number(hi.slice(8));
    return a === b ? String(a) : `${a}–${b}`;
  };

  const ruta = partesRuta(rango, seleccionArbol).join(' › ');
  return (
    <>
      <div className={styles.colsc} ref={columna}>
        <div className={styles.selchip} data-testid="selchip">
          <span>{ruta}</span>
          {hayAlgo && (
            <button type="button" className={styles.x} onClick={limpiar} aria-label="Limpiar selección" title="Limpiar selección (Esc)">
              ✕
            </button>
          )}
        </div>
        <div className={styles.th}>
          <span>Periodo</span>
          <span>{anio}</span>
        </div>
        <div className={styles.tree}>
          {SEMESTRES.map((s) => {
            const ab = semAbierto[s.id];
            return (
              <div key={s.id}>
                <Nodo texto={s.nombre} cuenta={6} activo={false} abierto={ab} expande onClick={() => setSemAbierto((a) => ({ ...a, [s.id]: !a[s.id] }))} />
                {ab &&
                  s.meses.map((m) => {
                    const t = textoMes(m);
                    const futuro = idDia(anio, m, 1) > hoy;
                    return (
                      <div key={m}>
                        <Nodo
                          hijo
                          mes={m}
                          icono={ICONO_CAL}
                          texto={MESES_ARBOL[m]}
                          cuenta={t}
                          activo={t != null}
                          abierto={calMes === m}
                          expande
                          desactivado={futuro}
                          onClick={() => (calMes === m ? cerrarCal(true) : setCalMes(m))}
                        />
                        {calMes === m && (
                          <CalendarioArbol
                            anio={anio}
                            mes={m}
                            rango={rango}
                            hoy={hoy}
                            onElegir={alElegirFechas}
                            onCerrar={cerrarCal}
                          />
                        )}
                      </div>
                    );
                  })}
              </div>
            );
          })}
        </div>
        <div className={styles.th}>
          <span>Líneas</span>
          <span>{enLineas} CEROS</span>
        </div>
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
        <div className={styles.th}>
          <span>Fuera de línea</span>
          <span>{totalFuera}</span>
        </div>
        <div className={styles.tree}>
          {arbol.fuera.map((f) => {
            const on = bancoSel === f.clave;
            return (
              <div key={f.clave} className={styles.lin}>
                <Nodo
                  texto={f.nombre || NOMBRE_BANCO[f.clave]}
                  cuenta={f.ceros.length}
                  activo={on}
                  onClick={() => ir({ linea: null, banco: f.clave })}
                />
              </div>
            );
          })}
        </div>
        <AtencionRed />
      </div>
      <Senales arbol={arbol} />
    </>
  );
}
