import { fechaHoraColombia } from '../../consola/fechaColombia';
import type { UsuarioAdmin } from './pantallaAdmin.service';
import a from './admin.module.css';

function estado(u: UsuarioAdmin): { texto: string; clase: string } {
  if (!u.activo) return { texto: 'Inactivo', clase: a.mute };
  if (u.bloqueado) return { texto: 'Bloqueado', clase: a.dan };
  if (u.debe_cambiar_password) return { texto: 'Debe cambiar clave', clase: a.warnT };
  return { texto: 'Activo', clase: a.ok };
}

/** Subvista Usuarios: tabla de usuarios; «Gestionar usuarios» abre la gestión de usuarios que ya existe en la app */
export function Usuarios({ usuarios, onUsuarios }: { usuarios: UsuarioAdmin[]; onUsuarios?: () => void }) {
  return (
    <div>
      <div className={a.pl}>
        <div className={a.plt}><span>Usuarios</span><span>{usuarios.length}</span></div>
        <div className={a.row} style={{ marginBottom: 10, justifyContent: 'flex-end' }}>
          <button type="button" className={`${a.btn} ${a.pri}`} disabled={!onUsuarios} onClick={onUsuarios}>Gestionar usuarios</button>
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
    </div>
  );
}
