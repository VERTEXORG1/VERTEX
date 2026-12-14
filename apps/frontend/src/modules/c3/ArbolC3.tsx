import { useEffect, useState } from 'react';
import type { ArbolData, CeroArbol, ClaveBanco, LineaArbol } from '../../contracts/arbol';
import { Emergente } from './Emergente';
import { nodosAtencion } from './red/datosRed';
import { Senales } from './Senales';
import { NOMBRE_BANCO, textoSeleccion, useSeleccion } from './seleccion';
import styles from './c3.module.css';

export const TRAMOS_MAX = 20;

const enMarcha = (c: CeroArbol) => /MARCHA|OPERA/i.test(c.estado ?? '');
/** Clave del nodo (la caja; si no tiene código, la MAC) con la que se completan CERO y tramo */
const nodoDe = (x: { caja_codigo: string | null; nodo_mac: string | null }) => x.caja_codigo ?? x.nodo_mac;

type Destino = { linea: number | null; banco: ClaveBanco | null };

/** Casillas CERO y Tramo; se completan entre sí por el nodo (el grupo «En el nodo de…» va primero) */
function Casillas({ linea, ceros }: { linea: LineaArbol | null; ceros: CeroArbol[] }) {
  const { seleccion, elegirCero, elegirTramo, momento } = useSeleccion();
  // Con el período de la línea a la vista, solo los CEROS activos en él se pueden elegir (los demás se ven atenuados)
  const delPeriodo = linea && momento && momento.linea.codigo ? new Map(momento.ceros.map((m) => [m.codigo, m.activoEnPeriodo])) : null;
  const activoEn = (codigo: string) => (delPeriodo ? delPeriodo.get(codigo) === true : true);
  const cero = ceros.find((c) => c.codigo === seleccion.cero) ?? null;
  const tramoSel = linea && seleccion.tramo ? linea.tramos.find((t) => t.numero === seleccion.tramo) ?? null : null;

  const opCero = (c: CeroArbol) => (
    <option key={c.codigo} value={c.codigo} data-activo={activoEn(c.codigo)} className={activoEn(c.codigo) ? undefined : styles.ceroInactivo}>
      {activoEn(c.codigo) ? c.codigo : `${c.codigo} · inactivo`}
    </option>
  );
  let opcionesCero: React.ReactNode = ceros.map(opCero);
  const nodoTramo = tramoSel ? nodoDe(tramoSel) : null;
  if (linea && nodoTramo) {
    const cerca = ceros.filter((c) => nodoDe(c) === nodoTramo);
    if (cerca.length) {
      opcionesCero = (
        <>
          <optgroup label={`En el nodo del tramo ${tramoSel!.numero} (${nodoTramo})`}>{cerca.map(opCero)}</optgroup>
          <optgroup label="Resto de la línea">{ceros.filter((c) => !cerca.includes(c)).map(opCero)}</optgroup>
        </>
      );
    }
  }

  let selectorTramo: React.ReactNode = null;
  if (linea) {
    const todos = Array.from({ length: TRAMOS_MAX }, (_, i) => {
      const t = linea.tramos.find((x) => x.numero === i + 1);
      return { numero: i + 1, existe: !!t, activo: !!t?.activo, nodo: t ? nodoDe(t) : null };
    });
    const opTramo = (t: (typeof todos)[number]) => (
      <option key={t.numero} value={t.numero} disabled={!t.existe}>
        {`Tramo ${t.numero}${t.activo ? '' : ' · inactivo'}`}
      </option>
    );
    let opcionesTramo: React.ReactNode = todos.map(opTramo);
    const nodoCero = cero ? nodoDe(cero) : null;
    if (cero && nodoCero) {
      const cerca = todos.filter((t) => t.nodo === nodoCero);
      if (cerca.length) {
        opcionesTramo = (
          <>
            <optgroup label={`En el nodo de ${cero.codigo} (${nodoCero})`}>{cerca.map(opTramo)}</optgroup>
            <optgroup label="Resto de la línea">{todos.filter((t) => !cerca.includes(t)).map(opTramo)}</optgroup>
          </>
        );
      }
    }
    selectorTramo = (
      <div className={`${styles.gfila} ${seleccion.tramo ? styles.gfilaSel : ''}`}>
        <label htmlFor="c3-tramo">Tramo</label>
        <select
          id="c3-tramo"
          className={styles.sel}
          value={seleccion.tramo ?? ''}
          onChange={(e) => elegirTramo(e.target.value ? Number(e.target.value) : null)}
        >
          <option value="">— todos —</option>
          {opcionesTramo}
        </select>
      </div>
    );
  }

  return (
    <div className={styles.gfil}>
      <div className={`${styles.gfila} ${seleccion.cero ? styles.gfilaSel : ''}`}>
        <label htmlFor="c3-cero">CERO</label>
        <select
          id="c3-cero"
          className={styles.sel}
          value={seleccion.cero ?? ''}
          onChange={(e) => elegirCero(e.target.value || null)}
        >
          <option value="">— todos —</option>
          {opcionesCero}
        </select>
      </div>
      {selectorTramo}
    </div>
  );
}

