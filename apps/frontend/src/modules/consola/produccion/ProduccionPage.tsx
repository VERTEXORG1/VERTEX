import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { leerSesion } from '../../auth/auth.service';
import { SelectorTema } from '../comun';
import { ArbolColumna, ColumnaMarco, SIN_MARCO, TituloColumna } from '../MarcoL';
import type { Marco, NodoColumna } from '../MarcoL';
import colStyles from '../distribucion/marcoL.module.css';
import { useTema } from '../tema';
import { AjustesProduccion } from './AjustesProduccion';
import { CargarPrograma } from './CargarPrograma';
import { DetalleLote } from './DetalleLote';
import { DialogoClave } from './DialogoClave';
import { EtiquetaEstado } from './EtiquetaEstado';
import { codigoEstado, ESTADOS, FILTRO_ESTADO, fmt, n0, TEXTO_ESTADO } from './formato';
import { accionLote, detalleLote, listarLotes } from './produccion.service';
import type { DetalleLote as Detalle, EstadoCodigo, Lote, Recuadros } from './produccion.service';
import styles from './produccion.module.css';

/** La tabla se actualiza sola cada minuto (las horas reales se confirman en el servidor) */
const REFRESCO_MS = 60_000;

/**
 * "Programa de producción" (F04, boceto E6c aprobado el 02/12/2026): tabla de lotes con
 * filtros, 8 recuadros, carga pegando filas de Excel, detalle del lote con sus tramos
 * inalterables y ventana de clave + nota para cada cambio. Línea y estado se eligen en el árbol de la columna. Solo ADMINISTRADOR en la consola.
 */
