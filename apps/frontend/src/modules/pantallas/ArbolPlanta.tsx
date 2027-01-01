import { useEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { ArbolData, CeroArbol, ClaveBanco } from '../../contracts/arbol';
import { SIN_PERMISO, usePermisos } from '../auth/permisos';
import { nodosAtencion } from './red/datosRed';
import { TANQUES, CAMARAS, LUGARES } from './gasPuente';
import type { AccionGas, ColorGas, Tanque } from './gasPuente';
import { SenalesGas } from './PantallaGas';
import type { Gas } from './PantallaGas';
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
  cuenta?: ReactNode;
  activo: boolean;
  abierto?: boolean;
  /** Muestra aria-expanded (el nodo despliega algo) */
  expande?: boolean;
  /** Además de desplegar, lleva a otra pantalla: en el celular recoge el panel */
  elige?: boolean;
  /** Nivel interior: más sangría */
  hijo?: boolean;
  icono?: ReactNode;
  mes?: number;
  onClick: () => void;
  desactivado?: boolean;
  /** Color de la cuenta en la estación de gas: avisa igual que el punto */
  color?: ColorGas;
  /** Sangría propia (niveles más hondos) */
  sangria?: number;
}
const TONO = { rojo: 'al', ambar: 'am', verde: 've' } as const;
function Nodo({ texto, nota, cuenta, activo, abierto = false, expande = false, elige = false, hijo = false, icono, mes, onClick, desactivado, color, sangria }: NodoProps) {
  return (
    <button
      type="button"
      className={`${styles.tr} ${hijo ? styles.h2 : ''} ${activo ? styles.on : ''} ${abierto ? styles.op : ''}`}
      onClick={onClick}
      aria-pressed={activo}
      aria-expanded={expande ? abierto : undefined}
      data-elige={elige || undefined}
      data-mes={mes}
      disabled={desactivado}
      style={sangria ? { paddingLeft: sangria } : undefined}
    >
      <span className={styles.tw} aria-hidden="true">{icono ?? (expande ? '▶' : null)}</span>
      <span className={styles.lb}>
        {texto}
        {nota && <small>{nota}</small>}
      </span>
      {cuenta != null && <span className={`${styles.n} ${color ? styles[TONO[color]] : ''}`}>{cuenta}</span>}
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
      </div>
    </div>
  );
}

/** Área que el rol no da: en gris y en su lugar, sin flecha ni cuenta; el motivo sale al pasar el cursor */
function AreaGris({ texto }: { texto: string }) {
  return (
    <button type="button" className={`${styles.tr} ${styles.sinPer}`} aria-disabled="true" title={SIN_PERMISO}>
      <span className={styles.tw} aria-hidden="true" />
      <span className={styles.lb}>{texto}</span>
    </button>
  );
}

/** Áreas de la planta (V017, dec. 83), con su código de permisos; por ahora se despliegan «Líneas de esmaltado» (líneas), «Insumos de gas» (estación de GLP) y «Mantenimiento» (bancos) */
const AREAS = [
  { codigo: 'PASTA', texto: 'Preparación de pasta' },
  { codigo: 'ESMALTE', texto: 'Preparación de esmalte' },
  { codigo: 'PRENSAS', texto: 'Prensas' },
  { codigo: 'LINEAS', texto: 'Líneas de esmaltado' },
  { codigo: 'HORNOS', texto: 'Hornos' },
  { codigo: 'SELECCION_EMPAQUE', texto: 'Selección y empaque' },
  { codigo: 'INSUMOS_GAS', texto: 'Insumos de gas' },
  { codigo: 'MANTENIMIENTO', texto: 'Mantenimiento' },
];

/** Nodos de «Insumos de gas»: datos con hijos, para poder añadir niveles (p. ej. Recirculación → Tanque 2 → …) */
interface NodoGas {
  texto: string;
  /** Lo que hace en la estación */
  accion?: AccionGas;
  tanque?: Tanque;
  hijos?: NodoGas[];
}
/** Tanques y a dónde mirar; lo demás está en la barra. Sobre la maqueta solo quedan la dona de movimiento y T1 a T5 (usuario, 28/12) */
const NODOS_GAS: NodoGas[] = [
  ...TANQUES.map((t): NodoGas => ({ texto: `Tanque ${t.slice(1)}`, tanque: t, accion: { tanque: t } })),
  ...LUGARES.map((v): NodoGas => ({ texto: v, accion: { vista: v } })),
  { texto: 'Cámaras', hijos: CAMARAS.map((v): NodoGas => ({ texto: v, accion: { vista: v } })) },
];

