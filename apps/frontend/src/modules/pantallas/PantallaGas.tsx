import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { cabeceraAuth, leerSesion } from '../auth/auth.service';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { API_URL, errorDeRespuesta } from '../../shared/api';
import { ponerConexionGas } from './gasConexion';
import { TANQUES, bloquearAnotaciones, crearPuente, inspeccionar } from './gasPuente';
import type { AccionGas, BotonGas, EstadoGas, Modo, PuenteGas } from './gasPuente';
import styles from './pantallas.module.css';

const ESPERA_ABRIR_MS = 25_000;
const CADA_VERSION_MS = 10_000;
/** Con una versión nueva y sin tocar la estación este rato, se recarga sola (igual que VERTEX en `shared/version.ts`) */
const QUIETO_MS = 60_000;
const PASO_MS = 200;
/** Pasos con la estación ya cargada y sin algún control antes de dejarla con sus botones originales (3 s) */
const PASOS_INCOMPLETA = 15;
/** Toque dentro de la estación, que es otra página: PantallasPage lo usa para la pantalla completa */
export const TOQUE_GAS = 'vertex:toque-gas';

type Fase = 'carga' | 'lista' | 'original' | 'fallo';
interface Pase { url: string; version: string | number }

async function consultar<T>(ruta: string, method: 'GET' | 'POST', signal: AbortSignal): Promise<T> {
  const res = await fetch(`${API_URL}${ruta}`, { method, signal, headers: cabeceraAuth() });
  const body = (await res.json().catch(() => null)) as (T & { error?: string; mensaje?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || 'La estación no abrió');
  return body;
}

/** Estado de la estación de gas: la usan la barra, el árbol, las señales y el 3D. Fuera de gas no hace nada */
export function useGas(abiertaAlEntrar = false, soloMirar = false) {
  const [abierto, setAbierto] = useState(abiertaAlEntrar);
  const [rama, setRama] = useState(abiertaAlEntrar);
  const [fase, setFase] = useState<Fase>('carga');
  const [pase, setPase] = useState<Pase | null>(null);
  const [intento, setIntento] = useState(0);
  const [estado, setEstado] = useState<EstadoGas | null>(null);
  const [marco, setMarco] = useState<HTMLIFrameElement | null>(null);
  const puente = useRef<PuenteGas | null>(null);
  /** Hora del último uso; 0 = sin usar */
  const usada = useRef(0);
  const hayNueva = useRef(false);
  const ultimo = useRef('');

  // La conexión con la que la estación anota: puesta antes del iframe (que espera su pase) y quitada al salir
  const usuarioId = Number(leerSesion()?.userId) || 0;
  useLayoutEffect(() => {
    if (!abierto) return;
    return ponerConexionGas(usuarioId, !soloMirar);
  }, [abierto, usuarioId, soloMirar]);

  const limpiarCarga = useCallback(() => {
    setFase('carga');
    setPase(null);
    setEstado(null);
    ultimo.current = '';
    usada.current = 0;
    hayNueva.current = false;
  }, []);
  const recargar = useCallback(() => {
    limpiarCarga();
    setIntento((n) => n + 1);
  }, [limpiarCarga]);
  const entrar = useCallback(() => {
    setAbierto(true);
    setRama(true);
  }, []);
  const salir = useCallback(() => {
    limpiarCarga();
    setAbierto(false);
    setRama(false);
  }, [limpiarCarga]);

  const leer = useCallback(() => {
    const p = puente.current;
    if (!p) return;
    try {
      const e = p.leer();
      const texto = JSON.stringify(e);
      if (texto !== ultimo.current) {
        ultimo.current = texto;
        setEstado(e);
      }
    } catch {
      // La maqueta cambió bajo los pies: se le devuelven sus botones y en la barra queda solo la salida
      try {
        p.soltar();
      } catch {
        // nada que devolver
      }
      puente.current = null;
      setEstado(null);
      setFase('original');
    }
  }, []);

  const accion = useCallback((a: AccionGas) => {
    usada.current = Date.now();
    try {
      puente.current?.accion(a);
    } catch {
      // un fallo dentro de la maqueta no tumba VERTEX
    }
    leer();
    requestAnimationFrame(leer);
  }, [leer]);

  // Pase para abrir la estación, con 25 s de plazo
  useEffect(() => {
    if (!abierto) return;
    const control = new AbortController();
    const plazo = window.setTimeout(() => setFase((f) => (f === 'carga' ? 'fallo' : f)), ESPERA_ABRIR_MS);
    consultar<Pase>('/api/gas/pase', 'POST', control.signal)
      .then((p) => {
        if (!control.signal.aborted) setPase(p);
      })
      .catch(() => {
        if (!control.signal.aborted) setFase('fallo');
      });
    return () => {
      clearTimeout(plazo);
      control.abort();
    };
  }, [abierto, intento]);

  // Con el iframe puesto: espera a que abra, lee su estado y atiende la versión nueva
  useEffect(() => {
    if (!marco) return;
    let incompletas = 0;
    let paso = 0;
    let roto = false;
    const conectar = (completo: boolean) => {
      try {
        puente.current = crearPuente(marco, completo, {
          alUsar: () => { usada.current = Date.now(); },
          // Cierra los menús de VERTEX: el clic dentro del 3D no llega a la página
          alPulsar: () => document.dispatchEvent(new MouseEvent('mousedown')),
          alSoltar: () => window.dispatchEvent(new Event(TOQUE_GAS)),
          alNueva: recargar,
          alCambiar: leer,
        });
        setFase(completo ? 'lista' : 'original');
        leer();
      } catch {
        roto = true;
        setFase('original');
      }
    };
    const reloj = window.setInterval(() => {
      // Antes que el puente y aunque este falle: el bloqueo no depende de que la maqueta esté completa
      if (soloMirar) bloquearAnotaciones(marco);
      if (roto) return;
      const p = puente.current;
      if (!p) {
        const r = inspeccionar(marco);
        if (r === 'error') setFase('fallo');
        else if (r === 'completa') conectar(true);
        else if (r === 'incompleta' && ++incompletas >= PASOS_INCOMPLETA) conectar(false);
        return;
      }
      // Un teléfono lento tarda en armar la maqueta: cuando sus controles ya están, la barra pasa a VERTEX
      if (!p.completo && inspeccionar(marco) === 'completa') {
        try {
          p.soltar();
        } catch {
          // nada que devolver
        }
        conectar(true);
        return;
      }
      if (++paso % 2 === 0) leer();
      try {
        const ocupado = p.formularioAbierto();
        if (hayNueva.current && !ocupado && Date.now() - usada.current >= QUIETO_MS) recargar();
        else p.botonNueva(hayNueva.current && !ocupado);
      } catch {
        // se reintenta en el siguiente paso
      }
    }, PASO_MS);
    return () => {
      clearInterval(reloj);
      try {
        puente.current?.soltar();
      } catch {
        // la maqueta ya no está
      }
      puente.current = null;
    };
  }, [marco, leer, recargar, soloMirar]);

  // Versión nueva: cada 10 s, sin solapar consultas; un error se ignora
  useEffect(() => {
    if (!pase) return;
    const control = new AbortController();
    let espera = 0;
    const mirar = async () => {
      try {
        const { version } = await consultar<{ version: Pase['version'] }>('/api/gas/version', 'GET', control.signal);
        if (version !== pase.version) hayNueva.current = true;
      } catch {
        // se reintenta
      }
      if (!control.signal.aborted) espera = window.setTimeout(mirar, CADA_VERSION_MS);
    };
    espera = window.setTimeout(mirar, CADA_VERSION_MS);
    return () => {
      clearTimeout(espera);
      control.abort();
    };
  }, [pase]);

  return { abierto, rama, setRama, fase, url: pase?.url ?? null, estado, entrar, salir, accion, recargar, setMarco };
}

export type Gas = ReturnType<typeof useGas>;

const BARRA: [BotonGas | Modo, string][] = [
  ['alarmas', 'Alarmas'], ['resumen', 'Resumen'], ['datos', 'Datos generales'], ['cuadros', 'Todos los tanques'], ['dentro', 'Por dentro'],
  ['aislar', 'Aislar'], ['recircular', 'Recircular'], ['registro', 'Cisterna y consumo'], ['simulador', 'Opciones'],
];
const esModo = (k: BotonGas | Modo): k is Modo => k === 'aislar' || k === 'recircular';
const enLista = (l: string[]) => (l.length > 1 ? `${l.slice(0, -1).join(', ')} y ${l[l.length - 1]}` : l.join(''));

/** Ventana «selecciona el tanque», anclada bajo su botón. No se cierra con clics fuera: con uno de ellos se elige el tanque */
function AvisoGuia({ modo, conGuia, ancla, cerrar }: { modo: Modo; conGuia: string[]; ancla: React.RefObject<HTMLElement | null>; cerrar: () => void }) {
  const [sitio, setSitio] = useState({ left: 8, top: 0, width: 300 });
  useLayoutEffect(() => {
    const colocar = () => {
      const c = ancla.current?.querySelector(`[data-b="${modo}"]`)?.getBoundingClientRect();
      if (!c) return;
      const width = Math.min(300, window.innerWidth - 16);
      // sin salirse de la pantalla, tampoco si el botón quedó corrido en el celular
      setSitio({ width, top: c.bottom + 8, left: Math.max(8, Math.min(c.left + c.width / 2 - width / 2, window.innerWidth - width - 8)) });
    };
    colocar();
    window.addEventListener('resize', colocar);
    window.addEventListener('scroll', colocar, true);
    return () => {
      window.removeEventListener('resize', colocar);
      window.removeEventListener('scroll', colocar, true);
    };
  }, [modo, ancla]);
  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') cerrar();
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [cerrar]);
  const titulo = `${modo === 'aislar' ? 'Aislar' : 'Recircular'}: selecciona el tanque`;
  return (
    <div className={styles.avisoGas} style={sitio} role="dialog" aria-label={titulo}>
      <button type="button" aria-label="Cerrar" onClick={cerrar}>×</button>
      <b>{titulo}</b>
      <ol>
        <li>Toca el tanque en la figura o en el árbol.</li>
        <li>Lee los avisos y pulsa Empezar.</li>
        <li>Las válvulas titilan una por una: haz lo que dice cada paso y márcalo.</li>
      </ol>
      {conGuia.length > 0 && <p>Con guía: {enLista(conGuia)}.</p>}
    </div>
  );
}

