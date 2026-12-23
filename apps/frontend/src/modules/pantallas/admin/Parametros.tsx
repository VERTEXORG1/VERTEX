import { useState } from 'react';
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import { AMBITOS } from '../../../contracts/tablas';
import type { Ambito, ParametroFila } from '../../../contracts/tablas';
import { fetchParametros, guardarVigencia } from './pantallaAdmin.service';
import a from './admin.module.css';
import { Fecha } from '../produccion/FechaHora';

/** Hoy en Colombia (AAAA-MM-DD) */
const hoyColombia = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota' }).format(new Date());

interface Borrador { clave: string; valor: string; ambito: Ambito; ambitoId: string; desde: string; motivo: string }
const vacio = (): Borrador => ({ clave: '', valor: '', ambito: 'GLOBAL', ambitoId: '', desde: hoyColombia(), motivo: '' });

/** Parametros del boceto: «Ámbito» (filtro) y «Parámetros vigentes» con «+ Agregar vigencia» */
export function Parametros({ soloLectura = false }: { soloLectura?: boolean } = {}) {
  const [ambito, setAmbito] = useState('');
  const [elemento, setElemento] = useState('');
  const [historial, setHistorial] = useState(false);
  const [version, setVersion] = useState(0);
  const [nueva, setNueva] = useState<Borrador | null>(null);
  const [aviso, setAviso] = useState<string | null>(null);
  const [guardando, setGuardando] = useState(false);
  const datos = useBackend(`adm|param|${ambito}|${elemento}|${historial ? 1 : 0}|${version}`, () => fetchParametros(ambito, elemento, historial));

  async function guardar() {
    if (!nueva) return;
    setAviso(null);
    setGuardando(true);
    try {
      await guardarVigencia({
        clave: nueva.clave.trim(),
        ambito: nueva.ambito,
        ambitoId: nueva.ambito === 'GLOBAL' ? null : nueva.ambitoId.trim() || null,
        valor: nueva.valor.trim(),
        vigenteDesde: nueva.desde ? `${nueva.desde}T05:00:00Z` : null,
        motivo: nueva.motivo.trim(),
      });
      setNueva(null);
      setVersion((v) => v + 1);
    } catch (e) {
      setAviso(e instanceof Error ? e.message : 'No se pudo guardar la vigencia');
    } finally {
      setGuardando(false);
    }
  }
  const cambiar = (c: Partial<Borrador>) => setNueva((n) => (n ? { ...n, ...c } : n));
  const filas: ParametroFila[] = datos.status === 'data' ? datos.data : [];

  return (
    <>
      <div className={a.pl}>
        <div className={a.plt}><span>Ámbito</span><span>filtro</span></div>
        <div className={a.filtros}>
          <select className={a.inp} aria-label="Filtro de ámbito" value={ambito} onChange={(e) => setAmbito(e.target.value)}>
            <option value="">Todos los ámbitos</option>
            {AMBITOS.map((x) => <option key={x} value={x}>{x}</option>)}
          </select>
          <input className={a.inp} aria-label="Filtro de elemento" placeholder="Elemento (número)" value={elemento} disabled={!ambito || ambito === 'GLOBAL'} onChange={(e) => setElemento(e.target.value)} />
          <label className={a.nota} style={{ margin: 0 }}>
            <input type="checkbox" checked={historial} onChange={(e) => setHistorial(e.target.checked)} /> ver historial
          </label>
          <span style={{ marginLeft: 'auto' }}>
            {!soloLectura && <button type="button" className={a.btn} disabled={nueva !== null} onClick={() => { setAviso(null); setNueva(vacio()); }}>+ Agregar vigencia</button>}
          </span>
        </div>
      </div>
      <div className={a.pl}>
        <div className={a.plt}><span>Parámetros vigentes</span><span>{historial ? 'con historial' : 'valor con vigencia'}</span></div>
        {aviso && <div className={a.err} role="alert"><span>{aviso}</span></div>}
        {datos.status === 'error' && (
          <div className={a.err} role="alert"><span>{datos.message}</span>{datos.reintentar && <BotonReintentar onClick={datos.reintentar} />}</div>
        )}
        {datos.status !== 'error' && (
          <div className={a.lista}>
            <table className={a.tabla}>
              <thead><tr><th>Clave</th><th>Valor</th><th>Ámbito</th><th>Elemento</th><th>Vigente desde</th>{historial && <th>Vigente hasta</th>}<th>Nota</th></tr></thead>
              <tbody>
                {nueva && (
                  <tr className={a.tnueva}>
                    <td><input className={a.inp} aria-label="Clave" value={nueva.clave} onChange={(e) => cambiar({ clave: e.target.value })} placeholder="clave" /></td>
                    <td><input className={a.inp} aria-label="Valor" value={nueva.valor} onChange={(e) => cambiar({ valor: e.target.value })} /></td>
                    <td>
                      <select className={a.inp} aria-label="Ámbito" value={nueva.ambito} onChange={(e) => cambiar({ ambito: e.target.value as Ambito })}>
                        {AMBITOS.map((x) => <option key={x} value={x}>{x}</option>)}
                      </select>
                    </td>
                    <td><input className={a.inp} aria-label="Elemento" value={nueva.ambitoId} disabled={nueva.ambito === 'GLOBAL'} onChange={(e) => cambiar({ ambitoId: e.target.value })} /></td>
                    <td><Fecha lleno etiqueta="Vigente desde" valor={nueva.desde} onCambio={(v) => cambiar({ desde: v })} /></td>
                    {historial && <td />}
                    <td>
                      <input className={a.inp} aria-label="Motivo" value={nueva.motivo} onChange={(e) => cambiar({ motivo: e.target.value })} placeholder="Motivo del cambio" />
                      <span style={{ display: 'flex', gap: 5, marginTop: 4 }}>
                        <button type="button" className={a.btn} disabled={guardando} onClick={() => void guardar()}>Guardar</button>
                        <button type="button" className={a.btn} disabled={guardando} onClick={() => { setNueva(null); setAviso(null); }}>Cancelar</button>
                      </span>
                    </td>
                  </tr>
                )}
                {datos.status !== 'data' ? (
                  <tr><td colSpan={7} className={a.mute}>Cargando…</td></tr>
                ) : filas.length === 0 ? (
                  <tr><td colSpan={7} className={a.mute}>Sin filas</td></tr>
                ) : (
                  filas.map((f) => (
                    <tr key={f.id}>
                      <td>{f.clave}</td><td>{f.valor}</td><td>{f.ambito}</td><td>{f.ambitoId ?? ''}</td>
                      <td>{fechaHoraColombia(f.vigenteDesde)}</td>
                      {historial && <td>{f.vigenteHasta ? fechaHoraColombia(f.vigenteHasta) : 'vigente'}</td>}
                      <td>{f.motivo ?? ''}</td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        )}
        <p className={a.nota}>Guardar cierra la fila vigente (vigente_hasta) y abre otra: el cálculo usa el valor vigente en el instante del dato. El valor de un ámbito más fino manda sobre el global.</p>
      </div>
    </>
  );
}
