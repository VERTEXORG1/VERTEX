import type { ArbolData, CeroArbol } from '../../contracts/arbol';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { useEspacio } from '../consola/espacio/useEspacio';
import { fx } from './dashComun';
import { NOMBRE_BANCO, useSeleccion } from './seleccion';
import styles from './c3.module.css';

const enMarcha = (c: CeroArbol) => /MARCHA|OPERA/i.test(c.estado ?? '');
/** Un nodo sin señal en los últimos 12 min (UMBRAL_ACTUALIDAD_MIN) se cuenta como «sin señal» */
const UMBRAL_MS = 12 * 60 * 1000;

type Nivel = '' | 'med' | 'mal';
/** Amarillo: falta hasta 1 de cada 4; rojo: faltan muchos o todos */
const nivel = (falta: number, tot: number): Nivel => (!tot || falta >= tot ? 'mal' : !falta ? '' : falta / tot > 0.25 ? 'mal' : 'med');

const ICONOS = {
  energia: <path className={styles.ray} d="M12.5 2L5 12.5h5.2L8.8 20 17 9h-5.4z" />,
  marcha: (
    <>
      <circle cx="11" cy="11" r="9" className={styles.aro} />
      <g className={styles.gira}>
        <path d="M11 11L11 3.6A3 3 0 0 1 14 6.6zM11 11L17.4 14.7A3 3 0 0 1 13.3 16.6zM11 11L4.6 14.7A3 3 0 0 1 4.9 10.1z" />
      </g>
      <circle cx="11" cy="11" r="1.6" className={styles.eje} />
    </>
  ),
  esp: (
    <>
      <path className={styles.pin} d="M8 2v3M11 2v3M14 2v3M8 17v3M11 17v3M14 17v3M2 8h3M2 11h3M2 14h3M17 8h3M17 11h3M17 14h3" />
      <rect x="5" y="5" width="12" height="12" rx="1.8" className={styles.chip} />
      <circle cx="11" cy="11" r="2.2" className={styles.led} />
    </>
  ),
  wifi: (
    <>
      <path className={styles.a3} d="M2.5 8.5a12 12 0 0 1 17 0" />
      <path className={styles.a2} d="M5.5 11.7a7.7 7.7 0 0 1 11 0" />
      <path className={styles.a1} d="M8.4 14.8a3.6 3.6 0 0 1 5.2 0" />
      <circle cx="11" cy="17.6" r="1.5" className={styles.pt} />
    </>
  ),
};

function Fila({ icono, nombre, estado, nv }: { icono: keyof typeof ICONOS; nombre: string; estado: string; nv: Nivel }) {
  return (
    <div className={`${styles.li2} ${nv ? styles[nv] : ''}`}>
      <span className={styles.ic}>
        <svg viewBox="0 0 22 22" aria-hidden="true">
          {ICONOS[icono]}
        </svg>
      </span>
      <span>{nombre}</span>
      <b>{estado}</b>
    </div>
  );
}

/** Administrador: porcentaje usado de los 10 GB de la base, en lugar de «CERO en marcha» (se monta solo para ese rol) */
function FilaEspacio() {
  const { espacio } = useEspacio();
  const pct = espacio?.porcentaje ?? null;
  const nv: Nivel = pct === null ? '' : pct >= 85 ? 'mal' : pct >= 70 ? 'med' : '';
  return (
    <div className={`${styles.li2} ${nv ? styles[nv] : ''}`} data-testid="fila-espacio" title="Espacio usado de los 10 GB de la base">
      <span className={styles.ic}>
        <svg viewBox="0 0 22 22" aria-hidden="true">
          <circle cx="11" cy="11" r="8" fill="none" className={styles.anf} strokeWidth="3" />
          {pct !== null && pct > 0 && <circle cx="11" cy="11" r="8" fill="none" stroke="var(--c, var(--dat))" strokeWidth="3" strokeLinecap="round" strokeDasharray={`${(2 * Math.PI * 8 * Math.min(pct, 100)) / 100} ${2 * Math.PI * 8}`} transform="rotate(-90 11 11)" />}
        </svg>
      </span>
      <span>Espacio de la base</span>
      <b>{pct === null ? '—' : `${fx(pct, 0)} % · ${fx(100 - pct, 0)} % libre`}</b>
    </div>
  );
}

/** Señales al pie del árbol, según la selección global (línea, banco o toda la planta) */
export function Senales({ arbol, ahora = Date.now() }: { arbol: ArbolData; ahora?: number }) {
  const { seleccion } = useSeleccion();
  const fuera = !!seleccion.banco;
  const lineas = seleccion.linea ? arbol.lineas.filter((l) => l.numero === seleccion.linea) : fuera ? [] : arbol.lineas;
  const ceros = seleccion.cero
    ? [...lineas.flatMap((l) => l.ceros), ...arbol.fuera.flatMap((f) => f.ceros)].filter((c) => c.codigo === seleccion.cero)
    : lineas.flatMap((l) => l.ceros);
  const contexto = seleccion.cero ?? (seleccion.linea ? `Línea ${seleccion.linea}` : seleccion.banco ? NOMBRE_BANCO[seleccion.banco] : 'Planta');

  const nodos = new Map<string, boolean>();
  for (const c of ceros) {
    const clave = c.caja_codigo ?? c.nodo_mac;
    if (!clave) continue;
    const t = c.rssi_ts ? new Date(c.rssi_ts).getTime() : NaN;
    const vivo = Number.isFinite(t) && ahora - t <= UMBRAL_MS;
    nodos.set(clave, (nodos.get(clave) ?? false) || vivo);
  }
  const totNodos = nodos.size;
  const conSenal = [...nodos.values()].filter(Boolean).length;
  const sin = totNodos - conSenal;
  const lAct = lineas.filter((l) => l.ceros.some(enMarcha)).length;
  const marcha = ceros.filter(enMarcha).length;

  return (
    <div className={styles.ley} data-testid="senales">
      <div className={styles.lt}>
        <span>SEÑALES</span>
        <span>{contexto}</span>
      </div>
      <Fila icono="energia" nombre="Energía" estado={fuera ? 'sin energía' : `${lAct}/${lineas.length}${lineas.length > 1 ? ' líneas' : ' con energía'}`} nv={fuera || !lAct ? 'mal' : ''} />
      {puedeVerConsola() ? <FilaEspacio /> : <Fila icono="marcha" nombre="CERO en marcha" estado={fuera ? 'fuera de línea' : `${marcha}/${ceros.length}`} nv={fuera || !marcha ? 'mal' : ''} />}
      <Fila icono="esp" nombre="ESP32" estado={fuera ? 'sin nodo' : `${conSenal}/${totNodos} nodos`} nv={fuera ? 'mal' : nivel(sin, totNodos)} />
      <Fila icono="wifi" nombre="Wi-Fi" estado={fuera ? 'sin comunicación' : sin ? `${sin} sin señal` : 'en línea'} nv={fuera ? 'mal' : nivel(sin, totNodos)} />
    </div>
  );
}
