import { Fragment, useCallback, useEffect, useState } from 'react';
import type { FormEvent } from 'react';
import { ColumnaMarco, FilaColumna, SIN_MARCO, TituloColumna } from '../consola/MarcoL';
import type { Marco } from '../consola/MarcoL';
import { Modal } from '../consola/dialogos/Modal';
import { fechaHoraColombia } from '../consola/fechaColombia';
import d4 from '../consola/d4.module.css';
import { EtiquetaEstado } from '../consola/produccion/EtiquetaEstado';
import { codigoEstado, NOMBRE_ACCION } from '../consola/produccion/formato';
import { accionLote, detalleLote } from '../consola/produccion/produccion.service';
import type { AccionLote, CabeceraLote, EstadoCodigo } from '../consola/produccion/produccion.service';
import { aColombiaLocal, deColombiaAUtc, ejecutarAccion, listarColumnasFecha, listarErrores, listarResumen, revisarMes } from './minado.service';
import type { AccionMinado, ErrorMinado, ResumenCodigo } from './minado.service';
import styles from './minado.module.css';

const MES_INICIAL = '2026-07';

const NOTA_MIN = 10;
const NOTA_MAX = 500;

/** Acciones válidas según el estado mostrado del lote (dec. 118) */
const ACCIONES_POR_ESTADO: Record<EstadoCodigo, { accion: AccionLote; texto: string }[]> = {
  PROGRAMADO: [
    { accion: 'INICIAR', texto: 'Iniciar' },
    { accion: 'CANCELAR', texto: 'Cancelar' },
  ],
  EN_PROCESO: [
    { accion: 'DETENER', texto: 'Suspender' },
    { accion: 'FINALIZAR', texto: 'Cerrar' },
    { accion: 'CANCELAR', texto: 'Cancelar' },
  ],
  EN_TRANSICION: [
    { accion: 'DETENER', texto: 'Suspender' },
    { accion: 'FINALIZAR', texto: 'Cerrar' },
    { accion: 'CANCELAR', texto: 'Cancelar' },
  ],
  SUSPENDIDO: [
    { accion: 'REANUDAR', texto: 'Reanudar' },
    { accion: 'FINALIZAR', texto: 'Cerrar' },
    { accion: 'CANCELAR', texto: 'Cancelar' },
  ],
  CERRADO: [],
  CANCELADO: [],
};

/** Número del lote de una fila del error: la clave de ProduccionLotes o el lote que informe el servidor; null si no se sabe */
function loteDe(f: ErrorMinado): number | null {
  const v = f.loteId ?? (f.tabla === 'ProduccionLotes' ? f.clave : null);
  return v != null && /^\d+$/.test(String(v)) ? Number(v) : null;
}
const esDeLote = (f: ErrorMinado) => f.tabla === 'ProduccionLotes' || f.tabla === 'ProduccionTramos';

/** Lee el lote (con su estado mostrado) del mes del minado */
function useLote(loteId: number | null, mes: string, version = 0) {
  const [lote, setLote] = useState<CabeceraLote | null>(null);
  const [error, setError] = useState('');
  useEffect(() => {
    if (loteId == null) return;
    let vigente = true;
    detalleLote(loteId, mes).then(
      (d) => vigente && (setLote(d.lote), setError('')),
      (e: unknown) => vigente && setError(mensajeDe(e, 'No se pudo leer el lote.')),
    );
    return () => {
      vigente = false;
    };
  }, [loteId, mes, version]);
  return { lote, error };
}

/** Insignia del estado del lote de la fila (se lee al desplegarla) */
function EstadoDelLote({ fila, mes }: { fila: ErrorMinado; mes: string }) {
  const id = loteDe(fila);
  const { lote, error } = useLote(id, mes);
  if (id == null) return <span className={styles.sugerida}>El error no trae el número del lote: falta el campo loteId en la respuesta del servidor.</span>;
  if (error) return <span className={styles.sugerida}>{error}</span>;
  return lote ? (
    <span>
      Lote {lote.codigo}: <EtiquetaEstado lote={lote} />
    </span>
  ) : (
    <span className={styles.sugerida}>Leyendo el lote…</span>
  );
}

