
import { useState } from 'react';
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import type { BackendState } from '../../dashboard/useBackend';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import type { Edicion, PrecioCelda, RespuestaTabla, SectorTablas, TablaCatalogo, ValoresFila } from '../../../contracts/tablas';
import { editarFila, fetchCatalogoTablas, fetchFormulario, fetchTabla, guardarFilas } from './pantallaAdmin.service';
import { FilaNueva, GrillaEditable, camposAlta, esAdministrador, PlanoPrecios, aValores, borradorDe, borradorVacio, claveCelda } from './EditorTabla';
import type { Borrador, CeldaEdit } from './EditorTabla';
import { useAdmin } from './adminContext';
import { Parametros } from './Parametros';
import a from './admin.module.css';

/** Textos de edición del boceto (TAB_ED) */
const TAB_ED: Record<Edicion, string> = { VAE: 'V/A/E', VA: 'V/A · E con reautenticación', H: 'H · solo agregar', V: 'solo ver' };

function Aviso<T>({ estado, hijos }: { estado: BackendState<T>; hijos: (d: T) => React.ReactNode }) {
  if (estado.status === 'data') return <>{hijos(estado.data)}</>;
  if (estado.status === 'error') {
    return (
      <div className={a.err} role="alert">
        <span>{estado.message}</span>
        {estado.reintentar && <BotonReintentar onClick={estado.reintentar} />}
      </div>
    );
  }
  return <p className={a.nota}>Cargando…</p>;
}

const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/;
function celda(v: string | number | boolean | null): string {
  if (v === null) return '';
  if (typeof v === 'boolean') return v ? 'sí' : 'no';
  if (typeof v === 'string' && ISO.test(v)) return fechaHoraColombia(v);
  return String(v);
}

function Grilla({ t, info }: { t: RespuestaTabla; info: TablaCatalogo }) {
  return (
    <div className={a.lista}>
      <table className={a.tabla}>
        <thead>
          <tr>{t.columnas.map((c) => <th key={c.nombre} title={`${c.tipo}${c.nula ? ' · admite nulo' : ''}`}>{c.nombre}{c.esClave ? ' ·PK' : ''}</th>)}</tr>
        </thead>
        <tbody>
          {t.filas.length === 0 ? (
            <tr><td colSpan={Math.max(1, t.columnas.length)} className={a.mute}>Sin filas{info.vaciaPermitida ? ' · vacía permitida' : ''}</td></tr>
          ) : (
            t.filas.map((f, i) => <tr key={i}>{f.map((v, j) => <td key={j}>{celda(v)}</td>)}</tr>)
          )}
        </tbody>
      </table>
    </div>
  );
}

function Cuerpo({ info, version }: { info: TablaCatalogo; version: number }) {
  const datos = useBackend(`adm|tabla|${info.tabla}`, () => fetchTabla(info.tabla), version);
  return <Aviso estado={datos} hijos={(t) => <Grilla t={t} info={info} />} />;
}

/** Administración › Tablas: lista por sectores y la tabla elegida (solo lectura; Parametros permite agregar vigencia) */
export function Tablas() {
  const { tabla, setTabla } = useAdmin();
  const [version, setVersion] = useState(0);
  const cat = useBackend('adm|tablas', () => fetchCatalogoTablas(), version);
  return <Aviso estado={cat} hijos={(s) => <Vista sectores={s} tabla={tabla} onElegir={setTabla} onGuardado={() => setVersion((v) => v + 1)} />} />;
}

