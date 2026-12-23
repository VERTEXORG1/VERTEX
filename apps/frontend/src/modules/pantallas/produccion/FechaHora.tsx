import { useEffect, useLayoutEffect, useRef, useState, type ChangeEvent, type KeyboardEvent } from 'react';
import './fechaHora.css';

const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const DIAS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const HORAS = Array.from({ length: 24 }, (_, i) => i);
const p2 = (n: number) => String(n).padStart(2, '0');

/** Date local -> 'YYYY-MM-DDTHH:mm' */
const aValor = (d: Date) => `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}T${p2(d.getHours())}:${p2(d.getMinutes())}`;

function armar(a: number, m: number, d: number, h: number, mi: number): Date | null {
  if (a < 1900 || a > 2999 || h > 23 || mi > 59) return null;
  const f = new Date(a, m - 1, d, h, mi);
  return f.getFullYear() === a && f.getMonth() === m - 1 && f.getDate() === d ? f : null;
}

function deValor(v: string): Date | null {
  const r = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)/.exec(v);
  return r ? armar(+r[1], +r[2], +r[3], +r[4], +r[5]) : null;
}

/** 'YYYY-MM-DDTHH:mm' -> 'dd/mm/aaaa hh:mm' ('' si no es válido) */
export function aTexto(v: string): string {
  const f = deValor(v);
  return f ? `${p2(f.getDate())}/${p2(f.getMonth() + 1)}/${f.getFullYear()} ${p2(f.getHours())}:${p2(f.getMinutes())}` : '';
}

/** 'dd/mm/aaaa hh:mm' -> 'YYYY-MM-DDTHH:mm' (null si no es válido) */
export function deTexto(t: string): string | null {
  const r = /^(\d{1,2})\/(\d{1,2})\/(\d{4}) (\d{1,2}):(\d\d)$/.exec(t.trim());
  if (!r) return null;
  const f = armar(+r[3], +r[2], +r[1], +r[4], +r[5]);
  return f ? aValor(f) : null;
}

/** Solo fecha: 'YYYY-MM-DD' (a mediodía local: sin desfase por zona ni horario de verano) */
function deDia(v: string): Date | null {
  const r = /^(\d{4})-(\d\d)-(\d\d)$/.exec(v);
  return r ? armar(+r[1], +r[2], +r[3], 12, 0) : null;
}
const aDia = (d: Date) => aValor(d).slice(0, 10);
const diaATexto = (v: string) => (deDia(v) ? `${v.slice(8)}/${v.slice(5, 7)}/${v.slice(0, 4)}` : '');
function textoADia(t: string): string | null {
  const r = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(t.trim());
  const f = r && armar(+r[3], +r[2], +r[1], 12, 0);
  return f ? aDia(f) : null;
}
const hoyColombia = () => new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota' }).format(new Date());

/** Máscara: pone '/', ' ' y ':' solos; un separador tecleado tras un dígito completa con 0. `partes`: 5 con hora, 3 sin ella. */
function mascara(t: string, partes = 5): string {
  const largo = [2, 2, 4, 2, 2];
  const sep = ['/', '/', ' ', ':'];
  const seg = [''];
  let i = 0;
  for (const c of t) {
    if (/\d/.test(c)) {
      if (seg[i].length === largo[i]) {
        if (i === partes - 1) break;
        seg[++i] = '';
      }
      seg[i] += c;
    } else if (i < partes - 1 && seg[i] && (largo[i] === 2 || seg[i].length === 4)) {
      seg[i] = seg[i].padStart(largo[i], '0');
      seg[++i] = '';
    }
  }
  return seg.reduce((s, x, n) => (n ? s + sep[n - 1] + x : x), '');
}

interface PropsSelector {
  valor: string;
  onCambio: (v: string) => void;
  inicioProg?: string | null;
  etiqueta?: string;
  invalido?: boolean;
  autoFocus?: boolean;
  disabled?: boolean;
  /** En tablas: la hora debajo de la fecha, para ocupar menos ancho */
  dosLineas?: boolean;
  /** Variante sin hora: valor 'YYYY-MM-DD' */
  soloFecha?: boolean;
  min?: string;
  max?: string;
  borrable?: boolean;
  /** Avisa si lo escrito no es una fecha válida (el valor entregado es '') */
  onMal?: (mal: boolean) => void;
  id?: string;
  titulo?: string;
  className?: string;
  /** Ocupa todo el ancho de su contenedor */
  lleno?: boolean;
}

