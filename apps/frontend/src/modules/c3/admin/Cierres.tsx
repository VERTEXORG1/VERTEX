import { nombreMes } from '../../consola/espacio/formato';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import { DESTINOS, estadoDestino } from './adminC3.service';
import type { Cierre } from './adminC3.service';
import { fx, tamanoBytes } from './formato';
import a from './admin.module.css';

const W = 1500;
const VERDE = 'var(--ok)';
const AMBAR = 'var(--warn)';
const GRIS = 'var(--dim)';

interface Paso { n: string; d: string; ok: 0 | 0.5 | 1 }

/** Los 5 pasos del cierre de un mes; sin mes (aún no hay cierres) todos quedan pendientes en gris */
export function pasosDe(c: Cierre | null): Paso[] {
  if (!c) {
    return [
      { n: 'Compilar totales', d: 'ResumenMensual* · 4 tablas', ok: 0 },
      { n: 'Archivo por línea', d: '6 archivos · SHA-256', ok: 0 },
      { n: 'Copias', d: 'Drive · correo 1 · correo 2 · USB', ok: 0 },
      { n: 'Restauración de prueba', d: 'diferencia 0 filas', ok: 0 },
      { n: 'Purga del detalle', d: 'bloqueada hasta tener copias', ok: 0 },
    ];
  }
  const tot = c.archivos.length;
  const verif = DESTINOS.map((d) => estadoDestino(c, d.clave));
  const copias: 0 | 0.5 | 1 = verif.every((v) => v === 'ok') && tot ? 1 : verif.some((v) => v !== 'falta') ? 0.5 : 0;
  const purgado = /PURG/i.test(c.estado);
  return [
    { n: 'Compilar totales', d: 'ResumenMensual* · 4 tablas', ok: 1 },
    { n: 'Archivo por línea', d: `${tot} archivos · SHA-256`, ok: tot ? 1 : 0 },
    { n: 'Copias', d: 'Drive · correo 1 · correo 2 · USB', ok: copias },
    { n: 'Restauración de prueba', d: c.restauracionOk ? 'diferencia 0 filas' : 'pendiente', ok: c.restauracionOk ? 1 : 0 },
    { n: 'Purga del detalle', d: purgado ? 'detalle purgado' : 'bloqueada hasta tener copias', ok: purgado ? 1 : 0 },
  ];
}

function Dibujo({ c, pasos }: { c: Cierre | null; pasos: Paso[] }) {
  const step = (W - 160) / (pasos.length - 1);
  const color = (ok: number) => (ok === 1 ? VERDE : ok ? AMBAR : GRIS);
  const cx = 80 + step * 2;
  const avance = pasos.reduce((s, p) => s + p.ok, 0);
  return (
    <svg className={a.sheet} viewBox={`0 0 ${W} 300`} role="img" aria-label="Cierre mensual">
      <path d={`M80 90H${W - 80}`} stroke="var(--ln)" strokeWidth="8" />
      {avance > 0 && <path d={`M80 90H${80 + Math.min(avance, pasos.length - 1) * step}`} stroke="var(--dat)" strokeWidth="8" opacity=".5" />}
      {pasos.map((p, i) => {
        const x = 80 + i * step;
        const col = color(p.ok);
        return (
          <g key={p.n}>
            <circle cx={x} cy="90" r="24" fill="var(--bg2)" stroke={col} strokeWidth="3" />
            <text x={x} y="96" textAnchor="middle" fontSize="16" fill={col}>{p.ok === 1 ? '✓' : p.ok ? '…' : i + 1}</text>
            <text x={x} y="40" textAnchor="middle" className={a.paso}>{p.n}</text>
            <text x={x} y="138" textAnchor="middle" className={a.lblm}>{p.d}</text>
          </g>
        );
      })}
      {DESTINOS.map((d, k) => {
        const e = c ? estadoDestino(c, d.clave) : 'falta';
        const x = cx - 150 + k * 100;
        const col = e === 'ok' ? VERDE : e === 'parcial' ? AMBAR : GRIS;
        return (
          <g key={d.clave}>
            <path d={`M${cx} 114V170H${x}V190`} stroke={col} fill="none" />
            <rect x={x - 42} y="190" width="84" height="40" className={a.hb} stroke={e === 'falta' ? undefined : col} strokeDasharray={e === 'ok' ? undefined : '4 3'} />
            <text x={x} y="208" textAnchor="middle" fontSize="11" fill="var(--ink)">{d.texto}</text>
            <text x={x} y="222" textAnchor="middle" className={a.lblm} fill={col}>{e === 'ok' ? 'huella ✓' : e === 'parcial' ? 'incompleta' : c ? 'pendiente' : 'sin datos'}</text>
          </g>
        );
      })}
      <text x="80" y="285" className={a.lbl}>EL DETALLE DE 5 MIN DE UN MES SALE DE LA BASE SOLO DESPUÉS DE LAS COPIAS VERIFICADAS Y LA RESTAURACIÓN CORRECTA</text>
    </svg>
  );
}

