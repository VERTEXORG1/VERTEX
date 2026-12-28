import { useEffect, useId, useState } from 'react';
import type { FormEvent, ReactNode } from 'react';
import type { NivelPestana } from '../../../contracts/roles';
import authStyles from '../../auth/auth.module.css';
import styles from '../../admin/admin.module.css';
import type { DatosUsuario, NuevoUsuario, Rol, UsuarioListado } from '../../admin/usuarios.service';
import { CODIGO_PESTANA, PESTANAS } from '../pestanas';

/** Contraseña temporal recién generada: se muestra una vez y desaparece al cerrar */
export interface Temporal {
  username: string;
  password: string;
  creado: boolean;
}

/** Lo escrito en «Crear usuario»; vive fuera del diálogo para no perderse al pedir la clave */
export interface Alta extends DatosUsuario {
  username: string;
  niveles: Record<string, NivelPestana>;
}
export const ALTA_VACIA: Alta = { username: '', nombre: '', email: '', rol: 'CONSULTA', niveles: {} };

const USERNAME = /^[a-z0-9._-]{3,50}$/;
/** Pestañas que se le dan a un usuario; Administración es solo del administrador */
const PESTANAS_USUARIO = PESTANAS.filter((p) => p.clave !== 'admin').map((p) => ({ codigo: CODIGO_PESTANA[p.clave], texto: p.texto }));

function problemaDatos(d: DatosUsuario): string | null {
  if (!d.nombre) return 'El nombre es obligatorio.';
  if (d.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(d.email)) return 'El correo no es válido.';
  return d.rol ? null : 'Elige un rol.';
}

/** Marco común: título, error, botones y Escape. Sin `onCancelar` solo se cierra con su botón */
function Dialogo({ titulo, error, boton, ancho, onEnviar, onCancelar, children }: { titulo: string; error?: string; boton: string; ancho?: boolean; onEnviar: () => void; onCancelar?: () => void; children: ReactNode }) {
  const tituloId = useId();
  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onCancelar?.();
    };
    window.addEventListener('keydown', alTeclear);
    return () => window.removeEventListener('keydown', alTeclear);
  }, [onCancelar]);
  function enviar(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    onEnviar();
  }
  return (
    <div className={styles.overlay}>
      <form className={`${styles.modal} ${ancho ? styles.modalAncho : ''}`} role="dialog" aria-modal="true" aria-labelledby={tituloId} onSubmit={enviar} noValidate>
        <h2 id={tituloId} className={styles.modalTitle}>{titulo}</h2>
        {error && (
          <div className={authStyles.errorBanner} role="alert">
            <span>{error}</span>
          </div>
        )}
        {children}
        <div className={styles.modalActions}>
          {onCancelar && <button type="button" className={styles.botonSecundario} onClick={onCancelar}>Cancelar</button>}
          <button type="submit" className={styles.botonPrimario}>{boton}</button>
        </div>
      </form>
    </div>
  );
}

/** Nombre, correo y rol: los mismos campos al crear y al editar */
function CamposUsuario({ valor, roles, rolFijo, onCambio }: { valor: DatosUsuario; roles: Rol[]; rolFijo?: string; onCambio: (v: DatosUsuario) => void }) {
  const ids = { nombre: useId(), email: useId(), rol: useId() };
  const datos: DatosUsuario = { nombre: valor.nombre, email: valor.email, rol: valor.rol };
  return (
    <>
      <div className={authStyles.field}>
        <label htmlFor={ids.nombre} className={authStyles.label}>Nombre completo</label>
        <input id={ids.nombre} className={authStyles.input} value={valor.nombre} onChange={(e) => onCambio({ ...datos, nombre: e.target.value })} />
      </div>
      <div className={authStyles.field}>
        <label htmlFor={ids.email} className={authStyles.label}>Correo (opcional)</label>
        <input id={ids.email} className={authStyles.input} type="email" autoCapitalize="none" spellCheck={false} value={valor.email} onChange={(e) => onCambio({ ...datos, email: e.target.value })} />
      </div>
      <div className={authStyles.field}>
        <label htmlFor={ids.rol} className={authStyles.label}>Rol</label>
        <select id={ids.rol} className={authStyles.input} value={valor.rol} disabled={!!rolFijo} title={rolFijo} onChange={(e) => onCambio({ ...datos, rol: e.target.value })}>
          {!roles.some((r) => r.codigo === valor.rol) && <option value={valor.rol}>{valor.rol || 'Elige un rol'}</option>}
          {roles.map((r) => <option key={r.codigo} value={r.codigo}>{r.nombre}</option>)}
        </select>
      </div>
    </>
  );
}

