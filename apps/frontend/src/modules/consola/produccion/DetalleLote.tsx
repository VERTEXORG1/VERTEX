import { useState } from 'react';
import type { ReactNode } from 'react';
import { DialogoClave } from './DialogoClave';
import { dur, fmt, n0, NOMBRE_ACCION, TEXTO_ESTADO } from './formato';
import { accionLote } from './produccion.service';
import type { AccionLote, CajaTramo, DetalleLote as Detalle, M2Tramo, Tramo } from './produccion.service';
import styles from './produccion.module.css';

interface DetalleLoteProps {
  detalle: Detalle | null;
  error: string;
  onCerrar: () => void;
  /** Tras un cambio: recarga el detalle y la tabla, y avisa */
  onCambio: (mensaje: string, advertencia?: boolean) => void;
  /** Hay una ventana abierta encima (Esc no cierra el cajón) */
  onDialogo: (abierto: boolean) => void;
}

function Delta({ minutos, palabra }: { minutos: number; palabra: string }) {
  if (Math.abs(minutos) < 1) return <span className={styles.okc}>{palabra} a tiempo</span>;
  return minutos > 0 ? (
    <span className={styles.late}>
      {palabra} {dur(minutos)} tarde
    </span>
  ) : (
    <span className={styles.early}>
      {palabra} {dur(minutos)} antes
    </span>
  );
}

const pendiente = (linea: number) => <span className={styles.pend}>Pendiente de confirmar: esperando el primer paquete de la línea {linea}</span>;
const sinPaquete = <span className={styles.lock}> (hora del clic, sin paquete de la línea)</span>;

/**
 * Las piezas solo se mantienen o bajan de caja en caja (caja 1 = la más cercana a la prensa).
 * Devuelve los índices de las filas cuya caja cuenta más que la caja anterior con sensor.
 */
export function aumentosAnomalos(cajas: CajaTramo[]): Set<number> {
  const porCaja = new Map<number, number>();
  for (const c of cajas) if (c.piezas != null) porCaja.set(c.posicion, Math.max(porCaja.get(c.posicion) ?? 0, c.piezas));
  const posiciones = [...porCaja.keys()].sort((a, b) => a - b);
  const anterior = new Map<number, number>();
  posiciones.forEach((p, k) => k > 0 && anterior.set(p, porCaja.get(posiciones[k - 1])!));
  const r = new Set<number>();
  cajas.forEach((c, i) => {
    const a = anterior.get(c.posicion);
    if (c.piezas != null && a != null && c.piezas > a) r.add(i);
  });
  return r;
}

/**
 * Coherencia de m² SIN margen (02/12/2026): lo declarado (primera + segunda + rotura) no puede
 * superar lo que midió la línea en el tramo; si el sensor no midió nada, cualquier m² declarado
 * es incoherente. No bloquea: se avisa en rojo y la nota debe explicar la diferencia.
 */
export function m2Excede(declarado: number, medido: number | null | undefined): boolean {
  return declarado > (medido ?? 0);
}

const MOTIVO_CIERRE: Record<NonNullable<Tramo['cierre_tipo']>, string> = {
  DETENER: 'Suspendido',
  FINALIZAR: 'Cerrado',
  CANCELAR: 'Cancelado',
};

/** Texto del aviso: «No coincide: declaras X m² y la línea midió Y m²» */
export function textoNoCoincide(declarado: number, medido: number | null | undefined): string {
  return medido == null || medido <= 0
    ? `No coincide: declaras ${n0(declarado, 1)} m² y la línea no midió m² en este tramo.`
    : `No coincide: declaras ${n0(declarado, 1)} m² y la línea midió ${n0(medido, 1)} m².`;
}

