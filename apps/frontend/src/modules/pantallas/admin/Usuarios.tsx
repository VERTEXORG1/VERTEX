import { useCallback, useState } from 'react';
import type { ReactNode } from 'react';
import { crearUsuario, editarUsuario, listarRoles, listarUsuarios, reactivarUsuario, restablecerPassword, retirarUsuario, suspenderUsuario } from '../../admin/usuarios.service';
import type { DatosUsuario, NuevoUsuario, UsuarioListado } from '../../admin/usuarios.service';
import { leerSesion } from '../../auth/auth.service';
import { ReauthModal } from '../../auth/ReauthModal';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import { BotonReintentar } from '../../dashboard/BotonReintentar';
import { useBackend } from '../../dashboard/useBackend';
import { ALTA_VACIA, ClaveTemporal, CrearUsuario, EditarUsuario } from './UsuarioDialogos';
import type { Alta, Temporal } from './UsuarioDialogos';
import a from './admin.module.css';

/** Acción que espera la clave del administrador */
type Pendiente =
  | { tipo: 'crear'; datos: NuevoUsuario }
  | { tipo: 'editar'; usuario: UsuarioListado; datos: DatosUsuario }
  | { tipo: 'suspender' | 'reactivar' | 'restablecer' | 'retirar'; usuario: UsuarioListado };

/** Título y texto de la confirmación con clave */
function textoConfirmar(p: Pendiente): { titulo: string; descripcion: string } {
  const clave = 'Confirma tu propia contraseña para continuar.';
  if (p.tipo === 'crear') return { titulo: `Crear el usuario ${p.datos.username}`, descripcion: clave };
  const u = p.usuario.username;
  if (p.tipo === 'editar') return { titulo: `Guardar los cambios de ${u}`, descripcion: clave };
  if (p.tipo === 'suspender') return { titulo: `Suspender a ${u}`, descripcion: `No podrá entrar hasta que lo reactives. ${clave}` };
  if (p.tipo === 'reactivar') return { titulo: `Reactivar a ${u}`, descripcion: clave };
  if (p.tipo === 'retirar') return { titulo: `Retirar a ${u}`, descripcion: `Si no tiene historial se borra del todo; si lo tiene, sale de la lista y se conserva su registro. ${clave}` };
  return { titulo: `Restablecer la contraseña de ${u}`, descripcion: clave };
}

const DIBUJOS: Record<'lapiz' | 'pausa' | 'reanudar' | 'llave' | 'papelera', ReactNode> = {
  lapiz: <path d="M4 20l1-4L16.5 4.5a2.1 2.1 0 0 1 3 3L8 19l-4 1zM14.5 6.5l3 3" />,
  pausa: <path d="M9 5v14M15 5v14" />,
  reanudar: <path d="M8 5l11 7-11 7z" />,
  llave: <path d="M12 12l8-8M17 7l2.5 2.5M12 16a4 4 0 1 1-8 0 4 4 0 0 1 8 0z" />,
  papelera: <path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5" />,
};

/** Acción de una fila: solo el dibujo; el nombre (o el motivo por el que no se puede) sale al pasar el cursor */
function Icono({ dibujo, nombre, motivo, disabled, peligro, onClick }: { dibujo: keyof typeof DIBUJOS; nombre: string; motivo: string; disabled: boolean; peligro?: boolean; onClick: () => void }) {
  return (
    <button type="button" className={`${a.btn} ${a.icono} ${peligro ? a.iconoPeligro : ''}`} aria-label={nombre} title={disabled ? motivo : nombre} disabled={disabled} onClick={onClick}>
      <svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
        {DIBUJOS[dibujo]}
      </svg>
    </button>
  );
}

function estado(u: UsuarioListado): { texto: string; clase: string } {
  if (!u.activo) return { texto: 'Suspendido', clase: a.mute };
  if (u.bloqueado) return { texto: 'Bloqueado', clase: a.dan };
  if (u.debe_cambiar_password) return { texto: 'Debe cambiar clave', clase: a.warnT };
  return { texto: 'Activo', clase: a.ok };
}

