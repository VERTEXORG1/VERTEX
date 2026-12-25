import { useCallback, useEffect, useRef, useState } from 'react';
import { nombreMes } from '../../consola/espacio/formato';
import { fechaColombia, fechaHoraColombia } from '../../consola/fechaColombia';
import { cerrarMes, copiarPorCorreo, descargarArchivoCierre, DESTINOS, estadoDestino, fetchEstadoCierre, purgarMes, reintentarDrive } from './pantallaAdmin.service';
import type { KeyboardEvent } from 'react';
import type { Cierre, DestinoCopia, EstadoCopia, PasoCierre } from './pantallaAdmin.service';
import { copiarAUsb } from './copiaUsb';
import { fx, tamanoBytes } from './formato';
import a from './admin.module.css';
import s from './cierres.module.css';

const W = 1500;
const VERDE = 'var(--ok)';
const AMBAR = 'var(--warn)';
const GRIS = 'var(--dim)';
const CELESTE = 'var(--dat)';
const ROJO = 'var(--err)';

interface Paso { n: string; d: string; ok: 0 | 0.5 | 1 }
interface Tarea { mes: string; paso: PasoCierre | null; destino?: DestinoCopia | null; mensaje?: string | null }
/** Copia que se está haciendo ahora mismo, para pintarla en su caja */
interface CopiaViva { destino: DestinoCopia; texto: string }
/** El backend antepone el destino al mensaje («Correo 1: Enviando parte 1 de 2») */
const destinoDe = (mensaje: string | null) => DESTINOS.find((d) => mensaje?.startsWith(d.texto))?.clave ?? null;
function copiaViva(t: Tarea | null): CopiaViva | null {
  if (t?.paso === 'DRIVE') return { destino: 'DRIVE', texto: 'copiando' };
  if (t?.paso !== 'CORREO' || !t.destino) return null;
  return { destino: t.destino, texto: /comprob|verificado/i.test(t.mensaje ?? '') ? 'comprobando' : 'enviando' };
}
const tareaDe = (cierres: Cierre[]): Tarea | null => {
  const x = cierres.find((c) => c.enCurso);
  return x ? { mes: x.mes, paso: x.enCurso } : null;
};

const PURGADO = (c: Cierre) => c.estado === 'PURGADO';
const conFecha = (texto: string, fecha: string | null) => (fecha ? `${texto} · ${fechaColombia(fecha)}` : texto);
/** Drive sale de pasos.drive; los demás destinos, de las copias verificadas de sus archivos */
function destino(c: Cierre, d: DestinoCopia): EstadoCopia {
  if (d !== 'DRIVE') return estadoDestino(c, d);
  if (c.pasos.drive.hecho) return 'ok';
  return estadoDestino(c, d) === 'parcial' ? 'parcial' : 'falta';
}

/** Los 5 pasos del cierre de un mes, solo con lo que informa el backend; sin mes, todos pendientes */
export function pasosDe(c: Cierre | null): Paso[] {
  const verif = c ? DESTINOS.map((d) => destino(c, d.clave)) : [];
  const bien = verif.filter((v) => v === 'ok').length;
  const copias: 0 | 0.5 | 1 = bien === DESTINOS.length ? 1 : verif.some((v) => v !== 'falta') ? 0.5 : 0;
  const compilar = c?.pasos.compilar;
  const archivos = c?.pasos.archivos;
  const restauracion = c?.pasos.restauracion;
  const purgado = !!c && PURGADO(c);
  return [
    { n: 'Cerrar mes', d: compilar?.hecho ? (compilar.fecha ? fechaHoraColombia(compilar.fecha) : 'hecho') : 'pendiente', ok: compilar?.hecho ? 1 : 0 },
    { n: 'Archivo por línea', d: archivos?.hecho ? conFecha(`${c?.archivos.length ?? 0} archivos`, archivos.fecha) : 'pendiente', ok: archivos?.hecho ? 1 : 0 },
    { n: 'Copias', d: copias ? `${bien} de ${DESTINOS.length}` : 'pendiente', ok: copias },
    { n: 'Restauración de prueba', d: restauracion?.hecho ? conFecha('0 diferencias', restauracion.fecha) : 'pendiente', ok: restauracion?.hecho ? 1 : 0 },
    { n: 'Purgar detalle', d: purgado ? 'detalle purgado' : c?.estado === 'ARCHIVADO' ? 'se puede purgar' : 'bloqueada', ok: purgado ? 1 : 0 },
  ];
}