function Vista({ sectores, tabla, onElegir, onGuardado }: { sectores: SectorTablas[]; tabla: string | null; onElegir: (t: string) => void; onGuardado: () => void }) {
  const todas = sectores.flatMap((s) => s.tablas.map((t) => ({ s, t })));
  const sel = todas.find((x) => x.t.tabla === tabla) ?? todas[0];
  if (!sel) return <p className={a.nota}>Sin tablas en el catálogo</p>;
  const { s: sec, t: info } = sel;
  return (
    <section className={a.cfg} data-testid="admin-tablas-vista">
      <nav className={`${a.cfgl} ${a.tabl}`} aria-label="Tablas por sector">
        {sectores.map((s) => (
          <div key={s.codigo}>
            <div className={a.tsec}>{s.nombre}<i>{s.tablas.length}</i></div>
            {s.tablas.map((t) => (
              <button key={t.tabla} type="button" className={t.tabla === info.tabla ? a.on : ''} aria-current={t.tabla === info.tabla ? 'true' : undefined} onClick={() => onElegir(t.tabla)}>
                {t.tabla}{t.vaciaPermitida && <small>vacía ok</small>}
              </button>
            ))}
          </div>
        ))}
      </nav>
      <div className={a.cfgb}>
        <select className={`${a.inp} ${a.cfgsel}`} aria-label="Tabla" value={info.tabla} onChange={(e) => onElegir(e.target.value)}>
          {sectores.map((s) => (
            <optgroup key={s.codigo} label={`${s.nombre} (${s.tablas.length})`}>
              {s.tablas.map((t) => <option key={t.tabla} value={t.tabla}>{t.tabla}</option>)}
            </optgroup>
          ))}
        </select>
        <PanelTabla key={info.tabla} info={info} sector={sec.nombre} onGuardado={onGuardado} />
      </div>
    </section>
  );
}

const MOTIVO_CORTO = 'Escribe el motivo del cambio (al menos 10 caracteres).';
const errTxt = (e: unknown, def: string) => (e instanceof Error ? e.message : def);