/** «Cambiar estado del lote»: acciones válidas según el estado, nota 10–500 y clave del administrador */
function DialogoEstadoLote({ fila, mes, onListo, onCancelar }: { fila: ErrorMinado; mes: string; onListo: (mensaje: string, ok: boolean) => void; onCancelar: () => void }) {
  const id = loteDe(fila);
  const { lote, error: errorLote } = useLote(id, mes);
  const acciones = lote ? ACCIONES_POR_ESTADO[codigoEstado(lote)] : [];
  const [accion, setAccion] = useState<AccionLote | ''>('');
  const [nota, setNota] = useState('');
  const [clave, setClave] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const elegida = accion || acciones[0]?.accion || '';
  const notaOk = nota.trim().length >= NOTA_MIN && nota.trim().length <= NOTA_MAX;

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!elegida || id == null || enviando) return;
    if (!notaOk) return setError(`La nota es obligatoria (${NOTA_MIN} a ${NOTA_MAX} caracteres).`);
    if (!clave) return setError('Falta la clave.');
    setEnviando(true);
    setError('');
    try {
      await accionLote(id, elegida, nota.trim(), clave);
      onListo(`Lote ${lote?.codigo ?? id}: ${NOMBRE_ACCION[elegida] ?? elegida} hecho.`, true);
    } catch (err) {
      setError(mensajeDe(err, 'No se pudo cambiar el estado del lote.'));
      setClave('');
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={`${fila.tabla} · ${fila.clave ?? fila.codigo}`}
      titulo="Cambiar estado del lote"
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={d4.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${d4.btn} ${d4.pr}`} disabled={!elegida || enviando}>
            {enviando ? 'Guardando…' : 'Confirmar'}
          </button>
        </>
      }
    >
      {lote ? (
        <p className={d4.lead}>
          Lote {lote.codigo} · estado actual: <EtiquetaEstado lote={lote} />
        </p>
      ) : (
        <p className={d4.lead}>{id == null ? 'No se sabe a qué lote pertenece este error.' : (errorLote || 'Leyendo el lote…')}</p>
      )}
      {lote && acciones.length === 0 && <p className={d4.lead}>Este lote ya está cerrado o cancelado: no admite cambios de estado.</p>}
      {acciones.length > 0 && (
        <>
          <label className={d4.etiqueta} htmlFor="lote-accion">
            Acción
          </label>
          <select id="lote-accion" className={d4.campo} value={elegida} onChange={(e) => setAccion(e.target.value as AccionLote)}>
            {acciones.map((a) => (
              <option key={a.accion} value={a.accion}>
                {a.texto}
              </option>
            ))}
          </select>
          <label className={d4.etiqueta} htmlFor="lote-nota">
            Nota ({NOTA_MIN} a {NOTA_MAX} caracteres)
          </label>
          <textarea id="lote-nota" className={d4.campo} rows={3} maxLength={NOTA_MAX} value={nota} onChange={(e) => setNota(e.target.value)} />
          <label className={d4.etiqueta} htmlFor="lote-clave">
            Tu clave
          </label>
          <input id="lote-clave" type="password" className={d4.campo} autoComplete="current-password" value={clave} onChange={(e) => setClave(e.target.value)} />
        </>
      )}
      {error && (
        <p className={styles.aviso2} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}

const mensajeDe = (e: unknown, defecto: string) => (e instanceof Error && e.message ? e.message : defecto);

/** Diálogo de «Cambiar fecha»: columna de la tabla origen y nueva fecha y hora en hora de Colombia */
function DialogoFecha({ fila, columnas, onListo, onCancelar }: { fila: ErrorMinado; columnas: string[]; onListo: (mensaje: string, ok: boolean) => void; onCancelar: () => void }) {
  const [columna, setColumna] = useState(columnas[0] ?? '');
  const [fecha, setFecha] = useState(aColombiaLocal(fila.fechaDato));
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const utc = deColombiaAUtc(fecha);

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!columna || !utc || enviando) return;
    setEnviando(true);
    setError('');
    try {
      const r = await ejecutarAccion(fila.errorId, { accion: 'CAMBIAR_FECHA', columna, nuevaFecha: utc });
      onListo(r.mensaje, r.ok);
    } catch (err) {
      setError(mensajeDe(err, 'No se pudo cambiar la fecha.'));
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={`${fila.tabla} · ${fila.clave ?? fila.codigo}`}
      titulo="Cambiar fecha"
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={d4.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${d4.btn} ${d4.pr}`} disabled={!columna || !utc || enviando}>
            {enviando ? 'Guardando…' : 'Cambiar fecha'}
          </button>
        </>
      }
    >
      <p className={d4.lead}>Fecha actual (hora de Colombia): {fechaHoraColombia(fila.fechaDato)}</p>
      <label className={d4.etiqueta} htmlFor="minado-columna">
        Columna de fecha
      </label>
      {columnas.length ? (
        <select id="minado-columna" className={d4.campo} value={columna} onChange={(e) => setColumna(e.target.value)}>
          {columnas.map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
        </select>
      ) : (
        <p className={d4.lead}>Esta tabla no tiene columnas de fecha editables.</p>
      )}
      <label className={d4.etiqueta} htmlFor="minado-fecha">
        Nueva fecha y hora (hora de Colombia)
      </label>
      <input id="minado-fecha" type="datetime-local" className={d4.campo} value={fecha} onChange={(e) => setFecha(e.target.value)} />
      {utc && <p className={d4.lead}>Se guardará como {utc.slice(0, 16).replace('T', ' ')} UTC.</p>}
      {error && (
        <p className={styles.aviso2} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}

/** Confirmación explícita de «Eliminar»: borra la fila de la tabla origen */
function DialogoEliminar({ fila, onListo, onCancelar }: { fila: ErrorMinado; onListo: (mensaje: string, ok: boolean) => void; onCancelar: () => void }) {
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (enviando) return;
    setEnviando(true);
    setError('');
    try {
      const r = await ejecutarAccion(fila.errorId, { accion: 'ELIMINAR' });
      onListo(r.mensaje, r.ok);
    } catch (err) {
      setError(mensajeDe(err, 'No se pudo eliminar la fila.'));
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={`${fila.tabla} · ${fila.clave ?? fila.codigo}`}
      titulo="Eliminar la fila"
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={d4.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${d4.btn} ${d4.dng}`} disabled={enviando}>
            {enviando ? 'Eliminando…' : 'Sí, eliminar la fila'}
          </button>
        </>
      }
    >
      <p className={d4.lead}>
        Esto <b>borra la fila de la tabla {fila.tabla}</b> (tabla de origen del dato), no solo el aviso del error. No se puede deshacer desde esta pantalla.
      </p>
      <p className={d4.lead}>
        {fila.descripcion}
        {fila.clave ? ` · ${fila.clave}` : ''} · {fechaHoraColombia(fila.fechaDato)}
      </p>
      {error && (
        <p className={styles.aviso2} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}

/** Confirmación de «Cancelar»: acepta el error y lo deja como está (como las otras acciones, pide confirmar) */
function DialogoCancelar({ fila, onListo, onCancelar }: { fila: ErrorMinado; onListo: (mensaje: string, ok: boolean) => void; onCancelar: () => void }) {
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (enviando) return;
    setEnviando(true);
    setError('');
    try {
      const r = await ejecutarAccion(fila.errorId, { accion: 'CANCELAR' });
      onListo(r.mensaje, r.ok);
    } catch (err) {
      setError(mensajeDe(err, 'No se pudo aceptar el error.'));
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={`${fila.tabla} · ${fila.clave ?? fila.codigo}`}
      titulo="Aceptar el error"
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={d4.btn} onClick={onCancelar} disabled={enviando}>
            Volver
          </button>
          <button type="submit" className={`${d4.btn} ${d4.pr}`} disabled={enviando}>
            {enviando ? 'Aceptando…' : 'Sí, aceptar el error'}
          </button>
        </>
      }
    >
      <p className={d4.lead}>
        Se acepta el error y <b>la fila queda como está</b> en la tabla {fila.tabla}; el aviso sale de la lista de errores abiertos.
      </p>
      <p className={d4.lead}>
        {fila.descripcion}
        {fila.clave ? ` · ${fila.clave}` : ''} · {fechaHoraColombia(fila.fechaDato)}
      </p>
      {error && (
        <p className={styles.aviso2} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}

/**
 * Pestaña «Errores del minado» (F07, solo administrador): filas con un chequeo del minado en error abierto.
 * Fichas por código, tabla con la explicación al desplegar y cuatro acciones por fila. Horas en Colombia.
 */
export function ErroresMinadoPage({ marco = SIN_MARCO, onLogout = () => undefined }: { marco?: Marco; onLogout?: () => void }) {
  const [mes, setMes] = useState(MES_INICIAL);
  const [codigo, setCodigo] = useState('');
  const [resumen, setResumen] = useState<ResumenCodigo[] | null>(null);
  const [filas, setFilas] = useState<ErrorMinado[] | null>(null);
  const [columnas, setColumnas] = useState<Record<string, string[]>>({});
  const [error, setError] = useState('');
  const [aviso, setAviso] = useState<{ texto: string; ok: boolean } | null>(null);
  const [abierta, setAbierta] = useState<string | null>(null);
  const [fecha, setFecha] = useState<ErrorMinado | null>(null);
  const [eliminar, setEliminar] = useState<ErrorMinado | null>(null);
  const [cancelar, setCancelar] = useState<ErrorMinado | null>(null);
  const [estadoLote, setEstadoLote] = useState<ErrorMinado | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const [version, setVersion] = useState(0);
  const recargar = useCallback(() => setVersion((v) => v + 1), []);

  const mesValido = /^\d{4}-(0[1-9]|1[0-2])$/.test(mes);

  useEffect(() => {
    listarColumnasFecha().then(setColumnas, () => undefined);
  }, []);

  useEffect(() => {
    if (!mesValido) return;
    let vigente = true;
    Promise.all([listarResumen(mes), listarErrores(mes, codigo)]).then(
      ([r, f]) => {
        if (!vigente) return;
        setResumen(r);
        setFilas(f);
        setError('');
      },
      (err: unknown) => {
        if (vigente) setError(mensajeDe(err, 'No se pudieron cargar los errores del minado.'));
      },
    );
    return () => {
      vigente = false;
    };
  }, [mes, mesValido, codigo, version]);

  const alTerminar = (mensaje: string, ok: boolean) => {
    setFecha(null);
    setEliminar(null);
    setCancelar(null);
    setEstadoLote(null);
    setAbierta(null);
    setAviso({ texto: mensaje, ok });
    recargar();
  };

  async function accion(fila: ErrorMinado, a: Exclude<AccionMinado, 'CAMBIAR_FECHA' | 'ELIMINAR' | 'CANCELAR'>) {
    if (ocupado) return;
    setOcupado(true);
    try {
      const r = await ejecutarAccion(fila.errorId, { accion: a });
      alTerminar(r.mensaje, r.ok);
    } catch (err) {
      alTerminar(mensajeDe(err, 'No se pudo completar la acción.'), false);
    } finally {
      setOcupado(false);
    }
  }

  async function revisar() {
    if (ocupado || !mesValido) return;
    setOcupado(true);
    setAviso(null);
    try {
      const r = await revisarMes(mes);
      const total = r.reduce((s, x) => s + x.abiertos, 0);
      setAviso({ texto: `Revisión terminada: ${total} errores abiertos en ${mes}.`, ok: true });
      recargar();
    } catch (err) {
      setAviso({ texto: mensajeDe(err, 'No se pudo revisar el mes.'), ok: false });
    } finally {
      setOcupado(false);
    }
  }

  const elegir = (c: string) => {
    setAbierta(null);
    setCodigo((actual) => (actual === c ? '' : c));
  };
  const totalAbiertos = resumen?.reduce((s, x) => s + x.abiertos, 0) ?? 0;

  const columna = (
    <ColumnaMarco etiqueta="Chequeos del minado" onLogout={onLogout}>
      <TituloColumna>Errores del minado</TituloColumna>
      <FilaColumna texto="Todos" cuenta={totalAbiertos} activa={codigo === ''} alta onClick={() => elegir('')} />
      {resumen?.map((r) => (
        <FilaColumna key={r.codigo} texto={r.codigo} cuenta={r.abiertos} activa={codigo === r.codigo} alta onClick={() => elegir(r.codigo)} />
      ))}
    </ColumnaMarco>
  );

  return marco(
    columna,
    <main className={styles.pag}>
      <h1>Errores del minado</h1>
      <p className={styles.sub}>Filas del mes que no pasaron un chequeo del minado. Elige qué hacer con cada una.</p>

      <div className={styles.barra}>
        <label>
          Mes
          <input type="month" value={mes} onChange={(e) => setMes(e.target.value)} aria-label="Mes del minado" />
        </label>
        <button type="button" className={styles.btn} onClick={revisar} disabled={ocupado || !mesValido}>
          {ocupado ? 'Trabajando…' : 'Revisar de nuevo'}
        </button>
      </div>

      {aviso && (
        <p className={`${styles.aviso} ${aviso.ok ? '' : styles.mal}`} role="status">
          {aviso.texto}
        </p>
      )}
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}

      <div className={styles.fichas}>
        {resumen?.map((r) => (
          <button key={r.codigo} type="button" className={`${styles.ficha} ${codigo === r.codigo ? styles.on : ''}`} aria-pressed={codigo === r.codigo} onClick={() => elegir(r.codigo)} title={r.accionSugerida}>
            <b className={r.abiertos === 0 ? styles.cero : undefined}>{r.abiertos}</b>
            <span>{r.descripcion}</span>
            <small>
              {r.codigo} · {r.tabla}
            </small>
          </button>
        ))}
      </div>

      <div className={styles.tw}>
        <table className={styles.tabla}>
          <thead>
            <tr>
              <th style={{ width: 130 }}>Fecha</th>
              <th>Tabla</th>
              <th>Clave</th>
              <th>Descripción</th>
              <th>Detalle</th>
              <th>Acciones</th>
            </tr>
          </thead>
          <tbody>
            {!filas && !error ? (
              <tr>
                <td colSpan={6} className={styles.vacio}>
                  Cargando…
                </td>
              </tr>
            ) : filas && filas.length === 0 ? (
              <tr>
                <td colSpan={6} className={styles.vacio}>
                  Sin errores abiertos en el mes
                </td>
              </tr>
            ) : (
              filas?.map((f) => {
                const id = String(f.errorId);
                const abierto = abierta === id;
                return (
                  <Fragment key={id}>
                    <tr className={`${styles.fila} ${abierto ? styles.abierta : ''}`} onClick={() => setAbierta(abierto ? null : id)} aria-expanded={abierto}>
                      <td className={styles.mono}>{fechaHoraColombia(f.fechaDato)}</td>
                      <td>{f.tabla}</td>
                      <td className={styles.mono}>{f.clave ?? '—'}</td>
                      <td>{f.descripcion}</td>
                      <td>{f.detalle ?? '—'}</td>
                      <td onClick={(e) => e.stopPropagation()}>
                        <div className={styles.acciones}>
                          <button type="button" className={`${styles.btn} ${styles.btnS}`} disabled={ocupado} onClick={() => setFecha(f)}>
                            Cambiar fecha
                          </button>
                          {esDeLote(f) && (
                            <button type="button" className={`${styles.btn} ${styles.btnS}`} disabled={ocupado} onClick={() => setEstadoLote(f)} title="Suspender, reanudar, cerrar o cancelar el lote de esta fila">
                              Cambiar estado del lote
                            </button>
                          )}
                          <button type="button" className={`${styles.btn} ${styles.btnS}`} disabled={ocupado} onClick={() => accion(f, 'CORRER')}>
                            Correr
                          </button>
                          <button type="button" className={`${styles.btn} ${styles.btnS}`} disabled={ocupado} onClick={() => setCancelar(f)} title="Aceptar el error y dejarlo como está">
                            Cancelar
                          </button>
                          <button type="button" className={`${styles.btn} ${styles.btnS} ${styles.btnPeligro}`} disabled={ocupado} onClick={() => setEliminar(f)}>
                            Eliminar
                          </button>
                        </div>
                      </td>
                    </tr>
                    {abierto && (
                      <tr className={styles.det}>
                        <td colSpan={6}>
                          {esDeLote(f) && (
                            <p className={styles.explicacion}>
                              <EstadoDelLote fila={f} mes={mes} />
                            </p>
                          )}
                          {f.explicacion && <p className={styles.explicacion}>{f.explicacion}</p>}
                          {f.accionSugerida && (
                            <span className={styles.sugerida}>
                              Acción sugerida: {f.accionSugerida}
                            </span>
                          )}
                        </td>
                      </tr>
                    )}
                  </Fragment>
                );
              })
            )}
          </tbody>
        </table>
      </div>

      {fecha && <DialogoFecha fila={fecha} columnas={columnas[fecha.tabla] ?? []} onListo={alTerminar} onCancelar={() => setFecha(null)} />}
      {estadoLote && <DialogoEstadoLote fila={estadoLote} mes={mes} onListo={alTerminar} onCancelar={() => setEstadoLote(null)} />}
      {cancelar && <DialogoCancelar fila={cancelar} onListo={alTerminar} onCancelar={() => setCancelar(null)} />}
      {eliminar && <DialogoEliminar fila={eliminar} onListo={alTerminar} onCancelar={() => setEliminar(null)} />}
    </main>,
  );
}