/** Edición de un usuario: su nombre de usuario no cambia */
export function EditarUsuario({ usuario, datos, roles, propio, onCambio, onGuardar, onCancelar }: { usuario: UsuarioListado; datos: DatosUsuario; roles: Rol[]; propio: boolean; onCambio: (v: DatosUsuario) => void; onGuardar: (v: DatosUsuario) => void; onCancelar: () => void }) {
  const [error, setError] = useState('');
  function enviar() {
    const limpio = { ...datos, nombre: datos.nombre.trim(), email: datos.email.trim() };
    const problema = problemaDatos(limpio);
    setError(problema ?? '');
    if (!problema) onGuardar(limpio);
  }
  return (
    <Dialogo titulo={`Editar a ${usuario.username}`} error={error} boton="Guardar" onEnviar={enviar} onCancelar={onCancelar}>
      <CamposUsuario valor={datos} roles={roles} rolFijo={propio ? 'No puedes cambiar tu propio rol' : undefined} onCambio={onCambio} />
    </Dialogo>
  );
}

/** Usuario nuevo: datos, rol y nivel en cada pestaña */
export function CrearUsuario({ alta, roles, onCambio, onCrear, onCancelar }: { alta: Alta; roles: Rol[]; onCambio: (v: Alta) => void; onCrear: (v: NuevoUsuario) => void; onCancelar: () => void }) {
  const idUsername = useId();
  const [error, setError] = useState('');
  const esAdmin = alta.rol === 'ADMINISTRADOR';
  function enviar() {
    const datos: NuevoUsuario = {
      username: alta.username.trim().toLowerCase(),
      nombre: alta.nombre.trim(),
      email: alta.email.trim(),
      rol: alta.rol,
      // El administrador lo tiene todo: no lleva pestañas propias
      pestanas: esAdmin ? [] : PESTANAS_USUARIO.map((p) => ({ pestana: p.codigo, nivel: alta.niveles[p.codigo] ?? 'NO' })).filter((p) => p.nivel !== 'NO'),
    };
    const problema = !USERNAME.test(datos.username)
      ? 'El usuario debe tener de 3 a 50 caracteres: letras minúsculas, números, punto, guion o guion bajo.'
      : problemaDatos(datos);
    setError(problema ?? '');
    if (!problema) onCrear(datos);
  }
  return (
    <Dialogo titulo="Crear usuario" error={error} boton="Crear" ancho onEnviar={enviar} onCancelar={onCancelar}>
      <div className={styles.formGrid}>
        <div className={authStyles.field}>
          <label htmlFor={idUsername} className={authStyles.label}>Usuario</label>
          <input id={idUsername} className={authStyles.input} autoFocus autoCapitalize="none" spellCheck={false} placeholder="nombre.apellido" value={alta.username} onChange={(e) => onCambio({ ...alta, username: e.target.value })} />
        </div>
        <CamposUsuario valor={alta} roles={roles} onCambio={(v) => onCambio({ ...alta, ...v })} />
        <fieldset className={styles.pestanas} disabled={esAdmin}>
          <legend className={authStyles.label}>Pestañas</legend>
          {PESTANAS_USUARIO.map((p) => (
            <label key={p.codigo} className={authStyles.field}>
              <span className={authStyles.label}>{p.texto}</span>
              <select className={authStyles.input} value={esAdmin ? 'EDITAR' : (alta.niveles[p.codigo] ?? 'NO')} onChange={(e) => onCambio({ ...alta, niveles: { ...alta.niveles, [p.codigo]: e.target.value as NivelPestana } })}>
                <option value="NO">No</option>
                <option value="VER">Ver</option>
                <option value="EDITAR">Editar</option>
              </select>
            </label>
          ))}
        </fieldset>
      </div>
    </Dialogo>
  );
}

/** Contraseña temporal: no se cierra con Escape, porque no se puede volver a ver */
export function ClaveTemporal({ temporal, onCerrar }: { temporal: Temporal; onCerrar: () => void }) {
  const [copiada, setCopiada] = useState(false);
  async function copiar() {
    try {
      await navigator.clipboard.writeText(temporal.password);
      setCopiada(true);
    } catch {
      // Portapapeles bloqueado: se copia a mano
    }
  }
  return (
    <Dialogo titulo={temporal.creado ? `Usuario ${temporal.username} creado` : `Contraseña de ${temporal.username} restablecida`} boton="Ya la entregué" onEnviar={onCerrar}>
      <p className={styles.modalText}>Contraseña temporal (se muestra una sola vez):</p>
      <div className={styles.temporalFila}>
        <code className={styles.temporalValor}>{temporal.password}</code>
        <button type="button" className={styles.botonSecundario} onClick={copiar}>{copiada ? 'Copiada' : 'Copiar'}</button>
      </div>
      <p className={styles.modalText}>Entrégala por un canal seguro. Al entrar, {temporal.username} deberá cambiarla.</p>
    </Dialogo>
  );
}
