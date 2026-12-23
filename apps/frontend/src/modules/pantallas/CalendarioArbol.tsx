import { useEffect, useRef, useState } from 'react';
import type { KeyboardEvent as TeclaReact } from 'react';
import { MES_INICIAL } from './energia/datosEnergia';
import type { RangoDias } from './seleccion';
import styles from './pantallas.module.css';

export const MESES_ARBOL = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const SEMANA = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

const dos = (n: number) => String(n).padStart(2, '0');
/** AAAA-MM-DD de un día del mes (mes de 0 a 11) */
export const idDia = (anio: number, mes: number, dia: number) => `${anio}-${dos(mes + 1)}-${dos(dia)}`;
export const diasDelMes = (anio: number, mes: number) => new Date(Date.UTC(anio, mes + 1, 0)).getUTCDate();

interface Props {
  anio: number;
  /** 0 a 11 */
  mes: number;
  rango: RangoDias;
  /** Hoy en Colombia (AAAA-MM-DD): los días posteriores no se pueden elegir */
  hoy: string;
  /** Último día elegible (por defecto hoy); el botón de fechas llega hasta el fin del mes de hoy + 2 */
  tope?: string;
  onElegir: (desde: string, hasta: string) => void;
  /** `volver`: el foco regresa al mes (Esc o al terminar); un clic fuera no roba el foco */
  onCerrar: (volver: boolean) => void;
  /** Con esta función el encabezado trae flechas «‹ Julio 2026 ›» (de julio de 2026 al mes de hoy) y el día inicial se conserva al cambiar de mes; sin ella, el calendario es el del árbol */
  onMes?: (anio: number, mes: number) => void;
  /** Máximo de días del rango (ambos incluidos): con el primer día elegido, los que se pasen quedan deshabilitados. Sin él, sin tope */
  maxDias?: number;
  /** Avisa al contenedor del primer día marcado (rango a medias; null al terminar o cancelar) para atenuar el resto y mostrar «01/07 → …» */
  onCurso?: (ancla: string | null) => void;
}

