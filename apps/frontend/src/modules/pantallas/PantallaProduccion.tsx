import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ChangeEvent, KeyboardEvent, MouseEvent, ReactNode } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import type { FilaLote, FilaPrograma, RespuestaProduccion } from '../../contracts/produccion';
import { formatearDiaMes, formatearFecha, formatearFechaHora, formatearHora } from '../../shared/hora/horaColombia';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import { DialogoClave } from '../consola/produccion/DialogoClave';
import { accionLote, cargarPrograma, corregirCierreLote, modificarPrograma, validarPrograma } from '../consola/produccion/produccion.service';
import type { Carga, CambioLotePrograma, FilaCarga } from '../consola/produccion/produccion.service';
import { Desplegable, ListaFlotante } from './desplegable';
import type { CajaAbierta } from './desplegable';
import { BotonFechas, fechasDe } from './BotonFechas';
import { diaCol } from './energia/datosEnergia';
import { EnFranja } from './franja';
import { DEFS_PLANTA } from './planta/plantaSvg';
import { MAX_FILAS, lineaResaltada, mesNombre, PENDIENTE, SUBS_PROD, fx, isoDia, respuestaProvisional } from './produccion/datosProd';
import { VentanaFlotante } from './produccion/VentanaFlotante';
import { aTextoCanonico, leerArchivoPrograma, unirProgramas } from './produccion/leerArchivoPrograma';
import { calendarioSvg, flujoHtml, procesoSvg } from './produccion/prodSvg';
import { fetchLote, fetchProduccion } from './produccion/prod.service';
import { SIN_PERMISO, usePermisos } from '../auth/permisos';
import { conM, useMotores } from './motores';
import { useSeleccion } from './seleccion';
import { useCierraAfuera } from './useCierraAfuera';
import './produccion/prod.css';

const VACIA: RespuestaProduccion = {
  desde: '', hasta: '', meses: [], flujo: { filas: [], m2Total: null, kwhTotal: null, kwhPorM2Prom: null, mesCerrado: false },
  calendario: { mes: '', diasMes: 0, tramos: [] }, lotes: [], programa: null, modificaciones: [],
};
const LINEAS = [1, 2, 3, 4, 5, 6];
const dis = { disabled: true, title: PENDIENTE } as const;
/** Botón que exige modificar Producción: con candado y el letrero único para quien solo mira */
const conCandado = { disabled: true, title: SIN_PERMISO } as const;
const num = (s: string): number => (s.trim() === '' || Number.isNaN(Number(s)) ? 0 : Number(s));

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
        <input className="prd-inp" type="date" aria-label="Desde" {...dis} /> → <input className="prd-inp" type="date" aria-label="Hasta" {...dis} />
        <button type="button" className="prd-btn prd-pri" {...(puede ? dis : conCandado)}>{puede ? '' : '🔒 '}Guardar periodo</button>
      </div>
    </>
  );
}

interface EdCierre { dig: string[]; fin: string }
const borCierre = (l: FilaLote): EdCierre => ({ dig: (l.digitado ?? [null, null, null]).map((x) => (x == null ? '' : String(x))), fin: isoDia(l.cerradoEn) });
const numONull = (s: string): number | null => (s.trim() === '' || Number.isNaN(Number(s)) ? null : Number(s));

const MES_ES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
/** «agosto», «ago y oct» (dos meses) u «otros meses» (más de dos) a partir de 'AAAA-MM' */
function etiquetaMeses(ms: string[]): string {
  const n = (m: string) => Number(m.slice(5, 7)) - 1;
  if (ms.length === 1) return MES_ES[n(ms[0])] ?? 'otro mes';
  if (ms.length === 2) return `${(MES_ES[n(ms[0])] ?? '').slice(0, 3)} y ${(MES_ES[n(ms[1])] ?? '').slice(0, 3)}`;
  return 'otros meses';
}

/** Recuadro de cierre: lote abierto → cerrar con m² digitados; lote cerrado → corregir (editable solo con `ed`) */
function CierreLote({ l, dig, setDig, onCerrar, ed, setEd }: { l: FilaLote; dig: string[]; setDig: (v: string[]) => void; onCerrar: () => void; ed?: EdCierre | null; setEd?: (v: EdCierre) => void }) {
  const cerrado = l.version != null;
  const dg = l.digitado ?? [null, null, null];
  const cruza = (l.trasladoMeses ?? []).length > 0;
  const cas = (n: string, v: string | number, unidad: string, extra: { onChange?: (s: string) => void; off?: boolean; texto?: boolean }) => (
    <label key={n}>{n}<span className="prd-un">
      <input className="prd-inp" type={extra.texto ? 'text' : 'number'} style={{ textAlign: 'right' }} value={v} aria-label={n} readOnly={!extra.onChange} tabIndex={extra.onChange ? undefined : -1} disabled={extra.off}
        title={extra.off ? PENDIENTE : undefined} onChange={(e) => extra.onChange?.(e.target.value)} />
      <span className="prd-mk" aria-hidden="true">{unidad}</span>
    </span></label>
  );
  const nom = ['primera', 'segunda', 'rotura'];
  const editable = cerrado && ed != null && setEd != null;
  return (
    <section className="prd-marco" style={{ padding: '16px 12px 12px', margin: '10px 0' }}>
      <span className="prd-mt">Cierre del lote {l.codigo} · L{l.linea}</span>
      <div className="prd-frm-fila">
        {cas('Censados (m²)', l.censado ?? l.m2Censados ?? '', 'm²', {})}
        {nom.map((n, k) => cerrado
          ? (editable ? cas(`Digitados · ${n}`, ed.dig[k], 'm²', { onChange: (s) => setEd({ ...ed, dig: ed.dig.map((x, j) => (j === k ? s : x)) }) }) : cas(`Digitados · ${n}`, dg[k] ?? '', 'm²', {}))
          : cas(`Digitados · ${n}`, dig[k], 'm²', { onChange: (s) => setDig(dig.map((x, j) => (j === k ? s : x))) }))}
        {cruza && cas(`kWh de ${etiquetaMeses(l.trasladoMeses)}`, l.kwhTraslado == null ? '' : fx(l.kwhTraslado), 'kWh', { texto: true })}
        <label>kWh de CEROS<span className="prd-un"><input className="prd-inp" value={l.kwhCeros == null ? 'al cerrar' : fx(l.kwhCeros)} readOnly style={{ textAlign: 'right' }} aria-label="kWh de CEROS" /><span className="prd-mk" aria-hidden="true">kWh</span></span></label>
        {editable
          ? <label>Fecha fin<input className="prd-inp" type="date" aria-label="Fecha fin" value={ed.fin} readOnly title="La fecha de fin de un lote terminado no se corrige" /></label>
          : <label>Fecha fin<input className="prd-inp" type="date" aria-label="Fecha fin" value={isoDia(l.cerradoEn)} readOnly {...(cerrado ? {} : dis)} /></label>}
      </div>
      <div className="prd-row" style={{ marginTop: 10 }}>
        {!cerrado && <button type="button" className="prd-btn prd-pri" onClick={onCerrar}>Cerrar lote</button>}
        <span className="prd-nota" style={{ margin: 0 }}>{cerrado ? 'Cada corrección guarda una versión nueva; la anterior queda consultable.' : 'Calidades que no se digiten quedan en NULL.'}</span>
      </div>
    </section>
  );
}

