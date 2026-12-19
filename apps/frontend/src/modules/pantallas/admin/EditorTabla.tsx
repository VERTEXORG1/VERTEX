import type { CampoFormulario, FilaEditable, PrecioCelda, ValoresFila } from '../../../contracts/tablas';
import { leerSesion } from '../../auth/auth.service';
import a from './admin.module.css';

/** Mejora 18: solo el ADMINISTRADOR ve Agregar/Editar/Guardar en Tablas (el backend también lo exige) */
export const esAdministrador = (): boolean => !!leerSesion()?.rol.includes('ADMINISTRADOR');

/** Mejora 17: campos que no aparecen en la fila nueva (solo en Editar) */
const SOLO_EDICION: Record<string, string[]> = { PlanesMantenimiento: ['vigente_hasta'] };
export const camposAlta = (tabla: string, campos: CampoFormulario[]): CampoFormulario[] =>
  campos.filter((c) => !SOLO_EDICION[tabla]?.includes(c.nombre));

/** Valores en pantalla: todo texto salvo el checkbox */
export type Borrador = Record<string, string | boolean>;

export const borradorVacio = (campos: CampoFormulario[]): Borrador =>
  Object.fromEntries(campos.map((c) => [c.nombre, c.tipo === 'booleano' ? c.porDefecto === 'true' || c.porDefecto === '1' : (c.porDefecto ?? '')]));

export const borradorDe = (campos: CampoFormulario[], v: ValoresFila): Borrador =>
  Object.fromEntries(campos.map((c) => {
    const x = v[c.nombre];
    return [c.nombre, c.tipo === 'booleano' ? x === true || x === 1 || x === 'true' : x === null || x === undefined ? '' : String(x)];
  }));

/** Convierte lo escrito al cuerpo del contrato: números como number, vacíos como null. Devuelve el error si falta algo. */
export function aValores(campos: CampoFormulario[], b: Borrador, fila?: number | string): { valores: ValoresFila } | { error: string } {
  const valores: ValoresFila = {};
  const donde = fila ? ` (fila ${fila})` : '';
  for (const c of campos) {
    const x = b[c.nombre];
    if (c.tipo === 'booleano') { valores[c.nombre] = x === true; continue; }
    const t = typeof x === 'string' ? x.trim() : '';
    if (t === '') {
      if (c.obligatorio) return { error: `Falta el campo obligatorio «${c.etiqueta}»${donde}.` };
      valores[c.nombre] = null;
    } else if (c.tipo === 'numero') {
      const n = Number(t.replace(',', '.'));
      if (!Number.isFinite(n)) return { error: `«${c.etiqueta}» debe ser un número${donde}.` };
      valores[c.nombre] = n;
    } else valores[c.nombre] = t;
  }
  return { valores };
}

export function CeldaCampo({ c, v, onChange, soloLectura }: { c: CampoFormulario; v: string | boolean; onChange: (x: string | boolean) => void; soloLectura?: boolean }) {
  if (soloLectura) return <span className={a.ro}>{c.tipo === 'lista' ? c.opciones?.find((o) => o.valor === v)?.etiqueta ?? String(v) : String(v)}</span>;
  if (c.tipo === 'booleano') return <input type="checkbox" className={a.chk} aria-label={c.etiqueta} title={c.ayuda} checked={v === true} onChange={(e) => onChange(e.target.checked)} />;
  if (c.tipo === 'lista') {
    return (
      <select className={a.inp} aria-label={c.etiqueta} title={c.ayuda} value={String(v)} onChange={(e) => onChange(e.target.value)}>
        {!c.obligatorio && <option value="" />}
        {c.obligatorio && v === '' && <option value="" />}
        {(c.opciones ?? []).map((o) => <option key={o.valor} value={o.valor}>{o.etiqueta}</option>)}
      </select>
    );
  }
  return <input className={a.inp} aria-label={c.etiqueta} title={c.ayuda} type={c.tipo === 'numero' ? 'number' : c.tipo === 'fecha' ? 'date' : 'text'} step={c.tipo === 'numero' ? 'any' : undefined} value={String(v)} onChange={(e) => onChange(e.target.value)} />;
}

/** Fila nueva (boceto: tr.tnueva) en una tablita propia: sus columnas son los campos del formulario */
export function FilaNueva({ campos, valores, onChange }: { campos: CampoFormulario[]; valores: Borrador; onChange: (n: string, x: string | boolean) => void }) {
  return (
    <div className={a.lista} data-testid="fila-nueva">
      <table className={a.tabla}>
        <thead><tr>{campos.map((c) => <th key={c.nombre} title={c.ayuda}>{c.etiqueta}{c.obligatorio ? ' *' : ''}</th>)}</tr></thead>
        <tbody>
          <tr className={a.tnueva}>{campos.map((c) => <td key={c.nombre}><CeldaCampo c={c} v={valores[c.nombre] ?? ''} onChange={(x) => onChange(c.nombre, x)} /></td>)}</tr>
        </tbody>
      </table>
    </div>
  );
}