/** Paso del dibujo que está trabajando en cada etapa de la tarea (ARCHIVAR no tiene círculo propio) */
const EN_PASO: Partial<Record<PasoCierre, { i: number; texto: string }>> = {
  COMPILAR: { i: 0, texto: 'compilando' },
  EXPORTAR: { i: 1, texto: 'exportando' },
  DRIVE: { i: 2, texto: 'copiando' },
  CORREO: { i: 2, texto: 'enviando' },
  RESTAURAR: { i: 3, texto: 'restaurando' },
};

/** Lo que se pinta: los pasos del mes y, si hay tarea en marcha, el paso actual en ámbar */
function vistaDe(c: Cierre | null, paso: PasoCierre | null): { pasos: Paso[]; corriendo: number } {
  const pasos = pasosDe(c);
  const x = paso ? EN_PASO[paso] : undefined;
  if (!x) return { pasos, corriendo: -1 };
  return { pasos: pasos.map((p, i) => (i === x.i ? { ...p, d: x.texto, ok: 0.5 as const } : p)), corriendo: x.i };
}

/** El que está en curso; si no, el más antiguo que se puede cerrar y no se ha restaurado; si no, el más reciente */
function mesInicial(cierres: Cierre[]): string | null {
  const orden = [...cierres].sort((x, y) => x.mes.localeCompare(y.mes));
  const c = orden.find((x) => x.enCurso) ?? orden.find((x) => x.puedeCerrar && !x.pasos.restauracion.hecho) ?? orden[orden.length - 1];
  return c?.mes ?? null;
}

const MESES_CORTOS = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const mesCorto = (mes: string) => `${MESES_CORTOS[Number(mes.slice(5, 7)) - 1]} ${mes.slice(0, 4)}`;

function Selector({ cierres, mes, tarea, onElegir }: { cierres: Cierre[]; mes: string | null; tarea: Tarea | null; onElegir: (mes: string) => void }) {
  return (
    <div className={s.meses} role="group" aria-label="Mes">
      {[...cierres].sort((x, y) => x.mes.localeCompare(y.mes)).map((x) => {
        const { pasos } = vistaDe(x, tarea?.mes === x.mes ? tarea.paso : null);
        const hechos = pasos.filter((p) => p.ok === 1).length;
        return (
          <button key={x.mes} type="button" className={`${s.mes} ${x.mes === mes ? s.mesOn : ''}`} aria-pressed={x.mes === mes}
            aria-label={`${nombreMes(x.mes)}: ${hechos} de ${pasos.length} pasos hechos`} onClick={() => onElegir(x.mes)}>
            <span>{mesCorto(x.mes)}</span>
            <span className={s.puntos} aria-hidden="true">
              {pasos.map((p) => <i key={p.n} className={p.ok === 1 ? s.pHecho : p.ok ? s.pMedio : undefined} />)}
            </span>
          </button>
        );
      })}
    </div>
  );
}

const reducido = () => typeof window !== 'undefined' && typeof window.matchMedia === 'function' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Qué hace cada paso y qué falta, para la línea que se muestra al hacer clic */
export function detalleDePaso(i: number, p: Paso, c: Cierre | null): string {
  const falta = p.ok === 1 ? 'Listo.' : c ? 'Falta completarlo.' : 'Aún sin mes en cierre.';
  switch (i) {
    case 0: return `Cerrar mes: compila los totales, crea los archivos, los copia a Drive y hace la restauración de prueba. ${falta}`;
    case 1: return `Archivo por línea: un archivo por línea con su huella SHA-256. ${falta}`;
    case 2: {
      const pend = c ? DESTINOS.filter((d) => destino(c, d.clave) !== 'ok').map((d) => d.texto) : [];
      return `Copias: cada archivo se guarda en Drive, correo 1, correo 2 y USB con la huella verificada. ${pend.length ? `Faltan: ${pend.join(', ')}.` : falta}`;
    }
    case 3: return `Restauración de prueba: se restaura una copia y se compara con la base (diferencia 0 filas). ${falta}`;
    default: return `Purgar detalle: borra de la base el detalle de 5 min, solo con copias verificadas y restauración correcta. ${falta}`;
  }
}