function Lotes({ R, onHecho, lineaSel = null, onLineaSel }: { R: RespuestaProduccion; onHecho: () => void; lineaSel?: number | null; onLineaSel?: (n: number | null) => void }) {
  const puede = usePermisos().editar('PRODUCCION');
  const [abiertos, setAbiertos] = useState<Record<number, boolean>>({});
  const [digs, setDigs] = useState<Record<number, string[]>>({});
  const [dialogo, setDialogo] = useState<FilaLote | null>(null);
  // Corrección de un cierre: una sola fila en edición a la vez
  const [edId, setEdId] = useState<number | null>(null);
  const [bor, setBor] = useState<EdCierre | null>(null);
  const [dlgG, setDlgG] = useState(false);
  const lotes = R.lotes.filter((l) => lineaSel == null || l.linea === lineaSel).slice(0, MAX_FILAS);
  const lineasDatos = [...new Set(R.lotes.map((l) => l.linea))].sort((a, b) => a - b);
  const digDe = (l: FilaLote) => digs[l.loteId] ?? ['0', '0', '0'];
  const filaEd = edId != null ? R.lotes.find((x) => x.loteId === edId) ?? null : null;
  const orig = filaEd ? borCierre(filaEd) : null;
  const cambio = !!(orig && bor && (bor.dig.some((x, k) => x !== orig.dig[k])));
  const alLapiz = (l: FilaLote) => {
    if (edId === l.loteId) { setEdId(null); setBor(null); return; }
    setEdId(l.loteId); setBor(borCierre(l));
  };
  return (
    <>
      <div className="prd-lista prd-scroll">
        <table className="prd-tabla">
          <thead><tr><th>Lote</th><th>{onLineaSel ? (
            <select className="prd-inp prd-selth" aria-label="Línea" value={lineaSel ?? ''} onChange={(e) => onLineaSel(e.target.value === '' ? null : Number(e.target.value))}>
              <option value="">Línea: todas</option>
              {lineasDatos.map((n) => <option key={n} value={n}>Línea {n}</option>)}
            </select>
          ) : 'Línea'}</th><th>Producto</th><th>Estado</th><th className="prd-r">m² censados</th><th className="prd-r">m² digitados</th><th>Versión del cierre</th><th>Código · tentativa</th><th>Acción</th></tr></thead>
          <tbody>
            {lotes.map((l) => {
              const cerrado = l.version != null;
              return [
                <tr key={l.loteId} className={edId === l.loteId ? 'prd-fed' : undefined}>
                  <td>{l.codigo}</td><td>L{l.linea}</td><td className="prd-f">{l.producto} {l.formato}</td><td>{l.estado}</td>
                  <td className="prd-r">{fx(l.m2Censados)}</td><td className="prd-r">{fx(l.m2Digitados)}</td>
                  <td>{l.version == null ? '—' : `v${l.version}${l.corrigeMotivo ? ` · ${l.corrigeMotivo}` : ''}`}</td>
                  <td className="prd-f" style={{ color: 'var(--mute)' }}>{l.codigo} · tent. {l.finTentativo ? formatearDiaMes(l.finTentativo) : '—'}</td>
                  <td className="prd-acc">{cerrado ? (
                    <>
                      <button type="button" className={`prd-ico${edId === l.loteId ? ' on' : ''}`} aria-label="Modificar cierre" aria-pressed={edId === l.loteId} {...(puede ? { title: 'Modificar cierre' } : conCandado)} onClick={() => alLapiz(l)}><IcoLapiz /></button>
                      <button type="button" className="prd-ico" aria-label="Guardar cierre" {...(puede ? { title: 'Guardar cierre', disabled: edId !== l.loteId || !cambio } : conCandado)} onClick={() => setDlgG(true)}><IcoDisquete /></button>
                    </>
                  ) : (
                    <button type="button" className="prd-btn" {...(puede ? { disabled: l.tramoAbiertoId == null, title: l.tramoAbiertoId == null ? 'Sin tramo abierto' : undefined } : conCandado)}
                      onClick={() => setAbiertos({ ...abiertos, [l.loteId]: !abiertos[l.loteId] })}>{puede ? '' : '🔒 '}Cerrar lote…</button>
                  )}</td>
                </tr>,
                cerrado
                  ? (edId === l.loteId && bor ? <tr key={`c${l.loteId}`}><td colSpan={9}><CierreLote l={l} dig={digDe(l)} setDig={() => {}} onCerrar={() => {}} ed={bor} setEd={setBor} /></td></tr> : null)
                  : (abiertos[l.loteId] ? <tr key={`c${l.loteId}`}><td colSpan={9}><CierreLote l={l} dig={digDe(l)} setDig={(v) => setDigs({ ...digs, [l.loteId]: v })} onCerrar={() => setDialogo(l)} /></td></tr> : null),
              ];
            })}
            {!lotes.length && <tr><td colSpan={9} className="prd-f" style={{ color: 'var(--mute)' }}>Sin lotes en el período.</td></tr>}
          </tbody>
        </table>
      </div>
      {dlgG && filaEd && bor && cambio && (
        <DialogoClave titulo={`Corregir el cierre del lote ${filaEd.codigo}`} textoBoton="Guardar"
          onCerrar={() => setDlgG(false)}
          onConfirmar={async (clave, nota) => {
            await corregirCierreLote(filaEd.loteId, {
              digitadoPrimera: numONull(bor.dig[0]), digitadoSegunda: numONull(bor.dig[1]), digitadoRotura: numONull(bor.dig[2]),
              finReal: null, // el SP no corrige el fin de un lote TERMINADO
            }, nota, clave);
            setDlgG(false); setEdId(null); setBor(null);
            onHecho();
          }} />
      )}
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

/** Fila de la tabla de verificación, en texto tal como irá al backend */
interface FilaVer { linea: string; producto: string; formato: string; desde: string; hasta: string; m2: string }
const ENC_PROG = 'Producto\tFormato\tLínea\tInicio\tFin\tm²';
/** Fila con problema: rojo si se rechazó, ámbar si tiene aviso; el motivo va en el title de la fila. */
const CLASE_FILA: Record<FilaCarga['estado'], string> = { VALIDA: '', AVISO: 'prd-faviso', RECHAZADA: 'prd-frech' };
const esDia = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v);
/** Mes que más se repite en «Desde» (aaaa-mm-dd o dd/mm/aaaa), como 'AAAA-MM'; '' si ninguna fecha se entiende. */
function mesDeFilas(fs: FilaVer[]): string {
  const n = new Map<string, number>();
  for (const { desde } of fs) {
    const m = /^(\d{4})-(\d{2})-\d{2}$/.exec(desde) ?? /^\d{1,2}\/(\d{1,2})\/(\d{4})$/.exec(desde);
    if (!m) continue;
    const k = m[1].length === 4 ? `${m[1]}-${m[2]}` : `${m[2]}-${m[1].padStart(2, '0')}`;
    n.set(k, (n.get(k) ?? 0) + 1);
  }
  return [...n].sort((a, b) => b[1] - a[1])[0]?.[0] ?? '';
}
const filaVerDe = (f: FilaCarga): FilaVer => ({
  linea: (f.linea_txt ?? '').replace(/\D/g, ''), producto: f.producto ?? '', formato: f.formato ?? '',
  desde: f.inicio ? f.inicio.slice(0, 10) : f.inicio_txt ?? '', hasta: f.fin ? f.fin.slice(0, 10) : f.fin_txt ?? '',
  m2: f.m2_txt ?? (f.m2 == null ? '' : String(f.m2).replace('.', ',')),
});
/** El procedimiento lee fechas dd/mm/aaaa (estilo 103) y la coma como decimal */
const diaDmy = (v: string) => (esDia(v) ? `${v.slice(8, 10)}/${v.slice(5, 7)}/${v.slice(0, 4)}` : v);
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

function Pegar({ onHecho }: { onHecho: () => void }) {
  const [txt, setTxt] = useState('');
  const [carga, setCarga] = useState<Carga | null>(null);
  const [filas, setFilas] = useState<FilaVer[]>([]);
  const [ed, setEd] = useState<number | null>(null);
  const [bor, setBor] = useState<FilaVer | null>(null);
  const [error, setError] = useState('');
  const [leyendo, setLeyendo] = useState(false);
  const [dialogo, setDialogo] = useState(false);
  const selector = useRef<HTMLInputElement>(null);
  const verificar = async (texto: string) => {
    setError(''); setEd(null); setBor(null);
    try { const c = await validarPrograma(texto); setCarga(c); setFilas(c.filas.map(filaVerDe)); } catch (e) { setCarga(null); setFilas([]); setError(e instanceof Error ? e.message : 'No se pudo leer el programa'); }
  };
  const agregar = async (archivos: File[]) => {
    if (!archivos.length) return;
    setError(''); setLeyendo(true);
    try {
      const textos = await Promise.all(archivos.map(leerArchivoPrograma));
      setTxt((t) => unirProgramas([...(t.trim() ? [aTextoCanonico(t)] : []), ...textos]));
      setCarga(null); setFilas([]);
    } catch (e) { setError(e instanceof Error ? e.message : 'No se pudo leer el archivo'); } finally { setLeyendo(false); }
  };
  const guardarFila = () => {
    if (ed == null || !bor) return;
    const t = textoDeFilas(filas.map((f, i) => (i === ed ? bor : f)));
    setTxt(t); void verificar(t);
  };
  const pon = (k: keyof FilaVer) => (ev: ChangeEvent<HTMLInputElement | HTMLSelectElement>) => { const v = ev.target.value; setBor((b) => (b ? { ...b, [k]: v } : b)); };
  // Solo las filas se desplazan: la lista llena el alto que queda en la ventana (márgenes debajo ≈ 40 px).
  const lista = useRef<HTMLDivElement>(null);
  const [altoLista, setAltoLista] = useState<number>();
  useLayoutEffect(() => {
    const medir = () => { const el = lista.current; if (el) setAltoLista(Math.max(160, window.innerHeight - el.getBoundingClientRect().top - 40)); };
    medir(); window.addEventListener('resize', medir);
    return () => window.removeEventListener('resize', medir);
  }, [carga, error]);
  const mes = mesDeFilas(filas);
  return (
    <>
      <div className="prd-marco" style={{ padding: '18px 14px 14px' }}>
        <span className="prd-mt">Pegar programa (.xlsx · .docx · .csv · .txt)</span>
        <div className="prd-pg">
        <span className="prd-pgi">
          <button type="button" className="prd-ico" aria-label="Cargar archivo" title="Cargar archivo" disabled={leyendo} onClick={() => selector.current?.click()}><IcoCargar /></button>
          <button type="button" className="prd-ico" aria-label="Verificar programa" title="Verificar programa" disabled={!txt.trim() || leyendo} onClick={() => void verificar(aTextoCanonico(txt))}><IcoVerificar /></button>
          <button type="button" className="prd-ico" aria-label="Limpiar" title="Limpiar" disabled={(!txt.trim() && !carga && !error) || leyendo} onClick={() => { setTxt(''); setCarga(null); setFilas([]); setEd(null); setBor(null); setError(''); }}><IcoBorrar /></button>
        </span>
        {!txt && <span className="prd-pgt" aria-hidden="true">Pega aquí (Ctrl+V) o suelta el archivo</span>}
        <textarea className="prd-inp" rows={7} style={{ width: '100%', fontFamily: 'var(--m)', resize: 'none', overflowY: 'auto', paddingTop: 40 }} aria-label="Programa" value={txt}
          onChange={(e) => setTxt(e.target.value)}
          onDragOver={(e) => { if (e.dataTransfer.types.includes('Files')) e.preventDefault(); }}
          onDrop={(e) => { if (!e.dataTransfer.files.length) return; e.preventDefault(); void archivosDe(e.dataTransfer).then(agregar); }}
          onPaste={(e) => { if (!e.clipboardData.files.length) return; e.preventDefault(); void agregar(Array.from(e.clipboardData.files)); }} />
        </div>
        <input ref={selector} type="file" multiple hidden accept=".xlsx,.docx,.csv,.txt" aria-label="Archivo del programa"
          onChange={(e) => { const fs = Array.from(e.target.files ?? []); e.target.value = ''; void agregar(fs); }} />
        {error && <p className="prd-err" role="alert">{error}</p>}
      </div>
      {carga && (
        <>
          <div className="prd-marco" style={{ padding: '18px 12px 12px', marginTop: 20 }}>
            <span className="prd-mt">Verificación del programa{mes ? ` · ${mesNombre(mes)}` : ''}</span>
            <span className="prd-mi">
              <button type="button" className="prd-ico" aria-label="Lanzar programa" title="Lanzar programa" disabled={carga.resumen.validas + carga.resumen.con_aviso === 0} onClick={() => setDialogo(true)}><IcoLanzar /></button>
              <button type="button" className="prd-ico" aria-label="Descartar programa" title="Descartar programa" onClick={() => { setCarga(null); setFilas([]); setTxt(''); }}><IcoDescartar /></button>
            </span>
            <div ref={lista} className="prd-lista prd-scroll" style={altoLista ? { maxHeight: altoLista } : undefined}><table className="prd-tabla" aria-label="Filas leídas">
              <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th>Desde</th><th>Hasta</th><th className="prd-r">m² meta</th><th>Acción</th></tr></thead>
              <tbody>
                {filas.slice(0, MAX_FILAS).map((f, i) => {
                  const e = ed === i && bor != null, v = e ? (bor as FilaVer) : f, c = carga.filas[i];
                  return (
                    <tr key={c?.fila ?? i} className={(e ? 'prd-fed' : c ? CLASE_FILA[c.estado] : '') || undefined} title={!e && c?.mensaje ? c.mensaje : undefined}>
                      <td><select className="prd-inp" disabled={!e} aria-label="Línea" value={v.linea} onChange={pon('linea')}>
                        {!LINEAS.some((n) => String(n) === v.linea) && <option value={v.linea}>{v.linea || '—'}</option>}
                        {LINEAS.map((n) => <option key={n} value={String(n)}>L{n}</option>)}
                      </select></td>
                      <td><input className="prd-inp" readOnly={!e} value={v.producto} onChange={pon('producto')} aria-label="Producto" /></td>
                      <td><input className="prd-inp" readOnly={!e} value={v.formato} onChange={pon('formato')} aria-label="Formato" /></td>
                      <td><input className="prd-inp" type={esDia(v.desde) ? 'date' : 'text'} readOnly={!e} value={v.desde} onChange={pon('desde')} aria-label="Desde" /></td>
                      <td><input className="prd-inp" type={esDia(v.hasta) ? 'date' : 'text'} readOnly={!e} value={v.hasta} onChange={pon('hasta')} aria-label="Hasta" /></td>
                      <td><input className="prd-inp" readOnly={!e} value={v.m2} onChange={pon('m2')} style={{ textAlign: 'right' }} aria-label="m² meta" /></td>
                      <td className="prd-acc">
                        <button type="button" className={`prd-ico${e ? ' on' : ''}`} aria-label="Modificar fila" title="Modificar fila" aria-pressed={e} onClick={() => { if (e) { setEd(null); setBor(null); } else { setEd(i); setBor(f); } }}><IcoLapiz /></button>
                        <button type="button" className="prd-ico" aria-label="Guardar fila" title="Guardar fila" disabled={!e} onClick={guardarFila}><IcoDisquete /></button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table></div>
          </div>
        </>
      )}
      {dialogo && (
        <DialogoClave titulo="Lanzar el programa" textoBoton="Lanzar programa" onCerrar={() => setDialogo(false)}
          onConfirmar={async (clave) => { await cargarPrograma(aTextoCanonico(txt), clave); setDialogo(false); setCarga(null); setFilas([]); setTxt(''); setEd(null); setBor(null); setError(''); onHecho(); }} />
      )}
    </>
  );
}

interface Borrador { linea: string; producto: string; formato: string; desde: string; hasta: string; m2Meta: string; m2Nec: string; umbral: string }
const txt = (v: number | null): string => (v == null ? '' : String(v));
const borradorDe = (r: FilaPrograma): Borrador => ({ linea: String(r.linea), producto: r.producto, formato: r.formato, desde: isoDia(r.desde), hasta: isoDia(r.hasta), m2Meta: txt(r.m2Meta), m2Nec: txt(r.m2Necesidad ?? r.m2Meta), umbral: txt(r.umbralPct) });
/** Solo los campos que cambiaron de esa fila (null si nada cambió) */
/** Cambia solo el día y conserva la hora original (UTC, 'AAAA-MM-DDTHH:MM:SS' como lo lee el procedimiento) */
function moverDia(original: string, diaAntes: string, diaNuevo: string): string {
  const dias = Math.round((Date.parse(`${diaNuevo}T00:00:00Z`) - Date.parse(`${diaAntes}T00:00:00Z`)) / 86400000);
  return new Date(Date.parse(original) + dias * 86400000).toISOString().slice(0, 19);
}
function cambiosDe(r: FilaPrograma, b: Borrador): CambioLotePrograma | null {
  const o = borradorDe(r), c: CambioLotePrograma = { lote_id: r.loteId };
  let n = 0;
  if (b.m2Nec !== o.m2Nec) { c.m2_necesidad = num(b.m2Nec); n++; }
  if (b.umbral !== o.umbral) { c.umbral_pct = num(b.umbral); n++; }
  return n ? c : null;
}
const IcoLapiz = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 14l1-4 8-8 3 3-8 8-4 1z" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;
const ico = (d: string) => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d={d} fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round" /></svg>;
const IcoCargar = () => ico('M2 6V3h4l1.5 1.5H14V13H2z M8 11.5V7 M6 9l2-2 2 2');
const IcoVerificar = () => ico('M3 8.5l3 3 7-7');
const IcoBorrar = () => ico('M6.5 13.5 2.5 9.5 9 3l4.5 4.5-6 6z M5 7l4.5 4.5 M6.5 13.5H14');
const IcoLanzar = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M4.5 2.5v11L13 8z" fill="currentColor" /></svg>;
const IcoDetener = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><rect x="3.5" y="3.5" width="9" height="9" fill="currentColor" /></svg>;
const IcoDescartar = () => ico('M4 4l8 8 M12 4l-8 8');
const IcoDisquete = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 2h9l3 3v9H2z M5 2v4h6V2 M5 14v-5h6v5" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;

const periodoMes = (ym: string): PeriodoUtc => {
  const [a, m] = ym.split('-').map(Number), sig = new Date(Date.UTC(a, m, 1)).toISOString().slice(0, 7);
  return { desde: `${ym}-01T05:00:00Z`, hasta: `${sig}-01T05:00:00Z` };
};
const sumarMes = (ym: string, d: number) => { const [a, m] = ym.split('-').map(Number); return new Date(Date.UTC(a, m - 1 + d, 1)).toISOString().slice(0, 7); };

const numOk = (s: string): number | null => { const v = s.trim().replace(',', '.'); return v !== '' && Number.isFinite(Number(v)) && Number(v) >= 0 ? Number(v) : null; };

/** Cierre del lote en curso por pasos: 1 siguiente producto · 2 m² de primera y segunda · 3 clave */
function CierreProgreso({ fila, filas, catalogo, siguientesMes, onCerrar, onHecho }: { fila: FilaPrograma; filas: FilaPrograma[]; catalogo?: RespuestaProduccion['catalogo']; siguientesMes?: RespuestaProduccion['siguientesMes']; onCerrar: () => void; onHecho: () => void }) {
  const sig = filas.filter((f) => f.linea === fila.linea && f.estado === 'PROGRAMADO').sort((a, b) => a.desde.localeCompare(b.desde));
  const [paso, setPaso] = useState(1);
  const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  const lotesMes = sig.map((f) => ({ id: f.loteId, txt: `${f.codigo ?? `L${f.linea}`} · ${f.producto} ${f.formato}` }));
  const lotesSig = (siguientesMes ?? []).filter((f) => f.linea === fila.linea).sort((a, b) => a.desde.localeCompare(b.desde))
    .map((f) => ({ id: f.loteId, txt: `${f.codigo ?? `L${f.linea}`} · ${f.producto} ${f.formato} (${MESES[Number(f.desde.slice(5, 7)) - 1] ?? f.desde.slice(0, 7)})` }));
  const lotesProg = [...lotesMes, ...lotesSig];
  const [elige, setElige] = useState<string>(sig[0] ? String(sig[0].loteId) : '');
  const [nv, setNv] = useState({ producto: '', formato: '', m2: '', umbral: '', nota: '' });
  const [p1, setP1] = useState(''), [p2, setP2] = useState('');
  const [clave, setClave] = useState('');
  const [error, setError] = useState('');
  const [env, setEnv] = useState(false);
  const produce = fila.produciendo === true;
  const nombre = `${fila.codigo ?? `L${fila.linea}`} · ${fila.producto} ${fila.formato}`;
  const esNuevo = elige.startsWith('P:');
  const prodSel = esNuevo ? (catalogo?.productos ?? []).find((x) => String(x.id) === nv.producto) : undefined;
  const formatosOpc = (catalogo?.formatos ?? []).filter((x) => !prodSel?.formatos?.length || prodSel.formatos.includes(x.id));
  const ponerProducto = (id: string, nvBase = nv) => {
    const pr = (catalogo?.productos ?? []).find((x) => String(x.id) === id);
    const fs = (catalogo?.formatos ?? []).filter((x) => !pr?.formatos?.length || pr.formatos.includes(x.id));
    setNv({ ...nvBase, producto: id, formato: fs.length === 1 ? String(fs[0].id) : fs.some((x) => String(x.id) === nvBase.formato) ? nvBase.formato : '' });
  };
  const pn = (k: keyof typeof nv) => (ev: ChangeEvent<HTMLInputElement | HTMLSelectElement>) => setNv({ ...nv, [k]: ev.target.value });
  const avanzar1 = () => {
    if (!elige) return setError('Elige el producto siguiente.');
    if (esNuevo) {
      if (!nv.producto || !nv.formato) return setError('Elige producto y formato.');
      if (numOk(nv.m2) == null || numOk(nv.umbral) == null) return setError('m² y umbral deben ser números.');
    }
    setError(''); setPaso(2);
  };
  const avanzar2 = () => {
    if (numOk(p1) == null || numOk(p2) == null) return setError('Digita los m² de primera y de segunda.');
    setError(''); setPaso(3);
  };
  const confirmar = async () => {
    if (!clave) return setError('Falta la clave.');
    const cuerpo: Record<string, unknown> = { m2_primera: numOk(p1), m2_segunda: numOk(p2), clave };
    let nota = '';
    if (esNuevo) {
      nota = `Agregado al cerrar ${fila.codigo ?? `L${fila.linea}`}`;
      Object.assign(cuerpo, { siguiente_modo: 'NUEVO', nuevo_producto_id: Number(nv.producto), nuevo_formato_id: Number(nv.formato), nuevo_m2: numOk(nv.m2), nuevo_umbral: numOk(nv.umbral), nota });
    } else if (sig[0] && String(sig[0].loteId) === elige) cuerpo.siguiente_modo = 'PROGRAMADO';
    else Object.assign(cuerpo, { siguiente_modo: 'OTRO', siguiente_lote_id: Number(elige) });
    setEnv(true); setError('');
    try { await accionLote(fila.loteId, 'FINALIZAR', nota, clave, cuerpo); onHecho(); }
    catch (e) { setError(e instanceof Error ? e.message : 'No se pudo cerrar el lote.'); setClave(''); setEnv(false); }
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
                <label>Producto<select className="prd-inp" value={nv.producto} onChange={(ev) => ponerProducto(ev.target.value)} aria-label="Producto nuevo"><option value="" />{(catalogo?.productos ?? []).map((x) => <option key={x.id} value={String(x.id)}>{x.nombre}</option>)}</select></label>
                <label>Formato<select className="prd-inp" value={nv.formato} onChange={pn('formato')} aria-label="Formato nuevo"><option value="" />{formatosOpc.map((x) => <option key={x.id} value={String(x.id)}>{x.nombre}</option>)}</select></label>
                <label>m²<input className="prd-inp" value={nv.m2} onChange={pn('m2')} aria-label="m² nuevo" /></label>
                <label>Umbral %<input className="prd-inp" value={nv.umbral} onChange={pn('umbral')} aria-label="Umbral nuevo" /></label>
              </>
            )}
          </>
        )}
        {paso === 2 && (
          <>
            <b>Antes debemos cerrar el producto que está corriendo</b>
            <span>{nombre}</span>
            <label>m² de primera<input className="prd-inp" value={p1} onChange={(ev) => setP1(ev.target.value)} aria-label="m² de primera" /></label>
            <label>m² de segunda<input className="prd-inp" value={p2} onChange={(ev) => setP2(ev.target.value)} aria-label="m² de segunda" /></label>
          </>
        )}
        {paso === 3 && (
          <label>Clave<input className="prd-inp" type="password" autoComplete="current-password" value={clave} onChange={(ev) => setClave(ev.target.value)} aria-label="Clave" autoFocus /></label>
        )}
        {error && <p className="prd-err" role="alert">{error}</p>}
        <div className="prd-md-pie">
          {paso < 3
            ? <button type="button" className="prd-ico" aria-label={dis} title="Guardar y continuar" onClick={paso === 1 ? avanzar1 : avanzar2}><IcoDisquete /></button>
            : <button type="button" className="prd-ico" aria-label="Cerrar lote" title="Cerrar lote" disabled={env} onClick={() => void confirmar()}><IcoVerificar /></button>}
          <button type="button" className="prd-ico" aria-label="Descartar" title="Descartar" onClick={onCerrar}><IcoDescartar /></button>
        </div>
      </div>
    </div>
  );
}


const cerrada = (r: FilaPrograma) => r.estado === 'TERMINADO' || r.estado === 'CANCELADO';
const nm = (n: number) => String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+(?!\d))/g, '.');