interface NodoProps {
  texto: string;
  nota?: string;
  cuenta: number;
  activo: boolean;
  abierto: boolean;
  onClick: () => void;
}
function Nodo({ texto, nota, cuenta, activo, abierto, onClick }: NodoProps) {
  return (
    <button type="button" className={`${styles.tr} ${activo ? styles.on : ''} ${abierto ? styles.op : ''}`} onClick={onClick} aria-pressed={activo}>
      <span className={styles.tw}>▶</span>
      <span className={styles.lb}>
        {texto}
        {nota && <small>{nota}</small>}
      </span>
      <span className={styles.n}>{cuenta}</span>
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

/** Árbol único: Todas las líneas · Línea 1…6 · Fuera de línea. Cambiar de línea con selección pide confirmación. */
export function ArbolC3({ arbol }: { arbol: ArbolData }) {
  const { seleccion, plegada, irA, alternarPlegado, plegar, limpiar, setCajaTramo } = useSeleccion();
  const [pendiente, setPendiente] = useState<Destino | null>(null);

  // La caja del tramo elegido se publica para que la pestaña Red resalte su nodo
  const cajaDelTramo = (() => {
    const t = seleccion.linea && seleccion.tramo ? arbol.lineas.find((l) => l.numero === seleccion.linea)?.tramos.find((x) => x.numero === seleccion.tramo) : null;
    return t ? nodoDe(t) : null;
  })();
  useEffect(() => {
    setCajaTramo(cajaDelTramo);
    return () => setCajaTramo(null);
  }, [cajaDelTramo, setCajaTramo]);
  const hayDetalle = !!seleccion.cero || !!seleccion.tramo;
  const lineaSel = seleccion.linea;
  const bancoSel = seleccion.banco;
  const nada = !lineaSel && !bancoSel;
  const enLineas = arbol.lineas.reduce((n, l) => n + l.ceros.length, 0);
  const totalFuera = arbol.fuera.reduce((n, f) => n + f.ceros.length, 0);

  // Clic en cualquier parte fuera de la línea abierta (su botón y sus casillas) repliega las casillas; la selección se conserva
  const hayCasillas = (!!lineaSel || !!bancoSel) && !plegada;
  useEffect(() => {
    if (!hayCasillas) return;
    const alClic = (e: MouseEvent) => {
      const t = e.target as Element | null;
      if (!t || !t.closest || t.closest('[data-nodoabierto]')) return;
      plegar();
    };
    document.addEventListener('click', alClic, true);
    return () => document.removeEventListener('click', alClic, true);
  }, [hayCasillas, plegar]);

  const ir = (d: Destino) => {
    if (d.linea === lineaSel && d.banco === bancoSel) {
      if (d.linea || d.banco) alternarPlegado(); // segundo clic: repliega o abre, conserva CERO y tramo
      return;
    }
    if (!hayDetalle) return irA(d);
    setPendiente(d);
  };
  const nombreDestino = (d: Destino) => (d.linea ? `Línea ${d.linea}` : d.banco ? NOMBRE_BANCO[d.banco] : 'Todas las líneas');

  const texto = textoSeleccion(seleccion);
  return (
    <>
      <div className={styles.colsc}>
        <div className={`${styles.selchip} ${texto ? '' : styles.vacio}`} data-testid="selchip">
          <span>{texto || 'Sin selección'}</span>
          {texto && (
            <button type="button" className={styles.x} onClick={limpiar} aria-label="Limpiar selección" title="Limpiar selección (Esc)">
              ✕
            </button>
          )}
        </div>
        <div className={styles.th}>
          <span>Líneas</span>
          <span>{enLineas} CEROS</span>
        </div>
        <div className={styles.tree}>
          <Nodo texto="Todas las líneas" nota="vista general" cuenta={enLineas} activo={nada} abierto={false} onClick={() => ir({ linea: null, banco: null })} />
          {arbol.lineas.map((l) => {
            const on = lineaSel === l.numero;
            return (
              <div key={l.numero} className={styles.lin} data-nodoabierto={on && !plegada ? '1' : undefined}>
                <Nodo
                  texto={l.nombre || `Línea ${l.numero}`}
                  nota={`${l.ceros.filter(enMarcha).length} en marcha`}
                  cuenta={l.ceros.length}
                  activo={on}
                  abierto={on && !plegada}
                  onClick={() => ir({ linea: l.numero, banco: null })}
                />
                {on && !plegada && <Casillas linea={l} ceros={l.ceros} />}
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
              <div key={f.clave} className={styles.lin} data-nodoabierto={on && !plegada ? '1' : undefined}>
                <Nodo
                  texto={f.nombre || NOMBRE_BANCO[f.clave]}
                  cuenta={f.ceros.length}
                  activo={on}
                  abierto={on && !plegada}
                  onClick={() => ir({ linea: null, banco: f.clave })}
                />
                {on && !plegada && <Casillas linea={null} ceros={f.ceros} />}
              </div>
            );
          })}
        </div>
        <AtencionRed />
      </div>
      <Senales arbol={arbol} />
      {pendiente && (
        <Emergente titulo={`¿Pasar a ${nombreDestino(pendiente)}?`} onCerrar={() => setPendiente(null)}>
          <p className={styles.nota}>Se borrará la selección actual ({texto}).</p>
          <div className={styles.fila}>
            <button
              type="button"
              className={`${styles.btn} ${styles.pri}`}
              onClick={() => {
                irA(pendiente);
                setPendiente(null);
              }}
            >
              Aceptar
            </button>
            <button type="button" className={styles.btn} onClick={() => setPendiente(null)}>
              Cancelar
            </button>
          </div>
        </Emergente>
      )}
    </>
  );
}
