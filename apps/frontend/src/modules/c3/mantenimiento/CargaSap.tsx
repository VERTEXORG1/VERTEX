import { useRef, useState } from 'react';
import type { RespuestaCargaSap } from '../../../contracts/mantenimiento';
import { Emergente } from '../Emergente';
import { descargarPlantillaSap, subirOrdenesSap } from './mant.service';

const COLUMNAS: [string, boolean][] = [
  ['Número de orden SAP', true],
  ['CERO', true],
  ['Fecha programada', true],
  ['Tipo (eléctrica o mecánica)', true],
  ['Fecha de la última orden', true],
  ['Descripción', false],
];

/** AAAA-MM-DD → dd/mm/aaaa sin pasar por zonas horarias */
const dma = (f: string): string => f.split('-').reverse().join('/');
const msg = (e: unknown): string => (e instanceof Error ? e.message : 'No se pudo completar');

/** Ventana para cargar el Excel de SAP: vista previa sin guardar y guardado de todo o nada */
export function CargaSap({ onCerrar, onGuardado }: { onCerrar: () => void; onGuardado: () => void }) {
  const [archivo, setArchivo] = useState<File | null>(null);
  const [leyendo, setLeyendo] = useState(false);
  const [guardando, setGuardando] = useState(false);
  const [resp, setResp] = useState<RespuestaCargaSap | null>(null);
  const [listo, setListo] = useState<RespuestaCargaSap | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [arrastra, setArrastra] = useState(false);
  const vuelta = useRef(0);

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
      if (r.guardado) { setListo(r); onGuardado(); } else setResp(r);
    } catch (e) {
      if (mia === vuelta.current) setError(msg(e));
    } finally {
      if (mia === vuelta.current) setGuardando(false);
    }
  };

  const plantilla = () => { descargarPlantillaSap().catch((e) => setError(msg(e))); };
  const ok = !!resp && !resp.faltan.length && !resp.errores.length;

  return (
    <Emergente titulo="Cargar Excel de SAP" onCerrar={onCerrar}>
      <div className="csap">
        {!archivo && (
          <>
            <p className="nota" style={{ margin: '0 0 4px' }}>El Excel debe traer estas columnas:</p>
            <ul className="csCols">
              {COLUMNAS.map(([n, ob]) => <li key={n}>{n}<small>{ob ? 'obligatoria' : 'opcional'}</small></li>)}
            </ul>
            <button type="button" className="csLink" onClick={plantilla}>Descargar plantilla</button>
          </>
        )}
        <label
          className={`csDrop${arrastra ? ' on' : ''}`}
          onDragOver={(e) => { e.preventDefault(); setArrastra(true); }}
          onDragLeave={() => setArrastra(false)}
          onDrop={(e) => { e.preventDefault(); setArrastra(false); void elegir(e.dataTransfer.files[0]); }}
        >
          <input type="file" accept=".xlsx" onChange={(e) => { void elegir(e.target.files?.[0]); e.target.value = ''; }} />
          {archivo ? <>Archivo: <b>{archivo.name}</b> · cambiar</> : 'Elige o arrastra el archivo .xlsx'}
        </label>
        {leyendo && <p className="nota">Leyendo…</p>}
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
        {ok && !listo && (resp.filas.length ? (
          <>
            <div className="csTabla">
              <table className="tabla">
                <thead><tr><th>Orden</th><th>CERO</th><th>Programada</th><th>Tipo</th><th>Última</th></tr></thead>
                <tbody>
                  {resp.filas.map((f) => (
                    <tr key={f.fila} title={f.descripcion ?? undefined}>
                      <td>{f.numeroSap}</td><td>{f.cero}</td><td>{dma(f.fechaProgramada)}</td>
                      <td className="f">{f.especialidad === 'ELECTRICA' ? 'Eléctrica' : 'Mecánica'}</td><td>{dma(f.fechaUltima)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div className="row" style={{ justifyContent: 'flex-end', marginTop: 10 }}>
              <button type="button" className="btn pri" onClick={() => void guardar()} disabled={guardando}>
                {guardando ? 'Guardando…' : `Guardar ${resp.filas.length} ${resp.filas.length === 1 ? 'orden' : 'órdenes'}`}
              </button>
            </div>
          </>
        ) : <p className="nota">El archivo no trae órdenes.</p>)}
        {listo && (
          <>
            <p className="csBien" role="status">{listo.filas.length} {listo.filas.length === 1 ? 'orden guardada' : 'órdenes guardadas'}</p>
            {listo.avisos.length > 0 && <ul className="csErr">{listo.avisos.map((a, i) => <li key={i}>{a.cero}: {a.detalle}</li>)}</ul>}
            <div className="row" style={{ justifyContent: 'flex-end', marginTop: 10 }}>
              <button type="button" className="btn" onClick={onCerrar}>Cerrar</button>
            </div>
          </>
        )}
      </div>
    </Emergente>
  );
}