/** Línea de m² y motivo de cierre del tramo; en rojo si lo declarado supera lo medido */
function LineaM2({ t }: { t: Tramo }) {
  if (!t.cierre_clic) return null;
  const tiene = t.m2_primera != null;
  const total = tiene ? Number(t.m2_primera) + Number(t.m2_segunda) + Number(t.m2_rotura) : 0;
  const mal = tiene && m2Excede(total, t.m2_prom);
  const motivo = t.cierre_tipo ? MOTIVO_CIERRE[t.cierre_tipo] : 'Cerrado';
  return (
    <div className={`${styles.m2l} ${mal ? styles.noco : ''}`} aria-label={`m² del tramo ${t.numero}`}>
      {tiene ? (
        <>
          m² del tramo: primera <b>{n0(t.m2_primera, 1)}</b> · segunda <b>{n0(t.m2_segunda, 1)}</b> · rotura <b>{n0(t.m2_rotura, 1)}</b> · total <b>{n0(total, 1)}</b>
          {t.m2_por && (
            <small>
              {' '}
              (guardados por {t.m2_por} el {fmt(t.m2_en)})
            </small>
          )}
          {mal && <div>{textoNoCoincide(total, t.m2_prom)}</div>}
          {t.m2_nota && t.m2_nota !== t.cierre_nota && <div>Nota de los m²: {t.m2_nota}</div>}
        </>
      ) : (
        <>Sin m² guardados.</>
      )}
      <div>
        Motivo de cierre: <b>{motivo}</b>
        {t.cierre_nota ? ` · Nota de cierre: ${t.cierre_nota}` : ''}
      </div>
    </div>
  );
}

/** Pie del tramo, una sola línea: formato, obstruido, piezas, m² según sensor, horas y corriente */
function ResumenTramo({ t }: { t: Tramo }) {
  const datos = !!t.inicio_real;
  const partes: [string, string][] = [
    ['Formato', t.formato.replace(/x/gi, '×')],
    ['Obstruido', datos && t.obstruido_s != null ? `${n0(t.obstruido_s, 2)} s/pieza` : '—'],
    ['Piezas (sensor)', datos ? n0(t.piezas_prom) : '—'],
    ['m² según sensor', datos ? n0(t.m2_prom) : '—'],
    ['Horas', datos ? n0(t.horas, 1) : '—'],
    ['Corriente', datos && t.ah != null ? `${n0(t.ah, 1)} A·h` : '—'],
  ];
  return (
    <div className={styles.res} aria-label={`Resumen del tramo ${t.numero}`}>
      {partes.map(([k, v], i) => (
        <span key={k}>
          {i > 0 && <i aria-hidden="true"> · </i>}
          {k} <b>{v}</b>
        </span>
      ))}
    </div>
  );
}