/** Edición (VAE): columnas = campos, la 1.ª solo lectura (boceto: tabT con ro = 1) */
export function GrillaEditable({ campos, filas, valores, onChange }: { campos: CampoFormulario[]; filas: FilaEditable[]; valores: Record<number | string, Borrador>; onChange: (id: number | string, n: string, x: string | boolean) => void }) {
  return (
    <div className={a.lista}>
      <table className={a.tabla}>
        <thead><tr>{campos.map((c) => <th key={c.nombre} title={c.ayuda}>{c.etiqueta}</th>)}</tr></thead>
        <tbody>
          {filas.length === 0 ? (
            <tr><td colSpan={Math.max(1, campos.length)} className={a.mute}>Sin filas</td></tr>
          ) : filas.map((f) => (
            <tr key={f.id}>
              {campos.map((c, j) => (
                <td key={c.nombre}>
                  <CeldaCampo c={{ ...c, etiqueta: `${c.etiqueta} · ${f.id}` }} v={valores[f.id]?.[c.nombre] ?? ''} soloLectura={j === 0 || c.clave === true} onChange={(x) => onChange(f.id, c.nombre, x)} />
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export interface CeldaEdit { precio?: string; desde?: string; hasta?: string }
export const claveCelda = (p: PrecioCelda) => `${p.productoId ?? ''}|${p.formatoId ?? ''}|${p.calidad}`;
export const fmtCOP = (n: number) => n.toLocaleString('es-CO');

/** preciosCalidadPlano del boceto: producto·formato × calidad con $/m² sin IVA editable y «Con IVA» calculado */
export function PlanoPrecios({ precios, ivaPct, edits, onChange }: { precios: PrecioCelda[]; ivaPct: number | null; edits: Record<string, CeldaEdit>; onChange: (k: string, c: Partial<CeldaEdit>) => void }) {
  const grupos: { nombre: string; filas: PrecioCelda[] }[] = [];
  for (const p of precios) {
    const g = grupos.find((x) => x.nombre === p.productoFormato);
    if (g) g.filas.push(p); else grupos.push({ nombre: p.productoFormato, filas: [p] });
  }
  return (
    <div className={a.lista} data-testid="plano-precios">
      <table className={a.tabla}>
        <thead>
          <tr>
            <th>Producto · formato</th><th>Calidad</th><th className={a.rt}>$/m² sin IVA</th>
            <th className={a.rt}>{ivaPct === null ? 'IVA sin parámetro' : `Con IVA ${ivaPct} %`}</th><th>Vigente desde</th><th>hasta</th>
          </tr>
        </thead>
        <tbody>
          {grupos.flatMap((g) => g.filas.map((p, i) => {
            const k = claveCelda(p);
            const e = edits[k] ?? {};
            const precioTxt = e.precio ?? (p.copM2 === null ? '' : String(p.copM2));
            const n = precioTxt === '' ? null : Number(precioTxt);
            const conIva = n !== null && Number.isFinite(n) && ivaPct !== null ? fmtCOP(Math.round(n * (1 + ivaPct / 100))) : '—';
            return (
              <tr key={k}>
                {i === 0 && <td className={a.f} rowSpan={g.filas.length}><b>{g.nombre}</b></td>}
                <td>{p.calidad}</td>
                <td className={a.rt}>
                  <input className={a.inp} type="number" style={{ width: 150 }} aria-label={`Precio sin IVA ${g.nombre} ${p.calidad}`} value={precioTxt} disabled={!p.calidadActiva}
                    placeholder={p.calidadActiva ? 'sin precio · por definir' : 'sin precio · desactivada'} onChange={(ev) => onChange(k, { precio: ev.target.value })} />
                </td>
                <td className={`${a.rt} ${a.mute}`}>{conIva}</td>
                <td><input className={a.inp} type="date" aria-label={`Vigente desde ${g.nombre} ${p.calidad}`} value={e.desde ?? p.desde ?? ''} disabled={!p.calidadActiva} onChange={(ev) => onChange(k, { desde: ev.target.value })} /></td>
                <td><input className={a.inp} type="date" aria-label={`Vigente hasta ${g.nombre} ${p.calidad}`} value={e.hasta ?? p.hasta ?? ''} disabled={!p.calidadActiva} onChange={(ev) => onChange(k, { hasta: ev.target.value })} /></td>
              </tr>
            );
          }))}
        </tbody>
      </table>
    </div>
  );
}