/** Cabecera de la tabla (botones del boceto) + cuerpo: grilla, fila nueva, edición o plano de precios */
function PanelTabla({ info, sector, onGuardado }: { info: TablaCatalogo; sector: string; onGuardado: () => void }) {
  const esParam = info.tabla === 'Parametros';
  const admin = esAdministrador();
  const editor = info.conEditor && !esParam && info.edicion !== 'V' && admin;
  const esPrecios = editor && info.tabla === 'PreciosProducto';
  const [modo, setModo] = useState<'agregar' | 'editar' | null>(null);
  const [versionGrilla, setVersionGrilla] = useState(0);
  const [versionForm, setVersionForm] = useState(0);
  const [motivo, setMotivo] = useState('');
  const [fuente, setFuente] = useState('');
  const [nueva, setNueva] = useState<Borrador>({});
  const [edits, setEdits] = useState<Record<number | string, Borrador>>({});
  const [celdas, setCeldas] = useState<Record<string, CeldaEdit>>({});
  const [error, setError] = useState<string | null>(null);
  const [exito, setExito] = useState<string | null>(null);
  const [guardando, setGuardando] = useState(false);
  const form = useBackend(editor ? `adm|form|${info.tabla}` : null, () => fetchFormulario(info.tabla), versionForm);
  const datosForm = form.status === 'data' ? form.data : null;

  function activar(m: 'agregar' | 'editar') {
    setError(null); setExito(null); setModo(m);
    setListoPara(null);
  }
  // el formulario llega después del clic: se inicializa la fila nueva o la edición con sus valores
  const [listoPara, setListoPara] = useState<string | null>(null);
  if (datosForm && modo && listoPara !== `${modo}|${versionForm}`) {
    setListoPara(`${modo}|${versionForm}`);
    if (modo === 'agregar') setNueva(borradorVacio(camposAlta(info.tabla, datosForm.campos)));
    else setEdits(Object.fromEntries((datosForm.filasEditables ?? []).map((f) => [f.id, borradorDe(datosForm.campos, f.valores)])));
  }

  function terminar(n: number) {
    setExito(`Guardado: ${n} fila(s) en ${info.tabla}. Queda en Registros › Tablas.`);
    setModo(null); setMotivo(''); setFuente(''); setCeldas({}); setListoPara(null);
    setVersionGrilla((v) => v + 1); setVersionForm((v) => v + 1); onGuardado();
  }

  async function ejecutar(trabajo: () => Promise<number>) {
    setError(null); setExito(null); setGuardando(true);
    try { terminar(await trabajo()); } catch (e) { setError(errTxt(e, 'No se pudo guardar')); } finally { setGuardando(false); }
  }

  function guardar() {
    if (!datosForm || !modo) return;
    if (motivo.trim().length < 10) { setError(MOTIVO_CORTO); return; }
    const m = motivo.trim();
    if (modo === 'agregar') {
      const r = aValores(camposAlta(info.tabla, datosForm.campos), nueva);
      if ('error' in r) { setError(r.error); return; }
      void ejecutar(async () => (await guardarFilas(info.tabla, [r.valores], m)).guardadas);
      return;
    }
    const cambios: { id: number | string; valores: ValoresFila }[] = [];
    for (const f of datosForm.filasEditables ?? []) {
      const orig = borradorDe(datosForm.campos, f.valores);
      const act = { ...(edits[f.id] ?? orig) };
      for (const c of datosForm.campos) if (c.clave) act[c.nombre] = orig[c.nombre]; // la clave no cambia en un PUT
      if (datosForm.campos.every((c) => c.clave || orig[c.nombre] === act[c.nombre])) continue;
      const r = aValores(datosForm.campos, act, f.id);
      if ('error' in r) { setError(r.error); return; }
      cambios.push({ id: f.id, valores: r.valores });
    }
    if (cambios.length === 0) { setError('No hay filas cambiadas.'); return; }
    void ejecutar(async () => {
      let n = 0;
      for (const c of cambios) n += (await editarFila(info.tabla, c.id, c.valores, m)).guardadas;
      return n;
    });
  }

  function guardarVigencias() {
    if (!datosForm?.precios) return;
    if (motivo.trim().length < 10) { setError(MOTIVO_CORTO); return; }
    if (fuente.trim() === '') { setError('Escribe la fuente del precio.'); return; }
    const filas: ValoresFila[] = [];
    for (const p of datosForm.precios as PrecioCelda[]) {
      const e = celdas[claveCelda(p)];
      if (!e) continue;
      const precioTxt = e.precio ?? (p.copM2 === null ? '' : String(p.copM2));
      const n = precioTxt === '' ? NaN : Number(precioTxt);
      if (!Number.isFinite(n)) { setError(`Falta el precio de ${p.productoFormato} ${p.calidad}.`); return; }
      filas.push({ producto_id: p.productoId, formato_id: p.formatoId, calidad: p.calidad, cop_m2: n, desde: (e.desde ?? p.desde) || null, hasta: (e.hasta ?? p.hasta) || null, fuente: fuente.trim(), es_estimado: true });
    }
    if (filas.length === 0) { setError('No hay precios cambiados.'); return; }
    void ejecutar(async () => (await guardarFilas(info.tabla, filas, motivo.trim())).guardadas);
  }

  const pocas = (txt: string) => <button type="button" className={a.btn} disabled title="Tanda siguiente">{txt}</button>;
  const h = info.edicion === 'H';
  return (
    <>
      <div className={a.tabcab}>
        <b>{info.tabla}</b>
        <span className={a.nota} style={{ margin: 0 }}>{sector} · {info.queGuarda}</span>
        <span className={`${a.chip} ${h ? a.w : ''}`}>{TAB_ED[info.edicion]}</span>
        {info.vaciaPermitida && <span className={a.chip}>vacía permitida</span>}
        <span className={a.chip}>{info.filas ?? '—'} filas</span>
        <span className={a.tbot}>
          {info.edicion === 'V' ? (
            <span className={a.chip}>solo ver · la llena el sistema o se crea en su pestaña</span>
          ) : !admin ? (
            esParam ? null : <span className={a.chip}>solo lectura · edita el ADMINISTRADOR</span>
          ) : esParam ? null : editor ? (
            <>
              {/* Usuarios: el backend responde 405 al POST a propósito, solo se edita */}
              {datosForm && !datosForm.sinAlta && info.tabla !== 'Usuarios' && <button type="button" className={`${a.btn} ${modo === 'agregar' ? a.pri : ''}`} onClick={() => activar('agregar')}>{`+ Agregar${h ? ' vigencia' : ''}`}</button>}
              {h ? (
                <button type="button" className={a.btn} disabled title="Historial inmutable: solo se agrega; la fila nueva cierra la vigente">Editar</button>
              ) : (
                <button type="button" className={`${a.btn} ${modo === 'editar' ? a.pri : ''}`} onClick={() => activar('editar')}>Editar</button>
              )}
              <input className={a.inp} placeholder="Motivo del cambio" aria-label="Motivo del cambio" title="RegistroCambios (área Tablas)" value={motivo} onChange={(e) => setMotivo(e.target.value)} />
              <button type="button" className={`${a.btn} ${a.pri}`} disabled={guardando || !modo || !datosForm} onClick={guardar}>Guardar</button>
            </>
          ) : (
            <>
              {pocas(`+ Agregar${h ? ' vigencia' : ''}`)}
              {pocas('Editar')}
              <input className={a.inp} placeholder="Motivo del cambio" disabled title="Tanda siguiente" aria-label="Motivo del cambio" />
              {pocas('Guardar')}
            </>
          )}
        </span>
      </div>
      {error && <div className={a.err} role="alert"><span>{error}</span></div>}
      {exito && <div className={a.exito} role="status">{exito}</div>}
      {editor && modo !== null && form.status === 'error' && (
        <div className={a.err} role="alert"><span>{form.message}</span>{form.reintentar && <BotonReintentar onClick={form.reintentar} />}</div>
      )}
      {editor && modo === 'agregar' && datosForm && (
        <FilaNueva campos={camposAlta(info.tabla, datosForm.campos)} valores={nueva} onChange={(n, x) => setNueva((b) => ({ ...b, [n]: x }))} />
      )}
      {esParam ? (
        <Parametros soloLectura={!admin} />
      ) : esPrecios ? (
        <>
          <div className={a.pl}>
            <div className={a.plt}><span>Precio por producto × formato × calidad · sin IVA</span><span>PreciosProducto · IVA_PCT</span></div>
            {form.status === 'error' && modo === null && (
              <div className={a.err} role="alert"><span>{form.message}</span>{form.reintentar && <BotonReintentar onClick={form.reintentar} />}</div>
            )}
            {datosForm?.precios ? (
              <>
                <PlanoPrecios precios={datosForm.precios} ivaPct={datosForm.ivaPct ?? null} edits={celdas} onChange={(k, c) => setCeldas((x) => ({ ...x, [k]: { ...x[k], ...c } }))} />
                {admin && <div className={a.row} style={{ marginTop: 8 }}>
                  <input className={a.inp} style={{ width: 220 }} placeholder="Fuente del precio" aria-label="Fuente" value={fuente} onChange={(e) => setFuente(e.target.value)} />
                  <input className={a.inp} style={{ width: 220 }} placeholder="Motivo del cambio" aria-label="Motivo de las vigencias" value={motivo} onChange={(e) => setMotivo(e.target.value)} />
                  <button type="button" className={`${a.btn} ${a.pri}`} disabled={guardando} onClick={guardarVigencias}>Guardar vigencias</button>
                </div>}
                <p className={a.nota}>Cada cambio abre una vigencia nueva; nunca se borra la anterior. El IVA es un parámetro, no un precio.</p>
              </>
            ) : form.status !== 'error' && <p className={a.nota}>Cargando…</p>}
          </div>
          <div className={a.pl}>
            <div className={a.plt}><span>Historial</span><span>solo lectura</span></div>
            <Cuerpo key={info.tabla} info={info} version={versionGrilla} />
          </div>
        </>
      ) : editor && modo === 'editar' && datosForm?.filasEditables ? (
        <div className={a.pl}>
          <div className={a.plt}><span>{info.tabla}</span><span>editando · la 1.ª columna no se cambia</span></div>
          <GrillaEditable campos={datosForm.campos} filas={datosForm.filasEditables} valores={edits} onChange={(id, n, x) => setEdits((e) => ({ ...e, [id]: { ...e[id], [n]: x } }))} />
        </div>
      ) : (
        <div className={a.pl}>
          <div className={a.plt}><span>{info.tabla}</span><span>solo lectura</span></div>
          <Cuerpo key={info.tabla} info={info} version={versionGrilla} />
        </div>
      )}
    </>
  );
}
