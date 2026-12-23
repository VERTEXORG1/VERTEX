import { Fragment, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ChangeEvent, KeyboardEvent, MouseEvent, ReactNode } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import type { FilaPrograma, RespuestaProduccion } from '../../contracts/produccion';
import { formatearFechaHora } from '../../shared/hora/horaColombia';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { accionLote, cargarPrograma, corregirInicioReal, modificarPrograma, validarPrograma, verificarClave } from '../consola/produccion/produccion.service';
import { DialogoClave } from '../consola/produccion/DialogoClave';
import type { Carga, FilaCarga } from '../consola/produccion/produccion.service';
import { ListaFlotante } from './desplegable';
import type { CajaAbierta } from './desplegable';
import { diaCol } from './energia/datosEnergia';
import { EnFranja } from './franja';
import { DEFS_PLANTA } from './planta/plantaSvg';
import { calcM2, MAX_FILAS, lineaResaltada, nm, textoPct, mesNombre, PENDIENTE, SUBS_PROD, fx, respuestaProvisional } from './produccion/datosProd';
import { CajaLote } from './produccion/CajaLote';
import { CeldaFecha, CeldaProducto } from './produccion/celdas';
import type { LoteOpcion } from './produccion/CajaLote';
import { FilasHistorial } from './produccion/HistorialLote';
import { aTextoCanonico, leerArchivoPrograma, unirProgramas } from './produccion/leerArchivoPrograma';
import { calendarioSvg, flujoHtml, procesoSvg } from './produccion/prodSvg';
import { fetchLote, fetchProduccion } from './produccion/prod.service';
import { SIN_PERMISO, usePermisos } from '../auth/permisos';
import { conM, useMotores } from './motores';
import { useSeleccion } from './seleccion';
import { useCierraAfuera } from './useCierraAfuera';
import './produccion/prod.css';
import { aTexto, Fecha, FechaHora } from './produccion/FechaHora';

const VACIA: RespuestaProduccion = {
  desde: '', hasta: '', meses: [], flujo: { filas: [], m2Total: null, kwhTotal: null, kwhPorM2Prom: null, mesCerrado: false },
  calendario: { mes: '', diasMes: 0, tramos: [] }, lotes: [], programa: null, modificaciones: [],
};
const LINEAS = [1, 2, 3, 4, 5, 6];
const dis = { disabled: true, title: PENDIENTE } as const;
/** Botón que exige modificar Producción: con candado y el letrero único para quien solo mira */
const conCandado = { disabled: true, title: SIN_PERMISO } as const;

function Calendario({ R, lineaSel = null }: { R: RespuestaProduccion; lineaSel?: number | null }) {
  const html = useMemo(() => calendarioSvg(R, Date.now(), lineaSel), [R, lineaSel]);
  const puede = usePermisos().editar('PRODUCCION');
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
        <Fecha etiqueta="Desde" titulo={PENDIENTE} disabled valor="" onCambio={() => {}} /> → <Fecha etiqueta="Hasta" titulo={PENDIENTE} disabled valor="" onCambio={() => {}} />
        <button type="button" className="prd-btn prd-pri" {...(puede ? dis : conCandado)}>{puede ? '' : '🔒 '}Guardar periodo</button>
      </div>
    </>
  );
}


/** Fila de la tabla de verificación, en texto tal como irá al backend */
interface FilaVer { linea: string; producto: string; formato: string; desde: string; hasta: string; m2: string }
const ENC_PROG = 'Producto\tFormato\tLínea\tInicio\tFin\tm²';
/** Fila con problema: rojo si se rechazó, ámbar si tiene aviso; el motivo va en el title de la fila. */
const CLASE_FILA: Record<FilaCarga['estado'], string> = { VALIDA: '', AVISO: 'prd-faviso', RECHAZADA: 'prd-frech' };
/** Fecha con hora entendida por el backend: 'AAAA-MM-DDTHH:mm' local */
const esFechaHora = (v: string) => /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(v);
/** Mes que más se repite en «Desde» (aaaa-mm-dd o dd/mm/aaaa), como 'AAAA-MM'; '' si ninguna fecha se entiende. */
function mesDeFilas(fs: FilaVer[]): string {
  const n = new Map<string, number>();
  for (const { desde } of fs) {
    const m = /^(\d{4})-(\d{2})-\d{2}/.exec(desde) ?? /^\d{1,2}\/(\d{1,2})\/(\d{4})(?: |$)/.exec(desde);
    if (!m) continue;
    const k = m[1].length === 4 ? `${m[1]}-${m[2]}` : `${m[2]}-${m[1].padStart(2, '0')}`;
    n.set(k, (n.get(k) ?? 0) + 1);
  }
  return [...n].sort((a, b) => b[1] - a[1])[0]?.[0] ?? '';
}
const filaVerDe = (f: FilaCarga): FilaVer => ({
  linea: (f.linea_txt ?? '').replace(/\D/g, ''), producto: f.producto ?? '', formato: f.formato ?? '',
  desde: f.inicio ? aLocal(f.inicio) : f.inicio_txt ?? '', hasta: f.fin ? aLocal(f.fin) : f.fin_txt ?? '',
  m2: f.m2_txt ?? (f.m2 == null ? '' : String(f.m2).replace('.', ',')),
});
/** El procedimiento lee fechas dd/mm/aaaa hh:mm (estilo 103) y la coma como decimal */
const diaDmy = (v: string) => (esFechaHora(v) ? aTexto(v) : v);
/** Fecha del programa a cargar: selector propio si se entiende; texto libre para corregir la que no */
function CampoFechaCarga({ original, valor, etiqueta, disabled, onCambio }: { original: string; valor: string; etiqueta: string; disabled?: boolean; onCambio: (v: string) => void }) {
  if (original && !esFechaHora(original)) return <input className="prd-inp" readOnly={disabled} value={valor} onChange={(ev) => onCambio(ev.target.value)} aria-label={etiqueta} />;
  return <FechaHora dosLineas etiqueta={etiqueta} disabled={disabled} valor={valor} onCambio={onCambio} />;
}
/** Celda del programa a cargar: fecha y, debajo, la hora */
function CeldaCarga({ v }: { v: string }) {
  if (!esFechaHora(v)) return <td>{v}</td>;
  const [dia, hora] = aTexto(v).split(' ');
  return <td className="prd-fh"><span>{dia}</span><small>{hora}</small></td>;
}
const textoDeFilas = (fs: FilaVer[]) => [ENC_PROG, ...fs.map((f) => [f.producto, f.formato, f.linea, diaDmy(f.desde), diaDmy(f.hasta), f.m2].join('\t'))].join('\n');

/** Archivos soltados en el recuadro; una carpeta se recorre entera. Las entradas se toman antes del primer await. */
async function archivosDe(dt: DataTransfer): Promise<File[]> {
  const entradas = Array.from(dt.items ?? []).map((i) => i.webkitGetAsEntry?.() ?? null).filter((e): e is FileSystemEntry => e != null);
  if (!entradas.length) return Array.from(dt.files);
  const salida: File[] = [];
  const recorrer = async (e: FileSystemEntry): Promise<void> => {
    if (e.isFile) { salida.push(await new Promise<File>((ok, mal) => (e as FileSystemFileEntry).file(ok, mal))); return; }
    const lector = (e as FileSystemDirectoryEntry).createReader();
    for (;;) {
      const lote = await new Promise<FileSystemEntry[]>((ok, mal) => lector.readEntries(ok, mal));
      if (!lote.length) break;
      for (const h of lote) await recorrer(h);
    }
  };
  for (const e of entradas) await recorrer(e);
  return salida.filter((f) => /\.(xlsx|docx|csv|txt)$/i.test(f.name)).sort((a, b) => a.name.localeCompare(b.name));
}

/** Tiempo desde el inicio de la carga en el que corregir filas no pide clave */
const GRACIA_MS = 5 * 60 * 1000;

/** «¿Estás seguro?» con clave: guardar o lanzar el programa siempre la pide */
function ConfirmarGuardado({ etiqueta, boton, onConfirmar, onCancelar }: { etiqueta: string; boton: string; onConfirmar: (clave: string) => Promise<void>; onCancelar: () => void }) {
  const [clave, setClave] = useState(''), [error, setError] = useState(''), [env, setEnv] = useState(false);
  const enviar = async () => {
    if (env) return;
    if (!clave) return setError('Falta la clave.');
    setEnv(true); setError('');
    try { await onConfirmar(clave); }
    catch (e) { setError(e instanceof Error ? e.message : 'No se pudo guardar el programa.'); setClave(''); }
    finally { setEnv(false); }
  };
  return (
    <div className="prd-ov" role="dialog" aria-modal="true" aria-label={etiqueta}>
      <form className="prd-md" onSubmit={(ev) => { ev.preventDefault(); void enviar(); }}>
        <p style={{ margin: 0 }}><b>¿Estás seguro?</b> Verifica que toda la información sea correcta. Una vez lo guardes, no podrás modificarlo nuevamente.</p>
        <label>Clave<input className="prd-inp" type="password" autoComplete="current-password" value={clave} onChange={(ev) => setClave(ev.target.value)} aria-label="Clave" autoFocus /></label>
        {error && <p className="prd-err" role="alert">{error}</p>}
        <div className="prd-row" style={{ justifyContent: 'flex-end' }}>
          <button type="button" className="prd-btn" disabled={env} onClick={onCancelar}>Cancelar</button>
          <button type="submit" className="prd-btn prd-pri" disabled={env}>{boton}</button>
        </div>
      </form>
    </div>
  );
}

