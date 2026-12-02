import { useCallback, useEffect, useRef, useState } from 'react';
import { leerSesion } from '../../auth/auth.service';
import { useTema } from '../tema';
import { AjustesProduccion } from './AjustesProduccion';
import { CargarPrograma } from './CargarPrograma';
import { DetalleLote } from './DetalleLote';
import { DialogoClave } from './DialogoClave';
import { ESTADOS, fmt, n0, TEXTO_ESTADO } from './formato';
import { accionLote, detalleLote, listarLotes } from './produccion.service';
import type { DetalleLote as Detalle, Lote, Recuadros } from './produccion.service';
import styles from './produccion.module.css';

/** La tabla se actualiza sola cada minuto (las horas reales se confirman en el servidor) */
const REFRESCO_MS = 60_000;

/**
 * "Programa de producción" (F04, boceto E6c aprobado el 02/12/2026): tabla de lotes con
 * filtros, 8 recuadros, carga pegando filas de Excel, detalle del lote con sus tramos
 * inalterables y ventana de clave + nota para cada cambio. Solo ADMINISTRADOR en la consola.
 */
export function ProduccionPage() {
  const [linea, setLinea] = useState('');
  const [estado, setEstado] = useState('');
  const [lotes, setLotes] = useState<Lote[] | null>(null);
  const [recuadros, setRecuadros] = useState<Recuadros | null>(null);
  const [error, setError] = useState('');
  const [cargar, setCargar] = useState(false);
  const [ajustes, setAjustes] = useState(false);
  const [sel, setSel] = useState<number | null>(null);
  const [detalle, setDetalle] = useState<Detalle | null>(null);
  const [errorDetalle, setErrorDetalle] = useState('');
  const [toast, setToast] = useState<{ t: string; w: boolean } | null>(null);
  /** Lote DETENIDO que se reanuda desde su fila (clave + nota) */
  const [reanudar, setReanudar] = useState<Lote | null>(null);
  const dialogo = useRef(false);
  const pedido = useRef(0);

  const sesion = leerSesion();
  const tema = useTema();

  const recargar = useCallback(async () => {
    const n = ++pedido.current;
    try {
      const r = await listarLotes(linea, estado);
      if (n !== pedido.current) return;
      setLotes(r.lotes);
      setRecuadros(r.recuadros);
      setError('');
    } catch (err) {
      if (n === pedido.current) setError(err instanceof Error ? err.message : 'No se pudo leer el programa.');
    }
  }, [linea, estado]);

  const recargarDetalle = useCallback(async (id: number) => {
    try {
      const d = await detalleLote(id);
      setDetalle((actual) => (actual && actual.lote.lote_id !== id ? actual : d));
      setErrorDetalle('');
    } catch (err) {
      setErrorDetalle(err instanceof Error ? err.message : 'No se pudo leer el lote.');
    }
  }, []);

  useEffect(() => {
    void recargar();
    const t = setInterval(() => {
      if (document.visibilityState === 'visible') void recargar();
    }, REFRESCO_MS);
    return () => clearInterval(t);
  }, [recargar]);

  useEffect(() => {
    if (sel == null) return;
    setDetalle(null);
    setErrorDetalle('');
    void recargarDetalle(sel);
    const t = setInterval(() => {
      if (document.visibilityState === 'visible' && !dialogo.current) void recargarDetalle(sel);
    }, REFRESCO_MS);
    return () => clearInterval(t);
  }, [sel, recargarDetalle]);

  useEffect(() => {
    if (sel == null) return;
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !dialogo.current) setSel(null);
    };
    document.addEventListener('keydown', alTeclear);
    return () => document.removeEventListener('keydown', alTeclear);
  }, [sel]);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(null), 4200);
    return () => clearTimeout(t);
  }, [toast]);

  const aviso = (t: string, w = false) => setToast({ t, w });

  const c = recuadros;
  const cards: [string, string][] = [
    ['m² programados', n0(c?.m2_programados)],
    ['Piezas (sensor)', n0(c?.piezas)],
    ['m² según sensor', n0(c?.m2_sensor)],
    ['m² de primera', n0(c?.m2_primera)],
    ['m² de segunda', n0(c?.m2_segunda)],
    ['m² de rotura', n0(c?.m2_rotura)],
    ['Horas', n0(c?.horas, 1)],
    ['Corriente (A·h)', n0(c?.ah)],
  ];

  return (
    <div className={styles.prod} data-tema={tema}>
      <div className={styles.top}>
        <div>
          <h1>Programa de producción</h1>
          <div className={styles.sub}>Horas en hora de Colombia (UTC−5).</div>
        </div>
        <span className={styles.ses}>
          Sesión: <b>{sesion?.username ?? '—'}</b> · rol Administrador
        </span>
      </div>

      <div className={styles.bar}>
        <button type="button" className={styles.pri} onClick={() => setCargar(true)} disabled={cargar}>
          Cargar Excel
        </button>
        <select aria-label="Línea" value={linea} onChange={(e) => setLinea(e.target.value)}>
          <option value="">Todas las líneas</option>
          {[1, 2, 3, 4, 5, 6].map((n) => (
            <option key={n} value={n}>
              {n}
            </option>
          ))}
        </select>
        <select aria-label="Estado" value={estado} onChange={(e) => setEstado(e.target.value)}>
          <option value="">Todos los estados</option>
          {ESTADOS.map((e) => (
            <option key={e} value={e}>
              {TEXTO_ESTADO[e]}
            </option>
          ))}
        </select>
        <span className={styles.sp} />
        <button type="button" onClick={() => setAjustes(true)}>
          Ajustes
        </button>
      </div>

      {cargar && (
        <CargarPrograma
          onCerrar={() => setCargar(false)}
          onCargado={(m) => {
            setCargar(false);
            aviso(m);
            void recargar();
          }}
        />
      )}

      {error && (
        <div className={styles.err} role="alert">
          {error}
        </div>
      )}

      <div className={styles.cards}>
        {cards.map(([nombre, valor]) => (
          <div key={nombre} className={styles.card}>
            <b>{lotes ? valor : '…'}</b>
            <span>{nombre}</span>
          </div>
        ))}
      </div>

      <div className={styles.tabw}>
        <table>
          <thead>
            <tr>
              <th>Lote</th>
              <th>Producto</th>
              <th>Formato</th>
              <th>Línea</th>
              <th>Estado</th>
              <th>Inicio programado</th>
              <th>Fin programado</th>
            </tr>
          </thead>
          <tbody className={styles.filas}>
            {!lotes ? (
              <tr>
                <td colSpan={7} className={styles.vacio}>
                  {error ? '—' : 'Cargando…'}
                </td>
              </tr>
            ) : lotes.length ? (
              lotes.map((x) => (
                <tr
                  key={x.lote_id}
                  tabIndex={0}
                  onClick={() => setSel(x.lote_id)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' || e.key === ' ') {
                      e.preventDefault();
                      setSel(x.lote_id);
                    }
                  }}
                >
                  <td>
                    <span className={styles.code}>{x.codigo}</span>
                  </td>
                  <td>{x.producto}</td>
                  <td>{x.formato}</td>
                  <td>{x.linea}</td>
                  <td>
                    <span className={`${styles.tag} ${styles[`t${x.estado}`]}`}>{TEXTO_ESTADO[x.estado]}</span>
                    {x.pendiente && <span className={styles.pend}>· pendiente</span>}
                    {x.estado === 'DETENIDO' && (
                      <button
                        type="button"
                        className={`${styles.fila} ${styles.pri}`}
                        onClick={(e) => {
                          e.stopPropagation();
                          setReanudar(x);
                        }}
                        onKeyDown={(e) => e.stopPropagation()}
                      >
                        Reanudar
                      </button>
                    )}
                  </td>
                  <td>{fmt(x.inicio_prog)}</td>
                  <td>{fmt(x.fin_prog)}</td>
                </tr>
              ))
            ) : (
              <tr>
                <td colSpan={7} className={styles.vacio}>
                  {linea || estado ? 'Sin lotes con estos filtros.' : 'Aún no hay lotes. Usa «Cargar Excel» para pegar el programa.'}
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
      <div className={styles.note}>
        Toca una fila para ver el detalle del lote. Los recuadros suman solo los tramos reales de lotes EN PROCESO o TERMINADO (según los filtros activos); los m² programados vienen del Excel.
      </div>

      {sel != null && (
        <div className={styles.drw} onMouseDown={(e) => e.target === e.currentTarget && !dialogo.current && setSel(null)}>
          <div className={styles.pan} role="dialog" aria-modal="true" aria-label="Detalle del lote">
            <DetalleLote
              detalle={detalle}
              error={errorDetalle}
              onCerrar={() => setSel(null)}
              onDialogo={(a) => {
                dialogo.current = a;
              }}
              onCambio={(m, w) => {
                aviso(m, w);
                void recargarDetalle(sel);
                void recargar();
              }}
            />
          </div>
        </div>
      )}

      {reanudar && (
        <DialogoClave
          titulo={`Reanudar lote ${reanudar.codigo}`}
          subtitulo={`${reanudar.producto} ${reanudar.formato} · línea ${reanudar.linea}`}
          aviso="Reanudar crea un tramo nuevo; el tramo anterior queda inalterable."
          textoAyuda="La hora real será la del primer paquete del ESP32 de la línea; también se guarda la hora de tu clic."
          onConfirmar={async (clave, nota) => {
            const r = await accionLote(reanudar.lote_id, 'REANUDAR', nota, clave);
            setReanudar(null);
            aviso(`Reanudar: tramo ${r.tramo_numero ?? ''} creado en ${reanudar.codigo}. La hora real será la del primer paquete de la línea ${reanudar.linea}.`);
            void recargar();
            if (sel === reanudar.lote_id) void recargarDetalle(sel);
          }}
          onCerrar={() => setReanudar(null)}
        />
      )}

      {ajustes && (
        <AjustesProduccion
          onCerrar={() => setAjustes(false)}
          onGuardado={(m) => {
            setAjustes(false);
            aviso(m);
          }}
        />
      )}

      {toast && (
        <div className={`${styles.toast} ${toast.w ? styles.w : ''}`} role="status">
          {toast.t}
        </div>
      )}
    </div>
  );
}
