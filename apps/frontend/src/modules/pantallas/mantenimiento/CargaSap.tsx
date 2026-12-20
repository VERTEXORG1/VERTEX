import { useRef, useState } from 'react';
import type { RespuestaCargaSap } from '../../../contracts/mantenimiento';
import { ConsolaCarga } from './ConsolaCarga';
import { subirOrdenesSap } from './mant.service';

const COLUMNAS = ['Orden', 'Equipo', 'Fecha programada', 'Fecha última orden', 'Tipo', 'Descripción'];

/** AAAA-MM-DD → dd/mm/aaaa sin pasar por zonas horarias */
const dma = (f: string): string => f.split('-').reverse().join('/');
const msg = (e: unknown): string => (e instanceof Error ? e.message : 'No se pudo completar');

/** Consola de carga del Excel de SAP: vista previa sin guardar y guardado de todo o nada */
export function CargaSap({ onGuardado }: { onGuardado: () => void }) {
  const [archivo, setArchivo] = useState<File | null>(null);
  const [leyendo, setLeyendo] = useState(false);
  const [guardando, setGuardando] = useState(false);
  const [resp, setResp] = useState<RespuestaCargaSap | null>(null);
  const [listo, setListo] = useState<RespuestaCargaSap | null>(null);
  const [error, setError] = useState<string | null>(null);
  const vuelta = useRef(0);

  const limpiar = () => { ++vuelta.current; setArchivo(null); setResp(null); setError(null); setLeyendo(false); setGuardando(false); };

  const elegir = async (f: File | undefined) => {
    const mia = ++vuelta.current;
    setResp(null);
    setListo(null);
    setError(null);
    setGuardando(false);
    if (!f) { setArchivo(null); setLeyendo(false); return; }
    setArchivo(f);
    if (!/\.xlsx$/i.test(f.name)) { setLeyendo(false); setError('Elige un archivo .xlsx'); return; }
    setLeyendo(true);
    try {
      const r = await subirOrdenesSap(f, 0);
      if (mia === vuelta.current) setResp(r);
    } catch (e) {
      if (mia === vuelta.current) setError(msg(e));
    } finally {
      if (mia === vuelta.current) setLeyendo(false);
    }
  };

  const guardar = async () => {
    if (!archivo || guardando) return;
    const mia = ++vuelta.current;
    setGuardando(true);
    setError(null);
    try {
      const r = await subirOrdenesSap(archivo, 1);
      if (mia !== vuelta.current) return;
      if (r.guardado) { limpiar(); setListo(r); onGuardado(); } else setResp(r);
    } catch (e) {
      if (mia === vuelta.current) setError(msg(e));
    } finally {
      if (mia === vuelta.current) setGuardando(false);
    }
  };

  const ok = !!resp && !resp.faltan.length && !resp.errores.length;
  const puedeGuardar = ok && !!resp && resp.filas.length > 0;
  const hayContenido = !!archivo || !!listo;

  return (
    <ConsolaCarga
      texto="Arrastra aquí tu archivo de órdenes de mantenimiento"
      hayArchivo={!!archivo}
      puedeGuardar={puedeGuardar}
      guardando={guardando}
      onArchivo={(f) => void elegir(f)}
      onGuardar={() => void guardar()}
      onBorrar={() => { limpiar(); setListo(null); }}
    >
      {hayContenido && (
        <div className="csap">
          {archivo && <p className="nota">Archivo: <b>{archivo.name}</b></p>}
          {leyendo && <p className="nota">Leyendo…</p>}
          {guardando && <p className="nota">Guardando…</p>}
          {error && <p className="csMal" role="alert">{error}</p>}
          {resp?.faltan.length ? (
            <div className="csMal" role="alert">
              <p>No se cargó nada. Faltan: {resp.faltan.join(', ')}.</p>
              <p>Encontré: {resp.encontradas.length ? resp.encontradas.join(', ') : 'ninguna columna'}.</p>
            </div>
          ) : null}
          {resp && !resp.faltan.length && resp.errores.length ? (
            <>
              <p className="csMal">No se cargó nada. Corrige estas filas:</p>
              <ul className="csErr">{resp.errores.map((x, i) => <li key={i}>{x.fila != null ? `Fila ${x.fila}: ` : ''}{x.motivo}</li>)}</ul>
            </>
          ) : null}
          {ok && resp && (resp.filas.length ? (
            <div className="csTabla">
              <table className="tabla">
                <thead><tr>{COLUMNAS.map((c) => <th key={c}>{c}</th>)}</tr></thead>
                <tbody>{resp.filas.map((f, i) => (
                  <tr key={i}>{[f.numeroSap, f.cero, dma(f.fechaProgramada), dma(f.fechaUltima), f.especialidad === 'ELECTRICA' ? 'Eléctrico' : 'Mecánico', f.descripcion ?? ''].map((x, j) => <td key={j} title={j === 5 && x ? x : undefined}>{x}</td>)}</tr>
                ))}</tbody>
              </table>
            </div>
          ) : <p className="nota">El archivo no trae órdenes.</p>)}
          {listo && (
            <>
              <p className="csBien" role="status">{listo.filas.length} {listo.filas.length === 1 ? 'orden guardada' : 'órdenes guardadas'}</p>
              {listo.avisos.length > 0 && <ul className="csErr">{listo.avisos.map((a, i) => <li key={i}>{a.cero}: {a.detalle}</li>)}</ul>}
            </>
          )}
        </div>
      )}
    </ConsolaCarga>
  );
}
