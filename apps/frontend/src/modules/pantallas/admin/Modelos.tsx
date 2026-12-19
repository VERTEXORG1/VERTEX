import { useState } from 'react';
import { fechaColombia } from '../../consola/fechaColombia';
import type { ModeloInversor } from './pantallaAdmin.service';
import { fx } from './formato';
import a from './admin.module.css';

/** Dirección Modbus: hexadecimal de 4 cifras (el decimal va en el título) */
function dir(v: number | string | null): React.ReactNode {
  if (v === null || v === undefined || v === '') return '';
  if (typeof v === 'number') return <span title={`decimal ${v}`}>{v.toString(16).toUpperCase().padStart(4, '0')}</span>;
  return v;
}
const escala = (v: number | string | null) => (typeof v === 'number' ? fx(v, Number.isInteger(v) ? 0 : 3) : (v ?? '—'));

/** Subvista Modelos: tabla de modelos y mapa de registros del elegido (clic en la fila) */
export function Modelos({ modelos }: { modelos: ModeloInversor[] }) {
  const [id, setId] = useState<string | null>(null);
  const sel = modelos.find((m) => String(m.modeloInversorId) === id) ?? modelos.find((m) => m.registros.length > 0) ?? modelos[0] ?? null;
  return (
    <>
      <div className={a.g2}>
        <div className={a.pl}>
          <div className={a.plt}><span>Modelos de inversor dados de alta</span><span>ModelosInversor</span></div>
          <table className={a.tabla}>
            <thead><tr><th>Marca</th><th>Modelo</th><th>Comunicación</th><th>Inversores</th><th>Estado</th></tr></thead>
            <tbody>
              {modelos.length === 0 && <tr><td colSpan={5} className={a.mute}>Sin modelos dados de alta</td></tr>}
              {modelos.map((m) => (
                <tr key={String(m.modeloInversorId)} className={`${a.ck} ${sel === m ? a.selFila : ''}`} onClick={() => setId(String(m.modeloInversorId))} aria-selected={sel === m}>
                  <td className={a.f}>{m.marca}</td>
                  <td className={a.f}>{m.modelo}</td>
                  <td>{[m.protocolo, m.baudios ? fx(m.baudios) : null, m.paridad].filter(Boolean).join(' · ') || '—'}</td>
                  <td>{fx(m.inversores)}</td>
                  <td className={m.activo ? a.ok : a.mute}>{m.activo ? 'Activo' : 'Inactivo'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <div className={a.pl}>
          <div className={a.plt}><span>Alta de un modelo nuevo de inversor</span><span>tanda 2</span></div>
          <div className={a.frm}>
            <label htmlFor="m-marca">Marca</label><input id="m-marca" className={a.inp} disabled placeholder="p. ej. Yaskawa, ABB, Siemens" />
            <label htmlFor="m-modelo">Modelo</label><input id="m-modelo" className={a.inp} disabled placeholder="p. ej. GA700" />
            <label htmlFor="m-proto">Protocolo</label><select id="m-proto" className={a.inp} disabled><option>MODBUS_RTU</option></select>
            <label htmlFor="m-ser">Velocidad · paridad</label><select id="m-ser" className={a.inp} disabled><option>19 200 8E1</option></select>
          </div>
          <div className={a.row} style={{ marginTop: 10 }}>
            <button type="button" className={`${a.btn} ${a.pri}`} disabled>Dar de alta</button>
            <span className={a.nota}>Llega en la tanda 2.</span>
          </div>
        </div>
      </div>
      <div className={a.sec}>Mapa de registros{sel ? ` · ${sel.marca} ${sel.modelo}` : ''}</div>
      <div className={a.lista}>
        <table className={a.tabla}>
          <thead><tr><th>Variable (magnitud física)</th><th>Registro</th><th>Registro alto</th><th>Tipo</th><th>Escala</th><th>Unidad</th><th>Columna de lectura</th><th>Confirmado en banco</th><th>Vigente desde</th></tr></thead>
          <tbody>
            {(!sel || sel.registros.length === 0) && <tr><td colSpan={9} className={a.mute}>Este modelo no tiene registros en el mapa</td></tr>}
            {sel?.registros.map((r) => (
              <tr key={String(r.mapaId)}>
                <td title={r.variableNombre ?? undefined}>{r.variableCodigo}</td>
                <td>{dir(r.registro)}</td>
                <td>{dir(r.registroAlto)}</td>
                <td>{r.tipoDato ?? '—'}</td>
                <td>{escala(r.escala)}</td>
                <td>{r.unidad ?? '—'}</td>
                <td>{r.columnaLectura ?? '—'}</td>
                <td className={r.confirmado ? a.ok : a.warnT}>{r.confirmado ? 'sí' : 'por confirmar'}</td>
                <td>{fechaColombia(r.vigenteDesde)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className={a.nota}>Las direcciones se confirman en el banco de pruebas (MapaRegistrosInversor.confirmado).</p>
    </>
  );
}