/** Celda con tooltip flotante (position:fixed calculado: no lo corta el overflow de la tabla ni empuja filas) */
function CeldaTip({ filas, total, children }: { filas: [ReactNode, number][]; total: number; children: ReactNode }) {
  const [pos, setPos] = useState<{ x: number; y: number } | null>(null);
  const abrir = (ev: MouseEvent<HTMLTableCellElement>) => { const c = ev.currentTarget.getBoundingClientRect(); setPos({ x: c.right, y: c.top }); };
  return (
    <td className="prd-r prd-tipc" onMouseEnter={abrir} onMouseLeave={() => setPos(null)}>
      {children}
      {pos && (
        <div className="prd-tip" role="tooltip" style={{ left: pos.x, top: pos.y }}>
          {filas.map(([k, v], i) => <div key={i} className="prd-tip-f"><span>{k}</span><span>{nm(v)}</span></div>)}
          <div className="prd-tip-f prd-tip-t"><span>Total</span><span>{nm(total)}</span></div>
        </div>
      )}
    </td>
  );
}

/** m² proyectados, m² reales y diferencia de una fila del progreso */
function CeldasM2({ r }: { r: FilaPrograma }) {
  const base = r.m2Necesidad ?? r.m2Meta;
  const proy = base == null ? null : Math.round(base * (1 + (r.umbralPct ?? 0) / 100));
  const sinCierre = r.m2Primera == null && r.m2Segunda == null && r.m2Rotura == null;
  const p1 = r.m2Primera ?? 0, p2 = r.m2Segunda ?? 0, ro = r.m2Rotura ?? 0;
  const reales = sinCierre ? null : p1 + p2 + ro;
  const dif = reales == null || proy == null ? null : reales - proy;
  return (
    <>
      {proy == null || base == null ? <td className="prd-r">—</td> : <CeldaTip filas={[['Producción', base], ['Umbral', proy - base]]} total={proy}>{nm(proy)}</CeldaTip>}
      {reales == null ? <td className="prd-r">—</td> : <CeldaTip filas={[[<>1<sup>a</sup></>, p1], [<>2<sup>a</sup></>, p2], ['Rotura', ro]]} total={reales}>{nm(reales)}</CeldaTip>}
      <td className="prd-r">{dif == null ? '—' : dif > 0 ? `+${nm(dif)}` : dif < 0 ? `−${nm(dif)}` : '0'}</td>
    </>
  );
}