/** Acción de un círculo o de una caja: solo existe cuando se puede pulsar */
type Accion = (() => void) | null;
interface Acciones { cerrar: Accion; purgar: Accion; copias: Partial<Record<DestinoCopia, () => void>> }
const alTeclado = (accion: () => void) => (ev: KeyboardEvent) => { if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); accion(); } };
const nombreCopia = (d: { clave: DestinoCopia; texto: string }) => (d.clave === 'DRIVE' ? 'Reintentar Drive' : `Copiar a ${d.clave === 'USB' ? d.texto : d.texto.toLowerCase()}`);

/** Iconos de los círculos, centrados en (x, 100) */
const Play = ({ x }: { x: number }) => <path data-icono="cerrar" d={`M${x - 7} 88L${x + 12} 100L${x - 7} 112Z`} fill={CELESTE} />;
const Papelera = ({ x }: { x: number }) => (
  <path data-icono="papelera" d={`M${x - 11} 92h22M${x - 4} 92v-4h8v4M${x - 9} 92l1.5 20h15l1.5-20M${x - 3} 97v10M${x + 3} 97v10`} fill="none" stroke={ROJO} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
);
const Candado = ({ x }: { x: number }) => (
  <path data-icono="candado" d={`M${x - 9} 98h18v13h-18zM${x - 5} 98v-5a5 5 0 0 1 10 0v5`} fill="none" stroke="var(--mute)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
);