function RamaGas({ nodos, gas, nivel = 1 }: { nodos: NodoGas[]; gas: Gas; nivel?: number }) {
  const [abiertos, setAbiertos] = useState<string[]>([]);
  const e = gas.estado;
  const hayElegido = !!e && TANQUES.some((t) => e.tanques[t].elegido);
  const lugar = e?.lugar ?? 'General';
  return (
    <>
      {nodos.map((n) => {
        const t = n.tanque;
        const x = t ? e?.tanques[t] : undefined;
        const a = n.accion;
        const color = x?.fuera ? '' : (x?.color ?? '');
        // uno solo encendido: el tanque elegido o, si no hay, el lugar que se está mirando
        const activo = !!x?.elegido || (!hayElegido && (t ?? (a && 'vista' in a ? a.vista : '')) === lugar);
        const abierto = abiertos.includes(n.texto);
        return (
          <div key={n.texto}>
            <div className={styles.fil}>
              <Nodo
                texto={n.texto}
                cuenta={x?.fuera ? <small>fuera de servicio</small> : x?.nivel || null}
                color={color}
                activo={activo}
                abierto={abierto}
                expande={!!n.hijos}
                hijo
                sangria={nivel > 1 ? 46 + 14 * (nivel - 1) : undefined}
                icono={t ? <i className={`${styles.pt3} ${color ? styles[TONO[color]] : styles.fu}`} /> : undefined}
                onClick={() => {
                  if (n.hijos) setAbiertos(abierto ? [] : [n.texto]);
                  if (a) gas.accion(a);
                }}
              />
            </div>
            {n.hijos && abierto && <RamaGas nodos={n.hijos} gas={gas} nivel={nivel + 1} />}
          </div>
        );
      })}
    </>
  );
}

/** Sin estación de gas (el árbol suelto): la rama queda cerrada */
const sinEfecto = () => {};
const SIN_GAS: Gas = { abierto: false, rama: false, setRama: sinEfecto, fase: 'carga', url: null, estado: null, entrar: sinEfecto, salir: sinEfecto, accion: sinEfecto, recargar: sinEfecto, setMarco: sinEfecto };

/** Árbol de quien solo puede ver la estación: todas las áreas en gris menos «Insumos de gas». No usa la selección ni pide datos de la planta */
export function ArbolSoloGas({ gas }: { gas: Gas }) {
  return (
    <>
      <div className={styles.colsc}>
        <div className={styles.th}>
          <span>Áreas</span>
          <span>Planta</span>
        </div>
        <div className={styles.tree}>
          {AREAS.map(({ codigo, texto }) => (codigo !== 'INSUMOS_GAS' ? <AreaGris key={codigo} texto={texto} /> : (
            <div key={codigo}>
              <Nodo texto={texto} activo={false} abierto={gas.rama} expande onClick={() => gas.setRama(!gas.rama)} />
              {gas.rama && <RamaGas nodos={NODOS_GAS} gas={gas} />}
            </div>
          )))}
        </div>
      </div>
      <SenalesGas gas={gas} />
    </>
  );
}