function TramoCard({ t, linea, abierto }: { t: Tramo; linea: number; abierto: boolean }) {
  let fin: ReactNode;
  if (t.fin_real) fin = <>{fmt(t.fin_real)}{t.fin_fuente === 'CLIC' && sinPaquete}</>;
  else if (t.cierre_clic) fin = pendiente(linea);
  else fin = <span className={styles.vacio}>En curso</span>;
  const ultima = t.cajas.length ? t.cajas[t.cajas.length - 1] : null;
  const anomalas = aumentosAnomalos(t.cajas);
  // Cajas alternas con fondo distinto: los CEROS de una misma caja quedan juntos
  const grupos: number[] = [];
  t.cajas.forEach((c, i) => grupos.push(i === 0 ? 0 : grupos[i - 1] + (t.cajas[i - 1].caja_codigo === c.caja_codigo ? 0 : 1)));
  return (
    <div className={styles.tr}>
      <h3>
        <span>
          Tramo {t.numero}
          {abierto ? ' · abierto' : ''}
        </span>
        <span className={styles.lock}>
          Registro inalterable · clic de inicio {fmt(t.inicio_clic)}
          {t.cierre_clic ? ` · clic de cierre ${fmt(t.cierre_clic)}` : ''}
          {t.sellado_en ? ' · sellado' : ''}
        </span>
      </h3>
      <div className={styles.tg}>
        <div>
          <span>Inicio real:</span> {t.inicio_real ? <>{fmt(t.inicio_real)}{t.inicio_fuente === 'CLIC' && sinPaquete}</> : pendiente(linea)}
        </div>
        <div>
          <span>Inició:</span> {t.inicio_por ?? '—'}
        </div>
        <div>
          <span>Fin real:</span> {fin}
        </div>
        <div>
          <span>Cerró:</span> {t.cierre_por ?? '—'}
        </div>
        <div className={styles.ancho}>
          <span>Nota de inicio:</span> {t.inicio_nota}
        </div>
      </div>
      {t.inicio_real ? (
        <>
          {t.cajas.length ? (
            <div className={styles.tcw}>
              <table className={styles.tc}>
                <thead>
                  <tr>
                    <th>Caja</th>
                    <th>CERO</th>
                    <th>Piezas</th>
                    <th>m²</th>
                    <th>Pérdida</th>
                    <th>Obstruido (s/pieza)</th>
                    <th>Horas encendido</th>
                    <th>Corriente (A·h)</th>
                  </tr>
                </thead>
                <tbody>
                  {t.cajas.map((c, i) => (
                    <tr
                      key={`${c.caja_codigo}-${c.cero_codigo}-${i}`}
                      className={`${grupos[i] % 2 ? styles.gB : styles.gA} ${i > 0 && t.cajas[i - 1].caja_codigo === c.caja_codigo ? styles.sigue : styles.nueva}`}
                    >
                      <td>{i > 0 && t.cajas[i - 1].caja_codigo === c.caja_codigo ? <span className={styles.rep}>{c.caja_codigo}</span> : <b>{c.caja_codigo}</b>}</td>
                      <td>
                        <span className={styles.code}>{c.cero_codigo}</span>
                      </td>
                      <td>
                        {anomalas.has(i) ? (
                          <span className={styles.anom} title="aumento anómalo">
                            {n0(c.piezas)} ▲
                          </span>
                        ) : (
                          n0(c.piezas)
                        )}
                      </td>
                      <td>{n0(c.m2, 1)}</td>
                      <td>
                        {c.perdida == null || c.posicion === t.cajas[0].posicion ? '—' : c.perdida > 0 ? <span className={styles.late}>{n0(c.perdida)}</span> : n0(c.perdida)}
                      </td>
                      <td>{n0(c.obstruido_s, 2)}</td>
                      <td>{n0(c.horas, 1)}</td>
                      <td>{n0(c.ah, 1)}</td>
                    </tr>
                  ))}
                </tbody>
                <tfoot>
                  <tr>
                    <td colSpan={2}>Total del tramo</td>
                    <td>
                      {n0(t.piezas_prom)} <small>prom.</small>
                    </td>
                    <td>
                      {n0(t.m2_prom, 1)} <small>prom.</small>
                    </td>
                    <td>{ultima ? n0(t.perdida) : '—'}</td>
                    <td>
                      {n0(t.obstruido_s, 2)} <small>prom.</small>
                    </td>
                    <td>{n0(t.horas, 1)}</td>
                    <td>{n0(t.ah, 1)}</td>
                  </tr>
                </tfoot>
              </table>
            </div>
          ) : (
            <div className={styles.vacio}>Ningún CERO estuvo conectado en la línea {linea} durante este tramo.</div>
          )}
        </>
      ) : (
        <div className={styles.vacio}>Sin datos del sensor hasta confirmar la hora de inicio.</div>
      )}
      <LineaM2 t={t} />
      <ResumenTramo t={t} />
    </div>
  );
}

const soloNumeros = (v: string) => v.replace(/[^0-9]/g, '');

/** Acción con la ventana de m² + clave + nota (botones bajo el último tramo) */
type AccionTramo = 'DETENER' | 'REANUDAR' | 'FINALIZAR' | 'CANCELAR';
const TITULO_TRAMO: Record<AccionTramo, string> = {
  DETENER: 'Suspender lote',
  REANUDAR: 'Reanudar lote',
  FINALIZAR: 'Cerrar lote',
  CANCELAR: 'Cancelar lote',
};
const AVISO_TRAMO: Record<AccionTramo, string> = {
  DETENER: 'Suspender deja el lote DETENIDO; Reanudar crea un tramo nuevo.',
  REANUDAR: 'Reanudar crea un tramo nuevo; el tramo anterior y sus m² quedan inalterables.',
  FINALIZAR: 'Cerrar deja el lote TERMINADO.',
  CANCELAR: 'Cancelar es para un lote que se desmonta y no se vuelve a producir. Deja el lote CANCELADO.',
};