/** Subvista Cierres mensuales: el mes más reciente en el dibujo de 5 pasos y la lista de meses cerrados */
export function Cierres({ cierres }: { cierres: Cierre[] }) {
  const c = cierres[0] ?? null;
  const pasos = pasosDe(c);
  const bytes = c?.archivos.reduce((s, x) => s + x.tamanoBytes, 0) ?? 0;
  const purgado = !!c && /PURG/i.test(c.estado);
  return (
    <>
      <div className={a.strip}>
        <div><small>Mes en cierre</small><b>{c ? nombreMes(c.mes) : '—'}</b></div>
        <div><small>Archivos del mes</small><b>{c ? fx(c.archivos.length) : '—'}</b><i>{c ? 'SHA-256' : ''}</i></div>
        <div><small>Tamaño del archivo</small><b>{c ? tamanoBytes(bytes) : '—'}</b></div>
        <div><small>Purga</small><b style={{ color: purgado ? 'var(--ok)' : 'var(--warn)' }}>{purgado ? 'hecha' : 'bloqueada'}</b></div>
      </div>
      {!c && <p className={a.aviso} role="status">Aún no hay meses cerrados (julio se cierra al pasar a VERTEX_DEMO).</p>}
      <div className={a.marco}>
        <span className={a.mt}>Cierre mensual{c ? ` · ${nombreMes(c.mes)}` : ''}</span>
        <Dibujo c={c} pasos={pasos} />
      </div>
      <div className={a.row}>
        <button type="button" className={a.btn} disabled title="Llega en la tanda 2">Registrar copia en correo 2</button>
        <button type="button" className={a.btn} disabled title="Llega en la tanda 2">Registrar copia en USB</button>
        <button type="button" className={`${a.btn} ${a.dan}`} disabled>Purgar (bloqueado)</button>
      </div>
      <div className={a.sec}>Meses cerrados</div>
      <div className={a.lista}>
        <table className={a.tabla}>
          <thead>
            <tr><th>Mes</th><th>Estado</th><th>Archivado</th><th>Filas del detalle</th><th>Archivos</th><th>Restauración</th></tr>
          </thead>
          <tbody>
            {cierres.length === 0 ? (
              <tr><td colSpan={6} className={a.mute}>Sin meses cerrados</td></tr>
            ) : (
              cierres.map((x) => (
                <tr key={x.mes}>
                  <td className={a.mute}>{nombreMes(x.mes)}</td>
                  <td>{x.estado}</td>
                  <td>{fechaHoraColombia(x.archivadoEn ?? '')}</td>
                  <td>{x.filasDetalle === null ? '—' : fx(x.filasDetalle)}</td>
                  <td>{x.archivos.length}</td>
                  <td className={x.restauracionOk ? a.ok : a.warnT}>{x.restauracionOk ? 'diferencia 0' : 'pendiente'}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </>
  );
}
