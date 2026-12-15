import { useLayoutEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import { Desplegable } from './desplegable';
import { diaCol, mesDePeriodo, mesesLista, nombreYm } from './energia/datosEnergia';
import { useCierraAfuera } from './useCierraAfuera';
import './desplegable.css';

/** Mes (AAAA-MM) que representa el período de la pestaña, y su texto «dd/mm a dd/mm» si no es un mes completo */
export function mesDeTab(periodo: PeriodoUtc | null): { ym: string | null; texto: string } {
  return periodo ? mesDePeriodo(periodo, diaCol(Date.now())) : { ym: null, texto: '' };
}

/** Selector «en agosto 2026 ▾» para usar dentro de un recuadro (lee como frase) */
export function SelectorMes({ ym, texto = '', onMes }: { ym: string | null; texto?: string; onMes?: (ym: string) => void }) {
  const [abierto, setAbierto] = useState(false);
  useCierraAfuera(abierto, () => setAbierto(false), '[data-endrop]');
  const hoy = diaCol(Date.now());
  const nombre = ym ? nombreYm(ym).toLowerCase() : texto || '—';
  return (
    <Desplegable abierto={abierto} onAbrir={() => setAbierto((a) => !a)} rotulo="Mes" clase="enFrase enMes" etiqueta={`en ${nombre}`} vista={<><span className="enEn">en</span>{nombre}</>}>
      {mesesLista(hoy).map((m) => (
        <button key={m} type="button" role="menuitem" className={`enIt${m === ym ? ' x' : ''}`} onClick={() => { onMes?.(m); setAbierto(false); }}>
          <span>{m === ym ? '✓ ' : ''}{nombreYm(m)}</span>
          {m === hoy.slice(0, 7) && <small>en curso</small>}
        </button>
      ))}
    </Desplegable>
  );
}

export interface OpcionRec { clave: string; texto: string; gris?: boolean; nota?: string; marcada?: boolean; onElegir: () => void }
export interface GrupoRec { clave: string; etiqueta: string; bloqueada?: boolean; opciones: OpcionRec[] }
export interface TerceroRec {
  titulo: string;
  /** Texto del valor elegido (null: «Selecciona») */
  valor: string | null;
  /** Un solo grupo con `directo`: la lista se abre dentro del panel; varios: cada grupo abre su lista al lado */
  directo?: boolean;
  grupos: GrupoRec[];
}
interface Props {
  /** Texto del botón cerrado (sin la flecha) */
  resumen: string;
  /** Solo el primer tramo («Línea 2») va en letra grande; el resto, en letra informativa (Planta) */
  informativo?: boolean;
  ym: string | null;
  onMes?: (ym: string) => void;
  linea: number | null;
  lineas: number[];
  onLinea?: (n: number | null) => void;
  tercero: TerceroRec;
}

/** Botón de recorrido de Equipos y Planta: cerrado se lee como una frase; abierto, tres cajetines (1 Mes, 2 Línea, 3 tercero) */
export function RecorridoC3({ resumen, informativo = false, ym, onMes, linea, lineas, onLinea, tercero }: Props) {
  const [abierto, setAbierto] = useState(false);
  const [cajon, setCajon] = useState<'mes' | 'linea' | 'tercero' | null>(null);
  const [grupo, setGrupo] = useState<{ clave: string; rect: DOMRect } | null>(null);
  const btn = useRef<HTMLButtonElement>(null);
  const pan = useRef<HTMLDivElement>(null);
  const flo = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);
  const [posF, setPosF] = useState<{ left: number; top: number; maxH: number } | null>(null);
  const cerrar = () => { setAbierto(false); setCajon(null); setGrupo(null); };
  useCierraAfuera(abierto, cerrar, '[data-recorrido]');
  useLayoutEffect(() => {
    if (!abierto) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = pan.current?.offsetWidth ?? 0;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 4, maxH: Math.max(160, window.innerHeight - b.bottom - 16) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  // Lista de al lado: empieza a la altura de la opción pulsada, hacia abajo; hacia arriba si se saldría; a la izquierda si no cabe a la derecha
  useLayoutEffect(() => {
    if (!grupo) { setPosF(null); return; }
    const f = flo.current;
    if (!f) return;
    const r = grupo.rect, h = Math.min(f.scrollHeight + 2, window.innerHeight - 16), w = f.offsetWidth;
    const top = r.top + h <= window.innerHeight - 8 ? r.top : Math.max(8, r.bottom - h);
    const left = r.right + 4 + w <= window.innerWidth - 8 ? r.right + 4 : Math.max(8, r.left - w - 4);
    const n = { left, top, maxH: window.innerHeight - 16 };
    setPosF((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  }, [grupo, abierto, tercero]);
  const hoy = diaCol(Date.now());
  const alternar = (c: 'mes' | 'linea' | 'tercero') => { setGrupo(null); setCajon((a) => (a === c ? null : c)); };
  const fila = (n: number, t: string, v: string, c: 'mes' | 'linea' | 'tercero', cuerpo: ReactNode) => (
    <div className="rcCaj">
      <button type="button" className="rcFila" aria-expanded={cajon === c} onClick={() => alternar(c)}>
        <span className="rcT"><i className="rcN">{n}</i> {t}</span><b className={v === 'Selecciona' ? 'rcVacio' : ''}>{v}</b><span aria-hidden="true">▾</span>
      </button>
      {cajon === c && <div className="rcLista">{cuerpo}</div>}
    </div>
  );
  /** `sigue`: tras elegir, el panel queda abierto en el cajetín siguiente (Mes → Línea → tercero); sin él se cierra */
  const item = (o: OpcionRec, sigue?: 'linea' | 'tercero') => (
    <button key={o.clave} type="button" role="menuitem" disabled={o.gris} aria-disabled={o.gris || undefined} className={`enIt${o.marcada ? ' x' : ''}${o.gris ? ' rcGris' : ''}`} onClick={() => { o.onElegir(); if (sigue) { setGrupo(null); setCajon(sigue); } else cerrar(); }}>
      <span>{o.marcada ? '✓ ' : ''}{o.texto}</span>{o.nota && <small>{o.nota}</small>}
    </button>
  );
  const g = tercero.grupos.find((x) => x.clave === grupo?.clave) ?? null;
  return (
    <span className="rcRaiz" data-recorrido="1">
      <button ref={btn} type="button" className={`enBtn rcBtn${informativo ? ' rcInf' : ''}`} aria-haspopup="true" aria-expanded={abierto} aria-label={`Recorrido: ${resumen}`} onClick={() => { setAbierto((a) => !a); setCajon(null); setGrupo(null); }}>{resumen.split(' → ').map((x, i) => <span key={i}>{i > 0 && <i className="rcFle"> → </i>}{ym && x === nombreYm(ym).toLowerCase() ? <span className="enMesTx">{x}</span> : x}</span>)} <i className="rcFle">▾</i></button>
      {abierto && (
        <div ref={pan} className="enDrop rcPanel" role="dialog" aria-label="Recorrido" style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}>
          {fila(1, 'Mes', ym ? nombreYm(ym) : '—', 'mes', mesesLista(hoy).map((m) => item({ clave: m, texto: nombreYm(m), marcada: m === ym, onElegir: () => onMes?.(m) }, 'linea')))}
          {fila(2, 'Línea', linea ? `Línea ${linea}` : 'Selecciona', 'linea', <>
            {item({ clave: 'todas', texto: 'Todas las líneas', marcada: linea == null, onElegir: () => onLinea?.(null) }, 'tercero')}
            {lineas.map((n) => item({ clave: String(n), texto: `Línea ${n}`, marcada: n === linea, onElegir: () => onLinea?.(n) }, 'tercero'))}
          </>)}
          {fila(3, tercero.titulo, tercero.valor ?? 'Selecciona', 'tercero', tercero.directo
            ? tercero.grupos[0]?.opciones.map((o) => item(o))
            : tercero.grupos.map((x) => (
              <button key={x.clave} type="button" className="enIt" disabled={x.bloqueada} aria-disabled={x.bloqueada || undefined} aria-haspopup="true" aria-expanded={grupo?.clave === x.clave}
                title={x.bloqueada ? 'Elige primero una línea' : undefined}
                onClick={(e) => setGrupo({ clave: x.clave, rect: e.currentTarget.getBoundingClientRect() })}>
                <span>{x.etiqueta}</span><span aria-hidden="true">▸</span>
              </button>
            )))}
        </div>
      )}
      {abierto && g && (
        <div ref={flo} className="enDrop rcFlo" role="menu" aria-label={g.etiqueta} style={posF ? { left: posF.left, top: posF.top, maxHeight: posF.maxH } : { left: 0, top: 0, visibility: 'hidden' }}>
          {g.opciones.length ? g.opciones.map((o) => item(o)) : <div className="enIt enSin">Sin opciones</div>}
        </div>
      )}
    </span>
  );
}