function Dibujo({ c, pasos, corriendo, viva, avance, acciones, elegido, onElegir }: { c: Cierre | null; pasos: Paso[]; corriendo: number; viva: CopiaViva | null; avance: string | null; acciones: Acciones; elegido: number | null; onElegir: (i: number) => void }) {
  const step = (W - 160) / (pasos.length - 1);
  const color = (ok: number) => (ok === 1 ? VERDE : ok ? AMBAR : GRIS);
  const cx = 80 + step * 2;
  // La línea azul usa lo ya hecho (no el paso en curso): une un paso hecho con el siguiente hecho o a medias
  const real = pasosDe(c);
  const empezado = real.some((p) => p.ok > 0);
  const actual = corriendo >= 0 ? corriendo : empezado ? pasos.findIndex((p) => p.ok !== 1) : -1;
  const quieto = reducido();
  return (
    <svg className={a.sheet} viewBox={`0 0 ${W} 280`} role="img" aria-label="Cierre mensual">
      <path d={`M80 100H${W - 80}`} stroke="var(--ln)" strokeWidth="8" />
      {real.slice(1).map((p, i) => real[i].ok === 1 && p.ok > 0 && <path key={p.n} data-tramo={i} d={`M${80 + i * step} 100h${step}`} stroke="var(--dat)" strokeWidth="8" opacity=".5" />)}
      {pasos.map((p, i) => {
        const x = 80 + i * step;
        const accion = i === 0 ? acciones.cerrar : i === 4 ? acciones.purgar : null;
        const aqui = i === actual && !accion;
        const col = accion ? (i === 0 ? CELESTE : ROJO) : aqui ? AMBAR : color(p.ok);
        const pulsar = accion ?? (() => onElegir(i));
        return (
          <g key={p.n} className={`${s.pasoBtn} ${accion ? s.accion : ''}`} role="button" tabIndex={0} aria-label={accion ? p.n : `${p.n}: ver detalle`} aria-pressed={accion ? undefined : elegido === i}
            onClick={pulsar} onKeyDown={alTeclado(pulsar)}>
            <circle cx={x} cy="100" r={aqui || accion ? 31 : 24} fill={accion ? 'var(--pan2)' : 'var(--bg2)'} stroke={col} strokeWidth={aqui || elegido === i ? 5 : 3} />
            {accion ? (i === 0 ? <Play x={x} /> : <Papelera x={x} />) : i === 4 && p.ok === 0 ? <Candado x={x} />
              : <text x={x} y="107" textAnchor="middle" fontSize="18" fill={col}>{p.ok === 1 ? '✓' : p.ok ? '…' : i + 1}</text>}
            <text x={x} y="34" textAnchor="middle" className={s.pasoG} style={accion ? { fill: col } : undefined}>{p.n}</text>
            {aqui && <text x={x} y="56" textAnchor="middle" className={s.aqui}>▼ aquí vamos</text>}
            <text x={x} y="152" textAnchor="middle" className={s.lblmG}>{accion && i === 0 ? (p.ok === 1 ? 'continuar' : 'pulsar') : p.d}</text>
          </g>
        );
      })}
      {DESTINOS.map((d, k) => {
        const e = c ? destino(c, d.clave) : 'falta';
        const x = cx - 165 + k * 110;
        const activa = viva?.destino === d.clave && e !== 'ok';
        const accion = e === 'ok' ? undefined : acciones.copias[d.clave];
        const col = e === 'ok' ? VERDE : activa ? AMBAR : accion ? CELESTE : e === 'parcial' ? AMBAR : GRIS;
        const ruta = `M${cx} 162V184H${x}V204`;
        return (
          <g key={d.clave} {...(accion ? { className: `${s.pasoBtn} ${s.accion}`, role: 'button', tabIndex: 0, 'aria-label': nombreCopia(d), onClick: accion, onKeyDown: alTeclado(accion) } : {})}>
            <path d={ruta} stroke={col} fill="none" />
            <rect x={x - 48} y="204" width="96" height="50" className={a.hb} style={accion ? { fill: 'var(--pan2)', stroke: col } : e === 'falta' && !activa ? undefined : { stroke: col }} strokeDasharray={e === 'ok' || activa || accion ? undefined : '4 3'} />
            <text x={x} y="224" textAnchor="middle" className={s.cajaT}>{d.texto}</text>
            <text x={x} y="244" textAnchor="middle" className={s.lblmG} style={{ fill: e === 'falta' && !activa && !accion ? undefined : col }}>{e === 'ok' ? 'huella ✓' : activa ? viva.texto : accion ? (d.clave === 'DRIVE' ? 'reintentar' : 'copiar') : e === 'parcial' ? 'incompleta' : c ? 'pendiente' : 'sin datos'}</text>
            {e === 'ok' && (quieto ? (
              <circle data-senal={d.clave} cx={x} cy="204" r="6" fill={VERDE} />
            ) : (
              <circle data-senal={d.clave} r="6" fill={VERDE}>
                <animateMotion dur="3s" repeatCount="indefinite" path={ruta} keyPoints="0;1;0" keyTimes="0;0.5;1" calcMode="linear" />
              </circle>
            ))}
            {activa && (quieto ? (
              <circle data-viva={d.clave} cx={x} cy="204" r="7" fill={AMBAR} />
            ) : (
              <circle data-viva={d.clave} r="7" fill={AMBAR}>
                <animateMotion dur="1.4s" repeatCount="indefinite" path={ruta} />
              </circle>
            ))}
          </g>
        );
      })}
      {avance && <text data-avance x={cx} y="273" textAnchor="middle" className={s.avance} aria-live="polite">{avance}</text>}
    </svg>
  );
}

/** Subvista Cierres mensuales: selector de mes, el mes elegido en el dibujo de 5 pasos y la lista de meses cerrados */
const PASO_TEXTO: Record<PasoCierre, string> = {
  COMPILAR: 'Compilando los totales del mes…',
  EXPORTAR: 'Exportando archivos por línea…',
  DRIVE: 'Copiando a Drive…',
  CORREO: 'Enviando por correo y comprobando las huellas',
  RESTAURAR: 'Restaurando de prueba…',
  ARCHIVAR: 'Archivando el mes…',
};
const mensajeDe = (e: unknown) => (e instanceof Error ? e.message : 'No se pudo completar la operación.');