/** Programación por mes: ◀ mes ▶ propio, sin el límite de hoy del calendario general (ve meses futuros lanzados).
 *  El mes del período usa la respuesta R; otro mes se pide aparte con ese mes completo. */
function ProgramacionPorMes({ R, verReg, onCerrarReg, onHecho }: { R: RespuestaProduccion; verReg: boolean; onCerrarReg: () => void; onHecho: () => void }) {
  const base = R.calendario.mes;
  const [sel, setSel] = useState<{ base: string; mes: string }>({ base, mes: base });
  const mes = sel.base === base ? sel.mes : base;
  const [k, setK] = useState(0);
  const otro = mes !== base;
  const est = useBackend(otro ? `progmes|${mes}|${k}` : null, (s) => fetchProduccion(periodoMes(mes), null, s));
  const Rm = !otro ? R : est.status === 'data' ? est.data : null;
  const mover = (d: number) => setSel({ base, mes: sumarMes(mes, d) });
  const selector = (
    <span className="prd-mi prd-msel">
      <button type="button" className="prd-ico" aria-label="Mes anterior" title="Mes anterior" onClick={() => mover(-1)}>◀</button>
      <span className="prd-msn">{mesNombre(mes)}</span>
      <button type="button" className="prd-ico" aria-label="Mes siguiente" title="Mes siguiente" onClick={() => mover(1)}>▶</button>
    </span>
  );
  if (!Rm) {
    return (
      <div className="prd-marco" style={{ padding: 12 }}>
        <span className="prd-mt">Programación del mes de {mesNombre(mes)}</span>{selector}
        {est.status === 'error' ? <p className="prd-err" role="alert">{est.message}</p> : <p className="prd-nota" role="status">Cargando…</p>}
      </div>
    );
  }
  return <ProgramaMes R={Rm} selector={selector} verReg={verReg} onCerrarReg={onCerrarReg} onHecho={() => { setK((x) => x + 1); onHecho(); }} />;
}

