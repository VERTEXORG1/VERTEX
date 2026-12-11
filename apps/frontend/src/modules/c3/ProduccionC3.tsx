import { useCallback, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import type { FilaLote, RespuestaProduccionC3 } from '../../contracts/produccion';
import { formatearDiaMes, formatearFecha, formatearFechaHora } from '../../shared/hora/horaColombia';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { DialogoClave } from '../consola/produccion/DialogoClave';
import { accionLote, cargarPrograma, validarPrograma } from '../consola/produccion/produccion.service';
import type { Carga } from '../consola/produccion/produccion.service';
import { EnFranja } from './franja';
import { DEFS_PLANTA } from './planta/plantaSvg';
import { EJEMPLO_PROG, MAX_FILAS, lineaResaltada, PENDIENTE, SUBS_PROD, fx, isoDia, mesNombre } from './produccion/datosProd';
import { calendarioSvg, flujoHtml, procesoSvg } from './produccion/prodSvg';
import { fetchLoteC3, fetchProduccionC3 } from './produccion/prod.service';
import { useSeleccion } from './seleccion';
import './produccion/prod.css';

const VACIA: RespuestaProduccionC3 = {
  desde: '', hasta: '', meses: [], flujo: { filas: [], m2Total: null, kwhTotal: null, kwhPorM2Prom: null, mesCerrado: false },
  calendario: { mes: '', diasMes: 0, tramos: [] }, lotes: [], programa: null, modificaciones: [],
};
const LINEAS = [1, 2, 3, 4, 5, 6];
const dis = { disabled: true, title: PENDIENTE } as const;
const num = (s: string): number => (s.trim() === '' || Number.isNaN(Number(s)) ? 0 : Number(s));

function Calendario({ R }: { R: RespuestaProduccionC3 }) {
  const html = useMemo(() => calendarioSvg(R), [R]);
  const activas = new Set(R.flujo.filas.filter((f) => f.activa).map((f) => f.linea));
  return (
    <>
      <div dangerouslySetInnerHTML={{ __html: html }} />
      <div className="prd-sec">Líneas activas en un periodo nuevo</div>
      <div className="prd-row">
        {LINEAS.map((n) => (
          <label key={n} className={`prd-chip ${activas.has(n) ? 'prd-ok' : 'prd-o'}`} style={{ padding: '5px 10px' }}>
            <input type="checkbox" checked={activas.has(n)} readOnly {...dis} /> L{n}
          </label>
        ))}
        <input className="prd-inp" type="date" aria-label="Desde" {...dis} /> → <input className="prd-inp" type="date" aria-label="Hasta" {...dis} />
        <button type="button" className="prd-btn prd-pri" {...dis}>Guardar periodo</button>
      </div>
    </>
  );
}

function CierreLote({ l, dig, setDig, onCerrar }: { l: FilaLote; dig: string[]; setDig: (v: string[]) => void; onCerrar: () => void }) {
  const cerrado = l.version != null;
  const cen = l.censado ?? [null, null, null], dg = l.digitado ?? [null, null, null];
  const q = (n: string, c: string, v: string | number, extra: { readOnly?: boolean; onChange?: (s: string) => void; off?: boolean }) => (
    <label key={n}>{n}<span className="prd-row">
      <input className="prd-inp" type="number" style={{ textAlign: 'right' }} value={v} aria-label={n} readOnly={extra.readOnly ?? !extra.onChange} disabled={extra.off}
        title={extra.off ? PENDIENTE : undefined} onChange={(e) => extra.onChange?.(e.target.value)} /> m²
    </span><code className="prd-cod">{c}</code></label>
  );
  const nom = ['primera', 'segunda', 'rotura'];
  return (
    <section className="prd-plano">
      <div className="prd-plt"><span>Cierre del lote {l.codigo} · L{l.linea}</span><span>ProduccionLoteCierre</span></div>
      <div className="prd-frm3">
        {nom.map((n, k) => q(`Censados · ${n}`, `ProduccionLoteCierre.m2_censado_${n}`, cen[k] ?? '', {}))}
        {nom.map((n, k) => cerrado
          ? q(`Digitados · ${n}`, `ProduccionLoteCierre.m2_digitado_${n}`, dg[k] ?? '', { off: true })
          : q(`Digitados · ${n}`, `ProduccionLoteCierre.m2_digitado_${n}`, dig[k], { onChange: (s) => setDig(dig.map((x, j) => (j === k ? s : x))) }))}
        <label>kWh de CEROS (calculado)<span className="prd-row"><input className="prd-inp" value={l.kwhCeros == null ? 'al cerrar' : fx(l.kwhCeros)} readOnly style={{ textAlign: 'right' }} aria-label="kWh de CEROS" /> kWh</span><code className="prd-cod">ProduccionLoteCierre.kwh_ceros</code></label>
        <label>Fecha fin<input className="prd-inp" type="date" value={isoDia(l.cerradoEn)} readOnly {...dis} /><code className="prd-cod">ProduccionLoteCierre.fecha_fin</code></label>
        <label>Versión<input className="prd-inp" value={l.version == null ? 'v1' : `v${l.version}`} readOnly aria-label="Versión" /><code className="prd-cod">ProduccionLoteCierre.version</code></label>
        <label>Motivo (obligatorio desde v2)<input className="prd-inp" value={l.corrigeMotivo ?? ''} readOnly {...dis} /><code className="prd-cod">ProduccionLoteCierre.motivo</code></label>
      </div>
      <div className="prd-row" style={{ marginTop: 10 }}>
        {cerrado
          ? <button type="button" className="prd-btn prd-pri" {...dis}>Guardar versión nueva</button>
          : <button type="button" className="prd-btn prd-pri" onClick={onCerrar}>Cerrar lote</button>}
        <span className="prd-nota" style={{ margin: 0 }}>Inmutable: cada corrección abre vN+1 con motivo y deja la anterior consultable. Calidades que no se digiten quedan en NULL.</span>
      </div>
    </section>
  );
}

function Lotes({ R, onHecho }: { R: RespuestaProduccionC3; onHecho: () => void }) {
  const [abiertos, setAbiertos] = useState<Record<number, boolean>>({});
  const [digs, setDigs] = useState<Record<number, string[]>>({});
  const [dialogo, setDialogo] = useState<FilaLote | null>(null);
  const lotes = R.lotes.slice(0, MAX_FILAS);
  const digDe = (l: FilaLote) => digs[l.loteId] ?? ['0', '0', '0'];
  return (
    <>
      <div className="prd-lista">
        <table className="prd-tabla">
          <thead><tr><th>Lote</th><th>Línea</th><th>Producto</th><th>Estado</th><th className="prd-r">m² censados</th><th className="prd-r">m² digitados</th><th>Versión del cierre</th><th>Código · tentativa</th><th /></tr></thead>
          <tbody>
            {lotes.map((l) => {
              const cerrado = l.version != null;
              return [
                <tr key={l.loteId}>
                  <td>{l.codigo}</td><td>L{l.linea}</td><td className="prd-f">{l.producto} {l.formato}</td><td>{l.estado}</td>
                  <td className="prd-r">{fx(l.m2Censados)}</td><td className="prd-r">{fx(l.m2Digitados)}</td>
                  <td>{l.version == null ? '—' : `v${l.version}${l.corrigeMotivo ? ` · ${l.corrigeMotivo}` : ''}`}</td>
                  <td className="prd-f" style={{ color: 'var(--mute)' }}>{l.codigo} · tent. {l.finTentativo ? formatearDiaMes(l.finTentativo) : '—'}</td>
                  <td><button type="button" className="prd-btn" disabled={!cerrado && l.tramoAbiertoId == null} title={!cerrado && l.tramoAbiertoId == null ? 'Sin tramo abierto' : undefined}
                    onClick={() => setAbiertos({ ...abiertos, [l.loteId]: !abiertos[l.loteId] })}>{cerrado ? 'Corregir cierre…' : 'Cerrar lote…'}</button></td>
                </tr>,
                abiertos[l.loteId] ? <tr key={`c${l.loteId}`}><td colSpan={9}><CierreLote l={l} dig={digDe(l)} setDig={(v) => setDigs({ ...digs, [l.loteId]: v })} onCerrar={() => setDialogo(l)} /></td></tr> : null,
              ];
            })}
            {!lotes.length && <tr><td colSpan={9} className="prd-f" style={{ color: 'var(--mute)' }}>Sin lotes en el período.</td></tr>}
          </tbody>
        </table>
      </div>
      <section className="prd-plano" style={{ marginTop: 14 }}>
        <div className="prd-plt"><span>Datos opcionales del lote (se llenan al abrir o después; NULL no bloquea)</span><span>ProduccionLotes</span></div>
        <div className="prd-frm3">
          {[['Código de lote', 'codigo_lote'], ['m² en stock', 'm2_stock'], ['Umbral', 'umbral_pct'], ['m² esperados', 'm2_esperados'], ['Duración estimada', 'duracion_estimada_h'], ['Fecha tentativa de cierre', 'fecha_tentativa']].map(([n, c]) => (
            <label key={c}>{n}<input className="prd-inp" aria-label={n} {...dis} /><code className="prd-cod">ProduccionLotes.{c}</code></label>
          ))}
        </div>
      </section>
      {dialogo && (
        <DialogoClave titulo={`Cerrar el lote ${dialogo.codigo}`} textoBoton="Cerrar lote"
          onCerrar={() => setDialogo(null)}
          onConfirmar={async (clave, nota) => {
            const d = digDe(dialogo);
            await accionLote(dialogo.loteId, 'FINALIZAR', nota, clave, { m2_primera: num(d[0]), m2_segunda: num(d[1]), m2_rotura: num(d[2]) });
            setDialogo(null);
            onHecho();
          }} />
      )}
    </>
  );
}

function Pegar({ onHecho }: { onHecho: () => void }) {
  const [txt, setTxt] = useState('');
  const [carga, setCarga] = useState<Carga | null>(null);
  const [error, setError] = useState('');
  const [dialogo, setDialogo] = useState(false);
  const leer = async () => {
    setError('');
    try { setCarga(await validarPrograma(txt)); } catch (e) { setCarga(null); setError(e instanceof Error ? e.message : 'No se pudo leer el programa'); }
  };
  const filas = (carga?.filas ?? []).slice(0, MAX_FILAS);
  return (
    <>
      <div className="prd-marco" style={{ padding: 14 }}>
        <span className="prd-mt">Pegar programa</span>
        <p className="prd-nota" style={{ margin: '0 0 8px' }}>Copia las filas desde la hoja de cálculo del programa (línea, producto, formato, desde, hasta, m² meta, piezas/min) y pégalas aquí. Debajo aparecen todas las variables para revisarlas y editarlas antes de lanzarlo.</p>
        <textarea className="prd-inp" rows={6} style={{ width: '100%', fontFamily: 'var(--m)', resize: 'vertical' }} placeholder="Pega aquí el programa (Ctrl+V)…" aria-label="Programa" value={txt} onChange={(e) => setTxt(e.target.value)} />
        <div className="prd-row" style={{ marginTop: 8 }}>
          <button type="button" className="prd-btn" onClick={() => setTxt(EJEMPLO_PROG)}>Pegar ejemplo</button>
          <button type="button" className="prd-btn" disabled={!txt.trim()} onClick={leer}>Leer de nuevo</button>
          <span className="prd-nota" style={{ margin: 0 }}>{carga ? `${carga.resumen.filas} filas leídas` : 'Aún sin filas'}</span>
        </div>
        {error && <p className="prd-err" role="alert">{error}</p>}
      </div>
      {carga && (
        <>
          <div className="prd-sec">Variables editables antes de lanzar</div>
          <div className="prd-marco" style={{ padding: 12 }}>
            <div className="prd-row" style={{ marginBottom: 10, gap: 14 }}>
              {['Mes del programa', 'Fecha de lanzamiento', 'Turnos por día', 'Horas por turno', 'Rendimiento esperado (%)'].map((n) => (
                <label key={n} className="prd-nota" style={{ margin: 0 }}>{n} <input className="prd-inp" aria-label={n} {...dis} /></label>
              ))}
            </div>
            <section className="prd-plano" data-pend="enlazar estos valores a los de arriba (hoy son los mismos campos)">
              <div className="prd-plt"><span>Variables que alimentan el programa</span><span>ProgramasMensuales</span></div>
              <div className="prd-frm3" style={{ gridTemplateColumns: 'repeat(5,minmax(0,1fr))' }}>
                {[['Mes del programa', 'mes'], ['Fecha de lanzamiento', 'fecha_lanzamiento'], ['Turnos por día', 'turnos_dia'], ['Horas por turno', 'horas_turno'], ['Rendimiento esperado (%)', 'rendimiento_pct']].map(([n, c]) => (
                  <label key={c}>{n}<input className="prd-inp" value="—" readOnly aria-label={`${n} (programa)`} /><code className="prd-cod">ProgramasMensuales.{c}</code></label>
                ))}
              </div>
              <p className="prd-nota" style={{ margin: '6px 0 0' }}>Horas efectivas del mes = turnos × horas × días × rendimiento; sirve para validar las m² meta antes de lanzar.</p>
            </section>
            <table className="prd-tabla" aria-label="Filas leídas">
              <thead><tr><th>Fila</th><th>Línea</th><th>Producto</th><th>Formato</th><th>Desde</th><th>Hasta</th><th className="prd-r">m² meta</th><th className="prd-r">Piezas/min</th><th>Estado</th><th>Mensaje</th></tr></thead>
              <tbody>
                {filas.map((f) => (
                  <tr key={f.fila}><td>{f.fila}</td><td>{f.linea_txt ?? '—'}</td><td className="prd-f">{f.producto ?? '—'}</td><td>{f.formato ?? '—'}</td><td>{f.inicio ? formatearFecha(f.inicio) : f.inicio_txt ?? '—'}</td><td>{f.fin ? formatearFecha(f.fin) : f.fin_txt ?? '—'}</td><td className="prd-r">{fx(f.m2)}</td><td className="prd-r">—</td><td>{f.estado}</td><td className="prd-f">{f.mensaje ?? ''}</td></tr>
                ))}
              </tbody>
            </table>
            <div className="prd-row" style={{ marginTop: 10 }}>
              <button type="button" className="prd-btn prd-pri" disabled={carga.resumen.validas + carga.resumen.con_aviso === 0} onClick={() => setDialogo(true)}>Lanzar programa</button>
              <button type="button" className="prd-btn" onClick={() => { setCarga(null); setTxt(''); }}>Descartar</button>
              <span className="prd-nota" style={{ margin: 0 }}>Valida solapes con el calendario de líneas antes de confirmar. Las variables se editan cuando exista la ruta del backend.</span>
            </div>
          </div>
        </>
      )}
      {dialogo && (
        <DialogoClave titulo="Lanzar el programa" textoBoton="Lanzar programa" onCerrar={() => setDialogo(false)}
          onConfirmar={async (clave) => { await cargarPrograma(txt, clave); setDialogo(false); setCarga(null); onHecho(); }} />
      )}
    </>
  );
}

function ProgramaMes({ R }: { R: RespuestaProduccionC3 }) {
  const P = R.programa, mods = R.modificaciones.slice(0, MAX_FILAS);
  if (!P) return <p className="prd-nota" role="status">Sin programa para el mes</p>;
  const filas = P.filas.slice(0, MAX_FILAS);
  return (
    <>
      <div className="prd-marco" style={{ padding: 12 }}>
        <span className="prd-mt">Ver / editar programa del mes</span>
        <table className="prd-tabla" aria-label="Programa del mes">
          <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th>Desde</th><th>Hasta</th><th className="prd-r">m² meta</th><th className="prd-r">Piezas/min</th></tr></thead>
          <tbody>
            {filas.map((r) => (
              <tr key={r.loteId}>
                <td><select className="prd-inp" disabled aria-label="Línea" value={r.linea} onChange={() => undefined}>{LINEAS.map((n) => <option key={n} value={n}>L{n}</option>)}</select></td>
                <td><input className="prd-inp" readOnly value={r.producto} aria-label="Producto" /></td><td><input className="prd-inp" readOnly value={r.formato} aria-label="Formato" /></td>
                <td><input className="prd-inp" type="date" readOnly value={isoDia(r.desde)} aria-label="Desde" /></td><td><input className="prd-inp" type="date" readOnly value={isoDia(r.hasta)} aria-label="Hasta" /></td>
                <td><input className="prd-inp" readOnly value={fx(r.m2Meta)} style={{ textAlign: 'right' }} aria-label="m² meta" /></td><td><input className="prd-inp" readOnly value={fx(r.ppm)} style={{ textAlign: 'right' }} aria-label="Piezas/min" /></td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="prd-row" style={{ marginTop: 10 }}>
          <button type="button" className="prd-btn prd-pri" {...dis}>Editar programa…</button>
          <span className="prd-nota" style={{ margin: 0 }}>Pide tus credenciales y una nota de motivo; queda registro de quién lo modificó.</span>
        </div>
      </div>
      <section className="prd-plano">
        <div className="prd-plt"><span>Proyección del programa</span><span>ProduccionLotes.m2_stock · umbral_pct · m2_esperados · duracion_estimada_h · fin_tentativo</span></div>
        <table className="prd-tabla" aria-label="Proyección del programa">
          <thead><tr><th>Línea</th><th>Producto</th><th className="prd-r">m² stock</th><th className="prd-r">Umbral %</th><th className="prd-r">m² esperados</th><th className="prd-r">Duración estimada</th><th>Fin tentativo</th></tr></thead>
          <tbody>
            {filas.map((r) => (
              <tr key={r.loteId}>
                <td>L{r.linea}</td><td className="prd-f">{r.producto} {r.formato}</td>
                <td className="prd-r"><input className="prd-inp" readOnly value={fx(r.m2Stock)} style={{ width: 90, textAlign: 'right' }} aria-label="m² stock" /></td>
                <td className="prd-r"><input className="prd-inp" readOnly value={fx(r.umbralPct)} style={{ width: 60, textAlign: 'right' }} aria-label="Umbral" /></td>
                <td className="prd-r">{fx(r.m2Esperados)}</td><td className="prd-r">{r.duracionEstimadaH == null ? '—' : `${fx(r.duracionEstimadaH, 1)} h`}</td><td>{r.finTentativo ? formatearFechaHora(r.finTentativo) : '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
        <p className="prd-nota">m² esperados = (m² meta + stock) × (1 + umbral/100); duración = m² esperados ÷ (piezas/min × m²/pieza × 60); fin tentativo = inicio + duración.</p>
      </section>
      <div className="prd-sec">Registro de modificaciones del programa</div>
      <div className="prd-lista">
        <table className="prd-tabla">
          <thead><tr><th>Cuándo</th><th>Quién</th><th>Motivo</th><th>Qué cambió</th></tr></thead>
          <tbody>
            {mods.length
              ? mods.map((m, i) => <tr key={i}><td>{formatearFechaHora(m.cuando)}</td><td>{m.quien}</td><td className="prd-f">{m.motivo}</td><td className="prd-f">{m.cambio}</td></tr>)
              : <tr><td colSpan={4} className="prd-f" style={{ color: 'var(--mute)' }}>Sin modificaciones registradas.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}

function Proceso({ id, periodo, cero, onCero }: { id: number; periodo: PeriodoUtc | null; cero: string | null; onCero?: (c: string, linea: number) => void }) {
  const est = useBackend(`prodlote|${id}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchLoteC3(id, periodo, s));
  const D = est.status === 'data' ? est.data : null;
  const svg = useMemo(() => (D ? procesoSvg(D) : ''), [D]);
  if (est.status === 'error') return <p className="prd-aviso" role="alert">{est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}</p>;
  if (!D) return <p className="prd-aviso" role="status">Cargando el lote…</p>;
  const L = D.lote;
  return (
    <div className="prd-marco" style={{ padding: 12, marginTop: 16 }} aria-label="Proceso del lote">
      <span className="prd-mt">Proceso del lote</span>
      <div className="prd-strip" style={{ marginBottom: 10 }}>
        <div><small>Lote</small><b>{L.codigo}</b></div>
        <div><small>Producto</small><b style={{ fontFamily: 'var(--f)', fontSize: 14 }}>{L.producto} {L.formato}</b></div>
        <div><small>Inicio → fin</small><b style={{ fontSize: 13 }}>{L.inicio ? formatearFechaHora(L.inicio) : '—'} → {L.fin ? formatearFechaHora(L.fin) : '—'}</b></div>
        <div><small>Avance</small><b>{L.avancePct == null ? '—' : `${L.avancePct}%`}</b></div>
      </div>
      <div dangerouslySetInnerHTML={{ __html: svg }} />
      <table className="prd-tabla" aria-label="CEROS del lote">
        <thead><tr><th>CERO</th><th>Caja</th><th className="prd-r">kWh</th><th className="prd-r">Horas</th><th className="prd-r">Arranques</th></tr></thead>
        <tbody>
          {D.ceros.slice(0, MAX_FILAS).map((c) => (
            <tr key={c.cero} className={`prd-cerobtn ${cero === c.cero ? 'prd-sel' : ''}`} aria-selected={cero === c.cero} onClick={() => onCero?.(c.cero, L.linea)}>
              <td>{c.cero}</td><td>{c.caja ?? '—'}</td><td className="prd-r">{fx(c.kwh)}</td><td className="prd-r">{fx(c.horas, 1)}</td><td className="prd-r">{fx(c.arranques)}</td>
            </tr>
          ))}
          {!D.ceros.length && <tr><td colSpan={5} className="prd-f" style={{ color: 'var(--mute)' }}>Sin CEROS en el período.</td></tr>}
        </tbody>
      </table>
    </div>
  );
}

interface Props {
  datos: RespuestaProduccionC3 | null;
  cargando?: boolean;
  onHecho?: () => void;
  /** Selección global */
  linea?: number | null;
  cero?: string | null;
  periodo?: PeriodoUtc | null;
  /** El momento de la línea elegida dice que estuvo activa en el período */
  momentoActiva?: boolean;
  onCero?: (cero: string, linea: number) => void;
}

/** Producción: reproducción fiel de la pestaña «05 · PRODUCCIÓN» del boceto C3 con datos de la API */
export function ProduccionVista({ datos, cargando = false, onHecho, linea = null, cero = null, periodo = null, momentoActiva = false, onCero }: Props) {
  const R = datos ?? VACIA;
  const [sub, setSub] = useState('flujo');
  const [clic, setClic] = useState<number | null>(null);
  const [rh, setRh] = useState(98.5);
  const raiz = useRef<HTMLDivElement>(null);
  const res = lineaResaltada(R, linea, cero);
  const loteDeRes = res ? R.flujo.filas.find((f) => f.linea === res)?.lote?.loteId ?? null : null;
  const loteId = clic ?? loteDeRes;
  const flujo = useMemo(() => flujoHtml(R, { linea, cero, loteId, momentoActiva, rh }), [R, linea, cero, loteId, momentoActiva, rh]);
  const hecho = onHecho ?? (() => undefined);
  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const g = (ev.target as Element).closest?.('[data-lote]') as HTMLElement | null;
    if (g?.dataset.lote) setClic(Number(g.dataset.lote));
  };
  /* ajustarRH del boceto: el alto de cada fila del Flujo llena el espacio libre (sin scroll), 72–150, holgura 25 px */
  const ajustar = useCallback(() => {
    const el = raiz.current;
    const sv = el?.querySelector<SVGSVGElement>('svg[data-fit="prod"]');
    if (!el || !sv) return;
    let v: HTMLElement | null = el.parentElement;
    while (v && !/(auto|scroll)/.test(getComputedStyle(v).overflowY)) v = v.parentElement;
    const sc = sv.getBoundingClientRect().width / 1200;
    if (!v || !sc) return;
    const libre = v.getBoundingClientRect().bottom - parseFloat(getComputedStyle(el).paddingBottom || '0') - 25 - sv.getBoundingClientRect().top;
    const nuevoRh = Math.max(72, Math.min(150, (libre / sc - 60) / 6));
    setRh((a) => (Math.abs(a - nuevoRh) >= 0.5 ? nuevoRh : a));
  }, []);
  useLayoutEffect(() => { if (sub === 'flujo') ajustar(); }, [sub, flujo, ajustar]);
  useLayoutEffect(() => {
    const el = raiz.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    let v: HTMLElement | null = el.parentElement;
    while (v && !/(auto|scroll)/.test(getComputedStyle(v).overflowY)) v = v.parentElement;
    const ro = new ResizeObserver(() => { if (sub === 'flujo') ajustar(); });
    ro.observe(v ?? el);
    return () => ro.disconnect();
  }, [sub, ajustar]);
  const F = R.flujo, P = R.programa;
  const caja = (t: string, b: React.ReactNode, i?: string, color?: string) => (
    <div key={t} title={`${t}: ${typeof b === 'string' || typeof b === 'number' ? b : ''}${i ? ` · ${i}` : ''}`}>
      <small>{t}</small><b style={color ? { color } : undefined}>{b}</b>{i != null && <i>{i}</i>}
    </div>
  );
  const cajas: React.ReactNode[] =
    sub === 'flujo' ? [caja('m² del mes (líneas activas)', fx(F.m2Total)), caja('kWh de CEROS', fx(F.kwhTotal)), caja('kWh de CEROS por m²', fx(F.kwhPorM2Prom, 3))]
      : sub === 'lotes' ? [
        caja(P ? mesNombre(P.mes) : 'Programa', P ? P.estado : '—', P?.confirmadoEn ? `programa 🔒 desde ${formatearDiaMes(P.confirmadoEn)}` : 'sin programa', 'var(--ok)'),
        caja(R.meses.map(mesNombre).join(' · ') || 'Período', F.mesCerrado ? 'Cerrado' : 'Abierto', F.mesCerrado ? 'archivo del mes' : 'mes en curso'),
        <div key="Nuevo"><small>Nuevo</small><b><button type="button" className="prd-btn prd-pri" {...dis}>+ Abrir lote</button></b></div>,
      ]
        : sub === 'editar' ? [caja('Programa', P ? mesNombre(P.mes) : '—'), caja('Filas', P ? Math.min(P.filas.length, MAX_FILAS) : 0), caja('Modificaciones', Math.min(R.modificaciones.length, MAX_FILAS))]
          : [];
  return (
    <>
      <EnFranja>
        <div className="prdFranja">
          {cajas.length > 0 && <div className="prdCajas">{cajas}</div>}
          <div className="prdSeg">
            {SUBS_PROD.map(([k, n]) => <button key={k} type="button" className={sub === k ? 'on' : ''} onClick={() => setSub(k)}>{n}</button>)}
          </div>
        </div>
      </EnFranja>
      <div ref={raiz} className="prd-raiz" data-testid="pestana-contenido">
        <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
        {cargando && !datos && <p className="prd-aviso" role="status">Cargando…</p>}
        {sub === 'flujo' && <div onClick={alClic} role="presentation" dangerouslySetInnerHTML={{ __html: flujo }} />}
        {sub === 'flujo' && loteId != null && <Proceso id={loteId} periodo={periodo} cero={cero} onCero={onCero} />}
        {sub === 'cal' && <Calendario R={R} />}
        {sub === 'lotes' && <Lotes R={R} onHecho={hecho} />}
        {sub === 'pegar' && <Pegar onHecho={hecho} />}
        {sub === 'editar' && <ProgramaMes R={R} />}
      </div>
    </>
  );
}

export function ProduccionC3() {
  const { seleccion, periodo, momento, elegirCero } = useSeleccion();
  const [n, setN] = useState(0);
  const est = useBackend(`prodc3|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}|${n}`, (s) => fetchProduccionC3(periodo, s));
  return (
    <>
      <ProduccionVista datos={est.status === 'data' ? est.data : null} cargando={est.status === 'loading' || est.status === 'idle'} onHecho={() => setN((x) => x + 1)}
        linea={seleccion.linea} cero={seleccion.cero} periodo={periodo} momentoActiva={!!momento && momento.ceros.length > 0}
        onCero={(c, l) => elegirCero(c, { linea: l })} />
      {est.status === 'error' && (
        <p className="prd-aviso" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
