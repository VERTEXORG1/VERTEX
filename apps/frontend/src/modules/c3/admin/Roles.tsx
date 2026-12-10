import { useState } from 'react';
import { ATAJOS } from '../../../contracts/roles';
import type { NivelPestana, RespuestaRoles } from '../../../contracts/roles';
import { fetchRoles, guardarRoles } from './adminC3.service';
import a from './admin.module.css';

const TEXTO: Record<NivelPestana, string> = { NO: '—', VER: 'Ver', EDITAR: 'Editar' };
const CLASE: Record<NivelPestana, string> = { NO: a.nivNo, VER: a.nivVer, EDITAR: a.nivEditar };
const ATAJO_TXT = { todo: 'Todo', pye: 'Ver Planta y Equipos', prod: 'Solo Producción' } as const;
type Atajo = keyof typeof ATAJOS;

/** Subvista Roles (boceto rolesMatriz): permisos por pestaña y usuario; cada cambio se guarda al instante */
export function Roles({ datos }: { datos: RespuestaRoles }) {
  const [d, setD] = useState(datos);
  const [aviso, setAviso] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const editables = d.filas.filter((f) => !f.esAdmin);
  const [elegido, setElegido] = useState(editables[0]?.usuarioId ?? '');

  async function guardar(usuarioId: string, niveles: Record<string, NivelPestana>, motivo: string) {
    setAviso(null);
    setOcupado(true);
    try {
      setD(await guardarRoles(usuarioId, { matriz: d.pestanas.map((p) => ({ pestana: p.codigo, nivel: niveles[p.codigo] ?? 'NO' })), motivo }));
    } catch (e) {
      setAviso(`No se guardó: ${e instanceof Error ? e.message : String(e)}`);
      try { setD(await fetchRoles()); } catch { /* se queda el estado anterior */ }
    } finally {
      setOcupado(false);
    }
  }

  function cambiar(usuarioId: string, codigo: string, nivel: NivelPestana) {
    const f = d.filas.find((x) => x.usuarioId === usuarioId);
    const p = d.pestanas.find((x) => x.codigo === codigo);
    if (!f || !p) return;
    void guardar(usuarioId, { ...f.niveles, [codigo]: nivel }, `${f.username}: ${p.nombre} pasa a «${TEXTO[nivel]}»`);
  }

  function atajo(k: Atajo) {
    const f = d.filas.find((x) => x.usuarioId === elegido);
    if (!f || f.esAdmin) return;
    const niveles: Record<string, NivelPestana> = {};
    d.pestanas.forEach((p) => { niveles[p.codigo] = ATAJOS[k](p.codigo); });
    void guardar(f.usuarioId, niveles, `${f.username}: atajo «${ATAJO_TXT[k]}»`);
  }

  return (
    <>
      <div className={a.row} style={{ marginBottom: 10 }}>
        <span className={a.nota} style={{ margin: 0 }}>Permisos por pestaña para cada usuario. Atajos:</span>
        {(Object.keys(ATAJO_TXT) as Atajo[]).map((k) => (
          <button key={k} type="button" className={a.btn} disabled={ocupado || !elegido} onClick={() => atajo(k)}>{ATAJO_TXT[k]}</button>
        ))}
        <select className={a.selR} aria-label="Usuario del atajo" value={elegido} onChange={(e) => setElegido(e.target.value)}>
          {editables.map((f) => <option key={f.usuarioId} value={f.usuarioId}>{f.username}</option>)}
        </select>
      </div>
      {aviso && <p className={`${a.nota} ${a.dan}`} role="alert">{aviso}</p>}
      <div className={a.lista}>
        <table className={a.tabla}>
          <thead>
            <tr><th>Usuario</th>{d.pestanas.map((p) => <th key={p.codigo}>{p.nombre}</th>)}<th>Pesos</th></tr>
          </thead>
          <tbody>
            {d.filas.map((f) => (
              <tr key={f.usuarioId}>
                <td className={a.celdaRol}>{f.username}<br /><small>{f.rolBase ?? '—'}</small></td>
                {d.pestanas.map((p) => {
                  const n: NivelPestana = f.esAdmin ? 'EDITAR' : (f.niveles[p.codigo] ?? 'NO');
                  return (
                    <td key={p.codigo}>
                      <select
                        className={`${a.selR} ${CLASE[n]}`}
                        aria-label={`${f.username} ${p.nombre}`}
                        value={n}
                        disabled={f.esAdmin || ocupado}
                        onChange={(e) => cambiar(f.usuarioId, p.codigo, e.target.value as NivelPestana)}
                      >
                        {(['NO', 'VER', 'EDITAR'] as NivelPestana[]).map((v) => <option key={v} value={v}>{TEXTO[v]}</option>)}
                      </select>
                    </td>
                  );
                })}
                <td className={a.cen}>{f.verCostos ? '●' : '🔒'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className={a.nota}>Los cambios de permisos quedan en Registros (área Roles).</p>
    </>
  );
}
