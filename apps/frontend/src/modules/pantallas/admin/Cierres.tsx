import { useCallback, useEffect, useRef, useState } from 'react';
import { nombreMes } from '../../consola/espacio/formato';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import { cerrarMes, descargarArchivoCierre, DESTINOS, estadoDestino, fetchEstadoCierre, purgarMes, registrarCopia, reintentarDrive } from './pantallaAdmin.service';
import type { Cierre, PasoCierre } from './pantallaAdmin.service';
import { fx, tamanoBytes } from './formato';
import a from './admin.module.css';
import s from './cierres.module.css';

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

const reducido = () => typeof window !== 'undefined' && typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Qué hace cada paso y qué falta, para la línea que se muestra al hacer clic */
export function detalleDePaso(i: number, p: Paso, c: Cierre | null): string {
  const falta = p.ok === 1 ? 'Listo.' : c ? 'Falta completarlo.' : 'Aún sin mes en cierre.';
  switch (i) {
    case 0: return `Compilar totales: suma el mes en las tablas de resumen. ${falta}`;
    case 1: return `Archivo por línea: un archivo por línea con su huella SHA-256 (${p.d}). ${falta}`;
    case 2: {
      const pend = c ? DESTINOS.filter((d) => estadoDestino(c, d.clave) !== 'ok').map((d) => d.texto) : [];
      return `Copias: cada archivo se guarda en Drive, correo 1, correo 2 y USB con la huella verificada. ${pend.length ? `Faltan: ${pend.join(', ')}.` : falta}`;
    }
    case 3: return `Restauración de prueba: se restaura una copia y se compara con la base (diferencia 0 filas). ${falta}`;
    default: return `Purga del detalle: borra de la base el detalle de 5 min, solo con copias verificadas y restauración correcta. ${falta}`;
  }
}

function Dibujo({ c, pasos, elegido, onElegir }: { c: Cierre | null; pasos: Paso[]; elegido: number | null; onElegir: (i: number) => void }) {
  const step = (W - 160) / (pasos.length - 1);
  const color = (ok: number) => (ok === 1 ? VERDE : ok ? AMBAR : GRIS);
  const cx = 80 + step * 2;
  const avance = pasos.reduce((s, p) => s + p.ok, 0);
  const actual = pasos.findIndex((p) => p.ok !== 1);
  const quieto = reducido();
  return (
    <svg className={a.sheet} viewBox={`0 0 ${W} 330`} role="img" aria-label="Cierre mensual">
      <path d={`M80 100H${W - 80}`} stroke="var(--ln)" strokeWidth="8" />
      {avance > 0 && <path d={`M80 100H${80 + Math.min(avance, pasos.length - 1) * step}`} stroke="var(--dat)" strokeWidth="8" opacity=".5" />}
      {pasos.map((p, i) => {
        const x = 80 + i * step;
        const col = i === actual ? AMBAR : color(p.ok);
        const aqui = i === actual;
        return (
          <g key={p.n} className={s.pasoBtn} role="button" tabIndex={0} aria-label={`${p.n}: ver detalle`} aria-pressed={elegido === i}
            onClick={() => onElegir(i)} onKeyDown={(ev) => { if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); onElegir(i); } }}>
            <circle cx={x} cy="100" r={aqui ? 31 : 24} fill="var(--bg2)" stroke={col} strokeWidth={aqui || elegido === i ? 5 : 3} />
            <text x={x} y="107" textAnchor="middle" fontSize="18" fill={col}>{p.ok === 1 ? '✓' : p.ok ? '…' : i + 1}</text>
            <text x={x} y="34" textAnchor="middle" className={s.pasoG}>{p.n}</text>
            {aqui && <text x={x} y="56" textAnchor="middle" className={s.aqui}>▼ aquí vamos</text>}
            <text x={x} y="152" textAnchor="middle" className={s.lblmG}>{p.d}</text>
          </g>
        );
      })}
      {DESTINOS.map((d, k) => {
        const e = c ? estadoDestino(c, d.clave) : 'falta';
        const x = cx - 165 + k * 110;
        const col = e === 'ok' ? VERDE : e === 'parcial' ? AMBAR : GRIS;
        const ruta = `M${cx} 132V184H${x}V204`;
        return (
          <g key={d.clave}>
            <path d={ruta} stroke={col} fill="none" />
            <rect x={x - 48} y="204" width="96" height="50" className={a.hb} stroke={e === 'falta' ? undefined : col} strokeDasharray={e === 'ok' ? undefined : '4 3'} />
            <text x={x} y="224" textAnchor="middle" className={s.cajaT}>{d.texto}</text>
            <text x={x} y="244" textAnchor="middle" className={s.lblmG} fill={col}>{e === 'ok' ? 'huella ✓' : e === 'parcial' ? 'incompleta' : c ? 'pendiente' : 'sin datos'}</text>
            {e === 'ok' && (quieto ? (
              <circle data-senal={d.clave} cx={x} cy="204" r="6" fill={VERDE} />
            ) : (
              <circle data-senal={d.clave} r="6" fill={VERDE}>
                <animateMotion dur="3s" repeatCount="indefinite" path={ruta} keyPoints="0;1;0" keyTimes="0;0.5;1" calcMode="linear" />
              </circle>
            ))}
          </g>
        );
      })}
      <text x="80" y="312" className={a.lbl}>EL DETALLE DE 5 MIN DE UN MES SALE DE LA BASE SOLO DESPUÉS DE LAS COPIAS VERIFICADAS Y LA RESTAURACIÓN CORRECTA</text>
    </svg>
  );
}