const IcoLapiz = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 14l1-4 8-8 3 3-8 8-4 1z" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;
const ico = (d: string) => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d={d} fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round" /></svg>;
const IcoHojaLapiz = () => ico('M3 2h5l3 3v2 M3 2v12h5 M8 2v3h3 M8 14l.6-2.4 4.6-4.6 1.8 1.8-4.6 4.6z');
const IcoCargar = () => ico('M2 6V3h4l1.5 1.5H14V13H2z M8 11.5V7 M6 9l2-2 2 2');
const IcoVerificar = () => ico('M3 8.5l3 3 7-7');
const IcoBorrar = () => ico('M6.5 13.5 2.5 9.5 9 3l4.5 4.5-6 6z M5 7l4.5 4.5 M6.5 13.5H14');
const IcoLanzar = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M4.5 2.5v11L13 8z" fill="currentColor" /></svg>;
const IcoDetener = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><rect x="3.5" y="3.5" width="9" height="9" fill="currentColor" /></svg>;
const IcoDescartar = () => ico('M4 4l8 8 M12 4l-8 8');
const IcoHoja = () => ico('M4 2h6l3 3v9H4z M10 2v3h3 M6 8h5 M6 11h5');
const IcoDisquete = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 2h9l3 3v9H2z M5 2v4h6V2 M5 14v-5h6v5" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;


const numOk = (s: string): number | null => { const v = s.trim().replace(',', '.'); return v !== '' && Number.isFinite(Number(v)) && Number(v) >= 0 ? Number(v) : null; };

/** Fila del progreso con los campos de los lotes heredados de meses anteriores */
type FilaHer = FilaPrograma & { mesOrigen?: string | null; programaId?: number };
const mesOrigenDe = (r: FilaPrograma) => (r as FilaHer).mesOrigen ?? null;
const MESES_CORTOS = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
/** 'AAAA-MM' → «dic 2026» */
const mesCorto = (m: string) => `${MESES_CORTOS[Number(m.slice(5, 7)) - 1] ?? m.slice(5, 7)} ${m.slice(0, 4)}`;
/** Lote que ocupa la línea de un lote programado (en proceso o detenido) */
const ocupanteDe = (fs: FilaPrograma[], r: FilaPrograma) => fs.find((f) => f.linea === r.linea && f.loteId !== r.loteId && (f.estado === 'EN_PROCESO' || f.estado === 'DETENIDO'));
const LINEA_OCUPADA = 'Hay un lote EN PROCESO en la linea';
/** Celda Línea; los heredados llevan la etiqueta de su mes de origen */
function CeldaLinea({ r }: { r: FilaPrograma }) {
  const m = mesOrigenDe(r);
  return <td title={m ? `Lote de ${mesCorto(m)}` : undefined}>L{r.linea}</td>;
}

/** Cierre del lote en curso por pasos: 1 siguiente producto · 2 m² de primera y segunda · 3 clave */
function CierreProgreso({ siguienteId, claveInicial, fila, filas, catalogo, siguientesMes, finInicial, p1Inicial, p2Inicial, onCerrar, onHecho }: { siguienteId?: number; claveInicial?: string; finInicial?: string; p1Inicial?: string; p2Inicial?: string; fila: FilaPrograma; filas: FilaPrograma[]; catalogo?: RespuestaProduccion['catalogo']; siguientesMes?: RespuestaProduccion['siguientesMes']; onCerrar: () => void; onHecho: () => void }) {
  const sig = filas.filter((f) => f.linea === fila.linea && f.estado === 'PROGRAMADO').sort((a, b) => a.desde.localeCompare(b.desde));
  const [paso, setPaso] = useState(1);
  const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  const lotesMes = sig.map((f) => ({ id: f.loteId, txt: `${f.codigo ?? `L${f.linea}`} · ${f.producto} ${f.formato}` }));
  const lotesSig = (siguientesMes ?? []).filter((f) => f.linea === fila.linea).sort((a, b) => a.desde.localeCompare(b.desde))
    .map((f) => ({ id: f.loteId, txt: `${f.codigo ?? `L${f.linea}`} · ${f.producto} ${f.formato} (${MESES[Number(f.desde.slice(5, 7)) - 1] ?? f.desde.slice(0, 7)})` }));
  // El lote que se quería iniciar (relevo) entra en la lista aunque no sea de los programados de la línea
  const pedido = siguienteId != null && ![...lotesMes, ...lotesSig].some((l) => l.id === siguienteId) ? filas.find((f) => f.loteId === siguienteId) : undefined;
  const lotesProg = [...(pedido ? [{ id: pedido.loteId, txt: `${pedido.codigo ?? `L${pedido.linea}`} · ${pedido.producto} ${pedido.formato}` }] : []), ...lotesMes, ...lotesSig];
  const [elige, setElige] = useState<string>(siguienteId != null ? String(siguienteId) : sig[0] ? String(sig[0].loteId) : '');
  const [nv, setNv] = useState({ producto: '', formato: '', m2: '', umbral: '', nota: '' });
  const [p1, setP1] = useState(p1Inicial ?? ''), [p2, setP2] = useState(p2Inicial ?? '');
  const [finF, setFinF] = useState(() => finInicial || ahoraLocal());
  const [clave, setClave] = useState('');
  const [error, setError] = useState('');
  const [env, setEnv] = useState(false);
  // La clave ya dada al guardar la fila sirve para cerrar; si el backend la rechaza se pide en el paso 3
  const [rechazada, setRechazada] = useState(false);
  const conClave = !!claveInicial && !rechazada;
  const [mal, setMal] = useState<Record<string, string>>({});
  const quitaMal = (k: string) => setMal(({ [k]: _, ...resto }) => resto);
  const marca = (k: string) => ({ className: `prd-inp${mal[k] ? ' prd-mal' : ''}`, title: mal[k], 'aria-invalid': mal[k] ? true : undefined });
  const produce = fila.produciendo === true;
  // Fin y m² ya escritos en la fila: no se vuelven a pedir
  const completo = !!(finInicial && p1Inicial?.trim() && p2Inicial?.trim());
  const nombre = `${fila.codigo ?? `L${fila.linea}`} · ${fila.producto} ${fila.formato}`;
  const esNuevo = elige.startsWith('P:');
  const prodSel = esNuevo ? (catalogo?.productos ?? []).find((x) => String(x.id) === nv.producto) : undefined;
  const formatosOpc = (catalogo?.formatos ?? []).filter((x) => !prodSel?.formatos?.length || prodSel.formatos.includes(x.id));
  const ponerProducto = (id: string, nvBase = nv) => {
    const pr = (catalogo?.productos ?? []).find((x) => String(x.id) === id);
    const fs = (catalogo?.formatos ?? []).filter((x) => !pr?.formatos?.length || pr.formatos.includes(x.id));
    setNv({ ...nvBase, producto: id, formato: fs.length === 1 ? String(fs[0].id) : fs.some((x) => String(x.id) === nvBase.formato) ? nvBase.formato : '' });
  };
  const pn = (k: keyof typeof nv) => (ev: ChangeEvent<HTMLInputElement | HTMLSelectElement>) => { quitaMal(k); setNv({ ...nv, [k]: ev.target.value }); };
  const avanzar1 = () => {
    if (!elige) return setError('Elige el producto siguiente.');
    if (esNuevo) {
      const m: Record<string, string> = {};
      if (!nv.producto) m.producto = 'Elige el producto.';
      if (!nv.formato) m.formato = 'Elige el formato.';
      if (numOk(nv.m2) == null) m.m2 = 'm² debe ser un número de 0 o más.';
      if (numOk(nv.umbral) == null) m.umbral = 'El umbral debe ser un número de 0 o más.';
      setMal(m);
      if (m.producto || m.formato) return setError('Elige producto y formato.');
      if (m.m2 || m.umbral) return setError('m² y umbral deben ser números de 0 o más.');
    }
    setError('');
    if (!completo || !validar2()) return setPaso(2);
    alFinal();
  };
  const validar2 = () => {
    const m: Record<string, string> = {};
    if (!finF || Number.isNaN(new Date(finF).getTime())) m.fin = 'Escribe el fin real.';
    else if (fila.inicioReal && new Date(finF).getTime() - new Date(fila.inicioReal).getTime() < SEIS_HORAS) m.fin = 'El fin real debe ser al menos 6 horas después del inicio real.';
    if (numOk(p1) == null) m.p1 = 'Digita los m² de primera (0 o más).';
    if (numOk(p2) == null) m.p2 = 'Digita los m² de segunda (0 o más).';
    setMal(m); setError(Object.values(m)[0] ?? '');
    return Object.keys(m).length === 0;
  };
  const avanzar2 = () => {
    if (validar2()) alFinal();
  };
  const alFinal = () => { if (conClave) void confirmar(claveInicial ?? ''); else setPaso(3); };
  const confirmar = async (clave: string) => {
    if (env) return;
    if (!clave) return setError('Falta la clave.');
    const cuerpo: Record<string, unknown> = { m2_primera: numOk(p1), m2_segunda: numOk(p2), clave, instante: new Date(finF).toISOString() };
    let nota = '';
    if (esNuevo) {
      nota = `Agregado al cerrar ${fila.codigo ?? `L${fila.linea}`}`;
      Object.assign(cuerpo, { siguiente_modo: 'NUEVO', nuevo_producto_id: Number(nv.producto), nuevo_formato_id: Number(nv.formato), nuevo_m2: numOk(nv.m2), nuevo_umbral: numOk(nv.umbral), nota });
    } else if (sig[0] && String(sig[0].loteId) === elige) cuerpo.siguiente_modo = 'PROGRAMADO';
    else Object.assign(cuerpo, { siguiente_modo: 'OTRO', siguiente_lote_id: Number(elige) });
    setEnv(true); setError('');
    try { await accionLote(fila.loteId, 'FINALIZAR', nota, clave, cuerpo); onHecho(); }
    catch (e) {
      // Nada de lo digitado se borra; si el error no es de la clave, se vuelve a los datos para corregirlos
      const msg = e instanceof Error ? e.message : 'No se pudo cerrar el lote.';
      const esClave = /clave|contraseña/i.test(msg);
      if (esClave) setRechazada(true);
      setError(msg); setEnv(false); setPaso(esClave || (completo && !conClave) ? 3 : 2);
    }
  };
  const dis = paso === 1 ? 'Siguiente' : paso === 2 ? 'Siguiente' : 'Cerrar lote';
  return (
    <div className="prd-ov" role="dialog" aria-label="Cerrar lote">
      <div className="prd-md">
        {paso === 1 && (
          <>
            {produce && <div className="prd-md-amb" role="status">La línea está en producción en este momento</div>}
            <b>{produce ? '¿A qué producto corresponde lo que corre ahora?' : '¿Con qué producto sigue la línea?'}</b>
            <select className="prd-inp" aria-label="Producto siguiente" value={elige} onChange={(ev) => { const v = ev.target.value; setElige(v); setError(''); if (v.startsWith('P:')) ponerProducto(v.slice(2), { ...nv, formato: '' }); }}>
              {!elige && <option value="" />}
              {lotesProg.length > 0 && <optgroup label={`Lotes programados de L${fila.linea}`}>{lotesProg.map((l) => <option key={l.id} value={String(l.id)}>{l.txt}</option>)}</optgroup>}
              <optgroup label="Producto nuevo">{[...(catalogo?.productos ?? [])].sort((a, b) => a.nombre.localeCompare(b.nombre)).map((x) => <option key={x.id} value={`P:${x.id}`}>{x.nombre}</option>)}</optgroup>
            </select>
            {esNuevo && (
              <>
                <label>Producto<select {...marca('producto')} value={nv.producto} onChange={(ev) => { quitaMal('producto'); ponerProducto(ev.target.value); }} aria-label="Producto nuevo"><option value="" />{(catalogo?.productos ?? []).map((x) => <option key={x.id} value={String(x.id)}>{x.nombre}</option>)}</select></label>
                <label>Formato<select {...marca('formato')} value={nv.formato} onChange={pn('formato')} aria-label="Formato nuevo"><option value="" />{formatosOpc.map((x) => <option key={x.id} value={String(x.id)}>{x.nombre}</option>)}</select></label>
                <label>m²<input {...marca('m2')} value={nv.m2} onChange={pn('m2')} aria-label="m² nuevo" /></label>
                <label>Umbral %<input {...marca('umbral')} value={nv.umbral} onChange={pn('umbral')} aria-label="Umbral nuevo" /></label>
              </>
            )}
            {completo && <span className="prd-md-res">{nombre} · fin {finF.slice(8, 10)}/{finF.slice(5, 7)}/{finF.slice(0, 4)} {finF.slice(11, 16)} · 1.ª {p1} m² · 2.ª {p2} m²</span>}
          </>
        )}
        {paso === 2 && (
          <>
            <b>Antes debemos cerrar el producto que está corriendo</b>
            <span>{nombre}</span>
            <label title={mal.fin}>Fin real<FechaHora valor={finF} onCambio={(v) => { quitaMal('fin'); setError(''); setFinF(v); }} invalido={!!mal.fin} etiqueta="Fin real" /></label>
            <label>m² de primera<input {...marca('p1')} value={p1} onChange={(ev) => { quitaMal('p1'); setError(''); setP1(ev.target.value); }} aria-label="m² de primera" /></label>
            <label>m² de segunda<input {...marca('p2')} value={p2} onChange={(ev) => { quitaMal('p2'); setError(''); setP2(ev.target.value); }} aria-label="m² de segunda" /></label>
          </>
        )}
        {paso === 3 && (
          <label>Clave<input className="prd-inp" type="password" autoComplete="current-password" value={clave} onChange={(ev) => setClave(ev.target.value)} aria-label="Clave" autoFocus /></label>
        )}
        {error && <p className="prd-err" role="alert">{error}</p>}
        <div className="prd-md-pie">
          {paso < 3
            ? <button type="button" className="prd-ico" aria-label={dis} title="Guardar y continuar" disabled={env} onClick={paso === 1 ? avanzar1 : avanzar2}><IcoDisquete /></button>
            : <button type="button" className="prd-ico" aria-label="Cerrar lote" title="Cerrar lote" disabled={env} onClick={() => void confirmar(clave)}><IcoVerificar /></button>}
          <button type="button" className="prd-ico" aria-label="Descartar" title="Descartar" onClick={onCerrar}><IcoDescartar /></button>
        </div>
      </div>
    </div>
  );
}


