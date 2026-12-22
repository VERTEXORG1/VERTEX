import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { KeyboardEvent } from 'react';
import type { PeriodoUtc } from '../../../contracts/momento';
import { fechasDe, topeFechas } from '../BotonFechas';
import { CalendarioArbol } from '../CalendarioArbol';
import { MAX_DIAS_COMUN, partesRuta } from '../seleccion';
import { SelectorTexto } from '../SelectorTexto';
import { useCierraAfuera } from '../useCierraAfuera';
import styles from '../dash.module.css';
import estilosPantallas from '../pantallas.module.css';

export interface LoteOpcion { loteId: number; linea: number; texto: string }

const LINEAS = [{ clave: '0', texto: 'Todas las líneas' }, ...[1, 2, 3, 4, 5, 6].map((n) => ({ clave: String(n), texto: `Línea ${n}` }))];
const textoCurso = (id: string) => `${id.slice(8, 10)}/${id.slice(5, 7)} → …`;

/** Contenedor de Producción: fecha › línea › lote, con el aspecto y el calendario de `CajaEquipo` */
export function CajaLote({ periodo, ymAlt, linea, lotes, loteSel, onRango, onLinea, onLote, onAbrir }: {
  periodo: PeriodoUtc | null; ymAlt?: string | null; linea: number | null;
  /** Lotes del período de la línea elegida (o de todas) */
  lotes: LoteOpcion[]; loteSel: number | null;
  onRango: (desde: string, hasta: string) => void; onLinea: (linea: number | null) => void; onLote: (id: number | null) => void; onAbrir?: () => void;
}) {
  const { hoy, rango } = fechasDe(periodo, ymAlt);
  const fecha = partesRuta(rango, { linea: null, banco: null, cero: null, tramo: null })[0];
  const [cal, setCal] = useState<{ anio: number; mes: number } | null>(null);
  const [curso, setCurso] = useState<string | null>(null);
  const [posCal, setPosCal] = useState<{ left: number; top: number } | null>(null);
  const btnCal = useRef<HTMLButtonElement>(null);
  useLayoutEffect(() => {
    if (!cal) return;
    const b = btnCal.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 278)), top: b.bottom + 6 };
    setPosCal((a) => (a && a.left === n.left && a.top === n.top ? a : n));
  });

  const [abierta, setAbierta] = useState(false);
  const btn = useRef<HTMLButtonElement>(null);
  const lista = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);
  useCierraAfuera(abierta, () => setAbierta(false), '[data-lotelista]');
  useLayoutEffect(() => {
    if (!abierta) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = lista.current?.offsetWidth ?? 258;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 6, maxH: Math.max(120, window.innerHeight - b.bottom - 20) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  useEffect(() => {
    if (abierta) lista.current?.querySelector<HTMLElement>('[aria-selected="true"]')?.focus();
  }, [abierta]);
  const mover = (e: KeyboardEvent) => {
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    e.preventDefault();
    const todos = Array.from(lista.current?.querySelectorAll<HTMLElement>('[role="option"]') ?? []);
    const i = todos.indexOf(document.activeElement as HTMLElement);
    todos[(i + (e.key === 'ArrowDown' ? 1 : -1) + todos.length) % todos.length]?.focus();
  };

  const elegido = loteSel == null ? null : lotes.find((l) => l.loteId === loteSel);
  const etiqueta = loteSel != null ? elegido?.texto ?? `Lote ${loteSel}` : lotes.length ? 'Todos los lotes' : 'Sin lotes';
  const textoLinea = linea ? `Línea ${linea}` : 'Todas las líneas';
  const opcion = (id: number | null, texto: string) => (
    <li key={id ?? 0} role="presentation">
      <button type="button" className={styles.opc} role="option" aria-selected={loteSel === id} onClick={() => { onLote(id); setAbierta(false); btn.current?.focus(); }}>
        <span>{texto}</span>
      </button>
    </li>
  );

  return (
    <div className={styles.dbper} data-testid="caja-lote" data-curso={curso ? '1' : undefined} title={`${fecha} › ${textoLinea} › ${etiqueta}`}>
      <div className={styles.rt} aria-label={`Ruta: ${fecha}, ${textoLinea}`}>
        <button ref={btnCal} type="button" className={styles.fbtn} data-fechas="1" aria-haspopup="dialog" aria-expanded={!!cal} aria-label={`Fechas: ${curso ? textoCurso(curso) : fecha}`} aria-disabled={!!curso} tabIndex={curso ? -1 : undefined}
          onClick={curso ? undefined : () => { onAbrir?.(); setCal((c) => (c ? null : { anio: Number(rango.desde.slice(0, 4)), mes: Number(rango.desde.slice(5, 7)) - 1 })); }}>
          <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
            <rect x="1.5" y="2.5" width="13" height="12" rx="1.5" fill="none" stroke="currentColor" />
            <path d="M1.5 6h13M5 1v3M11 1v3" stroke="currentColor" />
          </svg>
          <span>{curso ? textoCurso(curso) : fecha}</span>
        </button>
        <b className={styles.sp}>›</b>
        <SelectorTexto texto={textoLinea} rotulo="Línea" elegida={String(linea ?? 0)} opciones={LINEAS} onElegir={(c) => onLinea(Number(c) || null)} />
      </div>
      {cal && (
        <div className={estilosPantallas.calFlota} style={posCal ? { left: posCal.left, top: posCal.top } : { left: 0, top: 0, visibility: 'hidden' }}>
          <CalendarioArbol anio={cal.anio} mes={cal.mes} rango={rango} hoy={hoy} tope={topeFechas(hoy)} maxDias={MAX_DIAS_COMUN} onMes={(anio, mes) => setCal({ anio, mes })} onCurso={setCurso}
            onElegir={onRango}
            onCerrar={(volver) => { setCal(null); if (volver) btnCal.current?.focus(); }} />
        </div>
      )}
      <b className={styles.sp}>›</b>
      <div className={styles.cerow} data-lotelista="1">
        <button ref={btn} type="button" className={styles.cbtn} aria-haspopup="dialog" aria-expanded={abierta} aria-label={`Lote elegido: ${etiqueta}`} onClick={() => { onAbrir?.(); setAbierta((a) => !a); }}>
          <span style={{ maxWidth: 220, overflow: 'hidden', textOverflow: 'ellipsis' }}>{etiqueta}</span> <i>▼</i>
        </button>
        {abierta && (
          <div ref={lista} className={styles.lista} role="dialog" aria-label="Elegir lote" onKeyDown={mover} style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}>
            <ul role="listbox" aria-label="Lotes">
              {opcion(null, lotes.length ? 'Todos los lotes' : 'Sin lotes')}
              {lotes.map((l) => opcion(l.loteId, l.texto))}
            </ul>
          </div>
        )}
      </div>
    </div>
  );
}
