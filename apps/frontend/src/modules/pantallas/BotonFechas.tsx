import { useLayoutEffect, useRef, useState } from 'react';
import type { PeriodoUtc } from '../../contracts/momento';
import { CalendarioArbol } from './CalendarioArbol';
import { MAX_DIAS_COMUN, MAX_DIAS_LARGO } from './seleccion';
import { diaCol, mesDePeriodo, nombreYm, rangoMes } from './energia/datosEnergia';
import styles from './pantallas.module.css';
import './fechas.css';

/** Días del período, mes y texto del botón: «septiembre 2026» si es mes completo, si no «01/09 a 27/09» (sin período, el mes `ymAlt` o el de hoy) */
export function fechasDe(periodo: PeriodoUtc | null, ymAlt?: string | null) {
  const hoy = diaCol(Date.now());
  const mp = periodo ? mesDePeriodo(periodo, hoy) : { ym: ymAlt ?? hoy.slice(0, 7), texto: '' };
  const rango = periodo ? { desde: diaCol(Date.parse(periodo.desde)), hasta: diaCol(Date.parse(periodo.hasta) - 60_000) } : rangoMes(mp.ym ?? hoy.slice(0, 7), hoy);
  return { hoy, ym: mp.ym, rango, etq: mp.ym ? nombreYm(mp.ym).toLowerCase() : mp.texto };
}

/** Último día elegible en el botón de fechas: fin del mes de hoy + 2 (desde diciembre llega a febrero) */
export function topeFechas(hoy: string): string {
  const y = Number(hoy.slice(0, 4)), m = Number(hoy.slice(5, 7)) + 1; // mes 1-12 → +2 en base 0
  const d = new Date(Date.UTC(y, m + 1, 0));
  return d.toISOString().slice(0, 10);
}

/** Botón «01/09 al 28/09 ▾» que abre el calendario flotante (rango de días o «Mes completo»); el mismo en Producción, Mantenimiento y Energía */
export function BotonFechas({ periodo, ymAlt, onRango, onAbrir, permiteLargo = false }: { periodo: PeriodoUtc | null; ymAlt?: string | null; /** Solo Mantenimiento admite más de 62 días */ permiteLargo?: boolean; onRango?: (desde: string, hasta: string) => void; onAbrir?: () => void }) {
  const { hoy, rango, etq } = fechasDe(periodo, ymAlt);
  const [cal, setCal] = useState<{ anio: number; mes: number } | null>(null);
  const [curso, setCurso] = useState<string | null>(null);
  const txt = curso ? `${curso.slice(8, 10)}/${curso.slice(5, 7)} → …` : etq;
  const [pos, setPos] = useState<{ left: number; top: number } | null>(null);
  const btn = useRef<HTMLButtonElement>(null);
  useLayoutEffect(() => {
    if (!cal) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 278)), top: b.bottom + 6 };
    setPos((a) => (a && a.left === n.left && a.top === n.top ? a : n));
  });
  const alternar = () => { onAbrir?.(); setCal((c) => (c ? null : { anio: Number(rango.desde.slice(0, 4)), mes: Number(rango.desde.slice(5, 7)) - 1 })); };
  return (
    <>
      <button ref={btn} type="button" className="btnFechas" data-fechas="1" aria-haspopup="dialog" aria-expanded={!!cal} aria-label={`Fechas: ${txt}`} aria-disabled={!!curso} onClick={curso ? undefined : alternar}>{txt} ▾</button>
      {cal && (
        <div className={styles.calFlota} style={pos ? { left: pos.left, top: pos.top } : { left: 0, top: 0, visibility: 'hidden' }}>
          <CalendarioArbol anio={cal.anio} mes={cal.mes} rango={rango} hoy={hoy} tope={topeFechas(hoy)} maxDias={permiteLargo ? MAX_DIAS_LARGO : MAX_DIAS_COMUN} onMes={(anio, mes) => setCal({ anio, mes })} onCurso={setCurso}
            onElegir={(d, h) => onRango?.(d, h)}
            onCerrar={(volver) => { setCal(null); if (volver) btn.current?.focus(); }} />
        </div>
      )}
    </>
  );
}
