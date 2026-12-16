import { useState } from 'react';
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
