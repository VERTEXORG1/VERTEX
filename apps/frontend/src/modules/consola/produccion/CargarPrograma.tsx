import { useState } from 'react';
import { DialogoClave } from './DialogoClave';
import { fmt, n0 } from './formato';
import { cargarPrograma, validarPrograma } from './produccion.service';
import type { Carga } from './produccion.service';
import styles from './produccion.module.css';

interface CargarProgramaProps {
  onCerrar: () => void;
  /** Tras cargar: recarga la tabla y avisa */
  onCargado: (mensaje: string) => void;
}

const COLUMNAS = 'Producto · Formato · Línea · Inicio programado · Fin programado · m² programados';

/**
 * Carga del programa SIN subir archivos (riesgo de malware): el usuario copia las filas
 * en Excel y las pega aquí. Vista previa (filas válidas, avisos y rechazadas) y luego
 * "Confirmar carga", que pide la clave y graba todo o nada.
 */
export function CargarPrograma({ onCerrar, onCargado }: CargarProgramaProps) {
  const [texto, setTexto] = useState('');
  const [previa, setPrevia] = useState<Carga | null>(null);
  const [error, setError] = useState('');
  const [cargando, setCargando] = useState(false);
  const [pedirClave, setPedirClave] = useState(false);

  const verPrevia = async () => {
    if (!texto.trim()) return setError('Pega primero las filas copiadas del Excel.');
    setError('');
    setCargando(true);
    try {
      setPrevia(await validarPrograma(texto));
    } catch (err) {
      setPrevia(null);
      setError(err instanceof Error ? err.message : 'No se pudo revisar el texto.');
    } finally {
      setCargando(false);
    }
  };

  const confirmar = async (clave: string) => {
    const r = await cargarPrograma(texto, clave);
    setPedirClave(false);
    const { cargadas, codigo_desde, codigo_hasta, rechazadas } = r.resumen;
    onCargado(
      `${cargadas} ${cargadas === 1 ? 'lote nuevo' : 'lotes nuevos'} PROGRAMADO (${codigo_desde}${codigo_hasta && codigo_hasta !== codigo_desde ? ` a ${codigo_hasta}` : ''})` +
        (rechazadas ? `; ${rechazadas} ${rechazadas === 1 ? 'fila rechazada no se cargó' : 'filas rechazadas no se cargaron'}.` : '.'),
    );
  };

  const r = previa?.resumen;
  const rechazadas = previa?.filas.filter((f) => f.estado === 'RECHAZADA') ?? [];
  const conAviso = previa?.filas.filter((f) => f.estado === 'AVISO') ?? [];

  return (
    <div className={styles.prev}>
      <b>Cargar el programa desde Excel</b>
      <div className={styles.note} style={{ marginTop: 4 }}>
        En Excel, selecciona las filas (con o sin el encabezado), cópialas y pégalas aquí. No se sube ningún archivo. Columnas, en este orden: {COLUMNAS}. Fechas dd/mm/aaaa hh:mm en hora de Colombia; m² con coma decimal.
      </div>
      <textarea
        aria-label="Filas pegadas desde Excel"
        placeholder={`Pega aquí las filas de Excel\n${COLUMNAS.replace(/ · /g, '\t')}`}
        value={texto}
        onChange={(e) => {
          setTexto(e.target.value);
          setPrevia(null);
        }}
      />
      <div className={styles.err} role="alert">
        {error}
      </div>
      {!previa && (
        <>
          <button type="button" className={styles.pri} onClick={verPrevia} disabled={cargando}>
            {cargando ? 'Revisando…' : 'Vista previa'}
          </button>{' '}
          <button type="button" onClick={onCerrar}>
            Cancelar
          </button>
        </>
      )}

      {previa && r && (
        <>
          <div>Columnas reconocidas: Producto, Formato, Línea, Inicio programado, Fin programado, m² programados.</div>
          <div className={styles.ok}>
            {r.validas} {r.validas === 1 ? 'fila válida' : 'filas válidas'} · cada una entra como PROGRAMADO con su código único de lote
            {r.codigo_desde ? ` (${r.codigo_desde}${r.codigo_hasta !== r.codigo_desde ? ` a ${r.codigo_hasta}` : ''})` : ''}
          </div>
          {conAviso.length > 0 && (
            <div className={styles.wa}>
              {conAviso.length} {conAviso.length === 1 ? 'fila con aviso' : 'filas con aviso'} (se cargan igual): revisa la columna Aviso
            </div>
          )}
          {rechazadas.length > 0 && (
            <div className={styles.er}>
              {rechazadas.length} {rechazadas.length === 1 ? 'fila rechazada' : 'filas rechazadas'} (no se cargan):{' '}
              {rechazadas
                .slice(0, 5)
                .map((f) => `fila ${f.fila} ${f.mensaje ?? ''}`)
                .join('; ')}
              {rechazadas.length > 5 ? '…' : ''}
            </div>
          )}
          <div className={styles.tabw} style={{ marginTop: 8, maxHeight: 360, overflowY: 'auto' }}>
            <table>
              <thead>
                <tr>
                  <th>Fila</th>
                  <th>Producto</th>
                  <th>Formato</th>
                  <th>Línea</th>
                  <th>Inicio programado</th>
                  <th>Fin programado</th>
                  <th>m² programados</th>
                  <th>Código que recibirá</th>
                  <th>Aviso</th>
                </tr>
              </thead>
              <tbody>
                {previa.filas.map((f) => (
                  <tr key={f.fila}>
                    <td>{f.fila}</td>
                    <td>{f.producto ?? '—'}</td>
                    <td>{f.formato ?? '—'}</td>
                    <td>{f.linea_txt ?? '—'}</td>
                    <td>{f.inicio ? fmt(f.inicio) : (f.inicio_txt ?? '—')}</td>
                    <td>{f.fin ? fmt(f.fin) : (f.fin_txt ?? '—')}</td>
                    <td>{f.m2 != null && f.estado !== 'RECHAZADA' ? n0(f.m2, f.m2 % 1 ? 2 : 0) : (f.m2_txt ?? '—')}</td>
                    <td>{f.codigo ? <span className={styles.code}>{f.codigo}</span> : '—'}</td>
                    <td className={`${styles.msg} ${f.estado === 'RECHAZADA' ? styles.er : f.estado === 'AVISO' ? styles.wa : ''}`}>
                      {f.estado === 'RECHAZADA' ? `Rechazada: ${f.mensaje}` : (f.mensaje ?? '')}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <button type="button" className={styles.pri} onClick={() => setPedirClave(true)} disabled={!r.validas}>
            Confirmar carga
          </button>{' '}
          <button type="button" onClick={onCerrar}>
            Cancelar
          </button>
        </>
      )}

      {pedirClave && r && (
        <DialogoClave
          titulo="Confirmar carga del programa"
          subtitulo={`${r.validas} ${r.validas === 1 ? 'lote' : 'lotes'} nuevos PROGRAMADO`}
          conNota={false}
          textoBoton="Confirmar carga"
          textoAyuda="Se graba todo o nada. Los productos y formatos nuevos se crean solos."
          onConfirmar={(clave) => confirmar(clave)}
          onCerrar={() => setPedirClave(false)}
        />
      )}
    </div>
  );
}