/** Fecha (dd/mm) arriba y hora (HH:MM) abajo, atenuada; «—» si no hay. Sin hora en el dato (solo aaaa-mm-dd): solo la fecha. */
function CeldaFecha({ v }: { v: string | null | undefined }) {
  if (!v) return <td>—</td>;
  const soloFecha = v.length <= 10;
  return <td className="prd-fh"><span>{formatearFecha(v)}</span>{!soloFecha && <small>{formatearHora(v)}</small>}</td>;
}

/** Producto de dos palabras o más: la primera arriba y el resto debajo */
function CeldaProducto({ nombre }: { nombre: string }) {
  const t = nombre.trim(), i = t.indexOf(' ');
  return <td>{i < 0 ? t : <span className="prd-prod"><span>{t.slice(0, i)}</span><span>{t.slice(i + 1)}</span></span>}</td>;
}

function IcoEstado({ estado }: { estado: string | null | undefined }) {
  if (estado === 'EN_PROCESO') return <span role="img" aria-label="En curso" title="En curso" className="prd-ie curso"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><path d="M4 2.5v11l9-5.5z" fill="currentColor" /></svg></span>;
  if (estado === 'TERMINADO' || estado === 'CANCELADO' || estado === 'DETENIDO') return <span role="img" aria-label="Finalizado" title="Finalizado" className="prd-ie fin"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><rect x="3.5" y="3.5" width="9" height="9" rx="1" fill="currentColor" /></svg></span>;
  if (estado === 'PROGRAMADO') return <span role="img" aria-label="Programado" title="Programado" className="prd-ie prog"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round"><circle cx="8" cy="8" r="6.5" /><path d="M8 4.5V8l2.5 1.5" /></svg></span>;
  return null;
}

