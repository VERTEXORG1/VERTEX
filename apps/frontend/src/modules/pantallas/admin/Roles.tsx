import { useState } from 'react';
import { ATAJOS } from '../../../contracts/roles';
import type { AreaCatalogo, FilaPermisos, GuardarAccion, GuardarAreas, GuardarPermisos, NivelPestana, PestanaCatalogo, RespuestaRoles } from '../../../contracts/roles';
import { ReauthModal } from '../../auth/ReauthModal';
import { fetchRoles, guardarAccionRol, guardarAreaUsuario, guardarRoles, guardarRolesRol } from './pantallaAdmin.service';
import a from './admin.module.css';

/** Mismo orden que el árbol; un área nueva sale al final */
const ORDEN_ARBOL = ['PASTA', 'ESMALTE', 'PRENSAS', 'LINEAS', 'HORNOS', 'SELECCION_EMPAQUE', 'INSUMOS_GAS', 'MANTENIMIENTO'];
const lugar = (codigo: string) => (ORDEN_ARBOL.indexOf(codigo) + 1 || 99);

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
  esRol: boolean;
  gas?: FilaPermisos['gas'];
}

/** Subvista Roles (boceto rolesMatriz): áreas del árbol por rol y pestañas por usuario; cada cambio se guarda al instante */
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

  function cambiarUsuario(usuarioId: string, codigo: string, nivel: NivelPestana) {
    const f = d.filas.find((x) => x.usuarioId === usuarioId);
    const p = d.pestanas.find((x) => x.codigo === codigo);
    if (!f || !p) return;
    const cuerpo: GuardarPermisos = { matriz: [{ pestana: codigo, nivel }], motivo: `${f.username}: ${p.nombre} pasa a «${TEXTO[nivel]}»` };
    void guardar(() => guardarRoles(usuarioId, cuerpo));
  }

  function cambiarGas(usuarioId: string, nivel: NivelPestana | null) {
    void guardar(() => guardarAreaUsuario({ usuarioId, area: 'INSUMOS_GAS', nivel }));
  }

  /** Columna «Insumos de gas» (solo por usuario): '' = como el rol; el color es el del nivel que aplica */
  function celdaGas(f: FilaVista, gas: FilaPermisos['gas']) {
    const sinArea = !f.esAdmin && gas.rol === 'NO';
    const valor = f.esAdmin ? 'EDITAR' : sinArea ? 'NO' : (gas.propio ?? '');
    const aplica: NivelPestana = valor === '' ? gas.rol : valor;
    return (
      <td>
        <select
          className={`${a.selR} ${CLASE[aplica]}`}
          aria-label={`${f.titulo} Insumos de gas`}
          value={valor}
          disabled={f.esAdmin || sinArea || ocupado}
          onChange={(e) => cambiarGas(f.clave, (e.target.value || null) as NivelPestana | null)}
        >
          <option value="">Como el rol ({TEXTO[gas.rol]})</option>
          {(['NO', 'VER', 'EDITAR'] as NivelPestana[]).map((v) => <option key={v} value={v}>{TEXTO[v]}</option>)}
        </select>
      </td>
    );
  }

  function cambiarRol(rol: string, codigo: string, nivel: NivelPestana) {
    const p = d.areas.find((x) => x.codigo === codigo);
    if (!p) return;
    const cuerpo: GuardarAreas = { matriz: [{ area: codigo, nivel }], motivo: `${rol}: ${p.nombre} pasa a «${TEXTO[nivel]}»` };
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

  function tabla(filas: FilaVista[], cabecera: string, columnas: (AreaCatalogo | PestanaCatalogo)[], onCambio: (clave: string, codigo: string, nivel: NivelPestana) => void) {
    const conGas = filas.some((f) => f.gas);
    return (
      <div className={a.lista}>
        <table className={`${a.tabla} ${a.matriz}`}>
          <thead>
            <tr><th>{cabecera}</th>{columnas.map((p) => <th key={p.codigo}>{p.nombre}</th>)}{conGas && <th>Insumos de gas</th>}<th>Pesos</th><th>Cargar órdenes</th></tr>
          </thead>
          <tbody>
            {filas.map((f) => (
              <tr key={f.clave}>
                <td className={a.celdaRol}>{f.titulo}<br /><small>{f.sub}</small></td>
                {columnas.map((p) => {
                  const n: NivelPestana = f.esAdmin ? 'EDITAR' : (f.niveles[p.codigo] ?? 'NO');
                  return (
                    <td key={p.codigo}>
                      <select
                        className={`${a.selR} ${CLASE[n]}`}
                        aria-label={`${f.titulo} ${p.nombre}`}
                        value={n}
                        disabled={f.esAdmin || ocupado || p.codigo === 'ADMINISTRACION'}
                        onChange={(e) => onCambio(f.clave, p.codigo, e.target.value as NivelPestana)}
                      >
                        {(['NO', 'VER', 'EDITAR'] as NivelPestana[]).map((v) => <option key={v} value={v}>{TEXTO[v]}</option>)}
                      </select>
                    </td>
                  );
                })}
                {f.gas && celdaGas(f, f.gas)}
                <td className={a.cen}>{f.verCostos ? '●' : '🔒'}</td>
                <td className={a.cen}>
                  <input
                    type="checkbox"
                    aria-label={`${f.titulo} Cargar órdenes`}
                    checked={f.cargarOrdenes}
                    disabled={f.esAdmin || ocupado}
                    onChange={(e) => setPendiente({ clave: f.clave, esRol: f.esRol, titulo: f.titulo, permitido: e.target.checked })}
                  />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    );
  }

  const filasRol: FilaVista[] = d.roles.map((r) => ({ clave: r.codigo, titulo: r.codigo, sub: r.nombre, esAdmin: r.esAdmin, verCostos: r.verCostos, cargarOrdenes: r.cargarOrdenes === true, niveles: r.areas, esRol: true }));
  const filasUsuario: FilaVista[] = d.filas.map((f) => ({ clave: f.usuarioId, titulo: f.username, sub: f.rolBase ?? '—', esAdmin: f.esAdmin, verCostos: f.verCostos, cargarOrdenes: f.cargarOrdenes === true, niveles: f.niveles, esRol: false, gas: f.gas }));

  return (
    <>
      {aviso && <p className={`${a.nota} ${a.dan}`} role="alert">{aviso}</p>}
      <p className={a.nota} style={{ margin: '0 0 6px' }}>Por rol</p>
      {tabla(filasRol, 'Rol', [...d.areas].sort((x, y) => lugar(x.codigo) - lugar(y.codigo)), cambiarRol)}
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
      {tabla(filasUsuario, 'Usuario', d.pestanas, cambiarUsuario)}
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
