import { useState } from 'react';
import type { ArbolData, CeroArbol, ClaveBanco, LineaArbol } from '../../contracts/arbol';
import { Emergente } from './Emergente';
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
    <option key={c.codigo} value={c.codigo} disabled={!activoEn(c.codigo)} data-activo={activoEn(c.codigo)} className={activoEn(c.codigo) ? undefined : styles.ceroInactivo}>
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
      return { numero: i + 1, activo: !!t?.activo, nodo: t ? nodoDe(t) : null };
    });
    const opTramo = (t: (typeof todos)[number]) => (
      <option key={t.numero} value={t.numero} disabled={!t.activo}>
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
      <>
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
      </>
    );
  }

  return (
    <div className={styles.gfil}>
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

/** Árbol único: Todas las líneas · Línea 1…6 · Fuera de línea. Cambiar de línea con selección pide confirmación. */
export function ArbolC3({ arbol }: { arbol: ArbolData }) {
  const { seleccion, plegada, irA, alternarPlegado, limpiar } = useSeleccion();
  const [pendiente, setPendiente] = useState<Destino | null>(null);

  const hayDetalle = !!seleccion.cero || !!seleccion.tramo;
  const lineaSel = seleccion.linea;
  const bancoSel = seleccion.banco;
  const nada = !lineaSel && !bancoSel;
  const enLineas = arbol.lineas.reduce((n, l) => n + l.ceros.length, 0);
  const totalFuera = arbol.fuera.reduce((n, f) => n + f.ceros.length, 0);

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
              <div key={l.numero}>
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
              <div key={f.clave}>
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