type OpcionAcc = { clave: string; texto: string; ico: ReactNode; cls?: string; ok: boolean; on: () => void };
/** Botón «⋯» con menú flotante (position:fixed, no desplaza columnas ni lo corta el overflow) */
function MenuAcciones({ opciones }: { opciones: OpcionAcc[] }) {
  const [pos, setPos] = useState<{ x: number; y: number } | null>(null);
  const ref = useRef<HTMLDivElement>(null);
  const btn = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    if (!pos) return;
    const fuera = (ev: globalThis.MouseEvent) => { if (!ref.current?.contains(ev.target as Node) && !btn.current?.contains(ev.target as Node)) setPos(null); };
    const tecla = (ev: globalThis.KeyboardEvent) => { if (ev.key === 'Escape') setPos(null); };
    const cerrar = () => setPos(null);
    document.addEventListener('mousedown', fuera); document.addEventListener('keydown', tecla);
    window.addEventListener('scroll', cerrar, true); window.addEventListener('resize', cerrar);
    return () => { document.removeEventListener('mousedown', fuera); document.removeEventListener('keydown', tecla); window.removeEventListener('scroll', cerrar, true); window.removeEventListener('resize', cerrar); };
  }, [pos]);
  const abrir = () => {
    if (pos) { setPos(null); return; }
    const c = btn.current!.getBoundingClientRect();
    setPos({ x: c.right, y: c.bottom + 2 });
  };
  return (
    <>
      <button ref={btn} type="button" className="prd-ico" aria-label="Acciones" title="Acciones" aria-haspopup="menu" aria-expanded={pos != null} onClick={abrir}>⋯</button>
      {pos && (
        <div ref={ref} className="prd-menu" role="menu" style={{ left: pos.x, top: pos.y }}>
          {opciones.map((o) => (
            <button key={o.clave} type="button" role="menuitem" className={`prd-mop${o.cls ? ` ${o.cls}` : ''}${o.ok ? '' : ' off'}`} aria-disabled={!o.ok} onClick={() => { if (!o.ok) return; setPos(null); o.on(); }}>
              {o.ico}<span>{o.texto}</span>
            </button>
          ))}
        </div>
      )}
    </>
  );
}

