import { fechaHoraColombia } from '../../consola/fechaColombia';
import type { UsuarioAdmin } from './adminC3.service';
import a from './admin.module.css';

function estado(u: UsuarioAdmin): { texto: string; clase: string } {
  if (!u.activo) return { texto: 'Inactivo', clase: a.mute };
  if (u.bloqueado) return { texto: 'Bloqueado', clase: a.dan };
  if (u.debe_cambiar_password) return { texto: 'Debe cambiar clave', clase: a.warnT };
  return { texto: 'Activo', clase: a.ok };
}

/** Subvista Usuarios: tabla de usuarios; «Crear usuario» abre la gestión de usuarios que ya existe en la app */
export function Usuarios({ usuarios, onUsuarios }: { usuarios: UsuarioAdmin[]; onUsuarios?: () => void }) {
  return (
    <div className={a.g2}>
      <div className={a.pl}>
        <div className={a.plt}><span>Usuarios</span><span>{usuarios.length}</span></div>
        <div className={a.row} style={{ marginBottom: 10 }}>
          <button type="button" className={`${a.btn} ${a.pri}`} disabled={!onUsuarios} onClick={onUsuarios}>Gestionar usuarios</button>
          <span className={a.nota}>crear usuarios y restablecer contraseñas</span>
        </div>
        <table className={a.tabla}>
          <thead><tr><th>Usuario</th><th>Nombre o área</th><th>Rol base</th><th>Estado</th><th>Último acceso</th></tr></thead>
          <tbody>
            {usuarios.length === 0 && <tr><td colSpan={5} className={a.mute}>Sin usuarios</td></tr>}
            {usuarios.map((u) => {
              const e = estado(u);
              return (
                <tr key={u.usuario_id}>
                  <td>{u.username}</td>
                  <td className={a.f}>{u.nombre ?? '—'}</td>
                  <td>{u.roles.join(', ') || '—'}</td>
                  <td className={e.clase}>{e.texto}</td>
                  <td>{fechaHoraColombia(u.ultimo_acceso)}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <div className={a.pl}>
        <div className={a.plt}><span>Crear un usuario nuevo</span><span /></div>
        <p className={a.nota} style={{ marginTop: 0 }}>La contraseña la define la persona en su primer ingreso (enlace de activación). Aquí no se muestra ni se guarda.</p>
        <div className={a.row} style={{ marginTop: 10 }}>
          <button type="button" className={`${a.btn} ${a.pri}`} disabled={!onUsuarios} onClick={onUsuarios}>Crear usuario</button>
          <span className={a.nota}>Abre la gestión de usuarios.</span>
        </div>
      </div>
    </div>
  );
}
