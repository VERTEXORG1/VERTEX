import { useState } from 'react';
import { ATAJOS } from '../../../contracts/roles';
import type { GuardarAccion, GuardarPermisos, NivelGuardado, NivelPestana, RespuestaRoles } from '../../../contracts/roles';
import { ReauthModal } from '../../auth/ReauthModal';
import { fetchRoles, guardarAccionRol, guardarRoles, guardarRolesRol } from './pantallaAdmin.service';
import a from './admin.module.css';

const TEXTO: Record<NivelPestana, string> = { NO: '—', VER: 'Ver', EDITAR: 'Editar' };
const CLASE: Record<NivelPestana, string> = { NO: a.nivNo, VER: a.nivVer, EDITAR: a.nivEditar };
const ATAJO_TXT = { todo: 'Todo', pye: 'Ver Planta y Equipos', prod: 'Solo Producción' } as const;
type Atajo = keyof typeof ATAJOS;

interface FilaVista {
  clave: string;
  titulo: string;
  sub: string;
  esAdmin: boolean;
  verCostos: boolean;
  cargarOrdenes: boolean;
  niveles: Record<string, NivelPestana>;
  propios: string[] | null; // null: es un rol (no hereda)
}

/** Subvista Roles (boceto rolesMatriz): permisos por pestaña, por rol y por usuario; cada cambio se guarda al instante */
export function Roles({ datos }: { datos: RespuestaRoles }) {
  const [d, setD] = useState(datos);
  const [aviso, setAviso] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const [pendiente, setPendiente] = useState<{ clave: string; esRol: boolean; titulo: string; permitido: boolean } | null>(null);
  const editables = d.filas.filter((f) => !f.esAdmin);
  const [elegido, setElegido] = useState(editables[0]?.usuarioId ?? '');

  async function guardar(envio: () => Promise<RespuestaRoles>) {
    setAviso(null);
    setOcupado(true);
    try {
      setD(await envio());
    } catch (e) {
      setAviso(`No se guardó: ${e instanceof Error ? e.message : String(e)}`);
      try { setD(await fetchRoles()); } catch { /* se queda el estado anterior */ }
    } finally {
      setOcupado(false);
    }
  }

  function cambiarUsuario(usuarioId: string, codigo: string, nivel: NivelGuardado) {
    const f = d.filas.find((x) => x.usuarioId === usuarioId);
    const p = d.pestanas.find((x) => x.codigo === codigo);
    if (!f || !p) return;
    const cuerpo: GuardarPermisos = { matriz: [{ pestana: codigo, nivel }], motivo: `${f.username}: ${p.nombre} pasa a «${nivel === 'HEREDA' ? 'Hereda' : TEXTO[nivel]}»` };
    void guardar(() => guardarRoles(usuarioId, cuerpo));
  }

  function cambiarRol(rol: string, codigo: string, nivel: NivelGuardado) {
    const p = d.pestanas.find((x) => x.codigo === codigo);
    if (!p || nivel === 'HEREDA') return;
    const cuerpo: GuardarPermisos = { matriz: [{ pestana: codigo, nivel }], motivo: `${rol}: ${p.nombre} pasa a «${TEXTO[nivel]}»` };
    void guardar(() => guardarRolesRol(rol, cuerpo));
  }

  function atajo(k: Atajo) {
    const f = d.filas.find((x) => x.usuarioId === elegido);
    if (!f || f.esAdmin) return;
    const cuerpo: GuardarPermisos = { matriz: d.pestanas.map((p) => ({ pestana: p.codigo, nivel: ATAJOS[k](p.codigo) })), motivo: `${f.username}: atajo «${ATAJO_TXT[k]}»` };
    void guardar(() => guardarRoles(f.usuarioId, cuerpo));
  }

  /** Casilla «Cargar órdenes»: pide la clave del administrador y guarda la acción por rol o por usuario */
  async function confirmarAccion(password: string) {
    if (!pendiente) return;
    try {
      const cuerpo: GuardarAccion = { accion: 'CARGAR_ORDENES_MANT', permitido: pendiente.permitido, password_actual: password, ...(pendiente.esRol ? { rolCodigo: pendiente.clave } : { usuarioId: pendiente.clave }) };
      setD(await guardarAccionRol(cuerpo));
      setPendiente(null);
    } catch (e) {
      throw new Error(e instanceof Error ? e.message : String(e));
    }
  }

  function tabla(filas: FilaVista[], cabecera: string, onCambio: (clave: string, pestana: string, nivel: NivelGuardado) => void) {
    return (
      <div className={a.lista}>
        <table className={a.tabla}>
          <thead>
            <tr><th>{cabecera}</th>{d.pestanas.map((p) => <th key={p.codigo}>{p.nombre}</th>)}<th>Pesos</th><th>Cargar órdenes</th></tr>
          </thead>
          <tbody>
            {filas.map((f) => (
              <tr key={f.clave}>
                <td className={a.celdaRol}>{f.titulo}<br /><small>{f.sub}</small></td>
                {d.pestanas.map((p) => {
                  const n: NivelPestana = f.esAdmin ? 'EDITAR' : (f.niveles[p.codigo] ?? 'NO');
                  const hereda = f.propios !== null && !f.esAdmin && !f.propios.includes(p.codigo);
                  return (
                    <td key={p.codigo}>
                      <select
                        className={`${a.selR} ${CLASE[n]}`}
                        aria-label={`${f.titulo} ${p.nombre}`}
                        value={hereda ? 'HEREDA' : n}
                        disabled={f.esAdmin || ocupado || p.codigo === 'ADMINISTRACION'}
                        onChange={(e) => onCambio(f.clave, p.codigo, e.target.value as NivelGuardado)}
                      >
                        {f.propios !== null && <option value="HEREDA">{hereda ? `Hereda (${TEXTO[n]})` : 'Hereda'}</option>}
                        {(['NO', 'VER', 'EDITAR'] as NivelPestana[]).map((v) => <option key={v} value={v}>{TEXTO[v]}</option>)}
                      </select>
                    </td>
                  );
                })}
                <td className={a.cen}>{f.verCostos ? '●' : '🔒'}</td>
                <td className={a.cen}>
                  <input
                    type="checkbox"
                    aria-label={`${f.titulo} Cargar órdenes`}
                    checked={f.cargarOrdenes}
                    disabled={f.esAdmin || ocupado}
                    onChange={(e) => setPendiente({ clave: f.clave, esRol: f.propios === null, titulo: f.titulo, permitido: e.target.checked })}
                  />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    );
  }

  const filasRol: FilaVista[] = (d.roles ?? []).map((r) => ({ clave: r.codigo, titulo: r.codigo, sub: r.nombre, esAdmin: r.esAdmin, verCostos: r.verCostos, cargarOrdenes: r.cargarOrdenes === true, niveles: r.niveles, propios: null }));
  const filasUsuario: FilaVista[] = d.filas.map((f) => ({ clave: f.usuarioId, titulo: f.username, sub: f.rolBase ?? '—', esAdmin: f.esAdmin, verCostos: f.verCostos, cargarOrdenes: f.cargarOrdenes === true, niveles: f.niveles, propios: f.propios ?? [] }));

  return (
    <>
      {aviso && <p className={`${a.nota} ${a.dan}`} role="alert">{aviso}</p>}
      <p className={a.nota} style={{ margin: '0 0 6px' }}>Por rol</p>
      {tabla(filasRol, 'Rol', cambiarRol)}
      <p className={a.nota} style={{ margin: '14px 0 6px' }}>Por usuario</p>
      <div className={a.row} style={{ marginBottom: 10 }}>
        <span className={a.nota} style={{ margin: 0 }}>Atajos:</span>
        {(Object.keys(ATAJO_TXT) as Atajo[]).map((k) => (
          <button key={k} type="button" className={a.btn} disabled={ocupado || !elegido} onClick={() => atajo(k)}>{ATAJO_TXT[k]}</button>
        ))}
        <select className={a.selR} aria-label="Usuario del atajo" value={elegido} onChange={(e) => setElegido(e.target.value)}>
          {editables.map((f) => <option key={f.usuarioId} value={f.usuarioId}>{f.username}</option>)}
        </select>
      </div>
      {tabla(filasUsuario, 'Usuario', cambiarUsuario)}
      <p className={a.nota}>Los cambios de permisos quedan en Registros (área Roles).</p>
      {pendiente && (
        <ReauthModal
          titulo={pendiente.permitido ? 'Permitir cargar órdenes' : 'Quitar cargar órdenes'}
          descripcion={`${pendiente.titulo}: ${pendiente.permitido ? 'podrá' : 'ya no podrá'} cargar órdenes de mantenimiento. Confirma tu contraseña.`}
          onConfirmar={confirmarAccion}
          onCancelar={() => setPendiente(null)}
        />
      )}
    </>
  );
}