/** Barra de arriba en gas: la salida a la pestaña donde estaba y los controles de la estación */
export function BarraGas({ gas, pestana, soloMirar = false }: { gas: Gas; pestana?: string; soloMirar?: boolean }) {
  // Sin pestaña a la que volver no hay salida; solo mirando no hay «Cisterna y consumo» (anota)
  const barra = soloMirar ? BARRA.filter(([k]) => k !== 'registro') : BARRA;
  const nav = useRef<HTMLElement>(null);
  const { accion } = gas;
  const cerrar = useCallback(() => accion({ guia: '' }), [accion]);
  const e = gas.estado;
  return (
    <>
      {pestana && (
        <button type="button" className={styles.salir} title={`Volver a ${pestana}`} onClick={gas.salir}>
          <svg viewBox="0 0 6 10" width="7" height="11" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            <path d="M5 1L1 5l4 4" />
          </svg>
          {pestana}
        </button>
      )}
      {gas.fase === 'original' ? (
        <div className={styles.tabs} />
      ) : (
        <nav ref={nav} className={`${styles.tabs} ${styles.tabsGas}`} aria-label="Estación de gas" style={{ gridTemplateColumns: `repeat(${barra.length}, minmax(0, 1fr))` }}>
          {barra.map(([k, texto]) => {
            // Uno solo encendido: con «Aislar» o «Recircular» el puente apaga el de la vista
            const on = esModo(k) ? e?.modo === k : !!e?.activo[k];
            const pendientes = k === 'alarmas' && !!e?.alarmas && !e.activo.alarmas;
            return (
              <button
                key={k}
                data-b={k}
                type="button"
                className={`${styles.tab} ${on ? styles.tabOn : ''} ${pendientes ? styles.tabRojo : ''}`}
                aria-pressed={on}
                disabled={gas.fase !== 'lista'}
                onClick={() => gas.accion(esModo(k) ? { guia: k } : { boton: k })}
              >
                {texto}
                {k === 'alarmas' && !!e?.alarmas && <span className={styles.cta}>{e.alarmas}</span>}
              </button>
            );
          })}
        </nav>
      )}
      {e?.modo && <AvisoGuia modo={e.modo} conGuia={e.conGuia} ancla={nav} cerrar={cerrar} />}
    </>
  );
}