/** Árbol único: áreas de la planta; dentro de «Líneas de esmaltado», las líneas */
export function ArbolPlanta({ arbol, gas = SIN_GAS }: { arbol: ArbolData; gas?: Gas }) {
  const { area } = usePermisos();
  const conLineas = area('LINEAS') !== 'NO';
  const [linAb, setLinAb] = useState(true);
  const [mantAb, setMantAb] = useState(false);
  const { seleccion, seleccionArbol, seleccionCompartida: comp, hayLocal, irAArbol, setCajaTramo } = useSeleccion();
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
  // 20/12: la línea elegida en cualquier pestaña (seleccion.linea/banco, que cambian con irA) es la que marca el árbol
  const sigueCero = !!seleccion.linea || !!seleccion.banco;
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

  // Al entrar en gas se recogen las otras ramas; al volver con «‹ pestaña» quedan como estaban
  const antesDeGas = useRef<{ lin: boolean; mant: boolean } | null>(null);
  useEffect(() => {
    if (gas.abierto || !antesDeGas.current) return;
    setLinAb(antesDeGas.current.lin);
    setMantAb(antesDeGas.current.mant);
    antesDeGas.current = null;
  }, [gas.abierto]);
  const abrirGas = () => {
    if (!gas.abierto) {
      antesDeGas.current = { lin: linAb, mant: mantAb };
      gas.entrar();
    } else gas.setRama(!gas.rama);
    if (!gas.abierto || !gas.rama) {
      setLinAb(false);
      setMantAb(false);
    }
  };
  /** Abrir líneas o mantenimiento cierra la rama de gas (la estación sigue a la vista) */
  const alternar = (abierta: boolean, poner: (v: boolean) => void) => {
    if (!abierta) gas.setRama(false);
    poner(!abierta);
  };

  const ir = (d: Destino) => {
    // Un nodo de línea o banco sale de gas
    if (gas.abierto) {
      antesDeGas.current = null;
      gas.salir();
    }
    // Misma línea sin nada local y con la compartida ahí: no hay nada que mover
    if ((d.linea || d.banco) && d.linea === seleccionArbol.linea && d.banco === seleccionArbol.banco && !hayLocal && comp.linea === d.linea && comp.banco === d.banco) return;
    irAArbol(d);
  };

  /** Nodo del área, o el área en gris si el rol no la da. Las que aún no se despliegan no hacen nada */
  const nodoArea = (codigo: string, propio: Partial<NodoProps> = {}) => {
    const { texto } = AREAS.find((x) => x.codigo === codigo)!;
    return area(codigo) === 'NO' ? <AreaGris key={codigo} texto={texto} /> : <Nodo key={codigo} texto={texto} activo={false} expande onClick={sinEfecto} {...propio} />;
  };

  return (
    <>
      <div className={styles.colsc} ref={columna}>
        <div className={styles.th}>
          <span>Áreas</span>
          <span>Planta</span>
        </div>
        <div className={styles.tree}>
          <div className={styles.grupoTit}>Semielaborados</div>
          <div className={styles.grupoHijos}>{['PASTA', 'ESMALTE'].map((c) => nodoArea(c))}</div>
          {nodoArea('PRENSAS')}
          {nodoArea('LINEAS', { cuenta: `${enLineas} CEROS`, abierto: linAb, onClick: () => alternar(linAb, setLinAb) })}
        </div>
        {conLineas && linAb && <>
        <div className={styles.tree} ref={grupoLineas}>
          <Nodo texto="Todas las líneas" nota="vista general" cuenta={enLineas} activo={!gas.abierto && nada} onClick={() => ir({ linea: null, banco: null })} />
          {arbol.lineas.map((l) => {
            const on = !gas.abierto && lineaSel === l.numero;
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
          {['HORNOS', 'SELECCION_EMPAQUE'].map((c) => nodoArea(c))}
          {nodoArea('INSUMOS_GAS', { abierto: gas.rama, elige: !gas.abierto, onClick: abrirGas })}
          {area('INSUMOS_GAS') !== 'NO' && gas.rama && <RamaGas nodos={NODOS_GAS} gas={gas} />}
          {nodoArea('MANTENIMIENTO', { cuenta: totalFuera, abierto: mantAb, onClick: () => alternar(mantAb, setMantAb) })}
        </div>
        {area('MANTENIMIENTO') !== 'NO' && mantAb && (
          <div className={styles.tree}>
            {arbol.fuera.map((f) => {
              const on = !gas.abierto && bancoSel === f.clave;
              return (
                <div key={f.clave} className={styles.lin}>
                  <Nodo texto={f.nombre || NOMBRE_BANCO[f.clave]} cuenta={f.ceros.length} activo={on} onClick={() => ir({ linea: null, banco: f.clave })} />
                </div>
              );
            })}
          </div>
        )}
        {!gas.abierto && conLineas && <AtencionRed />}
      </div>
      {gas.abierto ? <SenalesGas gas={gas} /> : conLineas && <Senales arbol={arbol} />}
    </>
  );
}