/** Subvista Usuarios: la lista con sus acciones. Cada cambio pide la clave del administrador y vuelve a cargar la lista */
export function Usuarios() {
  const sesion = leerSesion();
  const esAdministrador = !!sesion?.rol.includes('ADMINISTRADOR');
  const [version, setVersion] = useState(0);
  const lista = useBackend(`adm|usuarios|${version}`, () => listarUsuarios());
  const catalogo = useBackend('adm|catalogo-roles', () => listarRoles());
  // Mientras se refresca (o si falla) queda a la vista la lista anterior
  const [usuarios, setUsuarios] = useState<UsuarioListado[] | null>(null);
  if (lista.status === 'data' && lista.data !== usuarios) setUsuarios(lista.data);
  const roles = catalogo.status === 'data' ? catalogo.data : [];

  const [alta, setAlta] = useState<Alta | null>(null);
  const [edicion, setEdicion] = useState<{ usuario: UsuarioListado; datos: DatosUsuario } | null>(null);
  const [pendiente, setPendiente] = useState<Pendiente | null>(null);
  const [retirado, setRetirado] = useState('');
  const [temporal, setTemporal] = useState<Temporal | null>(null);
  const cerrarAlta = useCallback(() => setAlta(null), []);
  const cerrarEdicion = useCallback(() => setEdicion(null), []);
  const cerrarPendiente = useCallback(() => setPendiente(null), []);

  const nombreRol = (codigo: string) => roles.find((r) => r.codigo === codigo)?.nombre ?? codigo;
  // Solo un administrador crea a otro (el backend también lo exige)
  const rolesAsignables = roles.filter((r) => esAdministrador || r.codigo !== 'ADMINISTRADOR');

  function pedir(p: Pendiente) {
    setRetirado('');
    setPendiente(p);
  }
  function abrirAlta() {
    setRetirado('');
    setAlta(ALTA_VACIA);
  }
  function abrirEdicion(u: UsuarioListado) {
    setRetirado('');
    setEdicion({ usuario: u, datos: { nombre: u.nombre, email: u.email ?? '', rol: u.roles[0] ?? '' } });
  }

  async function confirmar(password: string) {
    if (!pendiente) return;
    if (pendiente.tipo === 'crear') {
      const r = await crearUsuario(pendiente.datos, password);
      setTemporal({ username: pendiente.datos.username, password: r.password_temporal, creado: true });
      setAlta(null);
    } else if (pendiente.tipo === 'editar') {
      await editarUsuario(pendiente.usuario.usuario_id, pendiente.datos, password);
      setEdicion(null);
    } else if (pendiente.tipo === 'suspender') {
      await suspenderUsuario(pendiente.usuario.usuario_id, password);
    } else if (pendiente.tipo === 'reactivar') {
      await reactivarUsuario(pendiente.usuario.usuario_id, password);
    } else if (pendiente.tipo === 'retirar') {
      const { borrado } = await retirarUsuario(pendiente.usuario.usuario_id, password);
      const u = pendiente.usuario.username;
      setRetirado(borrado ? `${u} no tenía historial: se borró del todo.` : `${u} tenía historial: salió de la lista y se conserva su registro.`);
    } else {
      const r = await restablecerPassword(pendiente.usuario.usuario_id, password);
      setTemporal({ username: pendiente.usuario.username, password: r.password_temporal, creado: false });
    }
    setPendiente(null);
    setVersion((v) => v + 1);
  }

  const fallos = [lista, catalogo].flatMap((e) => (e.status === 'error' ? [e] : []));

  return (
    <>
      {fallos.map((e, i) => (
        <div key={i} className={a.err} role="alert">
          <span>{e.message}</span>
          {e.reintentar && <BotonReintentar onClick={e.reintentar} />}
        </div>
      ))}
      <p className={`${a.exito} ${a.avisoUsuarios}`} role="status">{retirado}</p>
      {!usuarios && lista.status === 'loading' && <p className={a.nota}>Cargando…</p>}
      {usuarios && (
        <div className={a.pl}>
          <div className={a.plt}><span>Usuarios</span><span>{usuarios.length}</span></div>
          <div className={a.row} style={{ marginBottom: 10, justifyContent: 'flex-end' }}>
            <button type="button" className={`${a.btn} ${a.pri}`} disabled={!roles.length} onClick={abrirAlta}>Crear usuario</button>
          </div>
          <div className={a.desliza}>
            <table className={`${a.tabla} ${a.usuarios}`}>
              <thead>
                <tr>
                  <th>Usuario</th><th>Nombre o área</th><th className={a.correo}>Correo</th><th>Rol base</th><th>Estado</th><th>Último acceso</th><th aria-label="Acciones" />
                </tr>
              </thead>
              <tbody>
                {usuarios.length === 0 && <tr><td colSpan={7} className={a.mute}>Sin usuarios</td></tr>}
                {usuarios.map((u) => {
                  const e = estado(u);
                  const propio = u.usuario_id === sesion?.userId;
                  const protegido = u.roles.includes('ADMINISTRADOR') && !esAdministrador;
                  return (
                    <tr key={u.usuario_id}>
                      <td className={a.corta} title={u.username}>{u.username}</td>
                      <td className={a.f}>{u.nombre || '—'}</td>
                      <td className={`${a.corta} ${a.correo}`} title={u.email ?? undefined}>{u.email ?? '—'}</td>
                      <td>{u.roles.map(nombreRol).join(', ') || '—'}</td>
                      <td className={e.clase}>{e.texto}</td>
                      <td>{fechaHoraColombia(u.ultimo_acceso)}</td>
                      <td className={a.celdaIconos}>
                        <div className={a.iconos}>
                          <Icono dibujo="lapiz" nombre={`Editar a ${u.username}`} disabled={protegido} motivo="Solo un administrador edita a otro administrador" onClick={() => abrirEdicion(u)} />
                          <Icono
                            dibujo={u.activo ? 'pausa' : 'reanudar'}
                            nombre={`${u.activo ? 'Suspender' : 'Reactivar'} a ${u.username}`}
                            disabled={propio || protegido}
                            motivo={propio ? 'No puedes suspender tu propio usuario' : 'Solo un administrador suspende a otro administrador'}
                            onClick={() => pedir({ tipo: u.activo ? 'suspender' : 'reactivar', usuario: u })}
                          />
                          <Icono
                            dibujo="llave"
                            nombre={`Restablecer la contraseña de ${u.username}`}
                            disabled={propio || protegido || !u.activo}
                            motivo={propio ? 'Tu propia contraseña no se restablece aquí' : protegido ? 'Solo un administrador restablece a otro administrador' : 'El usuario está suspendido'}
                            onClick={() => pedir({ tipo: 'restablecer', usuario: u })}
                          />
                          <Icono
                            dibujo="papelera"
                            nombre={`Retirar a ${u.username}`}
                            peligro
                            disabled={propio || protegido}
                            motivo={propio ? 'No puedes retirar tu propio usuario' : 'Solo un administrador retira a otro administrador'}
                            onClick={() => pedir({ tipo: 'retirar', usuario: u })}
                          />
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}

      <div className={a.dialogos}>
        {/* Al pedir la clave el formulario se guarda: si se cancela, vuelve con lo escrito */}
        {alta && !pendiente && (
          <CrearUsuario alta={alta} roles={rolesAsignables} onCambio={setAlta} onCrear={(datos) => pedir({ tipo: 'crear', datos })} onCancelar={cerrarAlta} />
        )}
        {edicion && !pendiente && (
          <EditarUsuario
            usuario={edicion.usuario}
            datos={edicion.datos}
            roles={rolesAsignables}
            propio={edicion.usuario.usuario_id === sesion?.userId}
            onCambio={(datos) => setEdicion({ ...edicion, datos })}
            onGuardar={(datos) => pedir({ tipo: 'editar', usuario: edicion.usuario, datos })}
            onCancelar={cerrarEdicion}
          />
        )}
        {pendiente && <ReauthModal {...textoConfirmar(pendiente)} onConfirmar={confirmar} onCancelar={cerrarPendiente} />}
        {temporal && <ClaveTemporal temporal={temporal} onCerrar={() => setTemporal(null)} />}
      </div>
    </>
  );
}