/** Fecha y hora local para <input type="datetime-local"> */
const ahoraLocal = () => { const d = new Date(); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };
/** Hora ISO (UTC) → valor local de <input type="datetime-local"> */
const aLocal = (iso: string) => { const d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };
/** Duración mínima de un lote entre inicio y fin reales */
const SEIS_HORAS = 6 * 60 * 60 * 1000;
/** Último día de un mes 'AAAA-MM' */
const finDeMes = (m: string) => new Date(Date.UTC(Number(m.slice(0, 4)), Number(m.slice(5, 7)), 0)).toISOString().slice(0, 10);
/** El lote pasó de mes: con fin real, si terminó en otro mes; abierto, si el mes mostrado o el actual ya es posterior al de inicio */
const pasoDeMes = (ini: string, fin: string, mesVisto: string) => {
  const m = ini.slice(0, 7);
  return !!m && (fin ? fin.slice(0, 7) > m : mesVisto > m || ahoraLocal().slice(0, 7) > m);
};
const cerrada = (r: FilaPrograma) => r.estado === 'TERMINADO' || r.estado === 'CANCELADO';
/** Con signo: +1.300 / −700 / 0 */
const sg = (n: number) => (Math.round(n) > 0 ? `+${nm(n)}` : Math.round(n) < 0 ? `−${nm(n)}` : '0');

/** Celda con tooltip flotante (position:fixed calculado: no lo corta el overflow de la tabla ni empuja filas) */
function CeldaTip({ filas, total, children, etTotal = 'Total', firmar = false, cls = '' }: { filas: [ReactNode, number][]; total: number; children: ReactNode; etTotal?: string; firmar?: boolean; cls?: string }) {
  const f = (n: number) => (firmar ? sg(n) : nm(n));
  const [pos, setPos] = useState<{ x: number; y: number } | null>(null);
  const abrir = (ev: MouseEvent<HTMLTableCellElement>) => { const c = ev.currentTarget.getBoundingClientRect(); setPos({ x: c.right, y: c.top }); };
  return (
    <td className={`prd-r prd-tipc ${cls}`} onMouseEnter={abrir} onMouseLeave={() => setPos(null)}>
      {children}
      {pos && (
        <div className="prd-tip" role="tooltip" style={{ left: pos.x, top: pos.y }}>
          {filas.map(([k, v], i) => <div key={i} className="prd-tip-f"><span>{k}</span><span>{f(v)}</span></div>)}
          <div className="prd-tip-f prd-tip-t"><span>{etTotal}</span><span>{f(total)}</span></div>
        </div>
      )}
    </td>
  );
}

/** m² proyectados, m² reales y diferencia de una fila del progreso */
function CeldasM2({ r, ocultar = false }: { r: FilaPrograma; ocultar?: boolean }) {
  const base = r.m2Necesidad ?? r.m2Meta;
  // `ocultar`: el lote se cerró (o se cerrará) después del mes mostrado; sus m² reales se ven en ese otro mes
  const sinCierre = ocultar || (r.m2Primera == null && r.m2Segunda == null && r.m2Rotura == null);
  const p1 = r.m2Primera ?? 0, p2 = r.m2Segunda ?? 0, ro = r.m2Rotura ?? 0;
  const { proy, reales, brecha, pct } = calcM2(base, r.umbralPct ?? 0, sinCierre ? null : p1, sinCierre ? null : p2, sinCierre ? null : ro);
  // Brecha de 1.ª vs req. = volumen (real − proyectado) + calidad (2.ª y rotura presupuestadas − reales)
  const vol = reales == null || proy == null ? 0 : reales - proy;
  const cal = brecha == null ? 0 : brecha - vol;
  return (
    <>
      <td className="prd-r">{sinCierre ? '—' : nm(p1)}</td>
      {proy == null || base == null ? <td className="prd-r">—</td> : <CeldaTip filas={[['Producción', base], ['Umbral', proy - base]]} total={proy}>{nm(proy)}</CeldaTip>}
      {reales == null ? <td className="prd-r">—</td> : <CeldaTip filas={[[<>1<sup>a</sup></>, p1], [<>2<sup>a</sup></>, p2], ['Rotura', ro]]} total={reales}>{nm(reales)}</CeldaTip>}
      {pct == null || brecha == null ? <td className="prd-r">—</td>
        : <CeldaTip cls={pct < 0 ? 'prd-err' : 'prd-dif-ok'} firmar etTotal="1.ª vs req." filas={[['Volumen', vol], ['Calidad', cal]]} total={brecha}>
            {textoPct(pct)}</CeldaTip>}
    </>
  );
}

function IcoEstado({ estado }: { estado: string | null | undefined }) {
  if (estado === 'EN_PROCESO') return <span role="img" aria-label="En curso" title="En curso" className="prd-ie curso"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><path d="M4 2.5v11l9-5.5z" fill="currentColor" /></svg></span>;
  if (estado === 'TERMINADO' || estado === 'CANCELADO' || estado === 'DETENIDO') return <span role="img" aria-label="Finalizado" title="Finalizado" className="prd-ie fin"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><rect x="3.5" y="3.5" width="9" height="9" rx="1" fill="currentColor" /></svg></span>;
  if (estado === 'PROGRAMADO') return <span role="img" aria-label="Programado" title="Programado" className="prd-ie prog"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round"><circle cx="8" cy="8" r="6.5" /><path d="M8 4.5V8l2.5 1.5" /></svg></span>;
  return null;
}