/** Señales del pie del árbol en gas */
export function SenalesGas({ gas }: { gas: Gas }) {
  const e = gas.estado;
  const enServicio = e ? TANQUES.filter((t) => !e.tanques[t].fuera).length : 0;
  const fila = (icono: React.ReactNode, nombre: string, valor: string, clase = '') => (
    <div className={`${styles.li2} ${clase}`}>
      <span className={styles.ic}>
        <svg viewBox="0 0 22 22" fill="none" stroke="var(--c)" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{icono}</svg>
      </span>
      <span>{nombre}</span>
      <b>{valor}</b>
    </div>
  );
  const datos = e ? (e.vivo ? `en vivo ${e.hora}` : 'simulación') : gas.fase === 'carga' ? 'cargando' : '—';
  return (
    <div className={styles.ley}>
      <div className={styles.lt}><span>SEÑALES</span><span>Estación</span></div>
      {fila(<path d="M2 11h4l3-7 4 14 3-7h4" />, 'Datos', datos, !e ? styles.neu : e.vivo ? '' : styles.med)}
      {fila(<path d="M11 3c3.5 4 5.5 6.6 5.5 9.4a5.5 5.5 0 0 1-11 0C5.5 9.6 7.5 7 11 3z" />, 'Gas total', e?.total ?? '—', styles.neu)}
      {fila(<><rect x="3" y="7" width="16" height="8" rx="4" /><path d="M7 15v3M15 15v3" /></>, 'Tanques en servicio', e ? `${enServicio}/5` : '—', e ? '' : styles.neu)}
    </div>
  );
}

/** La estación en 3D: el iframe solo existe mientras gas está abierto */
export function PantallaGas({ gas }: { gas: Gas }) {
  return (
    <div className={`${styles.marco3d} ${gas.estado?.simulando ? styles.simula : ''}`}>
      {gas.url && gas.fase !== 'fallo' && <iframe key={gas.url} ref={gas.setMarco} title="Estación de GLP en 3D" src={gas.url} />}
      {gas.fase === 'carga' && <div className={styles.carga}>Cargando la estación…</div>}
      {gas.fase === 'fallo' && (
        <div className={styles.carga} role="alert">
          <div>
            <p>La estación no abrió</p>
            <BotonReintentar onClick={gas.recargar} />
          </div>
        </div>
      )}
    </div>
  );
}