/** Detalle del lote (se abre al tocar la fila, sin clave): cabecera, atrasos, tramos y, bajo el último, sus acciones */
export function DetalleLote({ detalle, error, onCerrar, onCambio, onDialogo }: DetalleLoteProps) {
  /** Acciones del lote PROGRAMADO (arriba): Iniciar y Cancelar, sin m² */
  const [accion, setAccion] = useState<AccionLote | null>(null);
  /** Acción del último tramo: una sola ventana con m², clave y nota */
  const [tramoAccion, setTramoAccion] = useState<AccionTramo | null>(null);
  const [m2, setM2] = useState({ p: '', s: '', r: '' });

  const abrir = (a: AccionLote | null) => {
    setAccion(a);
    onDialogo(a != null);
  };
  const abrirTramo = (a: AccionTramo | null) => {
    setM2({ p: '', s: '', r: '' });
    setTramoAccion(a);
    onDialogo(a != null);
  };

  if (!detalle)
    return (
      <div className={styles.hd}>
        <div className={error ? styles.err : styles.vacio}>{error || 'Cargando…'}</div>
        <button type="button" onClick={onCerrar}>
          Cerrar ✕
        </button>
      </div>
    );

  const { lote: x, tramos, movimientos } = detalle;
  const t1 = tramos[0];
  const ult = tramos.length ? tramos[tramos.length - 1] : null;
  const ahora = Date.now();

  let k1: ReactNode = <span className={styles.vacio}>Aún no inicia</span>;
  let k2: ReactNode = <span className={styles.vacio}>Aún no termina</span>;
  if (t1) k1 = t1.inicio_real && x.atraso_inicio_min != null ? <Delta minutos={x.atraso_inicio_min} palabra="inició" /> : <span className={styles.late}>Inicio por confirmar</span>;
  if (x.estado === 'TERMINADO') {
    k2 = x.atraso_fin_min != null ? <Delta minutos={x.atraso_fin_min} palabra="terminó" /> : <span className={styles.late}>Fin por confirmar</span>;
  } else if (x.estado === 'EN_PROCESO' || x.estado === 'DETENIDO') {
    const d = (ahora - new Date(x.fin_prog).getTime()) / 60000;
    k2 = d > 0 ? <span className={styles.late}>Ya pasó el fin programado hace {dur(d)}</span> : <span className={styles.vacio}>Faltan {dur(d)} para el fin programado</span>;
  } else if (x.estado === 'CANCELADO') {
    k2 = <span className={styles.vacio}>Lote cancelado</span>;
  }

  const hayPendiente = tramos.some((t) => !t.inicio_real || (t.cierre_clic && !t.fin_real));
  const hayEn = !!x.en_proceso_linea;
  const m2Grabados = !!ult && ult.m2_primera != null;

  // Arriba solo las acciones del lote PROGRAMADO; las demás van bajo el último tramo
  let botones: ReactNode = null;
  if (x.estado === 'PROGRAMADO')
    botones = (
      <>
        <button type="button" className={styles.pri} onClick={() => abrir('INICIAR')} disabled={hayEn} title={hayEn ? 'Hay un lote EN PROCESO en esta línea' : undefined}>
          Iniciar
        </button>
        <button type="button" className={styles.dng} onClick={() => abrir('CANCELAR')}>
          Cancelar lote
        </button>
        {hayEn && (
          <span className={styles.vacio}>
            Hay un lote EN PROCESO en la línea {x.linea} ({x.en_proceso_linea}): deténlo o finalízalo antes.
          </span>
        )}
      </>
    );
  else if (x.estado === 'TERMINADO' || x.estado === 'CANCELADO') botones = <span className={styles.vacio}>Lote cerrado: solo consulta; sus datos y m² ya no se modifican.</span>;

  // Botones bajo el último tramo
  let botonesTramo: ReactNode = null;
  if (ult && x.estado === 'EN_PROCESO')
    botonesTramo = (
      <>
        <button type="button" className={styles.wrn} onClick={() => abrirTramo('DETENER')}>
          Suspender lote
        </button>
        <button type="button" className={styles.dng} onClick={() => abrirTramo('CANCELAR')}>
          Cancelar lote
        </button>
        <button type="button" className={styles.pri} onClick={() => abrirTramo('FINALIZAR')}>
          Cerrar lote
        </button>
      </>
    );
  else if (ult && x.estado === 'DETENIDO')
    botonesTramo = (
      <>
        <button type="button" className={styles.pri} onClick={() => abrirTramo('REANUDAR')} disabled={hayEn} title={hayEn ? 'Hay un lote EN PROCESO en esta línea' : undefined}>
          Reanudar lote
        </button>
        <button type="button" className={styles.dng} onClick={() => abrirTramo('CANCELAR')}>
          Cancelar lote
        </button>
        <button type="button" onClick={() => abrirTramo('FINALIZAR')}>
          Cerrar lote
        </button>
        {hayEn && (
          <span className={styles.vacio}>
            Hay un lote EN PROCESO en la línea {x.linea} ({x.en_proceso_linea}).
          </span>
        )}
      </>
    );

  let avisoAccion: string | null = null;
  if (accion === 'INICIAR')
    avisoAccion = x.anteriores
      ? `Hay lotes programados antes en la línea ${x.linea} (${x.anteriores}). Se puede adelantar este; explica la salvedad en la nota.`
      : 'Puedes iniciar cualquier lote programado; si no es el siguiente, dilo en la nota.';
  if (accion === 'CANCELAR') avisoAccion = 'Cancelar es para un lote que se desmonta y no se vuelve a producir.';

  const confirmarAccion = async (clave: string, nota: string) => {
    if (!accion) return;
    const r = await accionLote(x.lote_id, accion, nota, clave);
    abrir(null);
    if (accion === 'INICIAR') onCambio(`Iniciar: tramo ${r.tramo_numero ?? ''} creado. La hora real será la del primer paquete de la línea ${x.linea}.`);
    else onCambio('Lote cancelado.');
  };

  // Ventana del tramo: los m² se digitan si el tramo aún no los tiene (y no es Reanudar);
  // si ya los tiene, se muestran llenos y bloqueados
  const editaM2 = !!tramoAccion && tramoAccion !== 'REANUDAR' && !m2Grabados;
  const texto = (v: number | null | undefined) => (v != null ? String(v) : '');
  const valoresM2 = editaM2 ? m2 : { p: texto(ult?.m2_primera), s: texto(ult?.m2_segunda), r: texto(ult?.m2_rotura) };
  const declarado = Number(m2.p || 0) + Number(m2.s || 0) + Number(m2.r || 0);
  const noCoincide = editaM2 && (m2.p !== '' || m2.s !== '' || m2.r !== '') && !!ult && m2Excede(declarado, ult.m2_prom);
  // Acumulado del lote (los m² de cada tramo se suman, no se restan)
  const conM2 = tramos.filter((t) => t.m2_primera != null);
  const suma = (k: 'm2_primera' | 'm2_segunda' | 'm2_rotura') => conM2.reduce((a, t) => a + Number(t[k] ?? 0), 0);
  const validarM2 = () => (editaM2 && (m2.p === '' || m2.s === '' || m2.r === '') ? 'Digita los tres valores de m² (cero o más).' : null);
  const confirmarTramo = async (clave: string, nota: string) => {
    if (!ult || !tramoAccion) return;
    const valores: M2Tramo | undefined = editaM2 ? { m2_primera: Number(m2.p), m2_segunda: Number(m2.s), m2_rotura: Number(m2.r) } : undefined;
    const r = await accionLote(x.lote_id, tramoAccion, nota, clave, valores);
    const a = tramoAccion;
    abrirTramo(null);
    const conM2 = valores ? ` con los m² del tramo ${ult.numero}` : '';
    if (a === 'DETENER') onCambio(`Lote suspendido (DETENIDO)${conM2}. La hora real será la del primer paquete de la línea ${x.linea}.`);
    else if (a === 'REANUDAR') onCambio(`Reanudar: tramo ${r.tramo_numero ?? ''} creado. La hora real será la del primer paquete de la línea ${x.linea}.`);
    else if (a === 'FINALIZAR') onCambio(`Lote cerrado (TERMINADO)${conM2}.`);
    else onCambio(`Lote cancelado${conM2}.`);
  };

  return (
    <>
      <div className={styles.hd}>
        <div>
          <h2>
            {x.producto} {x.formato} <small>· Línea {x.linea} ·</small> <span className={`${styles.tag} ${styles[`t${x.estado}`]}`}>{TEXTO_ESTADO[x.estado]}</span>
            {x.adelantado && (
              <>
                {' '}
                <span className={`${styles.tag} ${styles.tDETENIDO}`}>Adelantado</span>
              </>
            )}
          </h2>
        </div>
        <button type="button" onClick={onCerrar}>
          Cerrar ✕
        </button>
      </div>
      <div className={styles.kv}>
        <div>
          <small>Código de lote</small>
          {x.codigo}
        </div>
        <div>
          <small>Formato</small>
          {x.formato}
        </div>
        <div>
          <small>Programado</small>
          {fmt(x.inicio_prog)} → {fmt(x.fin_prog)}
        </div>
        <div>
          <small>m² programados</small>
          {n0(x.m2_programados)}
        </div>
      </div>
      <div className={styles.kpi}>
        <div>
          <small>Inicio: programado frente a real</small>
          {k1}
        </div>
        <div>
          <small>Fin: programado frente a real</small>
          {k2}
        </div>
      </div>
      {x.adelantado && <div className={styles.warn}>Lote adelantado: se inició antes del que tocaba en la línea. La nota de inicio explica la salvedad.</div>}
      {hayPendiente && <div className={styles.warn}>Hay horas pendientes de confirmar: esperando el primer paquete de la línea {x.linea}.</div>}
      {error && (
        <div className={styles.err} role="alert">
          {error}
        </div>
      )}
      {botones && <div className={styles.acts}>{botones}</div>}

      <h4>Tramos ({tramos.length})</h4>
      {tramos.length ? (
        tramos.map((t) => <TramoCard key={t.tramo_id} t={t} linea={x.linea} abierto={!t.cierre_clic} />)
      ) : (
        <div className={styles.vacio}>Aún no tiene tramos. El primero se crea con Iniciar.</div>
      )}

      {botonesTramo && (
        <div className={styles.acts} style={{ marginTop: 12 }} aria-label={`Acciones del tramo ${ult?.numero ?? ''}`}>
          {botonesTramo}
        </div>
      )}

      {movimientos.length > 0 && (
        <>
          <h4>Otros movimientos del lote</h4>
          <ul className={styles.log}>
            {movimientos.map((g, i) => (
              <li key={i}>
                {fmt(g.fecha)} · {g.username ?? '—'} · {NOMBRE_ACCION[g.accion] ?? g.accion}: {g.nota}
              </li>
            ))}
          </ul>
        </>
      )}

      {accion && (
        <DialogoClave
          titulo={`${NOMBRE_ACCION[accion]} lote ${x.codigo}`}
          subtitulo={`${x.producto} ${x.formato} · línea ${x.linea}`}
          aviso={avisoAccion}
          textoAyuda="Se pide en cada cambio de estado. La hora real será la del primer paquete del ESP32 de la línea; también se guarda la hora de tu clic."
          onConfirmar={confirmarAccion}
          onCerrar={() => abrir(null)}
        />
      )}
      {tramoAccion && ult && (
        <DialogoClave
          titulo={`${TITULO_TRAMO[tramoAccion]} · ${x.codigo}`}
          subtitulo={`Tramo ${ult.numero} · ${x.producto} ${x.formato} · línea ${x.linea}`}
          aviso={AVISO_TRAMO[tramoAccion]}
          salirArriba
          validar={validarM2}
          contenido={
            <>
              <div className={styles.note} style={{ margin: '10px 0 4px' }}>
                {editaM2
                  ? `m² de primera, segunda y rotura del tramo ${ult.numero}`
                  : m2Grabados
                    ? `m² del tramo ${ult.numero} (ya guardados; solo el administrador los corrige)`
                    : `El tramo ${ult.numero} no tiene m² guardados`}
              </div>
              <div className={styles.qf}>
                {(
                  [
                    ['p', 'm² de primera'],
                    ['s', 'm² de segunda'],
                    ['r', 'm² de rotura'],
                  ] as const
                ).map(([k, nombre]) => (
                  <label key={k} className={styles.qc}>
                    <span>{nombre}</span>
                    <input
                      type="text"
                      inputMode="numeric"
                      value={valoresM2[k]}
                      readOnly={!editaM2}
                      disabled={!editaM2}
                      autoFocus={editaM2 && k === 'p'}
                      onChange={(e) => setM2((v) => ({ ...v, [k]: soloNumeros(e.target.value) }))}
                    />
                  </label>
                ))}
              </div>
              {noCoincide && ult && (
                <div className={styles.nocoAviso} role="status">
                  {textoNoCoincide(declarado, ult.m2_prom)} Explica la diferencia en la nota.
                </div>
              )}
              {!editaM2 && conM2.length > 0 && (
                <div className={styles.acum} aria-label="Acumulado del lote">
                  Acumulado del lote ({conM2.length} {conM2.length === 1 ? 'tramo' : 'tramos'}): primera <b>{n0(suma('m2_primera'), 1)}</b> · segunda <b>{n0(suma('m2_segunda'), 1)}</b> · rotura{' '}
                  <b>{n0(suma('m2_rotura'), 1)}</b>
                </div>
              )}
            </>
          }
          textoAyuda={
            editaM2
              ? 'Se graban los m² y el cambio de estado juntos: si algo falla, no se graba nada. Los m² se guardan una sola vez.'
              : 'Se pide en cada cambio de estado. La hora real será la del primer paquete del ESP32 de la línea; también se guarda la hora de tu clic.'
          }
          onConfirmar={confirmarTramo}
          onCerrar={() => abrirTramo(null)}
        />
      )}
    </>
  );
}