export function Cierres({ cierres, onCambio }: { cierres: Cierre[]; onCambio?: () => void }) {
  const [mesElegido, setMesElegido] = useState(() => mesInicial(cierres));
  // Una vez elegido, una recarga de datos no cambia el mes
  if (mesElegido === null && cierres.length) setMesElegido(mesInicial(cierres));
  const c = cierres.find((x) => x.mes === mesElegido) ?? cierres[0] ?? null;
  const bytes = c?.archivos.reduce((s, x) => s + x.tamanoBytes, 0) ?? 0;
  const purgado = !!c && PURGADO(c);
  const mes = c?.mes ?? null;
  // El mes que se está cerrando (puede no ser el que se mira)
  const [tarea, setTarea] = useState<Tarea | null>(() => tareaDe(cierres));
  const [ocupado, setOcupado] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [elegido, setElegido] = useState<number | null>(null);
  // Copia a la USB en marcha, con el mes con el que empezó
  const [usb, setUsb] = useState<{ mes: string; n: number; total: number } | null>(null);
  const vivo = useRef(true);
  const pasoVisto = useRef<PasoCierre | null>(tarea?.paso ?? null);
  const recargar = useCallback(() => onCambio?.(), [onCambio]);
  useEffect(() => { vivo.current = true; return () => { vivo.current = false; }; }, []);

  // Si al abrir o recargar hay un mes en curso, el sondeo arranca solo
  useEffect(() => {
    const nueva = tareaDe(cierres);
    if (nueva) setTarea((t) => t ?? nueva);
  }, [cierres]);

  // Mientras la tarea está EN_CURSO se consulta su estado cada 3 s; se detiene al terminar o al salir
  const mesTarea = tarea?.mes ?? null;
  useEffect(() => {
    if (!mesTarea) return;
    const id = setInterval(() => {
      fetchEstadoCierre(mesTarea).then((e) => {
        if (!vivo.current) return;
        if (e.estado === 'EN_CURSO') {
          setTarea((t) => ({ mes: mesTarea, paso: e.paso, mensaje: e.mensaje, destino: destinoDe(e.mensaje) ?? t?.destino ?? null }));
          if (e.paso !== pasoVisto.current) { pasoVisto.current = e.paso; recargar(); }
          return;
        }
        setTarea(null);
        if (e.estado === 'ERROR') setError(e.mensaje ?? 'La tarea terminó con error.');
        recargar();
      }).catch((er) => { if (vivo.current) { setTarea(null); setError(mensajeDe(er)); } });
    }, 3000);
    return () => clearInterval(id);
  }, [mesTarea, recargar]);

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
  const alCerrar = () => mes && ejecutar(async () => { await cerrarMes(mes); pasoVisto.current = null; setTarea({ mes, paso: null }); }, false);
  const alCorreo = (clave: 'CORREO_1' | 'CORREO_2') => {
    if (!mes) return;
    void ejecutar(async () => { await copiarPorCorreo(mes, clave); pasoVisto.current = 'CORREO'; setTarea({ mes, paso: 'CORREO', destino: clave }); }, false);
  };
  // Sin confirmación ni esperas previas: el selector de carpeta exige el gesto del usuario
  const alUsb = () => {
    if (!c) return;
    void ejecutar(async () => {
      try {
        if (await copiarAUsb(c.mes, c.archivos, (n, total) => { if (vivo.current) setUsb({ mes: c.mes, n, total }); })) recargar();
      } finally {
        if (vivo.current) setUsb(null);
      }
    }, false);
  };
  const alPurgar = () => {
    if (!mes || window.prompt('Escribe PURGAR para borrar el detalle de 5 min de este mes') !== 'PURGAR') return;
    void ejecutar(() => purgarMes(mes));
  };
  const bloqueado = !!tarea || ocupado || !c;
  const tareaMes = tarea?.mes === mes ? tarea : null;
  const usbMes = usb?.mes === mes;
  const { pasos, corriendo } = vistaDe(c, tareaMes?.paso ?? (usbMes ? 'DRIVE' : null));
  const viva: CopiaViva | null = usbMes ? { destino: 'USB', texto: 'copiando' } : copiaViva(tareaMes);
  // Avance de la tarea o de la USB, dentro del dibujo; si es de otro mes, lo nombra
  const deMes = (m: string) => (m !== mes ? `${nombreMes(m)} · ` : '');
  const textoTarea = (x: Tarea) => (x.paso === 'CORREO' && x.mensaje) || (x.paso ? PASO_TEXTO[x.paso] : 'Cierre en curso…');
  const avance = tarea ? deMes(tarea.mes) + textoTarea(tarea) : usb ? `${deMes(usb.mes)}USB: copiando ${usb.n} de ${usb.total}` : null;
  const hayArchivos = !!c && c.pasos.archivos.hecho;
  const driveFalta = hayArchivos && !c.pasos.drive.hecho;
  const archivado = c?.estado === 'ARCHIVADO';
  // Solo lo que se puede pulsar ahora; con una tarea en marcha no hay acciones
  const acciones: Acciones = { cerrar: null, purgar: null, copias: {} };
  if (!bloqueado && mes) {
    if (c?.puedeCerrar) acciones.cerrar = () => void alCerrar();
    if (archivado) acciones.purgar = alPurgar;
    if (driveFalta) acciones.copias.DRIVE = () => void ejecutar(() => reintentarDrive(mes));
    if (hayArchivos) {
      acciones.copias.CORREO_1 = () => alCorreo('CORREO_1');
      acciones.copias.CORREO_2 = () => alCorreo('CORREO_2');
      acciones.copias.USB = alUsb;
    }
  }
  const compilados = cierres.filter((x) => x.compilado);
  return (
    <>
      {cierres.length > 0 && <Selector cierres={cierres} mes={mes} tarea={tarea} onElegir={(m) => { setMesElegido(m); setError(null); }} />}
      <div className={a.strip}>
        <div><small>Mes en cierre</small><b>{c ? nombreMes(c.mes) : '—'}</b></div>
        <div><small>Archivos del mes</small><b>{c ? fx(c.archivos.length) : '—'}</b><i>{c ? 'SHA-256' : ''}</i></div>
        <div><small>Tamaño del archivo</small><b>{c ? tamanoBytes(bytes) : '—'}</b></div>
        <div><small>Purga</small><b style={{ color: purgado ? 'var(--ok)' : 'var(--warn)' }}>{purgado ? 'hecha' : 'bloqueada'}</b></div>
      </div>
      {!c && <p className={a.aviso} role="status">Aún no hay meses cerrados (julio se cierra al pasar a VERTEX_DEMO).</p>}
      <div className={a.marco}>
        <span className={a.mt}>Cierre mensual{c ? ` · ${nombreMes(c.mes)}` : ''}</span>
        <Dibujo c={c} pasos={pasos} corriendo={corriendo} viva={viva} avance={avance} acciones={acciones} elegido={elegido} onElegir={(i) => setElegido((x) => (x === i ? null : i))} />
        {elegido !== null && <p className={s.detalle} role="status">{detalleDePaso(elegido, pasos[elegido], c)}</p>}
      </div>
      {c && !c.puedeCerrar && !c.pasos.restauracion.hecho && c.motivo && <p className={s.motivo}>{c.motivo}</p>}
      {error && <div className={a.err} role="alert"><span>{error}</span></div>}
      {c && c.archivos.length > 0 && (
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
            {compilados.length === 0 ? (
              <tr><td colSpan={6} className={a.mute}>Sin meses cerrados</td></tr>
            ) : (
              compilados.map((x) => (
                <tr key={x.mes}>
                  <td className={a.mute}>{nombreMes(x.mes)}</td>
                  <td>{x.estado}</td>
                  <td>{fechaHoraColombia(x.archivadoEn ?? '')}</td>
                  <td>{x.filasDetalle === null ? '—' : fx(x.filasDetalle)}</td>
                  <td>{x.archivos.length}</td>
                  <td className={x.pasos.restauracion.hecho ? a.ok : a.warnT}>{x.pasos.restauracion.hecho ? 'diferencia 0' : 'pendiente'}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </>
  );
}