export function FechaHora(props: Pick<PropsSelector, 'valor' | 'onCambio' | 'inicioProg' | 'etiqueta' | 'invalido' | 'autoFocus' | 'disabled' | 'dosLineas'>) {
  return <Selector {...props} />;
}

/** Una sola fecha, con el mismo calendario; `valor` como en <input type="date"> ('' = vacío) */
export function Fecha({ borrable = true, ...props }: Omit<PropsSelector, 'soloFecha' | 'dosLineas' | 'inicioProg'>) {
  return <Selector {...props} borrable={borrable} soloFecha />;
}

function Selector({ valor, onCambio, inicioProg, etiqueta, invalido, autoFocus, disabled, dosLineas, soloFecha, min, max, borrable, onMal, id, titulo, className, lleno }: PropsSelector) {
  const mostrar = soloFecha ? diaATexto : aTexto;
  const leer = soloFecha ? textoADia : deTexto;
  /** Fecha fuera de [min, max] (solo sin hora) */
  const fuera = (v: string) => !!soloFecha && ((!!min && v < min) || (!!max && v > max));
  const [texto, setTexto] = useState(() => mostrar(valor));
  const [mal, setMal] = useState(false);
  const [abierto, setAbierto] = useState(false);
  const [borrador, setBorrador] = useState(() => new Date());
  const [vista, setVista] = useState(() => new Date());
  const [pos, setPos] = useState<{ top: number; left: number } | null>(null);
  const raiz = useRef<HTMLSpanElement>(null);
  const campo = useRef<HTMLSpanElement>(null);
  const panel = useRef<HTMLDivElement>(null);
  const boton = useRef<HTMLButtonElement>(null);
  const horas = useRef<HTMLDivElement>(null);
  const minutos = useRef<HTMLDivElement>(null);
  /** Se entregó '' por un texto inválido: se conserva lo escrito, marcado */
  const rechazado = useRef(false);

  useEffect(() => {
    if (rechazado.current) { rechazado.current = false; if (!valor) return; }
    setTexto(mostrar(valor));
    setMal(false);
  }, [valor]); // eslint-disable-line react-hooks/exhaustive-deps

  // El panel va en position:fixed para que las tablas con scroll no lo recorten.
  useLayoutEffect(() => {
    if (!abierto) { setPos(null); return; }
    const ubicar = () => {
      if (!campo.current || !panel.current) return;
      const c = campo.current.getBoundingClientRect();
      const w = panel.current.offsetWidth;
      const h = panel.current.offsetHeight;
      const cabeAbajo = c.bottom + 4 + h <= window.innerHeight;
      setPos({
        top: cabeAbajo ? c.bottom + 4 : Math.max(4, c.top - 4 - h),
        left: Math.max(4, Math.min(c.left, window.innerWidth - w - 4)),
      });
    };
    const alFuera = (e: MouseEvent) => {
      if (!raiz.current?.contains(e.target as Node)) setAbierto(false);
    };
    ubicar();
    window.addEventListener('resize', ubicar);
    window.addEventListener('scroll', ubicar, true);
    document.addEventListener('mousedown', alFuera);
    return () => {
      window.removeEventListener('resize', ubicar);
      window.removeEventListener('scroll', ubicar, true);
      document.removeEventListener('mousedown', alFuera);
    };
  }, [abierto]);

  // Una vez ubicado: foco en el panel y hora/minuto elegidos a la vista.
  const listo = pos !== null;
  useEffect(() => {
    if (!listo) return;
    panel.current?.focus();
    for (const col of [horas.current, minutos.current]) {
      const el = col?.querySelector<HTMLElement>('.fh-sel');
      if (col && el) col.scrollTop = el.offsetTop - (col.clientHeight - el.offsetHeight) / 2;
    }
  }, [listo]);

  const entregar = (v: string) => {
    setMal(false);
    setTexto(mostrar(v));
    if (v !== valor) onCambio(v);
  };

  // Sin hora, como <input type="date">: un texto inválido o fuera de rango no deja valor.
  const rechazar = () => {
    setMal(true);
    if (soloFecha && valor) { rechazado.current = true; onCambio(''); }
  };

  useEffect(() => { onMal?.(mal); }, [mal]); // eslint-disable-line react-hooks/exhaustive-deps

  const confirmarTexto = () => {
    if (!texto.trim()) { entregar(''); return; }
    const v = leer(texto);
    if (v && !fuera(v)) entregar(v); else rechazar();
  };

  const poner = (d: Date) => { setBorrador(d); setVista(new Date(d.getFullYear(), d.getMonth(), 1)); };

  const abrir = () => {
    if (abierto) { setAbierto(false); return; }
    if (soloFecha) {
      let v = textoADia(texto) ?? (valor || hoyColombia());
      if (min && v < min) v = min;
      if (max && v > max) v = max;
      poner(deDia(v) ?? new Date());
    } else {
      poner(deValor(deTexto(texto) ?? valor) ?? new Date());
    }
    setAbierto(true);
  };

  const cerrar = () => { setAbierto(false); boton.current?.focus(); };
  const confirmar = (d: Date) => {
    const v = soloFecha ? aDia(d) : aValor(d);
    if (fuera(v)) return;
    entregar(v);
    cerrar();
  };

  const conDia = (a: number, m: number, d: number) => new Date(a, m, d, borrador.getHours(), borrador.getMinutes());
  const conHora = (h: number, mi: number) => new Date(borrador.getFullYear(), borrador.getMonth(), borrador.getDate(), h, mi);
  const moverMes = (n: number) => setVista(new Date(vista.getFullYear(), vista.getMonth() + n, 1));

  const teclas = (e: KeyboardEvent<HTMLDivElement>) => {
    const salto = ({ ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 } as Record<string, number>)[e.key];
    if (e.key === 'Escape') {
      cerrar();
    } else if (salto) {
      panel.current?.focus();
      const d = conDia(borrador.getFullYear(), borrador.getMonth(), borrador.getDate() + salto);
      if (!fuera(aDia(d))) poner(d);
    } else if (e.key === 'Enter' && !(e.target as HTMLElement).dataset.nav) {
      confirmar(borrador);
    } else {
      return;
    }
    e.preventDefault();
    e.stopPropagation();
  };

  const prog = inicioProg ? new Date(inicioProg) : null;
  const diaHoy = soloFecha ? hoyColombia() : '';
  const hoy = (soloFecha && deDia(diaHoy)) || new Date();
  const campoTexto = {
    id,
    className: 'fh-inp',
    inputMode: 'numeric' as const,
    autoComplete: 'off',
    placeholder: soloFecha ? 'dd/mm/aaaa' : 'dd/mm/aaaa hh:mm',
    maxLength: soloFecha ? 10 : 16,
    'aria-label': etiqueta,
    'aria-invalid': mal || invalido || undefined,
    autoFocus,
    disabled,
    value: texto,
    onChange: (e: ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
      const t = e.target.value;
      // Solo se enmascara al escribir al final; editar en medio no corre los dígitos.
      const nuevo = e.target.selectionStart === t.length ? mascara(t, soloFecha ? 3 : 5) : t.replace(/[^\d/: ]/g, '');
      setTexto(nuevo);
      setMal(false);
      // Sin hora, la fecha completa se entrega al instante (como el campo nativo).
      if (soloFecha && /^\d\d\/\d\d\/\d{4}$/.test(nuevo)) {
        const v = textoADia(nuevo);
        if (v && !fuera(v)) entregar(v); else rechazar();
      }
    },
    onBlur: confirmarTexto,
    onKeyDown: (e: KeyboardEvent<HTMLInputElement | HTMLTextAreaElement>) => { if (e.key === 'Enter') { e.preventDefault(); confirmarTexto(); } },
  };
  const hueco = (vista.getDay() + 6) % 7;
  const nDias = new Date(vista.getFullYear(), vista.getMonth() + 1, 0).getDate();
  const listaMin = Array.from({ length: 12 }, (_, i) => i * 5);
  if (borrador.getMinutes() % 5) listaMin.push(borrador.getMinutes());
  listaMin.sort((a, b) => a - b);

  return (
    <span className={`fh-raiz${lleno ? ' fh-lleno' : ''}${className ? ` ${className}` : ''}`} ref={raiz} title={titulo}>
      <span className={`fh-campo${mal || invalido ? ' fh-mal' : ''}${disabled ? ' fh-off' : ''}${dosLineas ? ' fh-dos' : ''}${soloFecha ? ' fh-fecha' : ''}`} ref={campo}>
        {dosLineas ? <textarea rows={2} {...campoTexto} /> : <input type="text" {...campoTexto} />}
        <button type="button" ref={boton} className="fh-cal" title="Calendario" aria-label="Abrir calendario" aria-expanded={abierto} disabled={disabled}
          onClick={(e) => { e.preventDefault(); e.stopPropagation(); abrir(); }}>
          <svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" strokeWidth="1.4" aria-hidden="true">
            <rect x="2" y="3" width="12" height="11" rx="1.5" /><path d="M2 6.5h12M5 1.5v3M11 1.5v3" />
          </svg>
        </button>
      </span>
      {abierto && !disabled && (
        <div ref={panel} className="fh-panel" role="dialog" aria-label={etiqueta ?? (soloFecha ? 'Fecha' : 'Fecha y hora')} tabIndex={-1}
          style={pos ?? { top: 0, left: 0, visibility: 'hidden' }}
          onKeyDown={teclas}
          onClick={(e) => { e.preventDefault(); e.stopPropagation(); }}>
          <div className="fh-cuerpo">
            <div className="fh-mes">
              <div className="fh-cab">
                <button type="button" className="fh-nav" data-nav="1" title="Mes anterior" onClick={() => moverMes(-1)}>‹</button>
                <span>{MESES[vista.getMonth()]} {vista.getFullYear()}</span>
                <button type="button" className="fh-nav" data-nav="1" title="Mes siguiente" onClick={() => moverMes(1)}>›</button>
              </div>
              <div className="fh-grid">
                {DIAS.map((d, i) => <span key={i} className="fh-dsem">{d}</span>)}
                {Array.from({ length: hueco }, (_, i) => <span key={`h${i}`} />)}
                {Array.from({ length: nDias }, (_, i) => {
                  const d = conDia(vista.getFullYear(), vista.getMonth(), i + 1);
                  const sel = d.toDateString() === borrador.toDateString();
                  const esHoy = d.toDateString() === hoy.toDateString();
                  return (
                    <button type="button" key={i} aria-pressed={sel} disabled={fuera(aDia(d))}
                      className={`fh-dia${sel ? ' fh-sel' : ''}${esHoy ? ' fh-hoy' : ''}`}
                      onClick={() => setBorrador(d)} onDoubleClick={() => confirmar(d)}>{i + 1}</button>
                  );
                })}
              </div>
            </div>
            {!soloFecha && ([
              ['HH', horas, HORAS, borrador.getHours(), (n: number) => conHora(n, borrador.getMinutes())],
              ['MM', minutos, listaMin, borrador.getMinutes(), (n: number) => conHora(borrador.getHours(), n)],
            ] as const).map(([titulo, ref, lista, actual, nuevo]) => (
              <div key={titulo} className="fh-col">
                <span className="fh-dsem">{titulo}</span>
                <div className="fh-lista" ref={ref}>
                  {lista.map((n) => (
                    <button type="button" key={n} aria-pressed={n === actual} className={`fh-num${n === actual ? ' fh-sel' : ''}`}
                      onClick={() => setBorrador(nuevo(n))}>{p2(n)}</button>
                  ))}
                </div>
              </div>
            ))}
          </div>
          <div className="fh-pie">
            {soloFecha ? (
              <>
                <button type="button" className="fh-btn" data-nav="1" disabled={fuera(diaHoy)} onClick={() => poner(hoy)}>Hoy</button>
                {borrable && <button type="button" className="fh-btn" data-nav="1" onClick={() => { entregar(''); cerrar(); }}>Borrar</button>}
              </>
            ) : (
              <button type="button" className="fh-btn" data-nav="1" title="Fecha y hora actual" onClick={() => poner(new Date())}>Ahora</button>
            )}
            {prog && !Number.isNaN(prog.getTime()) && (
              <button type="button" className="fh-btn" data-nav="1" title={aTexto(aValor(prog))} onClick={() => poner(prog)}>Inicio prog.</button>
            )}
            <button type="button" className="fh-btn fh-ok" title="Confirmar" aria-label="Confirmar" disabled={fuera(aDia(borrador))} onClick={() => confirmar(borrador)}>
              <svg viewBox="0 0 16 16" width="15" height="15" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><path d="M3 8.5l3.2 3.2L13 4.8" /></svg>
            </button>
          </div>
        </div>
      )}
    </span>
  );
}