function ProgramaMes({ R, selector, verReg, onCerrarReg, onHecho }: { R: RespuestaProduccion; selector?: ReactNode; verReg: boolean; onCerrarReg: () => void; onHecho: () => void }) {
  const puede = usePermisos().editar('PRODUCCION');
  const P = R.programa, mods = R.modificaciones.slice(0, MAX_FILAS);
  const [abierta, setAbierta] = useState<number | null>(null);
  // Una sola fila en edición a la vez
  const [ed, setEd] = useState<{ id: number } | null>(null);
  const [ini, setIni] = useState<FilaPrograma | null>(null);
  const [cierre, setCierre] = useState<FilaPrograma | null>(null);
  const [bor, setBor] = useState<Borrador | null>(null);
  const [dlg, setDlg] = useState(false);
  const registro = verReg && (
    <VentanaFlotante titulo="Registro de modificaciones del programa" onCerrar={onCerrarReg}>
      {mods.length ? mods.map((m, i) => (
        <div key={i}>
          <button type="button" className="prd-mod" aria-expanded={abierta === i} onClick={() => setAbierta(abierta === i ? null : i)}>
            <span>{m.cambio}</span><span style={{ color: 'var(--mute)', whiteSpace: 'nowrap' }}>{formatearFecha(m.cuando)}</span>
          </button>
          {abierta === i && <div className="prd-mod-det">Modificado por {m.quien}<br />{formatearFechaHora(m.cuando)}<br />Motivo: {m.motivo}</div>}
        </div>
      )) : <p className="prd-nota">Sin modificaciones en el mes</p>}
    </VentanaFlotante>
  );
  if (!P) return <>{registro}<div className="prd-marco" style={{ padding: 12 }}><span className="prd-mt">Programación por mes</span>{selector}<p className="prd-nota" role="status">Sin programa para el mes</p></div></>;
  const filas = P.filas.slice(0, MAX_FILAS);
  const filaEd = ed ? filas.find((f) => f.loteId === ed.id) ?? null : null;
  const cambio = filaEd && bor ? cambiosDe(filaEd, bor) : null;
  const alLapiz = (r: FilaPrograma) => {
    if (ed && ed.id === r.loteId) { setEd(null); setBor(null); return; }
    setEd({ id: r.loteId }); setBor(borradorDe(r));
  };
  const enEd = (r: FilaPrograma) => ed != null && bor != null && ed.id === r.loteId;
  const poner = (k: keyof Borrador, v: string) => setBor((b) => (b ? { ...b, [k]: v } : b));
  const mesTxt = mesNombre(P.mes);
  const acciones = (r: FilaPrograma) => {
    const e = enEd(r);
    return (
      <td className="prd-acc">
        <MenuAcciones opciones={[
          { clave: 'mod', texto: 'Modificar', ico: <IcoLapiz />, ok: !cerrada(r), on: () => alLapiz(r) },
          { clave: 'gua', texto: 'Guardar', ico: <IcoDisquete />, ok: e && !!cambio, on: () => setDlg(true) },
          { clave: 'ini', texto: 'Iniciar', ico: <IcoLanzar />, cls: 'prd-go', ok: r.estado === 'PROGRAMADO', on: () => setIni(r) },
          { clave: 'cer', texto: 'Cerrar', ico: <IcoDetener />, cls: 'prd-st', ok: r.estado === 'EN_PROCESO', on: () => setCierre(r) },
        ]} />
      </td>
    );
  };
  return (
    <div className="prd-pm">
      {registro}
      <div className="prd-marco" style={{ padding: 12 }}>
        <span className="prd-mt">Programación del mes de {mesTxt}</span>{selector}
        <div className="prd-lista prd-scroll"><table className="prd-tabla" aria-label="Programa del mes">
          <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th>Desde</th><th>Hasta</th><th className="prd-r">m² meta</th></tr></thead>
          <tbody>
            {filas.map((r) => (
              <tr key={r.loteId}>
                <td>L{r.linea}</td><td>{r.producto}</td><td>{r.formato}</td><td>{formatearFecha(r.desde)}</td><td>{formatearFecha(r.hasta)}</td><td className="prd-r">{fx(r.m2Meta)}</td>
              </tr>
            ))}
          </tbody>
        </table></div>
      </div>
      <section className="prd-marco" style={{ padding: '16px 12px 12px' }}>
        <span className="prd-mt">Progreso del mes de {mesTxt}</span>
        <div className="prd-lista prd-scroll"><table className="prd-tabla" aria-label="Progreso del mes">
          <thead><tr><th>Línea</th><th>Producto</th><th>Formato</th><th title="Inicio programado">Inicio prog.</th><th title="Inicio real">Inicio real</th><th title="Fin programado">Fin prog.</th><th title="Fin real">Fin real</th><th className="prd-r" title="m² requeridos">m² req.</th><th className="prd-r" title="Umbral (%)">Umbral</th><th className="prd-r" title="m² proyectados">m² proy.</th><th className="prd-r" title="m² reales">m² reales</th><th className="prd-r" title="Diferencia">Dif.</th><th className="prd-c">Estado</th>{puede && <th className="prd-c">Acción</th>}</tr></thead>
          <tbody>
            {filas.map((r) => {
              const e = enEd(r), b = bor as Borrador;
              return (
                <tr key={r.loteId} className={e ? 'prd-fed' : undefined}>
                  <td>L{r.linea}</td><CeldaProducto nombre={r.producto} /><td>{r.formato}</td>
                  <CeldaFecha v={r.desde} /><CeldaFecha v={r.inicioReal} /><CeldaFecha v={r.hasta} /><CeldaFecha v={r.finReal} />
                  <td className="prd-r">{cerrada(r) ? fx(r.m2Necesidad ?? r.m2Meta) : <input className="prd-inp" readOnly={!e} value={e ? b.m2Nec : fx(r.m2Necesidad ?? r.m2Meta)} onChange={(ev) => poner('m2Nec', ev.target.value)} style={{ width: 60, textAlign: 'right' }} aria-label="m² requeridos" />}</td>
                  <td className="prd-r">{cerrada(r) ? fx(r.umbralPct) : <input className="prd-inp" readOnly={!e} value={e ? b.umbral : fx(r.umbralPct)} onChange={(ev) => poner('umbral', ev.target.value)} style={{ width: 36, textAlign: 'right' }} aria-label="Umbral" />}</td>
                  <CeldasM2 r={r} />
                  <td className="prd-c"><IcoEstado estado={r.estado} /></td>
                  {puede && acciones(r)}
                </tr>
              );
            })}
          </tbody>
        </table></div>
      </section>
      {ini && (
        <DialogoClave titulo={`Iniciar el lote ${ini.codigo ?? `L${ini.linea}`}`} textoBoton="Iniciar" conNota={false}
          onCerrar={() => setIni(null)}
          onConfirmar={async (clave) => { await accionLote(ini.loteId, 'INICIAR', '', clave, { clave }); setIni(null); onHecho(); }} />
      )}
      {cierre && <CierreProgreso fila={cierre} filas={filas} catalogo={R.catalogo} siguientesMes={R.siguientesMes} onCerrar={() => setCierre(null)} onHecho={() => { setCierre(null); onHecho(); }} />}
      {dlg && cambio && (
        <DialogoClave titulo="Guardar cambios de la fila" textoBoton="Guardar"
          onCerrar={() => setDlg(false)}
          onConfirmar={async (clave, nota) => {
            await modificarPrograma(P.programaId, nota, clave, [cambio]);
            setDlg(false); setEd(null); setBor(null);
            onHecho();
          }} />
      )}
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
  const [sub, setSub] = useState('flujo');
  // Línea elegida en Flujo; local de Producción (no toca la selección del árbol)
  const [lineaProd, setLineaProd] = useState<number | null>(null);
  // Fila pulsada para el detalle; vale solo mientras no cambie el lote elegido (al elegir otro, manda el elegido)
  const [clicE, setClicE] = useState<{ id: number; sel: number | null } | null>(null);
  const clic = clicE && clicE.sel === loteSel ? clicE.id : null;
  const setClic = (id: number | null) => setClicE(id == null ? null : { id, sel: loteSel });
  const [cajaAb, setCajaAb] = useState<CajaAbierta | null>(null);
  const [pmAb, setPmAb] = useState(false);
  const [verReg, setVerReg] = useState(false);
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
  useCierraAfuera(pmAb, () => setPmAb(false), '[data-endrop]');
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
      setLineaProd(n);
      if (n !== linea) onLinea?.(n);
      return;
    }
    // Clic en una parte vacía del dibujo: vuelve a todas las líneas y sale del lote
    if (linea != null || loteSel != null || clic != null) { salirDelLote(); setLineaProd(null); onLinea?.(null); }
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
  const puede = usePermisos().editar('PRODUCCION');
  const F = R.flujo;
  // Sin período global (pruebas aisladas) se toma el mes de la respuesta
  const ymAlt = datos?.desde ? diaCol(Date.parse(datos.desde)).slice(0, 7) : null;
  const { etq: etqFecha } = fechasDe(periodo, ymAlt);
  const fuente = base ?? (loteSel == null ? datos : null) ?? datos;
  const filaCaja = cajaAb ? (fuente?.flujo.filas.find((f) => f.linea === cajaAb.n) ?? null) : null;
  const lotesCaja = filaCaja?.lotesMes ?? [];
  // «Todos los lotes»: totales de la línea de la respuesta sin lote (si no existe, nulos)
  const filaTodos = cajaAb ? ((base ?? (loteSel == null ? datos : null))?.flujo.filas.find((f) => f.linea === cajaAb.n) ?? null) : null;
  // Recuadro de m²: todas las líneas; con línea elegida, esa línea; con lote elegido, ese lote (siempre del mes de la pestaña)
  const loteElegido = clic ?? loteSel;
  const loteMes = loteElegido != null ? (fuente?.flujo.filas.flatMap((f) => f.lotesMes ?? []).find((l) => l.loteId === loteElegido) ?? null) : null;
  const filaLinea = linea != null ? (datos?.flujo.filas.find((f) => f.linea === linea) ?? null) : null;
  let tituloM2 = 'Todas las líneas', valorM2: number | null | undefined = (base ?? datos)?.flujo.m2Total ?? F.m2Total;
  if (loteElegido != null) {
    tituloM2 = loteMes ? `${loteMes.producto} · ${loteMes.codigo}` : `Lote ${loteElegido}`;
    valorM2 = loteMes?.m2Total ?? (datos?.flujo.filas.find((f) => f.loteElegidoId === loteElegido)?.m2Total ?? null);
  } else if (linea != null) {
    tituloM2 = `Línea ${linea} · todos los lotes`;
    valorM2 = filaLinea?.m2Total ?? null;
  }
  return (
    <>
      <EnFranja>
        <div className="prdFranja frFila">
          <div className="prdCajas">
            <div className="prdM2" title={`${tituloM2}: ${fx(valorM2)} m² en ${etqFecha}`}>
              <small>{tituloM2}</small>
              <b>{fx(valorM2)} m²</b>
            </div>
          </div>
          <BotonFechas periodo={periodo} ymAlt={ymAlt} onAbrir={() => setCajaAb(null)} onRango={(d, h) => { salirDelLote(); onRango?.(d, h); }} />
          <Desplegable abierto={pmAb} onAbrir={() => setPmAb((v) => !v)} etiqueta="Programa mes" clase={`frSub${sub === 'pegar' || sub === 'editar' || sub === 'lotes' ? ' on' : ''}`}>
            <button type="button" role="menuitem" className={`enIt${sub === 'pegar' ? ' x' : ''}`} onClick={() => { cambiarSub('pegar'); setPmAb(false); }}>{sub === 'pegar' ? '✓ ' : ''}{puede ? '' : '🔒 '}Pegar programa del mes</button>
            <button type="button" role="menuitem" className={`enIt${sub === 'editar' ? ' x' : ''}`} onClick={() => { cambiarSub('editar'); setPmAb(false); }}>{sub === 'editar' ? '✓ ' : ''}Programación por mes</button>
            <button type="button" role="menuitem" className={`enIt${sub === 'lotes' ? ' x' : ''}`} onClick={() => { cambiarSub('lotes'); setPmAb(false); }}>{sub === 'lotes' ? '✓ ' : ''}Cerrar lotes del mes</button>
            <button type="button" role="menuitem" className={`enIt${verReg ? ' x' : ''}`} onClick={() => { cambiarSub('editar'); setVerReg((v) => !v); setPmAb(false); }}>{verReg ? '✓ ' : ''}Registro de modificaciones del programa</button>
          </Desplegable>
          <div className="frSubs">
            {SUBS_PROD.filter(([k]) => k !== 'pegar' && k !== 'editar' && k !== 'lotes').map(([k, n]) => <button key={k} type="button" className={`frSub${sub === k ? ' on' : ''}`} onClick={() => cambiarSub(k)}>{n}</button>)}
          </div>
        </div>
      </EnFranja>
      <div ref={raiz} className="prd-raiz" data-testid="pestana-contenido">
        <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
        {cargando && !datos && <p className="prd-aviso" role="status">Cargando…</p>}
        {sub === 'flujo' && <div onClick={alClic} onKeyDown={alTecla} role="presentation" dangerouslySetInnerHTML={{ __html: flujo }} />}
        {sub === 'flujo' && loteId != null && <Proceso id={loteId} delMes={R.flujo.filas.flatMap((f) => f.lotesMes ?? []).find((l) => l.loteId === loteId) ?? null} periodo={periodo} cero={cero} onCero={onCero} />}
        {sub === 'cal' && <Calendario R={R} lineaSel={lineaProd} />}
        {sub === 'lotes' && <Lotes R={R} onHecho={hecho} lineaSel={lineaProd} onLineaSel={setLineaProd} />}
        {sub === 'pegar' && (puede ? <Pegar onHecho={hecho} /> : <div className="prd-marco" role="status" style={{ padding: 30, textAlign: 'center', color: 'var(--mute)' }}>🔒 {SIN_PERMISO}</div>)}
        {sub === 'editar' && <ProgramacionPorMes R={R} onHecho={hecho} verReg={verReg} onCerrarReg={() => setVerReg(false)} />}
      </div>
      {sub === 'flujo' && cajaAb && (
        <ListaFlotante caja={cajaAb} etiqueta={`Lotes de la línea ${cajaAb.n}`} dep={lotesCaja.length}>
          <button type="button" role="menuitem" className={`enIt${loteSel == null ? ' x' : ''}`} onClick={() => { const n = cajaAb.n; salirDelLote(); setLineaProd(n); if (n !== linea) onLinea?.(n); }}>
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
  const real = est.status === 'data' ? est.data : null;
  if (real && loteEf == null) baseRef.current = { clave, n, r: real };
  // Las listas de lotes salen de la base, solo si es del mismo período
  const base = baseRef.current?.clave === clave ? baseRef.current.r : null;
  // Con lote: mientras llega la real, una provisional hecha de la base; si la petición falla no se deja nada (sale el error)
  const datos = est.status === 'error' ? null : real ?? (loteEf == null ? base : base && loteEf != null ? respuestaProvisional(base, loteEf) : null);
  const lineaLote = loteEf != null ? (base ?? datos)?.flujo.filas.find((f) => f.lotesMes?.some((l) => l.loteId === loteEf))?.linea ?? null : null;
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
          const l = (base ?? datos)?.flujo.filas.find((f) => f.lotesMes?.some((m) => m.loteId === id));
          if (l && seleccion.linea !== l.linea) irA({ linea: l.linea });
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
