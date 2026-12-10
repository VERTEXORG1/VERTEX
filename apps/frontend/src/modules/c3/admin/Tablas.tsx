
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import type { BackendState } from '../../dashboard/useBackend';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import type { Edicion, RespuestaTabla, SectorTablas, TablaCatalogo } from '../../../contracts/tablas';
import { fetchCatalogoTablas, fetchTabla } from './adminC3.service';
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

function Cuerpo({ info }: { info: TablaCatalogo }) {
  const datos = useBackend(`adm|tabla|${info.tabla}`, () => fetchTabla(info.tabla));
  return <Aviso estado={datos} hijos={(t) => <Grilla t={t} info={info} />} />;
}

/** Administración › Tablas: lista por sectores y la tabla elegida (solo lectura; ParametrosHistorial permite agregar vigencia) */
export function Tablas() {
  const { tabla, setTabla } = useAdmin();
  const cat = useBackend('adm|tablas', () => fetchCatalogoTablas());
  return <Aviso estado={cat} hijos={(s) => <Vista sectores={s} tabla={tabla} onElegir={setTabla} />} />;
}

function Vista({ sectores, tabla, onElegir }: { sectores: SectorTablas[]; tabla: string | null; onElegir: (t: string) => void }) {
  const todas = sectores.flatMap((s) => s.tablas.map((t) => ({ s, t })));
  const sel = todas.find((x) => x.t.tabla === tabla) ?? todas[0];
  if (!sel) return <p className={a.nota}>Sin tablas en el catálogo</p>;
  const { s: sec, t: info } = sel;
  const esParam = info.tabla === 'ParametrosHistorial';
  const pocas = (txt: string) => <button type="button" className={a.btn} disabled title="Tanda siguiente">{txt}</button>;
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
        <div className={a.tabcab}>
          <b>{info.tabla}</b>
          <span className={a.nota} style={{ margin: 0 }}>{sec.nombre} · {info.queGuarda}</span>
          <span className={`${a.chip} ${info.edicion === 'H' ? a.w : ''}`}>{TAB_ED[info.edicion]}</span>
          {info.vaciaPermitida && <span className={a.chip}>vacía permitida</span>}
          <span className={a.chip}>{info.filas ?? '—'} filas</span>
          <span className={a.tbot}>
            {info.edicion === 'V' ? (
              <span className={a.chip}>solo ver · la llena el sistema o se crea en su pestaña</span>
            ) : esParam ? null : (
              <>
                {pocas(`+ Agregar${info.edicion === 'H' ? ' vigencia' : ''}`)}
                {pocas('Editar')}
                <input className={a.inp} placeholder="Motivo del cambio" disabled title="Tanda siguiente" aria-label="Motivo del cambio" />
                {pocas('Guardar')}
              </>
            )}
          </span>
        </div>
        {esParam ? (
          <Parametros />
        ) : (
          <div className={a.pl}>
            <div className={a.plt}><span>{info.tabla}</span><span>solo lectura</span></div>
            <Cuerpo key={info.tabla} info={info} />
          </div>
        )}
      </div>
    </section>
  );
}
