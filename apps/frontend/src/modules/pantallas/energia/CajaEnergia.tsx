import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { PeriodoUtc } from '../../../contracts/momento';
import { fechasDe, topeFechas } from '../BotonFechas';
import { CalendarioArbol } from '../CalendarioArbol';
import { MAX_DIAS_COMUN, partesRuta } from '../seleccion';
import { SelectorTexto } from '../SelectorTexto';
import styles from '../dash.module.css';
import estilosPantallas from '../pantallas.module.css';
import '../desplegable.css';

const LINEAS = [{ clave: '0', texto: 'Todas las líneas' }, ...[1, 2, 3, 4, 5, 6].map((n) => ({ clave: String(n), texto: `Línea ${n}` }))];
const textoCurso = (id: string) => `${id.slice(8, 10)}/${id.slice(5, 7)} → …`;

/** Contenedor de Energía: fecha › línea › equipos, como `CajaLote`; el panel de equipos llega en `children` */
export function CajaEnergia({ periodo, ymAlt, linea, abierto, onEquipos, onRango, onLinea, onAbrir, children }: {
  periodo: PeriodoUtc | null; ymAlt?: string | null; linea: number | null;
  /** Panel de equipos abierto; lo cierra la pantalla (clic fuera o Esc, marca data-endrop) */
  abierto: boolean; onEquipos: () => void;
  onRango: (desde: string, hasta: string) => void; onLinea: (linea: number | null) => void; onAbrir?: () => void; children: ReactNode;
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

  // Panel en position:fixed desde el botón (como `Desplegable`): dentro de la ventana y recolocado al cambiar su tamaño
  const btn = useRef<HTMLButtonElement>(null);
  const pan = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number; minW: number } | null>(null);
  const colocar = useCallback(() => {
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = pan.current?.offsetWidth ?? 0;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - w - 8)), top: b.bottom + 4, maxH: Math.max(120, window.innerHeight - b.bottom - 16), minW: b.width };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH && a.minW === n.minW ? a : n));
  }, []);
  useLayoutEffect(() => { if (abierto) colocar(); });
  useEffect(() => {
    if (!abierto) return;
    window.addEventListener('resize', colocar);
    return () => window.removeEventListener('resize', colocar);
  }, [abierto, colocar]);

  const textoLinea = linea ? `Línea ${linea}` : 'Todas las líneas';

  return (
    <div className={styles.dbper} data-testid="caja-energia" data-curso={curso ? '1' : undefined} title={`${fecha} › ${textoLinea} › Equipos`}>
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
      <div className={styles.cerow} data-endrop="1">
        <button ref={btn} type="button" className={styles.cbtn} aria-haspopup="true" aria-expanded={abierto} onClick={onEquipos}>
          <span>Equipos</span> <i>▼</i>
        </button>
        {abierto && (
          // title="" y white-space: que el panel no herede el globo ni el «sin salto» de la caja
          <div ref={pan} className="enDrop" role="menu" aria-label="Equipos" title="" style={pos ? { whiteSpace: 'normal', left: pos.left, top: pos.top, maxHeight: pos.maxH, minWidth: pos.minW } : { whiteSpace: 'normal', left: 0, top: 0, visibility: 'hidden' }}>
            {children}
          </div>
        )}
      </div>
    </div>
  );
}
