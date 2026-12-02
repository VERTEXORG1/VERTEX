import { useState } from 'react';
import type { ReactNode } from 'react';
import { DialogoClave } from './DialogoClave';
import { dur, fmt, n0, NOMBRE_ACCION, TEXTO_ESTADO } from './formato';
import { accionLote, guardarM2 } from './produccion.service';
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
        {t.cierre_nota && (
          <div className={styles.ancho}>
            <span>Nota de cierre:</span> {t.cierre_nota}
          </div>
        )}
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
      <ResumenTramo t={t} />
    </div>
  );
}

const soloNumeros = (v: string) => v.replace(/[^0-9]/g, '');

/** Detalle del lote (se abre al tocar la fila, sin clave): cabecera, atrasos, acciones, tramos y m² */
export function DetalleLote({ detalle, error, onCerrar, onCambio, onDialogo }: DetalleLoteProps) {
  const [accion, setAccion] = useState<AccionLote | null>(null);
  const [m2, setM2] = useState({ p: '', s: '', r: '' });
  const [m2Error, setM2Error] = useState('');
  /** Tras "Guardar": la ventana de opciones (Cerrar, Pausar, Cancelar) */
  const [opciones, setOpciones] = useState(false);
  /** Opción elegida: se pide clave y nota y se graba todo junto */
  const [cierre, setCierre] = useState<'FINALIZAR' | 'DETENER' | 'SOLO_M2' | null>(null);

  const abrir = (a: AccionLote | null) => {
    setAccion(a);
    onDialogo(a != null);
  };
  const abrirOpciones = (v: boolean) => {
    setOpciones(v);
    onDialogo(v);
  };
  const abrirCierre = (c: typeof cierre) => {
    setOpciones(false);
    setCierre(c);
    onDialogo(c != null);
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
  const faltaM2 = ult && ult.m2_primera == null && x.estado !== 'CANCELADO';
  const hayEn = !!x.en_proceso_linea;

  // m²: solo los del último tramo, que se graban al pausar o cerrar el lote (o, si el lote ya está
  // detenido o terminado sin ellos, en su último tramo cerrado). Nunca se salta a un tramo anterior.
  const objetivo = ult && ult.m2_primera == null && (x.estado === 'EN_PROCESO' || x.estado === 'DETENIDO' || x.estado === 'TERMINADO') ? ult : null;
  const mostrado = objetivo ?? ult;
  const valoresM2 = objetivo
    ? m2
    : { p: mostrado?.m2_primera != null ? String(mostrado.m2_primera) : '', s: mostrado?.m2_segunda != null ? String(mostrado.m2_segunda) : '', r: mostrado?.m2_rotura != null ? String(mostrado.m2_rotura) : '' };

  let botones: ReactNode;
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
  else if (x.estado === 'EN_PROCESO')
    botones = (
      <>
        <button type="button" className={styles.dng} onClick={() => abrir('CANCELAR')}>
          Cancelar lote
        </button>
        <span className={styles.vacio}>Para pausar o cerrar el lote, digita abajo los m² de primera, segunda y rotura y da «Guardar».</span>
      </>
    );
  else if (x.estado === 'DETENIDO')
    botones = (
      <>
        <button type="button" className={styles.pri} onClick={() => abrir('REANUDAR')} disabled={hayEn} title={hayEn ? 'Hay un lote EN PROCESO en esta línea' : undefined}>
          Reanudar
        </button>
        {!objetivo && (
          <button type="button" onClick={() => abrir('FINALIZAR')}>
            Cerrar lote
          </button>
        )}
        <button type="button" className={styles.dng} onClick={() => abrir('CANCELAR')}>
          Cancelar lote
        </button>
        {hayEn && (
          <span className={styles.vacio}>
            Hay un lote EN PROCESO en la línea {x.linea} ({x.en_proceso_linea}).
          </span>
        )}
      </>
    );
  else botones = <span className={styles.vacio}>Lote cerrado: sin acciones de estado.</span>;

  let avisoAccion: string | null = null;
  if (accion === 'INICIAR')
    avisoAccion = x.anteriores
      ? `Hay lotes programados antes en la línea ${x.linea} (${x.anteriores}). Se puede adelantar este; explica la salvedad en la nota.`
      : 'Puedes iniciar cualquier lote programado; si no es el siguiente, dilo en la nota.';
  if (accion === 'REANUDAR') avisoAccion = 'Reanudar crea un tramo nuevo; el tramo anterior queda inalterable.';
  if (accion === 'CANCELAR') avisoAccion = 'Cancelar es para un lote que se desmonta y no se vuelve a producir.';

  const confirmarAccion = async (clave: string, nota: string) => {
    if (!accion) return;
    const r = await accionLote(x.lote_id, accion, nota, clave);
    abrir(null);
    let texto = '';
    if (accion === 'INICIAR' || accion === 'REANUDAR') texto = `${NOMBRE_ACCION[accion]}: tramo ${r.tramo_numero ?? ''} creado. La hora real será la del primer paquete de la línea ${x.linea}.`;
    else if (accion === 'DETENER') texto = `Tramo detenido. La hora real será la del primer paquete de la línea ${x.linea}.`;
    else if (accion === 'FINALIZAR') texto = 'Lote terminado.';
    else texto = 'Lote cancelado.';
    const advertir = accion === 'REANUDAR' && ult != null && ult.m2_primera == null;
    onCambio(advertir ? `${texto} Faltan m² de primera, segunda y rotura del tramo anterior.` : texto, advertir);
  };

  const pedirGuardarM2 = () => {
    if (!objetivo) return;
    if (m2.p === '' || m2.s === '' || m2.r === '') return setM2Error('Digita los tres valores (cero o más).');
    setM2Error('');
    abrirOpciones(true);
  };
  const valores: M2Tramo = { m2_primera: Number(m2.p), m2_segunda: Number(m2.s), m2_rotura: Number(m2.r) };
  const confirmarCierre = async (clave: string, nota: string) => {
    if (!objetivo || !cierre) return;
    if (cierre === 'SOLO_M2') await guardarM2(objetivo.tramo_id, valores, nota, clave);
    else await accionLote(x.lote_id, cierre, nota, clave, valores);
    abrirCierre(null);
    setM2({ p: '', s: '', r: '' });
    if (cierre === 'FINALIZAR') onCambio(`Lote cerrado (TERMINADO) con los m² del tramo ${objetivo.numero}.`);
    else if (cierre === 'DETENER') onCambio(`Lote pausado (DETENIDO) con los m² del tramo ${objetivo.numero}. La hora real será la del primer paquete de la línea ${x.linea}.`);
    else onCambio(`m² guardados en el tramo ${objetivo.numero}.`);
  };
  const resumenM2 = `primera ${m2.p} · segunda ${m2.s} · rotura ${m2.r}`;
  const tituloCierre = cierre === 'FINALIZAR' ? 'Cerrar lote' : cierre === 'DETENER' ? 'Pausar lote' : 'Guardar m²';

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
          {x.formato} ({n0(x.area_m2, 4)} m²/pieza)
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
      {faltaM2 && ult && <div className={styles.warn}>Faltan m² de primera, segunda y rotura en el tramo {ult.numero}.</div>}
      {hayPendiente && <div className={styles.warn}>Hay horas pendientes de confirmar: esperando el primer paquete de la línea {x.linea}.</div>}
      {error && (
        <div className={styles.err} role="alert">
          {error}
        </div>
      )}
      <div className={styles.acts}>{botones}</div>

      <h4>Tramos ({tramos.length})</h4>
      {tramos.length ? (
        tramos.map((t) => <TramoCard key={t.tramo_id} t={t} linea={x.linea} abierto={!t.cierre_clic} />)
      ) : (
        <div className={styles.vacio}>Aún no tiene tramos. El primero se crea con Iniciar.</div>
      )}

      {mostrado && (
        <div className={styles.note} style={{ marginTop: 12 }}>
          {objetivo
            ? `m² de primera, segunda y rotura del tramo ${objetivo.numero}${x.estado === 'EN_PROCESO' ? ' (se graban al pausar o cerrar el lote)' : ''}`
            : `m² del tramo ${mostrado.numero} (guardados por ${mostrado.m2_por ?? '—'} el ${fmt(mostrado.m2_en)}; solo el administrador los corrige)`}
        </div>
      )}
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
            <input type="text" inputMode="numeric" value={valoresM2[k]} disabled={!objetivo} onChange={(e) => setM2((v) => ({ ...v, [k]: soloNumeros(e.target.value) }))} />
          </label>
        ))}
        <button type="button" className={styles.pri} onClick={pedirGuardarM2} disabled={!objetivo}>
          Guardar
        </button>
      </div>
      {!ult && (
        <div className={styles.note} style={{ marginTop: 4 }}>
          Disponible cuando el lote tenga un tramo.
        </div>
      )}
      <div className={styles.err} role="alert">
        {m2Error}
      </div>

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
      {opciones && objetivo && (
        <div className={styles.capa} onMouseDown={(e) => e.target === e.currentTarget && abrirOpciones(false)}>
          <div className={styles.box} role="dialog" aria-modal="true" aria-label="¿Qué hacer con el lote?">
            <b>
              m² del tramo {objetivo.numero} · {x.codigo}
            </b>
            <div className={styles.sub} style={{ margin: '4px 0 10px' }}>
              {resumenM2}
            </div>
            <div className={styles.note} style={{ margin: '0 0 10px' }}>
              Los m² se graban junto con el cambio de estado, con tu clave y una nota. Se guardan una sola vez: después solo el administrador los corrige.
            </div>
            <div className={styles.acts}>
              {x.estado !== 'TERMINADO' && (
                <button type="button" className={styles.pri} onClick={() => abrirCierre('FINALIZAR')}>
                  Cerrar lote
                </button>
              )}
              {x.estado === 'EN_PROCESO' && (
                <button type="button" className={styles.wrn} onClick={() => abrirCierre('DETENER')}>
                  Pausar lote
                </button>
              )}
              {x.estado !== 'EN_PROCESO' && objetivo.cierre_clic && (
                <button type="button" className={x.estado === 'TERMINADO' ? styles.pri : undefined} onClick={() => abrirCierre('SOLO_M2')}>
                  {x.estado === 'TERMINADO' ? 'Guardar m²' : 'Solo guardar m² (sigue detenido)'}
                </button>
              )}
              <button type="button" onClick={() => abrirOpciones(false)}>
                Cancelar
              </button>
            </div>
          </div>
        </div>
      )}
      {cierre && objetivo && (
        <DialogoClave
          titulo={`${tituloCierre} · ${x.codigo}`}
          subtitulo={`Tramo ${objetivo.numero} · ${resumenM2}`}
          aviso={cierre === 'DETENER' ? 'Pausar deja el lote DETENIDO; Reanudar crea un tramo nuevo.' : cierre === 'FINALIZAR' ? 'Cerrar deja el lote TERMINADO.' : null}
          textoAyuda="Se graban los m² y el cambio de estado juntos: si algo falla, no se graba nada."
          onConfirmar={confirmarCierre}
          onCerrar={() => abrirCierre(null)}
        />
      )}
    </>
  );
}