export function ProduccionPage({ marco = SIN_MARCO, onLogout = () => undefined }: { marco?: Marco; onLogout?: () => void }) {
  const [linea, setLinea] = useState('');
  const [estado, setEstado] = useState('');
  /** Mes que se ve (AAAA-MM); vacío = mes actual */
  const [mes, setMes] = useState('');
  const [lotes, setLotes] = useState<Lote[] | null>(null);
  const [error, setError] = useState('');
  const [cargar, setCargar] = useState(false);
  const [ajustes, setAjustes] = useState(false);
  /** Lote seleccionado (fila en gris): llena las 8 casillas */
  const [sel, setSel] = useState<number | null>(null);
  /** Detalle abierto con la flecha › de la fila seleccionada */
  const [abierto, setAbierto] = useState(false);
  const [detalle, setDetalle] = useState<Detalle | null>(null);
  const [errorDetalle, setErrorDetalle] = useState('');
  const [toast, setToast] = useState<{ t: string; w: boolean } | null>(null);
  /** Lote SUSPENDIDO que se reanuda desde su fila (clave + nota) */
  const [reanudar, setReanudar] = useState<Lote | null>(null);
  const dialogo = useRef(false);
  const pedido = useRef(0);

  const sesion = leerSesion();
  const tema = useTema();

  const recargar = useCallback(async () => {
    const n = ++pedido.current;
    try {
      const r = await listarLotes(linea, estado ? FILTRO_ESTADO[estado as EstadoCodigo] : '', mes);
      if (n !== pedido.current) return;
      // El servidor filtra con el código viejo; el estado mostrado (p. ej. En transición) se afina aquí
      const vistos = estado ? r.lotes.filter((x) => codigoEstado(x) === estado) : r.lotes;
      setLotes(vistos);
      // Si el lote seleccionado ya no está en la tabla (filtros), se quita la selección
      setSel((s) => (s != null && !vistos.some((x) => x.lote_id === s) ? null : s));
      setError('');
    } catch (err) {
      if (n === pedido.current) setError(err instanceof Error ? err.message : 'No se pudo leer el programa.');
    }
  }, [linea, estado, mes]);

  const recargarDetalle = useCallback(async (id: number) => {
    try {
      const d = await detalleLote(id, mes);
      setDetalle((actual) => (actual && actual.lote.lote_id !== id ? actual : d));
      setErrorDetalle('');
    } catch (err) {
      setErrorDetalle(err instanceof Error ? err.message : 'No se pudo leer el lote.');
    }
  }, [mes]);

  useEffect(() => {
    void recargar();
    const t = setInterval(() => {
      if (document.visibilityState === 'visible') void recargar();
    }, REFRESCO_MS);
    return () => clearInterval(t);
  }, [recargar]);

  useEffect(() => {
    setAbierto(false);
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
    if (!abierto) return;
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !dialogo.current) setAbierto(false);
    };
    document.addEventListener('keydown', alTeclear);
    return () => document.removeEventListener('keydown', alTeclear);
  }, [abierto]);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(null), 4200);
    return () => clearTimeout(t);
  }, [toast]);

  const aviso = (t: string, w = false) => setToast({ t, w });

  // Casillas: vacías sin selección; con un lote, sus valores (suma de sus tramos)
  const c: Recuadros | null | undefined = detalle && detalle.lote.lote_id === sel ? detalle.recuadros : undefined;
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

  const nodos = useMemo<NodoColumna[]>(
    () => [
      { id: 'lineas', texto: 'Líneas', soloAbre: true, hijos: [{ id: 'l:', texto: 'Todas las líneas' }, ...[1, 2, 3, 4, 5, 6].map((n) => ({ id: `l:${n}`, texto: `Línea ${n}` }))] },
      { id: 'estados', texto: 'Estados', soloAbre: true, hijos: [{ id: 'e:', texto: 'Todos los estados' }, ...ESTADOS.map((e) => ({ id: `e:${e}`, texto: TEXTO_ESTADO[e] }))] },
    ],
    [],
  );
  const elegir = (id: string) => {
    if (id.startsWith('l:')) setLinea(id.slice(2));
    else if (id.startsWith('e:')) setEstado(id.slice(2));
  };

  const columna = (
    <ColumnaMarco etiqueta="Programa de producción" onLogout={onLogout} pieExtra={<SelectorTema enMenu />}>
      <TituloColumna>Programa</TituloColumna>
      <button type="button" className={colStyles.principal} onClick={() => setCargar(true)} disabled={cargar} title="Copia las filas en Excel y pégalas aquí">
        Pegar programa
      </button>
      <ArbolColumna nodos={nodos} elegidos={[`l:${linea}`, `e:${estado}`]} onElegir={elegir} etiqueta="Líneas y estados" abiertosIni={['lineas', 'estados']} />
    </ColumnaMarco>
  );

  return marco(
    columna,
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
        <span className={styles.note} style={{ margin: 0 }}>
          Copia las filas en Excel y pégalas aquí (botón «Pegar programa»).
        </span>
        <span className={styles.sp} />
        <label className={styles.note} style={{ margin: 0 }}>
          Mes{' '}
          <input type="month" value={mes} onChange={(e) => setMes(e.target.value)} aria-label="Mes que se ve" />
        </label>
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
            {sel == null ? <i className={styles.marca}>Sin seleccionar</i> : <b>{c === undefined ? '…' : valor}</b>}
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
              <th className={styles.colFlecha} aria-label="Trazabilidad" />
            </tr>
          </thead>
          <tbody className={styles.filas}>
            {!lotes ? (
              <tr>
                <td colSpan={8} className={styles.vacio}>
                  {error ? '—' : 'Cargando…'}
                </td>
              </tr>
            ) : lotes.length ? (
              lotes.map((x) => (
                <tr
                  key={x.lote_id}
                  tabIndex={0}
                  className={sel === x.lote_id ? styles.selec : undefined}
                  aria-selected={sel === x.lote_id}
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
                    <EtiquetaEstado lote={x} />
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
                  <td className={styles.colFlecha}>
                    {sel === x.lote_id && (
                      <button
                        type="button"
                        className={styles.flecha}
                        aria-label="Trazabilidad del lote"
                        data-ayuda="Trazabilidad del lote"
                        onClick={(e) => {
                          e.stopPropagation();
                          setAbierto(true);
                        }}
                        onKeyDown={(e) => e.stopPropagation()}
                      >
                        <span className={styles.manita} aria-hidden="true">
                          👉
                        </span>
                        ›
                      </button>
                    )}
                  </td>
                </tr>
              ))
            ) : (
              <tr>
                <td colSpan={8} className={styles.vacio}>
                  {linea || estado ? 'Sin lotes con estos filtros.' : 'Aún no hay lotes. Usa «Pegar programa» para pegar las filas.'}
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
      <div className={styles.note}>
        Toca una fila para ver en las casillas los valores de ese lote (suma de sus tramos); los m² programados vienen del Excel.
      </div>

      {sel != null && abierto && (
        <div className={styles.drw} onMouseDown={(e) => e.target === e.currentTarget && !dialogo.current && setAbierto(false)}>
          <div className={styles.pan} role="dialog" aria-modal="true" aria-label="Detalle del lote">
            <DetalleLote
              detalle={detalle}
              error={errorDetalle}
              onCerrar={() => setAbierto(false)}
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
    </div>,
  );
}