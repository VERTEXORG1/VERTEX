import { useRef, useState } from 'react';
import { DialogoClave } from '../../consola/produccion/DialogoClave';
import { ConsolaCarga } from './ConsolaCarga';
import { guardarHojaRepuestos, validarHojaRepuestos } from './mant.service';
import type { RespuestaHojaRepuestos } from './mant.service';

const msg = (e: unknown): string => (e instanceof Error ? e.message : 'No se pudo completar');
const fmtPrecio = (n: number): string => n.toLocaleString('es-CO', { maximumFractionDigits: 2 });
const difPct = (antes: number, ahora: number): string => {
  if (!antes) return '—';
  const p = ((ahora - antes) / antes) * 100;
  return `${p > 0 ? '+' : ''}${p.toLocaleString('es-CO', { maximumFractionDigits: 1 })} %`;
};

/** Consola de carga de la hoja de repuestos: compara con el catálogo y guarda con la clave del usuario */
export function CargaRepuestos({ onGuardado }: { onGuardado: () => void }) {
  const [archivo, setArchivo] = useState<File | null>(null);
  const [leyendo, setLeyendo] = useState(false);
  const [resp, setResp] = useState<RespuestaHojaRepuestos | null>(null);
  const [listo, setListo] = useState<{ creados: number; actualizados: number } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pedir, setPedir] = useState(false);
  const vuelta = useRef(0);

  const elegir = async (f: File | undefined) => {
    const mia = ++vuelta.current;
    setResp(null);
    setListo(null);
    setError(null);
    if (!f) { setArchivo(null); setLeyendo(false); return; }
    setArchivo(f);
    if (!/\.xlsx$/i.test(f.name)) { setLeyendo(false); setError('Elige un archivo .xlsx'); return; }
    setLeyendo(true);
    try {
      const r = await validarHojaRepuestos(f);
      if (mia === vuelta.current) setResp(r);
    } catch (e) {
      if (mia === vuelta.current) setError(msg(e));
    } finally {
      if (mia === vuelta.current) setLeyendo(false);
    }
  };

  const hayCambios = !!resp && (resp.nuevos.length > 0 || resp.cambiados.length > 0);

  const guardar = async (clave: string) => {
    if (!resp) return;
    const r = await guardarHojaRepuestos(clave, resp.nuevos, resp.cambiados); // si lanza, DialogoClave muestra el error y deja reintentar
    setListo(r);
    setResp(null);
    setArchivo(null);
    setPedir(false);
    onGuardado();
  };

  const hayContenido = !!archivo || !!listo;
  return (
    <>
      <ConsolaCarga
        texto="Arrastra aquí tu archivo de repuestos"
        hayArchivo={!!archivo}
        puedeGuardar={hayCambios}
        onArchivo={(f) => void elegir(f)}
        onGuardar={() => setPedir(true)}
        onBorrar={() => { ++vuelta.current; setArchivo(null); setResp(null); setListo(null); setError(null); setLeyendo(false); }}
      >
        {hayContenido && (
          <div className="csap">
            {archivo && <p className="nota">Archivo: <b>{archivo.name}</b></p>}
            {leyendo && <p className="nota">Leyendo…</p>}
            {error && <p className="csMal" role="alert">{error}</p>}
            {resp && resp.errores.length > 0 && (
              <>
                <p className="csMal">Filas con error ({resp.errores.length}):</p>
                <ul className="csErr csMal">{resp.errores.map((x, i) => <li key={i}>Fila {x.fila}: {x.mensaje}</li>)}</ul>
              </>
            )}
            {resp && (
              <>
                <p className="crTit">Nuevos ({resp.nuevos.length})</p>
                {resp.nuevos.length > 0 && (
                  <div className="csTabla"><table className="tabla">
                    <thead><tr><th>Código</th><th>Nombre</th><th>Precio</th></tr></thead>
                    <tbody>{resp.nuevos.map((n) => <tr key={n.fila}><td>{n.codigo}</td><td title={n.nombre}>{n.nombre}</td><td>{fmtPrecio(n.precio)}</td></tr>)}</tbody>
                  </table></div>
                )}
                <p className="crTit">Precio cambiado ({resp.cambiados.length})</p>
                {resp.cambiados.length > 0 && (
                  <div className="csTabla"><table className="tabla">
                    <thead><tr><th>Código</th><th>Nombre</th><th>Antes → ahora</th><th>Diferencia</th></tr></thead>
                    <tbody>{resp.cambiados.map((c) => (
                      <tr key={c.fila}><td>{c.codigo}</td><td title={c.nombre}>{c.nombre}</td><td>{fmtPrecio(c.precioActual)} → {fmtPrecio(c.precioNuevo)}</td>
                        <td className={c.precioNuevo >= c.precioActual ? 'crSube' : 'crBaja'}>{difPct(c.precioActual, c.precioNuevo)}</td></tr>
                    ))}</tbody>
                  </table></div>
                )}
                <p className="crTit">Sin cambio ({resp.iguales})</p>
              </>
            )}
            {listo && <p className="csBien" role="status">{listo.creados} creados, {listo.actualizados} actualizados · registrado en auditoría</p>}
          </div>
        )}
      </ConsolaCarga>
      {pedir && resp && (
        <DialogoClave
          titulo="Guardar hoja de repuestos"
          subtitulo={`${resp.nuevos.length} nuevos · ${resp.cambiados.length} con precio cambiado`}
          conNota={false}
          textoBoton="Guardar"
          onConfirmar={guardar}
          onCerrar={() => setPedir(false)}
        />
      )}
    </>
  );
}