/** Subvista Cierres mensuales: el mes más reciente en el dibujo de 5 pasos y la lista de meses cerrados */
const PASO_TEXTO: Record<PasoCierre, string> = {
  EXPORTAR: 'Exportando archivos por línea…',
  DRIVE: 'Copiando a Drive…',
  RESTAURAR: 'Restaurando de prueba…',
  ARCHIVAR: 'Archivando el mes…',
};
const mensajeDe = (e: unknown) => (e instanceof Error ? e.message : 'No se pudo completar la operación.');

export function Cierres({ cierres, onCambio }: { cierres: Cierre[]; onCambio?: () => void }) {
  const c = cierres[0] ?? null;
  const pasos = pasosDe(c);
  const bytes = c?.archivos.reduce((s, x) => s + x.tamanoBytes, 0) ?? 0;
  const purgado = !!c && /PURG/i.test(c.estado);
  const mes = c?.mes ?? null;
  const [paso, setPaso] = useState<PasoCierre | null>(null);
  const [enCurso, setEnCurso] = useState(false);
  const [ocupado, setOcupado] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [elegido, setElegido] = useState<number | null>(null);
  const vivo = useRef(true);
  const recargar = useCallback(() => onCambio?.(), [onCambio]);
  useEffect(() => { vivo.current = true; return () => { vivo.current = false; }; }, []);

  // Mientras la tarea está EN_CURSO se consulta su estado cada 3 s; se detiene al terminar o al salir
  useEffect(() => {
    if (!enCurso || !mes) return;
    const id = setInterval(() => {
      fetchEstadoCierre(mes).then((e) => {
        if (!vivo.current) return;
        if (e.estado === 'EN_CURSO') { setPaso(e.paso); return; }
        setEnCurso(false);
        setPaso(null);
        if (e.estado === 'ERROR') setError(e.mensaje ?? 'El cierre terminó con error.');
        recargar();
      }).catch((er) => { if (vivo.current) { setEnCurso(false); setError(mensajeDe(er)); } });
    }, 3000);
    return () => clearInterval(id);
  }, [enCurso, mes, recargar]);

  const ejecutar = async (accion: () => Promise<unknown>, recarga = true) => {
    setError(null);
    setOcupado(true);
    try {
      await accion();
      if (recarga) recargar();
    } catch (e) {
      if (vivo.current) setError(mensajeDe(e));
    } finally {
      if (vivo.current) setOcupado(false);
    }
  };
  const alCerrar = () => mes && ejecutar(async () => { await cerrarMes(mes); setEnCurso(true); setPaso(null); }, false);
  const alCopia = (clave: 'CORREO_1' | 'CORREO_2' | 'USB', texto: string) => {
    if (!mes || !window.confirm(`¿Guardaste el archivo en ${texto} y el SHA-256 coincide?`)) return;
    void ejecutar(() => registrarCopia(mes, clave));
  };
  const alPurgar = () => {
    if (!mes || window.prompt('Escribe PURGAR para borrar el detalle de 5 min de este mes') !== 'PURGAR') return;
    void ejecutar(() => purgarMes(mes));
  };
  const bloqueado = enCurso || ocupado || !c;
  const hayArchivos = !!c && c.archivos.length > 0;
  const driveFalta = hayArchivos && estadoDestino(c, 'DRIVE') !== 'ok';
  const archivado = c?.estado === 'ARCHIVADO';
  const siguiente = hayArchivos ? DESTINOS.find((d) => estadoDestino(c, d.clave) !== 'ok') : undefined;
  const pendientes = DESTINOS.filter((d) => d.clave !== 'DRIVE' && c && estadoDestino(c, d.clave) !== 'ok');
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
        <Dibujo c={c} pasos={pasos} elegido={elegido} onElegir={(i) => setElegido((x) => (x === i ? null : i))} />
        {elegido !== null && <p className={s.detalle} role="status">{detalleDePaso(elegido, pasos[elegido], c)}</p>}
        {siguiente && <p className={s.sig}>Siguiente: {siguiente.clave === 'DRIVE' ? 'Reintentar Drive' : `Registrar copia en ${siguiente.texto.toLowerCase()}`}</p>}
      </div>
      <div className={a.row}>
        <button type="button" className={a.btn} disabled={bloqueado || purgado} onClick={alCerrar}>Cerrar mes</button>
        {driveFalta && <button type="button" className={a.btn} disabled={bloqueado} onClick={() => mes && void ejecutar(() => reintentarDrive(mes))}>Reintentar Drive</button>}
        {hayArchivos && pendientes.map((d) => (
          <button key={d.clave} type="button" className={a.btn} disabled={bloqueado} onClick={() => alCopia(d.clave as 'CORREO_1' | 'CORREO_2' | 'USB', d.texto)}>
            Registrar copia en {d.texto.toLowerCase()}
          </button>
        ))}
        <button type="button" className={`${a.btn} ${a.dan}`} disabled={bloqueado || !archivado} onClick={alPurgar}>{archivado ? 'Purgar detalle' : 'Purgar (bloqueado)'}</button>
      </div>
      {enCurso && <p className={a.nota} role="status">{paso ? PASO_TEXTO[paso] : 'Cierre en curso…'}</p>}
      {error && <div className={a.err} role="alert"><span>{error}</span></div>}
      {hayArchivos && (
        <div className={a.lista}>
          <table className={a.tabla}>
            <thead><tr><th>Archivo</th><th>SHA-256</th><th></th></tr></thead>
            <tbody>
              {c.archivos.map((f) => (
                <tr key={String(f.archivoId)}>
                  <td className={a.mute}>{f.nombreArchivo}</td>
                  <td title={f.huellaHex ?? ''}>{f.huellaHex ?? '—'}</td>
                  <td><button type="button" className={a.btn} disabled={ocupado} onClick={() => mes && void ejecutar(() => descargarArchivoCierre(mes, f.archivoId, f.nombreArchivo), false)}>Descargar</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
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