/** Borrador de la fila en edición del progreso */
interface BorradorLote { loteId: number; ini: string; fin: string; p1: string; p2: string; umbral: string }
type CampoEd = Exclude<keyof BorradorLote, 'loteId'>;
function ProgramaMes({ R, mesVisto, linea, loteSel, onHecho, onRango }: { R: RespuestaProduccion; mesVisto: string | null; /** Filtro de lo que se dibuja (no de las reglas) */ linea: number | null; loteSel: number | null; onHecho: () => void; onRango?: (desde: string, hasta: string) => void }) {
  const puede = usePermisos().editar('PRODUCCION');
  const P = R.programa;
  /** Lote con el historial desplegado debajo de su fila */
  const [historial, setHistorial] = useState<number | null>(null);
  const ver = (r: FilaPrograma) => (linea == null || r.linea === linea) && (loteSel == null || r.loteId === loteSel);
  // Modo carga del marco superior: hoja con lápiz = «Cargar programa»; carpeta/chulo/disquete/borrador solo dentro del modo
  const archivo = useRef<HTMLInputElement>(null);
  const [modoCarga, setModoCarga] = useState(false);
  const [txtC, setTxtC] = useState('');
  const [cargaV, setCargaV] = useState<Carga | null>(null);
  const [filasV, setFilasV] = useState<FilaVer[]>([]);
  const [errC, setErrC] = useState('');
  const [leyendo, setLeyendo] = useState(false);
  const [arrastre, setArrastre] = useState(false);
  const [confG, setConfG] = useState(false);
  const [edC, setEdC] = useState<number | null>(null);
  const [borC, setBorC] = useState<FilaVer | null>(null);
  const inicioCarga = useRef(0);
  // El historial se cierra con Escape (salvo dentro de un diálogo) y cuando su fila deja de verse
  const historialVisible = !modoCarga && !!P?.filas.some((r) => r.loteId === historial && ver(r));
  useEffect(() => { if (historial != null && !historialVisible) setHistorial(null); }, [historial, historialVisible]);
  useEffect(() => {
    if (historial == null) return;
    const alTeclear = (e: globalThis.KeyboardEvent) => {
      if (e.key === 'Escape' && !(e.target as Element | null)?.closest?.('[role="dialog"]')) setHistorial(null);
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [historial]);
  const [pideClave, setPideClave] = useState(false);
  const salirCarga = () => { setPideClave(false); setModoCarga(false); setTxtC(''); setCargaV(null); setFilasV([]); setErrC(''); setArrastre(false); setConfG(false); setEdC(null); setBorC(null); };
  // Al verificar, el botón del mes pasa al mes del programa; si se descarta la carga, vuelve al que estaba
  const mesAntes = useRef<string | null>(null);
  const irMes = (m: string) => onRango?.(`${m}-01`, finDeMes(m));
  const mostrarMes = (m: string) => {
    if (!m || m === mesVisto) return;
    mesAntes.current ??= mesVisto;
    irMes(m);
  };
  const descartarCarga = () => {
    const m = mesAntes.current;
    mesAntes.current = null; salirCarga();
    if (m && m !== mesVisto) irMes(m);
  };
  const verificarC = async (texto: string) => {
    setErrC(''); setEdC(null); setBorC(null);
    try { const c = await validarPrograma(texto); setCargaV(c); const fs = c.filas.map(filaVerDe); setFilasV(fs); mostrarMes(mesDeFilas(fs)); } catch (e) { setCargaV(null); setFilasV([]); setErrC(e instanceof Error ? e.message : 'No se pudo leer el programa'); }
  };
  const agregarC = async (archivos: File[]) => {
    if (!archivos.length || cargaV) return;
    setErrC(''); setLeyendo(true);
    try {
      const textos = await Promise.all(archivos.map(leerArchivoPrograma));
      const t = unirProgramas([...(txtC.trim() ? [aTextoCanonico(txtC)] : []), ...textos]);
      setTxtC(t); setCargaV(null); setFilasV([]); setEdC(null); setBorC(null);
    } catch (e) { setErrC(e instanceof Error ? e.message : 'No se pudo leer el archivo'); } finally { setLeyendo(false); }
  };
  const aplicarFilaC = () => {
    if (edC == null || !borC) return;
    const t = textoDeFilas(filasV.map((f, i) => (i === edC ? borC : f)));
    setTxtC(t); void verificarC(t);
  };
  const guardarFilaC = () => {
    if (Date.now() - inicioCarga.current > GRACIA_MS) setPideClave(true);
    else aplicarFilaC();
  };
  const guardarPrograma = async (clave: string) => {
    setErrC(''); setLeyendo(true);
    try { const m = mesC; await cargarPrograma(aTextoCanonico(txtC), clave); mesAntes.current = null; salirCarga(); if (m) irMes(m); onHecho(); }
    finally { setLeyendo(false); }
  };
  // Guía de pasos: cargar programa → carpeta → verificar → guardar
  const puedeGuardar = modoCarga && !leyendo && !!cargaV && edC == null && cargaV.resumen.validas + cargaV.resumen.con_aviso > 0;
  const paso = !puede ? '' : !modoCarga ? 'cargar' : leyendo ? '' : !txtC.trim() ? 'archivo' : !cargaV ? 'verificar' : puedeGuardar && cargaV.resumen.rechazadas === 0 ? 'guardar' : '';
  const sig = (p: string) => (paso === p ? ' prd-sig' : '');
  const ponC = (k: keyof FilaVer) => (ev: ChangeEvent<HTMLInputElement | HTMLSelectElement>) => { const v = ev.target.value; setBorC((b) => (b ? { ...b, [k]: v } : b)); };
  const iconos = (
    <span className="prd-mi prd-mig">
      <button type="button" className={`prd-ico${sig('cargar')}${modoCarga ? ' prd-hecho' : ''}`} aria-label="Cargar programa" title="Cargar programa" disabled={!puede || modoCarga} onClick={() => { inicioCarga.current = Date.now(); setModoCarga(true); }}><IcoHojaLapiz /></button>
      <button type="button" className={`prd-ico${sig('archivo')}${cargaV ? ' prd-hecho' : ''}`} aria-label="Cargar archivo" title="Cargar archivo" disabled={!puede || !modoCarga || leyendo || !!cargaV} onClick={() => archivo.current?.click()}><IcoCargar /></button>
      <button type="button" className={`prd-ico${sig('verificar')}`} aria-label="Verificar programa" title="Verificar programa" disabled={!modoCarga || !txtC.trim() || leyendo} onClick={() => void verificarC(aTextoCanonico(txtC))}><IcoVerificar /></button>
      <button type="button" className={`prd-ico${sig('guardar')}`} aria-label="Guardar programa" title="Guardar programa" disabled={!puedeGuardar} onClick={() => setConfG(true)}><IcoDisquete /></button>
      <button type="button" className="prd-ico" aria-label="Limpiar" title="Limpiar" disabled={!modoCarga} onClick={descartarCarga}><IcoBorrar /></button>
      <input ref={archivo} type="file" multiple hidden accept=".xlsx,.docx,.csv,.txt" aria-label="Archivo del programa"
        onChange={(e) => { const fs = Array.from(e.target.files ?? []); e.target.value = ''; void agregarC(fs); }} />
    </span>
  );
  const [ini, setIni] = useState<FilaPrograma | null>(null);
  const [iniF, setIniF] = useState('');
  const [cierre, setCierre] = useState<{ fila: FilaPrograma; fin?: string; p1?: string; p2?: string; clave?: string; siguienteId?: number } | null>(null);
  // Relevo: lote que se quiere iniciar en una línea ocupada (se muestra junto al lote en curso)
  const [relevo, setRelevo] = useState<number | null>(null);
  const [errIni, setErrIni] = useState(''), [claveIni, setClaveIni] = useState('');
  // Guardado de una fila de abajo a la espera de la clave (una sola por guardado)
  const [porGuardar, setPorGuardar] = useState<{ r: FilaPrograma; umbral: number | null; inicio: string | null; cierreEd: { fila: FilaPrograma; fin: string; p1: string; p2: string } | null; relevo?: boolean } | null>(null);
  const [enviando, setEnviando] = useState(false);
  // Fila de abajo en edición (una sola)
  const [ed, setEd] = useState<BorradorLote | null>(null);
  const [errEd, setErrEd] = useState('');
  const [malEd, setMalEd] = useState<Partial<Record<CampoEd, string>>>({});
  const salirEd = () => { setEd(null); setErrEd(''); setMalEd({}); setRelevo(null); };
  const limpiaMal = (k: CampoEd) => { setErrEd(''); setMalEd((m) => ({ ...m, [k]: undefined })); };
  // 22/12: arriba el programa como se cargó (sin Umbral, Estado ni Acción); abajo el avance (sin m² req., m² reales ni Dif.)
  const encArriba = (conAcc: boolean, conHist = false) => (
    <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th title="Inicio programado">Inicio prog.</th><th title="Inicio real">Inicio real</th><th title="Fin programado">Fin prog.</th><th title="Fin real">Fin real</th><th className="prd-r" title="m² requeridos">m² req.</th><th className="prd-r" title="m² de primera">m² 1.ª</th><th className="prd-r" title="m² proyectados">m² proy.</th><th className="prd-r" title="m² reales">m² reales</th><th className="prd-r" title="Diferencia de primera frente a lo requerido">Dif.</th>{conAcc && <th className="prd-c prd-acc">Acción</th>}{conHist && <th className="prd-c prd-acc">Historial</th>}</tr></thead>
  );
  const encAbajo = (
    <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th title="Inicio real">Inicio real</th><th title="Fin real">Fin real</th><th className="prd-r" title="m² de primera">m² 1.ª</th><th className="prd-r" title="m² de segunda">m² 2.ª</th><th className="prd-r" title="Umbral (%)">Umbral</th><th className="prd-c">Estado</th>{puede && <th className="prd-c prd-acc">Acción</th>}</tr></thead>
  );
  const mesC = mesDeFilas(filasV);
  const vacia = <td />;
  const marcoCarga = (
    <div className="prd-marco" style={{ padding: '16px 12px 12px' }}>
      <span className="prd-mt">Programa producción{mesC ? ` ${mesNombre(mesC)}` : ''}</span>{iconos}
      <div className={`prd-lista prd-scroll${arrastre ? ' prd-arr' : ''}`}
        onDragOver={(e) => { if (e.dataTransfer.types.includes('Files')) { e.preventDefault(); if (!cargaV) setArrastre(true); } }}
        onDragLeave={() => setArrastre(false)}
        onDrop={(e) => { setArrastre(false); if (!e.dataTransfer.files.length) return; e.preventDefault(); void archivosDe(e.dataTransfer).then(agregarC); }}>
        {txtC && !cargaV && (
          <textarea className="prd-inp" style={{ width: '100%', height: '100%', boxSizing: 'border-box', fontFamily: 'var(--m)', resize: 'none', overflowY: 'auto', margin: 0 }} aria-label="Programa" value={txtC}
            onChange={(e) => { setTxtC(e.target.value); setCargaV(null); setFilasV([]); setEdC(null); setBorC(null); }} />
        )}
        {(!txtC || cargaV) && (
          <table className="prd-tabla prd-holgada" aria-label="Programa a cargar">
            {encArriba(true)}
            <tbody>
              {!txtC && <tr><td colSpan={13} className="prd-soltar">{leyendo ? 'Leyendo…' : 'Suelta aquí el archivo del programa'}</td></tr>}
              {filasV.slice(0, MAX_FILAS).map((f, i) => {
                const c = cargaV?.filas[i], e = edC === i && borC != null, v = e ? (borC as FilaVer) : f;
                return (
                  <tr key={c?.fila ?? i} className={(e ? 'prd-fed' : c ? CLASE_FILA[c.estado] : '') || undefined} title={!e && c?.mensaje ? c.mensaje : undefined}>
                    <td>{e ? (
                      <select className="prd-inp" aria-label="Línea" value={v.linea} onChange={ponC('linea')}>
                        {!LINEAS.some((n) => String(n) === v.linea) && <option value={v.linea}>{v.linea || '—'}</option>}
                        {LINEAS.map((n) => <option key={n} value={String(n)}>L{n}</option>)}
                      </select>
                    ) : (f.linea ? `L${f.linea}` : '')}</td>
                    <td>{e ? <input className="prd-inp" value={v.producto} onChange={ponC('producto')} aria-label="Producto" /> : f.producto}</td>
                    <td>{e ? <input className="prd-inp" value={v.formato} onChange={ponC('formato')} aria-label="Formato" /> : f.formato}</td>
                    {e ? <td><CampoFechaCarga original={f.desde} valor={v.desde} etiqueta="Inicio prog." onCambio={(x) => setBorC((y) => (y ? { ...y, desde: x } : y))} /></td> : <CeldaCarga v={f.desde} />}{vacia}
                    {e ? <td><CampoFechaCarga original={f.hasta} valor={v.hasta} etiqueta="Fin prog." onCambio={(x) => setBorC((y) => (y ? { ...y, hasta: x } : y))} /></td> : <CeldaCarga v={f.hasta} />}{vacia}
                    <td className="prd-r">{e ? <input className="prd-inp" value={v.m2} onChange={ponC('m2')} style={{ width: 50, textAlign: 'right' }} aria-label="m² requeridos" /> : f.m2}</td>
                    {vacia}{vacia}{vacia}{vacia}
                    <td className="prd-acc">
                      <button type="button" className={`prd-ico${e ? ' on' : ''}`} aria-label="Modificar fila" title="Modificar fila" aria-pressed={e} onClick={() => { if (e) { setEdC(null); setBorC(null); } else { setEdC(i); setBorC(f); } }}><IcoLapiz /></button>
                      <button type="button" className="prd-ico" aria-label="Guardar fila" title="Guardar fila" disabled={!e} onClick={guardarFilaC}><IcoDisquete /></button>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        )}
      </div>
      {errC && <p className="prd-err" role="alert">{errC}</p>}
    </div>
  );
  const confirmarGuardar = (
    <>
      {confG && <ConfirmarGuardado etiqueta="Confirmar guardado" boton="Continuar" onConfirmar={guardarPrograma} onCancelar={() => setConfG(false)} />}
      {pideClave && <DialogoClave titulo="Guardar fila" conNota={false} onCerrar={() => setPideClave(false)} onConfirmar={async (clave) => { await verificarClave(clave); setPideClave(false); aplicarFilaC(); }} />}
    </>
  );
  // Mientras se carga otro programa, el progreso queda vacío hasta que ese programa se guarde
  const progresoVacio = (
    <section className="prd-marco" style={{ padding: '16px 12px 12px' }}>
      <span className="prd-mt">Progreso producción{mesC ? ` ${mesNombre(mesC)}` : ''}</span>
      <div className="prd-lista prd-scroll"><table className="prd-tabla prd-holgada" aria-label="Progreso del mes">{encAbajo}<tbody /></table></div>
    </section>
  );
  if (modoCarga) return <div className="prd-pm">{marcoCarga}{confirmarGuardar}{progresoVacio}</div>;
  if (!P) return <><div className="prd-marco" style={{ padding: '16px 12px 12px' }}><span className="prd-mt">Programa producción</span>{iconos}<p className="prd-nota" role="status">Sin programa para el mes</p></div>{confirmarGuardar}</>;
  // Dentro de cada línea, los heredados van primero (orden estable)
  const filas = (P.filas.some((r) => mesOrigenDe(r))
    ? [...P.filas].sort((a, b) => a.linea - b.linea || Number(!mesOrigenDe(a)) - Number(!mesOrigenDe(b)))
    : P.filas).slice(0, MAX_FILAS);
  const mesTxt = mesNombre(P.mes);
  const iniDe = (r: FilaPrograma) => (r.inicioReal ? aLocal(r.inicioReal) : '');
  const cambiado = (r: FilaPrograma, b: BorradorLote) => b.ini !== iniDe(r) || b.umbral !== String(r.umbralPct ?? '') || !!(b.fin || b.p1 || b.p2);
  const editar = (r: FilaPrograma) => {
    if (ed?.loteId === r.loteId) return salirEd();
    setErrEd(''); setMalEd({}); setRelevo(null); setEd({ loteId: r.loteId, ini: iniDe(r), fin: '', p1: '', p2: '', umbral: String(r.umbralPct ?? '') });
  };
  const ponEd = (k: Exclude<keyof BorradorLote, 'loteId'>) => (ev: ChangeEvent<HTMLInputElement>) => { const v = ev.target.value; limpiaMal(k); setEd((b) => (b ? { ...b, [k]: v } : b)); };
  // Errores por campo de la fila en edición; no se borra nada de lo digitado
  const erroresEd = (r: FilaPrograma, b: BorradorLote) => {
    const m: Partial<Record<CampoEd, string>> = {};
    const fecha = (v: string) => new Date(v).getTime();
    if (b.umbral !== String(r.umbralPct ?? '') && numOk(b.umbral) == null) m.umbral = 'El umbral debe ser un número de 0 o más.';
    if (r.estado === 'EN_PROCESO' && r.inicioReal && !b.ini) m.ini = 'Escribe el inicio real.';
    else if (b.ini && Number.isNaN(fecha(b.ini))) m.ini = 'El inicio real no es válido.';
    if (b.p1.trim() && numOk(b.p1) == null) m.p1 = 'm² de primera debe ser un número de 0 o más.';
    if (b.p2.trim() && numOk(b.p2) == null) m.p2 = 'm² de segunda debe ser un número de 0 o más.';
    const cierreCampos = ['fin', 'p1', 'p2'] as const;
    if (cierreCampos.some((k) => b[k].trim())) for (const k of cierreCampos) if (!b[k].trim()) m[k] = 'Para cerrar faltan fin real y m² de primera y segunda.';
    if (b.fin) {
      const inicio = b.ini || r.inicioReal;
      if (Number.isNaN(fecha(b.fin))) m.fin = 'El fin real no es válido.';
      else if (inicio && fecha(b.fin) - fecha(inicio) < SEIS_HORAS) m.fin = 'El fin real debe ser al menos 6 horas después del inicio real.';
    }
    return m;
  };
  // Guardar: según lo llenado cambia el umbral, inicia o corrige el inicio y, con fin y m² completos, pasa al cierre
  const guardarEd = async (r: FilaPrograma) => {
    if (!ed || ed.loteId !== r.loteId || enviando) return;
    const mal = erroresEd(r, ed);
    const primero = Object.values(mal)[0];
    setMalEd(mal); setErrEd(primero ?? '');
    if (primero) return;
    const umbral = ed.umbral !== String(r.umbralPct ?? '') ? numOk(ed.umbral) : null;
    const inicio = ed.ini && ed.ini !== iniDe(r) ? new Date(ed.ini).toISOString() : null;
    const cierreEd = ed.fin ? { fila: inicio ? { ...r, inicioReal: inicio } : r, fin: ed.fin, p1: ed.p1, p2: ed.p2 } : null;
    if (umbral == null && !inicio) { if (cierreEd) setCierre(cierreEd); return; }
    // Línea ocupada: no se manda el inicio; lo digitado se queda y se ofrece el relevo (el umbral sí se guarda)
    if (inicio && r.estado === 'PROGRAMADO' && ocupanteDe(filas, r)) {
      if (umbral == null) return setRelevo(r.loteId);
      return setPorGuardar({ r, umbral, inicio: null, cierreEd: null, relevo: true });
    }
    setPorGuardar({ r, umbral, inicio, cierreEd });
  };
  const enviarEd = async (clave: string) => {
    if (!porGuardar || !P) return;
    // Clave mala: el error queda en el cuadro y no se guarda nada
    await verificarClave(clave);
    const { r, umbral, inicio, cierreEd, relevo: conRelevo } = porGuardar;
    setPorGuardar(null);
    setEnviando(true);
    let guardado = false;
    try {
      if (umbral != null) {
        await modificarPrograma((r as FilaHer).programaId ?? P.programaId, `Cambio de umbral del lote ${r.codigo ?? `L${r.linea}`}`, clave, [{ lote_id: r.loteId, umbral_pct: umbral }]);
        guardado = true;
        setEd((x) => (x ? { ...x, umbral: String(umbral) } : x));
      }
      if (inicio) {
        if (r.estado === 'PROGRAMADO') await accionLote(r.loteId, 'INICIAR', '', '', { clave, instante: inicio });
        else await corregirInicioReal(r.loteId, inicio, clave);
      }
      // Con cierre pendiente la fila sigue en edición hasta que el lote quede cerrado
      if (cierreEd) setCierre({ ...cierreEd, clave }); else if (conRelevo) setRelevo(r.loteId); else salirEd();
      onHecho();
    } catch (e) {
      const msg = e instanceof Error ? e.message : 'No se pudo guardar.';
      if (msg.includes(LINEA_OCUPADA) && ocupanteDe(filas, r)) setRelevo(r.loteId); else setErrEd(msg);
      if (guardado) onHecho();
    } finally { setEnviando(false); }
  };
  const abrirInicio = (r: FilaPrograma) => {
    if (ocupanteDe(filas, r)) return setRelevo(r.loteId);
    setRelevo(null); setIniF(ahoraLocal()); setErrIni(''); setClaveIni(''); setIni(r);
  };
  const iniciar = async () => {
    if (!ini || enviando) return;
    if (!iniF || Number.isNaN(new Date(iniF).getTime())) return setErrIni('Escribe el inicio real.');
    if (!claveIni) return setErrIni('Falta la clave.');
    setErrIni(''); setEnviando(true);
    try { await accionLote(ini.loteId, 'INICIAR', '', '', { clave: claveIni, instante: new Date(iniF).toISOString() }); setIni(null); onHecho(); }
    catch (e) {
      const msg = e instanceof Error ? e.message : 'No se pudo iniciar el lote.';
      if (msg.includes(LINEA_OCUPADA) && ocupanteDe(filas, ini)) { setRelevo(ini.loteId); setIni(null); }
      else { setErrIni(msg); setClaveIni(''); }
    }
    finally { setEnviando(false); }
  };
  // Abajo se modifica, se arranca y se cierra; arriba queda lo registrado
  const acciones = (r: FilaPrograma) => {
    const boton = (texto: string, icono: ReactNode, on: () => void, cls = '', off = false) => (
      <button type="button" className={`prd-ico${cls}`} aria-label={texto} title={texto} disabled={off} onClick={on}>{icono}</button>
    );
    const b = ed?.loteId === r.loteId ? ed : null;
    return (
      <td className="prd-acc">
        {b ? (
          <>
            {boton('Guardar', <IcoDisquete />, () => void guardarEd(r), cambiado(r, b) ? ' prd-sig' : '', !cambiado(r, b) || enviando)}
            {boton('Cancelar', <IcoDescartar />, salirEd, '', enviando)}
          </>
        ) : (
          <>
            {boton('Modificar', <IcoLapiz />, () => editar(r))}
            {r.estado === 'PROGRAMADO' && boton('Iniciar', <IcoLanzar />, () => abrirInicio(r), ' prd-go')}
            {r.estado === 'EN_PROCESO' && boton('Cerrar', <IcoDetener />, () => setCierre({ fila: r }), ' prd-st')}
          </>
        )}
      </td>
    );
  };
  // Arriba: inicio real apenas exista; fin real, m² reales y Dif. solo con el lote cerrado
  const tablaPrograma = (
    <div className={`prd-lista prd-scroll${historialVisible ? ' prd-hist-abierto' : ''}`}><table className="prd-tabla prd-holgada" aria-label="Programa del mes">
      {encArriba(false, true)}
      <tbody>
        {filas.filter(ver).map((r) => {
          const her = !!mesOrigenDe(r);
          // Sigue en un mes posterior: cerrado después del mes mostrado o, si es propio del mes, todavía abierto
          const despues = !!r.finReal && aLocal(r.finReal).slice(0, 7) > P.mes;
          const sigue = despues ? `→ ${mesCorto(aLocal(r.finReal as string))}`
            : !her && (r.estado === 'EN_PROCESO' || r.estado === 'DETENIDO') ? '→ en curso' : null;
          const fin = cerrada(r) && r.finReal ? aLocal(r.finReal) : '';
          const pasa = (!cerrada(r) || !!fin) && pasoDeMes(iniDe(r), fin, P.mes);
          const abierto = historial === r.loteId;
          return (
            <Fragment key={r.loteId}>
            <tr>
              <CeldaLinea r={r} /><CeldaProducto nombre={r.producto} /><td>{r.formato}</td>
              <CeldaFecha v={r.desde} /><CeldaFecha v={r.inicioReal} pasa={pasa} /><CeldaFecha v={r.hasta} />
              {sigue ? <td className={pasa && fin ? 'prd-fh prd-pasa' : 'prd-fh'}>{sigue}</td> : <CeldaFecha v={cerrada(r) ? r.finReal : null} pasa={pasa} />}
              <td className="prd-r">{fx(r.m2Necesidad ?? r.m2Meta)}</td>
              <CeldasM2 r={r} ocultar={!!sigue} />
              <td className="prd-c prd-acc"><button type="button" className={`prd-ico${abierto ? ' on' : ''}`} aria-label="Historial" title={abierto ? 'Cerrar historial' : 'Historial'} aria-expanded={abierto} onClick={() => setHistorial(abierto ? null : r.loteId)}><IcoHoja /></button></td>
            </tr>
            {abierto && <FilasHistorial key={r.loteId} fila={r} />}
            </Fragment>
          );
        })}
      </tbody>
    </table></div>
  );
  const m2c = (v: number | null | undefined) => <td className="prd-r">{v == null ? '—' : nm(v)}</td>;
  const abiertas = filas.filter((r) => !cerrada(r));
  const porIniciar = abiertas.find((r) => r.loteId === relevo && r.estado === 'PROGRAMADO');
  const enCurso = porIniciar && ocupanteDe(abiertas, porIniciar);
  // Con relevo, el lote en curso sube justo encima del que se quiere iniciar
  const orden = porIniciar && enCurso ? abiertas.filter((r) => r !== enCurso).flatMap((r) => (r === porIniciar ? [enCurso, r] : [r])) : abiertas;
  const claseRel = (r: FilaPrograma) => (!enCurso ? '' : r === enCurso ? 'prd-relevo prd-relevo-a' : r === porIniciar ? 'prd-relevo' : '');
  const tablaAvance = (
    <div className="prd-lista prd-scroll"><table className={`prd-tabla prd-holgada${enCurso ? ' prd-sep' : ''}`} aria-label="Progreso del mes">
      {encAbajo}
      <tbody>
        {orden.filter((r) => ver(r) || (!!enCurso && (r === enCurso || r === porIniciar))).map((r) => {
          const b = puede && ed?.loteId === r.loteId ? ed : null;
          const enProceso = r.estado === 'EN_PROCESO';
          const id = `L${r.linea} ${r.producto}`;
          const finVisto = b ? b.fin : r.finReal ? aLocal(r.finReal) : '';
          const pasa = pasoDeMes(b ? b.ini : iniDe(r), finVisto, P.mes);
          const num = (k: 'p1' | 'p2' | 'umbral', nombre: string, activo: boolean) => (
            <td className="prd-r"><input className={`prd-inp${malEd[k] ? ' prd-mal' : ''}`} title={malEd[k]} aria-invalid={malEd[k] ? true : undefined} inputMode="decimal" style={{ width: 60, textAlign: 'right' }} aria-label={`${nombre} ${id}`} disabled={!activo} value={b?.[k] ?? ''} onChange={ponEd(k)} /></td>
          );
          const fecha = (k: 'ini' | 'fin', nombre: string, activo: boolean) => (
            <td className={pasa ? 'prd-pasa' : undefined} title={malEd[k]}><FechaHora dosLineas etiqueta={`${nombre} ${id}`} disabled={!activo} invalido={!!malEd[k]} valor={b?.[k] ?? ''} inicioProg={r.desde} onCambio={(v) => { limpiaMal(k); setEd((x) => (x ? { ...x, [k]: v } : x)); }} /></td>
          );
          return (
            <Fragment key={r.loteId}>
              <tr className={[b ? 'prd-fed' : '', claseRel(r)].filter(Boolean).join(' ') || undefined}>
                <CeldaLinea r={r} /><CeldaProducto nombre={r.producto} /><td>{r.formato}</td>
                {b ? fecha('ini', 'Inicio real', enProceso || r.estado === 'PROGRAMADO') : <CeldaFecha v={r.inicioReal} pasa={pasa} />}
                {b ? fecha('fin', 'Fin real', enProceso) : <CeldaFecha v={r.finReal} pasa={pasa} />}
                {b ? num('p1', 'm² de primera', enProceso) : m2c(r.m2Primera)}
                {b ? num('p2', 'm² de segunda', enProceso) : m2c(r.m2Segunda)}
                {b ? num('umbral', 'Umbral', true) : <td className="prd-r">{fx(r.umbralPct)}</td>}
                <td className="prd-c"><IcoEstado estado={r.estado} /></td>
                {puede && acciones(r)}
              </tr>
              {b && errEd && <tr className={claseRel(r) ? 'prd-relevo' : undefined}><td colSpan={10} className="prd-err" role="alert">{errEd}</td></tr>}
              {r === porIniciar && enCurso && (
                <tr className="prd-relevo prd-relevo-z">
                  <td colSpan={puede ? 10 : 9}>
                    <div className="prd-relevo-pie">
                      <span className="prd-err" role="alert">L{r.linea} tiene en curso {enCurso.codigo ?? `L${enCurso.linea}`} ({mesCorto(mesOrigenDe(enCurso) ?? P.mes)}).</span>
                      <button type="button" className="prd-btn prd-pri" onClick={() => setCierre({ fila: enCurso, siguienteId: r.loteId })}>Cerrar y seguir</button>
                      <button type="button" className="prd-ico" aria-label="Cancelar relevo" title="Cancelar relevo" onClick={() => setRelevo(null)}><IcoDescartar /></button>
                    </div>
                  </td>
                </tr>
              )}
            </Fragment>
          );
        })}
      </tbody>
    </table></div>
  );
  return (
    <div className="prd-pm">
      <div className="prd-marco" style={{ padding: '16px 12px 12px' }}>
        <span className="prd-mt">Programa producción {mesTxt}</span>{iconos}
        {tablaPrograma}
      </div>
      {confirmarGuardar}
      <section className="prd-marco" style={{ padding: '16px 12px 12px' }}>
        <span className="prd-mt">Progreso producción {mesTxt}</span>
        {tablaAvance}
      </section>
      {ini && (
        <div className="prd-ov" role="dialog" aria-label={`Iniciar el lote ${ini.codigo ?? `L${ini.linea}`}`} onKeyDown={(e) => { if (e.key === 'Escape') setIni(null); }}>
          <div className="prd-md">
            <b>Iniciar el lote {ini.codigo ?? `L${ini.linea}`}</b>
            <label>Inicio real<FechaHora valor={iniF} onCambio={(v) => { setErrIni(''); setIniF(v); }} inicioProg={ini.desde} invalido={!!errIni && (!iniF || Number.isNaN(new Date(iniF).getTime()))} etiqueta="Inicio real" autoFocus /></label>
            <label>Clave<input className="prd-inp" type="password" autoComplete="current-password" value={claveIni} onChange={(ev) => { setErrIni(''); setClaveIni(ev.target.value); }} aria-label="Clave" /></label>
            {errIni && <p className="prd-err" role="alert">{errIni}</p>}
            <div className="prd-md-pie">
              <button type="button" className="prd-ico" aria-label="Iniciar" title="Iniciar" disabled={enviando} onClick={() => void iniciar()}><IcoVerificar /></button>
              <button type="button" className="prd-ico" aria-label="Descartar" title="Descartar" disabled={enviando} onClick={() => setIni(null)}><IcoDescartar /></button>
            </div>
          </div>
        </div>
      )}
      {porGuardar && <DialogoClave titulo="Guardar cambios" conNota={false} onCerrar={() => setPorGuardar(null)} onConfirmar={enviarEd} />}
      {cierre && <CierreProgreso siguienteId={cierre.siguienteId} claveInicial={cierre.clave} finInicial={cierre.fin} p1Inicial={cierre.p1} p2Inicial={cierre.p2} fila={cierre.fila} filas={filas} catalogo={R.catalogo} siguientesMes={R.siguientesMes} onCerrar={() => setCierre(null)} onHecho={() => { setCierre(null); salirEd(); onHecho(); }} />}
    </div>
  );
}

function Proceso({ id, periodo, cero, onCero, delMes }: { id: number; delMes?: { avance: number | null; avancePrevio?: number | null } | null; periodo: PeriodoUtc | null; cero: string | null; onCero?: (c: string, linea: number) => void }) {
  const est = useBackend(`prodlote|${id}|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchLote(id, periodo, s));
  const D = est.status === 'data' ? est.data : null;
  const svg = useMemo(() => (D ? procesoSvg(D) : ''), [D]);
  useMotores();
  if (est.status === 'error') return <p className="prd-aviso" role="alert">{est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}</p>;
  if (!D) return <p className="prd-aviso" role="status">Cargando el lote…</p>;
  const L = D.lote;
  // Avance al cierre del período (el mismo de la dona); si el lote viene de un mes anterior, también lo hecho solo en el período
  const av = delMes ? delMes.avance : L.avancePct, previo = delMes?.avancePrevio ?? 0;
  return (
    <div className="prd-marco" style={{ padding: 12, marginTop: 16 }} aria-label="Proceso del lote">
      <span className="prd-mt">Proceso del lote</span>
      <div className="prd-strip" style={{ marginBottom: 10 }}>
        <div><small>Lote</small><b>{L.codigo}</b></div>
        <div><small>Producto</small><b style={{ fontFamily: 'var(--f)', fontSize: 14 }}>{L.producto} {L.formato}</b></div>
        <div><small>Inicio → fin</small><b style={{ fontSize: 13 }}>{L.inicio ? formatearFechaHora(L.inicio) : '—'} → {L.estado === 'EN_PROCESO' ? 'en curso' : L.fin ? formatearFechaHora(L.fin) : '—'}</b></div>
        <div><small>Avance</small><b>{av == null ? '—' : `${av}%`}</b>{av != null && previo > 0 && <small>{av - previo}% en el período · {previo}% antes</small>}</div>
      </div>
      <div dangerouslySetInnerHTML={{ __html: svg }} />
      <table className="prd-tabla" aria-label="CEROS del lote">
        <thead><tr><th>CERO</th><th>Caja</th><th className="prd-r">kWh</th><th className="prd-r">Horas</th><th className="prd-r">Arranques</th></tr></thead>
        <tbody>
          {D.ceros.slice(0, MAX_FILAS).map((c) => (
            <tr key={c.cero} className={`prd-cerobtn ${cero === c.cero ? 'prd-sel' : ''}`} aria-selected={cero === c.cero} onClick={() => onCero?.(c.cero, L.linea)}>
              <td>{c.cero}{conM(c.cero)}</td><td>{c.caja ?? '—'}</td><td className="prd-r">{fx(c.kwh)}</td><td className="prd-r">{fx(c.horas, 1)}</td><td className="prd-r">{fx(c.arranques)}</td>
            </tr>
          ))}
          {!D.ceros.length && <tr><td colSpan={5} className="prd-f" style={{ color: 'var(--mute)' }}>Sin CEROS en el período.</td></tr>}
        </tbody>
      </table>
    </div>
  );
}

interface Props {
  datos: RespuestaProduccion | null;
  cargando?: boolean;
  onHecho?: () => void;
  /** Selección global */
  linea?: number | null;
  cero?: string | null;
  periodo?: PeriodoUtc | null;
  /** El momento de la línea elegida dice que estuvo activa en el período */
  momentoActiva?: boolean;
  onCero?: (cero: string, linea: number) => void;
  /** Lote elegido desde la flecha ▾ de la caja de su línea (la fila de esa línea es de ese lote); null = mes completo */
  loteSel?: number | null;
  /** Última respuesta sin lote elegido: de ella salen las listas de lotes (por defecto, `datos` si no hay lote elegido) */
  base?: RespuestaProduccion | null;
  /** Elegir un lote (null = salir del lote) */
  onLote?: (id: number | null) => void;
  /** Elegir línea desde la franja o el dibujo (null: todas, es la misma selección del árbol) */
  onLinea?: (linea: number | null) => void;
  /** Fechas elegidas en el calendario (día, rango o mes): cambian solo la fecha local de la pestaña */
  onRango?: (desde: string, hasta: string) => void;
}

/** Producción: reproducción fiel de la pestaña «05 · PRODUCCIÓN» del boceto C3 con datos de la API */
export function ProduccionVista({ datos, cargando = false, onHecho, linea = null, cero = null, periodo = null, momentoActiva = false, onCero, loteSel = null, base = null, onLote, onLinea, onRango }: Props) {
  const R = datos ?? VACIA;
  const [sub, setSub] = useState('editar');
  // Fila pulsada para el detalle; vale solo mientras no cambie el lote elegido (al elegir otro, manda el elegido)
  const [clicE, setClicE] = useState<{ id: number; sel: number | null } | null>(null);
  const clic = clicE && clicE.sel === loteSel ? clicE.id : null;
  const setClic = (id: number | null) => setClicE(id == null ? null : { id, sel: loteSel });
  const [cajaAb, setCajaAb] = useState<CajaAbierta | null>(null);
  const [rh, setRh] = useState(98.5);
  const raiz = useRef<HTMLDivElement>(null);
  const res = lineaResaltada(R, linea, cero);
  const loteDeRes = res ? R.flujo.filas.find((f) => f.linea === res)?.lote?.loteId ?? null : null;
  const loteId = clic ?? loteSel ?? loteDeRes;
  const flujo = useMemo(() => flujoHtml(R, { linea, cero, loteId, momentoActiva, rh }), [R, linea, cero, loteId, momentoActiva, rh]);
  const hecho = onHecho ?? (() => undefined);
  // La lista de la flecha se cierra con clic fuera y Escape (el Escape no llega a «limpiar» de PantallasPage); el calendario lo hace por su cuenta
  useCierraAfuera(cajaAb != null, () => setCajaAb(null), '[data-encaja],[data-lcaja]');
  useEffect(() => {
    if (!cajaAb) return;
    const c = () => setCajaAb(null);
    window.addEventListener('resize', c);
    return () => window.removeEventListener('resize', c);
  }, [cajaAb]);
  const cambiarSub = (k: string) => { setSub(k); setCajaAb(null); };
  const salirDelLote = () => { setCajaAb(null); setClic(null); onLote?.(null); };
  const alClic = (ev: MouseEvent<HTMLDivElement>) => {
    const t = ev.target as Element;
    const fl = t.closest?.('[data-lflecha]') as Element | null;
    const lc = t.closest?.('[data-lcaja]') as Element | null;
    if (lc && fl) {
      // Flecha ▾: abre (o cierra) la lista de lotes de la línea
      const n = Number(lc.getAttribute('data-lcaja'));
      const b = lc.getBoundingClientRect();
      setCajaAb((a) => (a?.n === n ? null : { n, left: Math.max(8, Math.min(b.left, window.innerWidth - 328)), minW: b.width, t: b.top, b: b.bottom }));
      return;
    }
    if (lc) {
      // Resto de la caja: con un lote elegido, vuelve al mes completo de la línea
      setCajaAb(null);
      if (loteSel != null) salirDelLote();
    }
    // Clic en una línea: queda elegida igual que en el árbol (y abajo su detalle). Con una línea ya elegida, el fondo de las filas cuenta como vacío
    const g = t.closest?.('[data-linea]') as HTMLElement | null;
    if (g?.dataset.linea && !(linea != null && t.closest('.prd-fondo'))) {
      const n = Number(g.dataset.linea);
      setClic(null);
      if (n !== linea) onLinea?.(n);
      return;
    }
    // Clic en una parte vacía del dibujo: vuelve a todas las líneas y sale del lote
    if (linea != null || loteSel != null || clic != null) { salirDelLote(); onLinea?.(null); }
  };
  const alTecla = (ev: KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = (ev.target as Element).closest('[data-lflecha],[data-lcaja]');
    if (!el) return;
    ev.preventDefault();
    el.dispatchEvent(new window.MouseEvent('click', { bubbles: true }));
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
  // Sin período global (pruebas aisladas) se toma el mes de la respuesta
  const ymAlt = datos?.desde ? diaCol(Date.parse(datos.desde)).slice(0, 7) : null;
  const fuente = base ?? (loteSel == null ? datos : null) ?? datos;
  const filaCaja = cajaAb ? (fuente?.flujo.filas.find((f) => f.linea === cajaAb.n) ?? null) : null;
  const lotesCaja = filaCaja?.lotesMes ?? [];
  // «Todos los lotes»: totales de la línea de la respuesta sin lote (si no existe, nulos)
  const filaTodos = cajaAb ? ((base ?? (loteSel == null ? datos : null))?.flujo.filas.find((f) => f.linea === cajaAb.n) ?? null) : null;
  // Con lote elegido el backend puede devolver el programa recortado: entonces manda el de la base
  const progBase = loteSel != null ? base?.programa : null;
  const Rp = progBase && progBase.filas.length > (R.programa?.filas.length ?? 0) ? { ...R, programa: progBase } : R;
  // Lotes del contenedor: los del flujo y los que solo están en el programa del mes
  const porId = new Map<number, LoteOpcion>();
  const nombreLote = (n: number, codigo: string | undefined, producto: string, formato: string) => `${linea == null ? `L${n} · ` : ''}${codigo ?? `L${n}`} · ${producto} ${formato}`;
  for (const f of fuente?.flujo.filas ?? []) for (const l of f.lotesMes ?? []) porId.set(l.loteId, { loteId: l.loteId, linea: f.linea, texto: nombreLote(f.linea, l.codigo, l.producto, l.formato) });
  for (const r of (base ?? datos)?.programa?.filas ?? []) if (!porId.has(r.loteId)) porId.set(r.loteId, { loteId: r.loteId, linea: r.linea, texto: nombreLote(r.linea, r.codigo, r.producto, r.formato) });
  const lotes = [...porId.values()].filter((l) => linea == null || l.linea === linea).sort((a, b) => a.linea - b.linea);
  return (
    <>
      <EnFranja>
        <div className="prdFranja frFila">
          <CajaLote periodo={periodo} ymAlt={ymAlt} linea={linea} lotes={lotes} loteSel={loteSel} onAbrir={() => setCajaAb(null)}
            onRango={(d, h) => { salirDelLote(); onRango?.(d, h); }}
            onLinea={(n) => { setCajaAb(null); setClic(null); onLinea?.(n); }}
            onLote={(id) => { if (id == null) salirDelLote(); else { setCajaAb(null); setClic(null); onLote?.(id); } }} />
          <div className="frSubs">
            {SUBS_PROD.map(([k, n]) => <button key={k} type="button" className={`frSub${sub === k ? ' on' : ''}`} onClick={() => cambiarSub(k)}>{n}</button>)}
          </div>
        </div>
      </EnFranja>
      <div ref={raiz} className="prd-raiz" data-testid="pestana-contenido">
        <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
        {cargando && !datos && <p className="prd-aviso" role="status">Cargando…</p>}
        {sub === 'flujo' && <div onClick={alClic} onKeyDown={alTecla} role="presentation" dangerouslySetInnerHTML={{ __html: flujo }} />}
        {sub === 'flujo' && loteId != null && <Proceso id={loteId} delMes={R.flujo.filas.flatMap((f) => f.lotesMes ?? []).find((l) => l.loteId === loteId) ?? null} periodo={periodo} cero={cero} onCero={onCero} />}
        {sub === 'cal' && <Calendario R={R} lineaSel={linea} />}
        {sub === 'editar' && <ProgramaMes R={Rp} mesVisto={periodo ? aLocal(periodo.desde).slice(0, 7) : R.programa?.mes ?? null} linea={linea} loteSel={loteSel} onHecho={hecho} onRango={onRango} />}
      </div>
      {sub === 'flujo' && cajaAb && (
        <ListaFlotante caja={cajaAb} etiqueta={`Lotes de la línea ${cajaAb.n}`} dep={lotesCaja.length}>
          <button type="button" role="menuitem" className={`enIt${loteSel == null ? ' x' : ''}`} onClick={() => { const n = cajaAb.n; salirDelLote(); if (n !== linea) onLinea?.(n); }}>
            <span>{loteSel == null ? '✓ ' : ''}Todos los lotes</span>
            <b>{fx(filaTodos?.m2Total)} m² · {fx(filaTodos?.kwh)} kWh</b>
          </button>
          {lotesCaja.map((l) => {
            const x = loteSel === l.loteId;
            return (
              <button key={l.loteId} type="button" role="menuitem" className={`enIt${x ? ' x' : ''}`} onClick={() => { setClic(null); onLote?.(l.loteId); setCajaAb(null); }}>
                <span>{x ? '✓ ' : ''}{l.codigo} · {l.producto} {l.formato}</span>
                <b>{fx(l.m2Total)} m² · {fx(l.kwh)} kWh</b>
              </button>
            );
          })}
          <div className="enIt enSin" role="menuitem" aria-disabled="true">
            <span>Sin lote · cambio de producto</span>
            <b>{fx(filaCaja?.sinLoteKwh)} kWh</b>
          </div>
        </ListaFlotante>
      )}
    </>
  );
}

/** Línea de un lote: por el flujo o, si solo está programado, por el programa */
const lineaDe = (R: RespuestaProduccion | null, id: number) =>
  R?.flujo.filas.find((f) => f.lotesMes?.some((l) => l.loteId === id))?.linea ?? R?.programa?.filas.find((r) => r.loteId === id)?.linea ?? null;

export function PantallaProduccion({ onRango }: { onRango?: (desde: string, hasta: string) => void } = {}) {
  const { seleccion, periodo, momento, elegirCero, irA } = useSeleccion();
  const [n, setN] = useState(0);
  // El lote elegido vale solo para el período en que se eligió: al cambiar de mes se sale del lote
  const clave = `${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`;
  const [elegido, setElegido] = useState<{ id: number; clave: string } | null>(null);
  const loteEf = elegido && elegido.clave === clave ? elegido.id : null;
  // Última respuesta sin lote: su clave es la del período COMPLETO (desde y hasta) y la recarga `n` con que se pidió
  const baseRef = useRef<{ clave: string; n: number; r: RespuestaProduccion } | null>(null);
  const fresca = baseRef.current?.clave === clave && baseRef.current.n === n;
  // Sin lote y con la base al día no se vuelve a pedir
  const est = useBackend(loteEf == null && fresca ? null : `prodvista|${clave}|${loteEf ?? ''}|${n}`, (s) => fetchProduccion(periodo, loteEf, s));
  // Tras guardar con un lote elegido la base queda vieja: se vuelve a pedir
  const estB = useBackend(loteEf != null && !fresca ? `prodbase|${clave}|${n}` : null, (s) => fetchProduccion(periodo, null, s));
  if (estB.status === 'data') baseRef.current = { clave, n, r: estB.data };
  const real = est.status === 'data' ? est.data : null;
  if (real && loteEf == null) baseRef.current = { clave, n, r: real };
  // Las listas de lotes salen de la base, solo si es del mismo período
  const base = baseRef.current?.clave === clave ? baseRef.current.r : null;
  // Con lote: mientras llega la real, una provisional hecha de la base; si la petición falla no se deja nada (sale el error)
  const datos = est.status === 'error' ? null : real ?? (loteEf == null ? base : base && loteEf != null ? respuestaProvisional(base, loteEf) ?? base : null);
  const lineaLote = loteEf != null ? lineaDe(base ?? datos, loteEf) : null;
  const salir = useCallback(() => setElegido(null), []);
  // Si en el árbol se elige otra línea distinta a la del lote, se sale del lote
  useEffect(() => { if (loteEf != null && seleccion.linea != null && lineaLote != null && lineaLote !== seleccion.linea) salir(); }, [loteEf, seleccion.linea, lineaLote, salir]);
  return (
    <>
      <ProduccionVista datos={datos} cargando={est.status === 'loading'} onHecho={() => setN((x) => x + 1)}
        linea={seleccion.linea} cero={seleccion.cero} periodo={periodo} momentoActiva={!!momento && momento.ceros.length > 0}
        onCero={(c, l) => elegirCero(c, { linea: l })}
        loteSel={loteEf} base={base}
        onLote={(id) => {
          if (id == null) { salir(); return; }
          setElegido({ id, clave });
          const l = lineaDe(base ?? datos, id);
          if (l != null && seleccion.linea !== l) irA({ linea: l });
        }}
        onLinea={(l) => { if (l == null || l !== lineaLote) salir(); irA({ linea: l }); }}
        onRango={(d, h) => { salir(); onRango?.(d, h); }} />
      {est.status === 'error' && (
        <p className="prd-aviso" role="alert" style={{ margin: '4px 12px' }}>
          {est.message} {est.reintentar && <BotonReintentar onClick={est.reintentar} />}
        </p>
      )}
    </>
  );
}
