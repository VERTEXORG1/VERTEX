import { useState } from 'react';
import type { PrecioProducto, RespuestaEnergia, Tarifa } from '../../../contracts/energia';
import { DialogoClave } from '../../consola/produccion/DialogoClave';
import { guardarPrecioProducto, guardarTarifa } from './energia.service';
import { Fecha } from '../produccion/FechaHora';

const IcoLapiz = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 14l1-4 8-8 3 3-8 8-4 1z" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;
const IcoDisquete = () => <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 2h9l3 3v9H2z M5 2v4h6V2 M5 14v-5h6v5" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" /></svg>;

const fx = (n: number | null | undefined): string => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { maximumFractionDigits: 0 }));
const orden: Record<string, number> = { PRIMERA: 0, SEGUNDA: 1 };
const IVA = 1.19;

interface Borrador { valor: string; desde: string; hasta: string }
type Clave = { t: 'prod' | 'kwh'; k: string };
const igual = (a: Clave | null, t: 'prod' | 'kwh', k: string) => a != null && a.t === t && a.k === k;

/** Tablas editables de Precios (solo el ADMINISTRADOR ve «Acción»): una fila a la vez, lápiz → disquete → clave + motivo */
export function PreciosEditables({ datos, admin, onHecho }: { datos: RespuestaEnergia; admin: boolean; onHecho: () => void }) {
  const [ed, setEd] = useState<Clave | null>(null);
  const [bor, setBor] = useState<Borrador | null>(null);
  const [dlg, setDlg] = useState(false);
  const [hastaMal, setHastaMal] = useState(false);
  const tarifas = datos.precios.tarifas.slice(0, 60);
  const productos = [...datos.precios.productos.slice(0, 300)].sort((a, b) => `${a.producto} ${a.formato}`.localeCompare(`${b.producto} ${b.formato}`) || (orden[a.calidad] ?? 9) - (orden[b.calidad] ?? 9));
  const kT = (t: Tarifa, i: number) => String(t.costoId ?? `i${i}`);
  const kP = (p: PrecioProducto, i: number) => String(p.precioId ?? `i${i}`);
  const borrador = (v: number | null, desde: string, hasta: string | null): Borrador => ({ valor: v == null ? '' : String(v), desde, hasta: hasta ?? '' });
  const alLapiz = (t: 'prod' | 'kwh', k: string, b: Borrador) => {
    if (igual(ed, t, k)) { setEd(null); setBor(null); return; }
    setEd({ t, k }); setBor(b);
  };
  const poner = (c: keyof Borrador, v: string) => setBor((b) => (b ? { ...b, [c]: v } : b));
  const cancelar = () => { setDlg(false); setEd(null); setBor(null); };

  const filaT = ed?.t === 'kwh' ? tarifas.find((t, i) => kT(t, i) === ed.k) : undefined;
  const filaP = ed?.t === 'prod' ? productos.find((p, i) => kP(p, i) === ed.k) : undefined;
  const orig = filaT ? borrador(filaT.copKwh, filaT.desde, filaT.hasta) : filaP ? borrador(filaP.copM2, filaP.desde, filaP.hasta) : null;
  const cambio = !!(bor && orig && (bor.valor !== orig.valor || bor.desde !== orig.desde || bor.hasta !== orig.hasta));
  const validar = (): string | null => {
    if (!bor) return 'Sin cambios';
    const v = Number(bor.valor);
    if (bor.valor.trim() === '' || !Number.isFinite(v) || v < 0) return 'Escribe un valor válido (mayor o igual a 0)';
    if (!bor.desde) return 'Indica la fecha «Vigente desde»';
    if (hastaMal) return 'La fecha «hasta» no es válida';
    if (bor.hasta && bor.hasta < bor.desde) return 'La fecha «hasta» no puede ser anterior a «desde»';
    return null;
  };
  const acc = (t: 'prod' | 'kwh', k: string, b: Borrador) => {
    const e = igual(ed, t, k);
    return (
      <td className="eneAcc">
        <button type="button" className={`eneIco${e ? ' on' : ''}`} aria-label="Modificar fila" title="Modificar fila" aria-pressed={e} onClick={() => alLapiz(t, k, b)}><IcoLapiz /></button>
        <button type="button" className="eneIco" aria-label="Guardar fila" title="Guardar fila" disabled={!e || !cambio} onClick={() => setDlg(true)}><IcoDisquete /></button>
      </td>
    );
  };
  const rc = (t: 'prod' | 'kwh', k: string) => (igual(ed, t, k) ? 'eneFed' : undefined);
  const b = bor as Borrador;
  const iva = (valor: string) => { const n = Number(valor); return valor.trim() === '' || !Number.isFinite(n) ? '—' : `$ ${fx(Math.round(n * IVA))}`; };

  return (
    <>
      <section className="plano">
        <div className="plt"><span>Valor del kWh · vigencias</span><span>TarifasEnergia</span></div>
        <table className="tabla pr" aria-label="Valor del kWh">
          <thead><tr><th>Franja</th><th className="r">$/kWh</th><th>Vigente desde</th><th>hasta</th><th>Estado</th>{admin && <th>Acción</th>}</tr></thead>
          <tbody>
            {tarifas.length ? tarifas.map((t, i) => {
              const k = kT(t, i), e = igual(ed, 'kwh', k);
              return (
                <tr key={k} className={rc('kwh', k)}>
                  <td className="f">{t.franja ?? '—'}</td>
                  <td className="r">{e ? <input className="inp" type="number" aria-label="$/kWh" value={b.valor} onChange={(ev) => poner('valor', ev.target.value)} /> : t.copKwh == null ? '—' : `$ ${fx(t.copKwh)}`}</td>
                  <td>{e ? <Fecha etiqueta="Vigente desde" borrable={false} valor={b.desde} onCambio={(v) => poner('desde', v)} /> : t.desde}</td>
                  <td>{e ? <Fecha etiqueta="Hasta" onMal={setHastaMal} valor={b.hasta} onCambio={(v) => poner('hasta', v)} /> : t.hasta ?? 'vigente'}</td>
                  <td>{t.esEstimado ? 'estimado' : t.fuente ?? 'confirmado'}</td>
                  {admin && acc('kwh', k, borrador(t.copKwh, t.desde, t.hasta))}
                </tr>
              );
            }) : <tr><td className="f" colSpan={admin ? 6 : 5} style={{ color: 'var(--mute)' }}>Sin tarifas registradas en la base</td></tr>}
          </tbody>
        </table>
      </section>
      <section className="plano">
        <div className="plt"><span>Precio por producto × formato × calidad · sin IVA · IVA 19 %</span><span>PreciosProducto · IVA_PCT</span></div>
        <table className="tabla pr" aria-label="Precio por producto">
          <thead><tr><th>Producto · formato</th><th>Calidad</th><th className="r">$/m² sin IVA</th><th className="r">Con IVA 19 %</th><th>Vigente desde</th><th>hasta</th>{admin && <th>Acción</th>}</tr></thead>
          <tbody>
            {productos.length ? productos.map((p, i) => {
              const k = kP(p, i), e = igual(ed, 'prod', k);
              return (
                <tr key={k} className={rc('prod', k)}>
                  <td className="f"><b>{p.producto}</b> {p.formato}</td>
                  <td>{p.calidad}{p.esEstimado ? ' · estimado' : ''}</td>
                  <td className="r">{e ? <input className="inp" type="number" aria-label="$/m² sin IVA" value={b.valor} onChange={(ev) => poner('valor', ev.target.value)} /> : p.copM2 == null ? <span style={{ color: 'var(--dim)' }}>sin precio</span> : `$ ${fx(p.copM2)}`}</td>
                  <td className="r" style={{ color: 'var(--mute)' }}>{e ? iva(b.valor) : p.copM2 == null ? '—' : `$ ${fx(Math.round(p.copM2 * IVA))}`}</td>
                  <td>{e ? <Fecha etiqueta="Vigente desde" borrable={false} valor={b.desde} onCambio={(v) => poner('desde', v)} /> : p.desde}</td>
                  <td>{e ? <Fecha etiqueta="Hasta" onMal={setHastaMal} valor={b.hasta} onCambio={(v) => poner('hasta', v)} /> : p.hasta ?? 'vigente'}</td>
                  {admin && acc('prod', k, borrador(p.copM2, p.desde, p.hasta))}
                </tr>
              );
            }) : <tr><td className="f" colSpan={admin ? 7 : 6} style={{ color: 'var(--mute)' }}>Sin precios por producto registrados en la base</td></tr>}
          </tbody>
        </table>
        <p className="nota" style={{ margin: '8px 0 0' }}>Nunca se borra: cada guardado abre una vigencia nueva desde la fecha indicada y cierra la anterior. El IVA (19 %) es un parámetro, no un precio.</p>
      </section>
      {dlg && bor && ed && (
        <DialogoClave titulo="Guardar cambios de la fila" textoBoton="Guardar" validar={validar}
          onCerrar={() => setDlg(false)}
          onConfirmar={async (clave, motivo) => {
            const v = Number(bor.valor), hasta = bor.hasta || null;
            if (filaT) await guardarTarifa({ copKwh: v, desde: bor.desde, hasta, franja: filaT.franja ?? null, motivo, password_actual: clave });
            else if (filaP) await guardarPrecioProducto({ productoId: filaP.productoId ?? null, formatoId: filaP.formatoId ?? null, calidad: filaP.calidadCodigo ?? filaP.calidad, copM2: v, desde: bor.desde, hasta, motivo, password_actual: clave });
            cancelar();
            onHecho();
          }} />
      )}
    </>
  );
}
