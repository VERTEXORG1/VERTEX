import { fechaColombia } from '../../consola/fechaColombia';
import { nombreMes } from '../../consola/espacio/formato';
import { DESTINOS, estadoDestino } from './pantallaAdmin.service';
import type { Cierre, EspacioAdmin } from './pantallaAdmin.service';
import { fx, tamanoBytes } from './formato';
import a from './admin.module.css';

const COLORES = ['#2be0f0', '#a98bff', '#f6b83c', '#ff8a4c', '#5fe29a', '#506468'];

const celda = (e: 'ok' | 'parcial' | 'falta') =>
  e === 'ok' ? <td className={a.ok}>✓</td> : <td className={a.warnT}>{e === 'parcial' ? 'incompleta' : 'pendiente'}</td>;

/** Subvista Espacio: barra apilada por grupo de tablas, indicadores y copias de seguridad por mes */
export function EspacioVista({ e, cierres }: { e: EspacioAdmin; cierres: Cierre[] }) {
  const limite = e.limiteMb || e.capacidadMb || 10240;
  let acum = 0;
  const grupos = e.grupos ?? [];
  const barras = grupos.map((g, i) => {
    const w = (g.mb / limite) * 100;
    const x = acum;
    acum += w;
    return (
      <rect key={g.codigo} x={x} y="0" width={w} height="26" fill={COLORES[i % COLORES.length]} opacity=".8">
        <title>{`${g.nombre} · ${fx(g.mb / 1024, 2)} GB`}</title>
      </rect>
    );
  });
  const usadoMb = e.datosUsadosMb;
  const copiasFalt = cierres.reduce((s, c) => s + c.archivos.reduce((t, x) => t + x.destinosFaltantes.length, 0), 0);
  const verificadas = cierres.flatMap((c) => c.archivos.flatMap((x) => x.copias.filter((k) => k.verificadoEn).map((k) => k.verificadoEn as string))).sort();
  const ultima = verificadas[verificadas.length - 1];
  const meta = e.metaPct ?? null;
  return (
    <>
      <div className={a.strip}>
        <div><small>Espacio usado</small><b>{fx(usadoMb / 1024, 2)}</b><i>de {fx(limite / 1024, 0)} GB</i></div>
        <div><small>Aviso</small><b>{e.umbralPct === null ? 'nunca' : `${fx(e.umbralPct)} %`}</b><i>{meta !== null ? `purga hasta ${fx(meta)} %` : `ocupado ${fx(e.porcentaje, 1)} %`}</i></div>
        <div><small>Última copia verificada</small><b>{ultima ? fechaColombia(ultima).slice(0, 5) : '—'}</b><i>{ultima ? '' : 'sin copias'}</i></div>
        <div><small>Copias pendientes</small><b style={{ color: copiasFalt ? 'var(--warn)' : undefined }}>{cierres.length ? fx(copiasFalt) : '—'}</b></div>
      </div>
      <div className={a.marco} style={{ padding: 14 }}>
        <span className={a.mt}>Espacio de la base · {fx(limite / 1024, 0)} GB</span>
        <svg className={a.sheet} viewBox="0 0 100 26" preserveAspectRatio="none" style={{ height: 26 }} role="img" aria-label="Espacio por grupo de tablas">
          <rect width="100" height="26" fill="var(--ln)" />
          {barras}
          {e.umbralPct !== null && <path d={`M${(e.umbralPct * e.capacidadMb) / limite} 0V26`} stroke="#f6b83c" strokeWidth=".3" />}
          {meta !== null && <path d={`M${(meta * e.capacidadMb) / limite} 0V26`} stroke="#5fe29a" strokeWidth=".3" strokeDasharray="1 1" />}
        </svg>
        <div className={a.leyenda}>
          {grupos.map((g, i) => (
            <span key={g.codigo}><span className={a.sw} style={{ background: COLORES[i % COLORES.length] }} />{g.nombre} {fx(g.mb / 1024, 2)} GB</span>
          ))}
        </div>
      </div>
      <div className={a.sec}>Copias de seguridad · archivo mensual comprimido</div>
      {cierres.length === 0 && <p className={a.aviso} role="status">Aún no hay meses cerrados (julio se cierra al pasar a VERTEX_DEMO).</p>}
      <div className={a.lista}>
        <table className={a.tabla}>
          <thead>
            <tr><th>Mes</th><th>Archivo</th>{DESTINOS.map((d) => <th key={d.clave}>{d.texto}</th>)}<th>Restauración</th></tr>
          </thead>
          <tbody>
            {cierres.length === 0 ? (
              <tr><td colSpan={7} className={a.mute}>Sin copias registradas</td></tr>
            ) : (
              cierres.map((c) => (
                <tr key={c.mes}>
                  <td>{nombreMes(c.mes)}</td>
                  <td>{c.archivos.length} archivos · {tamanoBytes(c.archivos.reduce((s, x) => s + x.tamanoBytes, 0))} · SHA-256</td>
                  {DESTINOS.map((d) => <FragmentoCelda key={d.clave} e={estadoDestino(c, d.clave)} />)}
                  <td className={c.restauracionOk ? a.ok : a.warnT}>{c.restauracionOk ? 'diferencia 0' : 'pendiente'}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </>
  );
}

function FragmentoCelda({ e }: { e: 'ok' | 'parcial' | 'falta' }) {
  return celda(e);
}
