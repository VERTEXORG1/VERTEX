import type { ArbolData, CeroArbol } from '../../contracts/arbol';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { useEspacio } from '../consola/espacio/useEspacio';
import { formatearFechaHora } from '../../shared/hora/horaColombia';
import { fx } from './dashComun';
import { NOMBRE_BANCO, useSeleccion } from './seleccion';
import styles from './pantallas.module.css';

const enMarcha = (c: CeroArbol) => /MARCHA|OPERA/i.test(c.estado ?? '');
/** Un nodo sin señal en los últimos 12 min (UMBRAL_ACTUALIDAD_MIN) se cuenta como «sin señal» */
const UMBRAL_MS = 12 * 60 * 1000;

/** '' verde · med amarillo · mal: solo el NÚMERO de la derecha va en rojo (el nombre y el ícono nunca) · neu: neutro (apagada, banco) */
type Nivel = '' | 'med' | 'mal' | 'neu';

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

/** «dd/mm hh:mm» (Colombia) de un instante UTC */
const ddmmhhmm = (ms: number): string => { const t = formatearFechaHora(new Date(ms).toISOString()); return t === '—' ? t : `${t.slice(0, 5)} ${t.slice(11)}`; };

/** Señales al pie del árbol, según la selección global (línea, banco o toda la planta). La señal se mide contra `datosHasta`, no contra el reloj del navegador. */
export function Senales({ arbol, ahora = Date.now() }: { arbol: ArbolData; ahora?: number }) {
  const { seleccionCompartida: seleccion } = useSeleccion(); // sigue el equipo del Dashboard, no lo local
  const fuera = !!seleccion.banco;
  const lineas = seleccion.linea ? arbol.lineas.filter((l) => l.numero === seleccion.linea) : fuera ? [] : arbol.lineas;
  const ceros = seleccion.cero
    ? [...lineas.flatMap((l) => l.ceros), ...arbol.fuera.flatMap((f) => f.ceros)].filter((c) => c.codigo === seleccion.cero)
    : lineas.flatMap((l) => l.ceros);
  const contexto = seleccion.cero ?? (seleccion.linea ? `Línea ${seleccion.linea}` : seleccion.banco ? NOMBRE_BANCO[seleccion.banco] : 'Planta');

  const hasta = arbol.datosHasta ? Date.parse(arbol.datosHasta) : NaN;
  const ref = Number.isFinite(hasta) ? hasta : ahora;
  const viejo = Number.isFinite(hasta) && ahora - hasta > UMBRAL_MS;
  const vivoCero = (c: CeroArbol) => { const t = c.rssi_ts ? Date.parse(c.rssi_ts) : NaN; return Number.isFinite(t) && ref - t <= UMBRAL_MS && ref - t >= -UMBRAL_MS; };
  /** Nodos (cajas) de un grupo de CEROS: total y con señal */
  const contar = (cs: CeroArbol[]) => {
    const m = new Map<string, boolean>();
    for (const c of cs) {
      const clave = c.caja_codigo ?? c.nodo_mac;
      if (clave) m.set(clave, (m.get(clave) ?? false) || vivoCero(c));
    }
    return { tot: m.size, con: [...m.values()].filter(Boolean).length };
  };

  // Líneas encendidas (las apagadas no cuentan como falla). Con un CERO elegido, solo la caja de ese CERO.
  const encendidas = lineas.filter((l) => !l.apagada);
  const apagadaSel = lineas.length > 0 && !encendidas.length;
  let tot = 0, con = 0, sinEnergia = 0;
  if (seleccion.cero) {
    const r = contar(ceros);
    tot = r.tot; con = r.con;
  } else {
    for (const l of encendidas) {
      const r = l.nodos != null ? { tot: l.nodos, con: l.nodosConSenal ?? 0 } : contar(l.ceros);
      tot += r.tot; con += r.con;
      if (r.tot > 0 && r.con === 0) sinEnergia++;
    }
  }
  if (seleccion.cero && encendidas.length && tot > 0 && con === 0) sinEnergia = 1;
  const sin = tot - con;
  const marcha = ceros.filter(enMarcha).length;
  const apagadoTxt = 'apagada';

  let energia: [string, Nivel], esp: [string, Nivel], wifi: [string, Nivel], cero: [string, Nivel];
  if (fuera) {
    energia = ['sin energía', 'neu']; esp = ['sin nodo', 'neu']; wifi = ['sin comunicación', 'neu']; cero = ['fuera de línea', 'neu'];
  } else if (apagadaSel) {
    energia = lineas.length > 1 ? [`0/${lineas.length} líneas`, 'neu'] : [apagadoTxt, 'neu']; esp = [apagadoTxt, 'neu']; wifi = [apagadoTxt, 'neu'];
    cero = [`${marcha}/${ceros.length}`, 'neu'];
  } else {
    energia = sinEnergia ? [`${sinEnergia} sin energía`, 'mal'] : [lineas.length > 1 ? `${encendidas.length}/${lineas.length} líneas` : 'con energía', lineas.length > 1 ? 'neu' : ''];
    esp = sin ? [`${sin} con falla`, 'mal'] : [`${con}/${tot} nodos`, ''];
    wifi = sin ? [`${sin} sin señal`, 'mal'] : ['en línea', ''];
    cero = [`${marcha}/${ceros.length}`, !marcha && encendidas.length ? 'mal' : ''];
  }

  return (
    <div className={styles.ley} data-testid="senales">
      <div className={styles.lt}>
        <span>
          SEÑALES
          {viejo && <small className={styles.hasta} data-testid="datos-hasta"> datos hasta {ddmmhhmm(hasta)}</small>}
        </span>
        <span>{contexto}</span>
      </div>
      <Fila icono="energia" nombre="Energía" estado={energia[0]} nv={energia[1]} />
      {puedeVerConsola() ? <FilaEspacio /> : <Fila icono="marcha" nombre="CERO en marcha" estado={cero[0]} nv={cero[1]} />}
      <Fila icono="esp" nombre="ESP32" estado={esp[0]} nv={esp[1]} />
      <Fila icono="wifi" nombre="Wi-Fi" estado={wifi[0]} nv={wifi[1]} />
    </div>
  );
}