/** Calendario del mes, desplegado dentro del árbol bajo el mes (boceto aprobado 15/12/2026) */
export function CalendarioArbol({ anio, mes, rango, hoy, tope = hoy, onElegir, onCerrar, onMes, maxDias, onCurso }: Props) {
  const raiz = useRef<HTMLDivElement>(null);
  const [ancla, setAncla] = useState<string | null>(null);
  const [sobre, setSobre] = useState<string | null>(null);
  const [tocado, setTocado] = useState(false);
  const cierre = useRef<(volver: boolean) => void>(() => {});
  const aviso = useRef(onCurso);
  aviso.current = onCurso;
  useEffect(() => { aviso.current?.(ancla); }, [ancla]);
  useEffect(() => () => aviso.current?.(null), []);

  const total = diasDelMes(anio, mes);
  const primero = (new Date(Date.UTC(anio, mes, 1)).getUTCDay() + 6) % 7; // lunes = 0
  const ultimoHabil = tope < idDia(anio, mes, total) ? Number(tope.slice(8, 10)) : total;
  const mesEntero = tope >= idDia(anio, mes, 1);

  // Al cerrar (clic fuera o Esc): con un día marcado (rango a medias) se cancela y queda el periodo anterior; mes tocado sin día = el mes; nada = nada. Un solo día: se marca dos veces
  cierre.current = (volver: boolean) => {
    if (ancla) { /* cancelado */ }
    else if (tocado && mesEntero) onElegir(idDia(anio, mes, 1), idDia(anio, mes, ultimoHabil));
    onCerrar(volver);
  };

  // Al abrir: foco en el día inicial del rango (o el primero elegible) y se desplaza a la vista
  useEffect(() => {
    const el = raiz.current;
    if (!el) return;
    const enRango = rango.desde.slice(0, 7) === idDia(anio, mes, 1).slice(0, 7) ? Number(rango.desde.slice(8, 10)) : 1;
    const ini = el.querySelector<HTMLButtonElement>(`[data-dia="${enRango}"]:not(:disabled)`) ?? el.querySelector<HTMLButtonElement>('[data-dia]:not(:disabled)');
    ini?.focus();
    el.scrollIntoView?.({ block: 'nearest' });
    // solo al abrir
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Clic fuera (excepto sobre un mes, que alterna por su cuenta) o Esc: cierra confirmando lo elegido. El Esc no llega a PantallasPage
  useEffect(() => {
    const alClic = (e: MouseEvent) => {
      const t = e.target as Element | null;
      if (!t || !t.closest || t.closest('[data-cal]') || t.closest('[data-mes]') || t.closest('[data-fechas]')) return;
      cierre.current(false);
    };
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      e.stopPropagation();
      cierre.current(true);
    };
    document.addEventListener('click', alClic, true);
    window.addEventListener('keydown', alTeclear, true);
    return () => {
      document.removeEventListener('click', alClic, true);
      window.removeEventListener('keydown', alTeclear, true);
    };
  }, []);

  let lo: string | null = null;
  let hi: string | null = null;
  let previa = false;
  if (ancla) {
    const fin = sobre ?? ancla;
    [lo, hi] = ancla <= fin ? [ancla, fin] : [fin, ancla];
    previa = !!sobre && sobre !== ancla;
  } else if (tocado && mesEntero) {
    lo = idDia(anio, mes, 1);
    hi = idDia(anio, mes, ultimoHabil);
    previa = true;
  } else {
    lo = rango.desde;
    hi = rango.hasta;
  }

  const elegir = (id: string) => {
    if (!ancla) {
      setAncla(id);
      setSobre(null);
      return;
    }
    const [a, b] = ancla <= id ? [ancla, id] : [id, ancla];
    onElegir(a, b);
    onCerrar(true);
  };
  const mover = (e: TeclaReact<HTMLDivElement>) => {
    const paso = ({ ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 } as Record<string, number>)[e.key];
    const actual = (e.target as HTMLElement).closest?.('[data-dia]');
    if (!paso || !actual) return;
    e.preventDefault();
    const n = Number(actual.getAttribute('data-dia')) + paso;
    raiz.current?.querySelector<HTMLButtonElement>(`[data-dia="${n}"]:not(:disabled)`)?.focus();
  };

  const ym = `${anio}-${dos(mes + 1)}`;
  const irMes = (paso: number) => {
    const n = anio * 12 + mes + paso;
    setTocado(true);
    onMes?.(Math.floor(n / 12), n % 12);
  };
  const nombre = (id: string) => MESES_ARBOL[Number(id.slice(5, 7)) - 1].toLowerCase();
  const dia = (id: string) => Number(id.slice(8));
  const unDia = (id: string) => `${dia(id)} de ${nombre(id)}`;
  // Pie: lo que quedará elegido al cerrar
  let pie = '';
  if (ancla) {
    const fin = sobre ?? ancla;
    const [a, b] = ancla <= fin ? [ancla, fin] : [fin, ancla];
    pie = a === b ? unDia(a) : a.slice(0, 7) === b.slice(0, 7) ? `${dia(a)} al ${unDia(b)}` : `${unDia(a)} al ${unDia(b)}`;
  } else if (tocado && mesEntero) pie = `${MESES_ARBOL[mes]} completo`;

  const celdas = [];
  for (let i = 0; i < primero; i++) celdas.push(<span key={`v${i}`} />);
  for (let d = 1; d <= total; d++) {
    const id = idDia(anio, mes, d);
    const col = (primero + d - 1) % 7;
    // Con el primer día ya elegido, no se puede pasar de `maxDias` (mismo tope para el día anterior y el posterior)
    const lejos = !!ancla && !!maxDias && Math.abs(Date.parse(`${id}T00:00:00Z`) - Date.parse(`${ancla}T00:00:00Z`)) / 86_400_000 + 1 > maxDias;
    const futuro = id > tope || lejos;
    const dentro = !!lo && !!hi && id >= lo && id <= hi;
    const cls = [
      styles.dia,
      col === 0 ? styles.lun : '',
      col === 6 ? styles.dom : '',
      col >= 5 ? styles.fs : '',
      id === hoy ? styles.hoy : '',
      dentro ? styles.rg : '',
      dentro && (previa || !ancla) ? styles.pv : '',
      dentro && id === lo ? styles.ini : '',
      dentro && id === hi ? styles.fin : '',
    ].filter(Boolean).join(' ');
    celdas.push(
      <button
        key={d}
        type="button"
        className={cls}
        data-dia={d}
        disabled={futuro}
        aria-pressed={dentro}
        aria-label={`${d} de ${MESES_ARBOL[mes].toLowerCase()}${id === hoy ? ', hoy' : ''}`}
        onClick={() => elegir(id)}
        onMouseOver={() => ancla && setSobre(id)}
        onFocus={() => ancla && setSobre(id)}
      >
        <span>{d}</span>
      </button>,
    );
  }

  return (
    <div ref={raiz} className={`${styles.cal}${ancla ? ` ${styles.calCurso}` : ''}`} data-cal="1" role="dialog" aria-label={`Calendario de ${MESES_ARBOL[mes]} ${anio}`} onKeyDown={mover}>
      {onMes && (
        <div className={styles.calMes}>
          <button type="button" aria-label="Mes anterior" disabled={ym <= MES_INICIAL} onClick={() => irMes(-1)}>‹</button>
          <button type="button" className={styles.calNom} disabled={!mesEntero || !!ancla} title="Elegir el mes completo" onClick={() => { onElegir(idDia(anio, mes, 1), idDia(anio, mes, ultimoHabil)); onCerrar(true); }}>
            {MESES_ARBOL[mes]} {anio}
          </button>
          <button type="button" aria-label="Mes siguiente" disabled={ym >= tope.slice(0, 7)} onClick={() => irMes(1)}>›</button>
        </div>
      )}
      <div className={styles.calSem} aria-hidden="true">
        {SEMANA.map((s, i) => <span key={i}>{s}</span>)}
      </div>
      <div className={styles.calDias} onMouseLeave={() => setSobre(null)}>{celdas}</div>
      <div className={styles.calPie}>
        <button type="button" disabled={!mesEntero || !!ancla || (!!maxDias && ultimoHabil > maxDias)} onClick={() => { onElegir(idDia(anio, mes, 1), idDia(anio, mes, ultimoHabil)); onCerrar(true); }}>Mes completo</button>
        <span aria-live="polite">{pie || '\u00a0'}</span>
      </div>
    </div>
  );
}
