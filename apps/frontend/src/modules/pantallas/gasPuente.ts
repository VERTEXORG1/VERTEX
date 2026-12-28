/**
 * Puente con la estación de GLP (maqueta en 3D dentro de un iframe del mismo origen).
 * Toda la lectura y los clics dentro de la maqueta viven solo aquí. Solo se ocultan los controles
 * que VERTEX ya tiene, uno a uno: lo que la maqueta añada se sigue viendo y se puede pulsar.
 */

export const TANQUES = ['T1', 'T2', 'T3', 'T4', 'T5'] as const;
export type Tanque = (typeof TANQUES)[number];
export const CAMARAS = ['General', 'Frente', 'Arriba', 'Atrás'] as const;
const LUGARES = ['Bombas', 'Regulación', 'Descargue'];
const ROTULOS = [...TANQUES, 'CIS'];
/** Lo que ya está en el árbol o en la barra; el movimiento, «Aislar» y «Recircular» se quedan sobre la maqueta (usuario, 28/12) */
const IDS_OCULTOS = ['b-resumen', 'b-todos', 'b-mas', 'b-interior'];
const VISTAS: string[] = [...CAMARAS, ...TANQUES, ...LUGARES];
const IDS_NECESARIOS = [...IDS_OCULTOS, 'b-registro', 'resumen', 'arriba', 'vistas', 'senales', 'graves', 'origen', 'cuadros', 'mas', 'panel', 'cerrar', 'descargue', 'f-cerrar'];
const OCULTO = 'data-vertex-oculto';

export type BotonGas = 'alarmas' | 'dentro' | 'cuadros' | 'datos' | 'registro' | 'simulador' | 'resumen';
export type AccionGas = { boton: BotonGas } | { camara: string } | { lugar: string } | { tanque: Tanque };

export interface TanqueGas { nivel: string; alarma: boolean; fuera: boolean; elegido: boolean }
export interface EstadoGas {
  tanques: Record<Tanque, TanqueGas>;
  vivo: boolean;
  simulando: boolean;
  hora: string;
  total: string;
  alarmas: number;
  lugar: string;
  activo: Record<BotonGas, boolean>;
}

export interface PuenteGas {
  /** false: falta algún control esperado; la maqueta queda con sus botones originales */
  completo: boolean;
  leer: () => EstadoGas | null;
  accion: (a: AccionGas) => void;
  formularioAbierto: () => boolean;
  botonNueva: (visible: boolean) => void;
  soltar: () => void;
}

const todos = <T extends Element = HTMLElement>(r: ParentNode, s: string) => [...r.querySelectorAll<T>(s)];

function rotulo(d: Document, t: string): HTMLElement | undefined {
  return todos(d, '.rot').find((r) => {
    const x = r.querySelector('b')?.textContent?.replace('✓', '').trim();
    if (x === undefined) return false;
    return t === 'CIS' ? /^(Datos generales|Cisterna)/.test(x) : x.startsWith(t);
  });
}
const botonVista = (d: Document, n: string) => todos<HTMLButtonElement>(d, '#vistas button').find((x) => x.textContent === n);

/** espera: aún no abre · error: llegó un JSON u otra cosa en vez de la estación · incompleta: abrió, pero falta algún control */
export function inspeccionar(marco: HTMLIFrameElement): 'espera' | 'error' | 'incompleta' | 'completa' {
  try {
    const d = marco.contentDocument;
    if (!d) return 'error';
    if (d.URL === 'about:blank' || !d.body) return 'espera';
    if (d.contentType.includes('json')) return d.readyState === 'complete' ? 'error' : 'espera';
    if (IDS_NECESARIOS.every((id) => d.getElementById(id)) && VISTAS.every((n) => botonVista(d, n)) && ROTULOS.every((t) => rotulo(d, t))) return 'completa';
    return d.readyState === 'complete' && d.querySelector('button') ? 'incompleta' : 'espera';
  } catch {
    return 'error';
  }
}

const CSS_NUEVA = `
#vx-nueva{display:flex;align-items:center;gap:8px;width:max-content;min-height:36px;padding:0 16px 0 12px;border:1px solid #8fa9cc;border-radius:18px;background:#1f3864;color:#fff;font-size:14px;font-weight:600;cursor:pointer;pointer-events:auto}
#vx-nueva[hidden]{display:none}#vx-nueva:hover{background:#284677;border-color:#35e0d2}#vx-nueva:focus-visible{outline:2px solid #35e0d2;outline-offset:-4px}
#vx-nueva svg{width:16px;height:16px;flex:none}
body>#vx-nueva{position:fixed;left:12px;bottom:12px;z-index:99}`;

const CSS_MARCO = `
[${OCULTO}],#guias>span:has([${OCULTO}]),#origen.vivo{display:none!important}
html.vx-sin-arriba #mas,html.vx-sin-arriba #panel{top:12px!important;max-height:calc(100% - 24px)!important}
#senales{max-width:min(430px,calc(100% - 350px))!important}
@media(max-width:899px){#senales{max-width:calc(100% - 116px)!important}}
.tira{bottom:8px!important}
@media(min-width:900px){.tira.varios{right:0!important;max-height:calc(100% - 150px)!important}body:has(.tira.varios) :is(#vistas,#guias){visibility:hidden}}
.tira.varios{justify-content:safe center}
html.sim:not(.veral) #graves{display:none!important}.tira.varios .cuadro{width:252px!important;zoom:var(--cabe5,1);max-height:calc(66vh/var(--cabe5,1))}
html.ambar #origen{background:#ffb547;color:#1b1200}
html.ambar #b-volver{background:#fff;color:#1b1200;border:1px solid #935700}
#senales{display:flex;flex-direction:column;overflow:hidden!important}#senales>*{flex:none}#senales>#graves{flex:0 1 auto;min-height:0;overflow:auto}`;

const ICONO_NUEVA = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M13.5 8a5.5 5.5 0 1 1-1.7-4"/><path d="M13.7 1.8v3h-3"/></svg>Nueva versión';

/**
 * Controles de la maqueta que anotan o guardan datos (lecturas, descargues, registro). Los cuadros se
 * vuelven a dibujar: por eso van por selector (CSS y clic/envío en captura). Uno que ya no exista no estorba.
 */
export const SELECTORES_ANOTAR = [
  '.c-anota', '.c-lee', '.c-form', '#t-form', '#t-cambio', '#t-llego', '#t-volver', '#t-nada', '[data-cierra]',
  '.c-mas', '#b-registro', '#descargue',
];
const ID_CONSULTA = 'vx-consulta';

/** Solo mirar: oculta e impide anotar dentro de la maqueta. Se puede llamar en cada paso; actúa una vez por documento */
export function bloquearAnotaciones(marco: HTMLIFrameElement) {
  try {
    const d = marco.contentDocument;
    if (!d?.head || !d.body || d.getElementById(ID_CONSULTA)) return;
    const estilo = d.createElement('style');
    estilo.id = ID_CONSULTA;
    estilo.textContent = `${SELECTORES_ANOTAR.join(',')}{display:none!important}`;
    d.head.append(estilo);
    const todo = SELECTORES_ANOTAR.join(',');
    const frenar = (e: Event) => {
      if (!(e.target as Element | null)?.closest?.(todo)) return;
      e.preventDefault();
      e.stopImmediatePropagation();
    };
    d.addEventListener('click', frenar, true);
    d.addEventListener('submit', frenar, true);
  } catch {
    // la maqueta aún no está: se reintenta en el siguiente paso
  }
}

interface Avisos {
  /** La persona tocó la estación (clic, rueda o tecla) */
  alUsar: () => void;
  alPulsar: () => void;
  alNueva: () => void;
}

export function crearPuente(marco: HTMLIFrameElement, completo: boolean, avisos: Avisos): PuenteGas {
  const d = marco.contentDocument!;
  const raiz = d.documentElement;
  const el = <T extends HTMLElement = HTMLElement>(id: string) => d.getElementById(id) as T;

  const estilo = d.createElement('style');
  estilo.textContent = completo ? CSS_NUEVA + CSS_MARCO : CSS_NUEVA;
  d.head.append(estilo);
  const nueva = d.createElement('button');
  nueva.type = 'button';
  nueva.id = 'vx-nueva';
  nueva.hidden = true;
  nueva.innerHTML = ICONO_NUEVA;
  nueva.onclick = avisos.alNueva;
  (d.getElementById('senales') ?? d.body).append(nueva);

  const pulsar = () => { avisos.alUsar(); avisos.alPulsar(); };
  const usar = () => avisos.alUsar();
  /** El lugar también cambia con los botones de movimiento de la maqueta */
  const mirar = (e: Event) => { const b = (e.target as Element | null)?.closest?.('#vistas button'); if (b) lugar = b.textContent || lugar; };
  d.addEventListener('click', mirar, true);
  d.addEventListener('pointerdown', pulsar, true);
  d.addEventListener('wheel', usar, { capture: true, passive: true });
  d.addEventListener('keydown', usar, true);

  /** Oculta lo conocido; un contenedor solo si no le queda ningún control visible (se repite en cada lectura) */
  function ocultar() {
    IDS_OCULTOS.forEach((id) => el(id)?.setAttribute(OCULTO, ''));
    const c = el('arriba');
    const vacio = [...c.children].every((h) => h.hasAttribute(OCULTO) || (h as HTMLElement).hidden);
    c.toggleAttribute(OCULTO, vacio);
    raiz.classList.toggle('vx-sin-arriba', vacio);
  }
  function ajustar() {
    const z = Math.min(1, (marco.clientWidth - 56) / (5 * 252));
    raiz.style.setProperty('--cabe5', z < 0.72 ? '1' : z.toFixed(3));
  }
  let medidas: ResizeObserver | null = null;
  if (completo) {
    ocultar();
    ajustar();
    if (typeof ResizeObserver === 'function') {
      medidas = new ResizeObserver(ajustar);
      medidas.observe(marco);
    }
  }

  let lugar = 'General';
  const esperas: number[] = [];
  const cuadro = (t: string) => d.querySelector<HTMLElement>(`.cuadro[data-id="${t}"]`);
  const abierto = (t: string) => { const c = cuadro(t); return !!c && !c.hidden; };
  const simula = () => { const o = el('origen'); return !(o.classList.contains('vivo') || o.hidden); };
  const tiene = (t: string) => {
    const r = rotulo(d, t);
    if (!r) return false;
    return r.classList.contains('avisa') || (!simula() && r.classList.contains('alerta'));
  };
  /** Rojo en el árbol solo si la maqueta también lo pinta de rojo; un aviso leve no */
  const grave = (r?: HTMLElement) => !!r && ((!simula() && r.classList.contains('alerta')) || (r.classList.contains('avisa') && !r.classList.contains('leve')));
  const mostrada = (t: string) => {
    if (simula()) return false;
    const r = rotulo(d, t);
    return !!r && r.classList.contains('alerta') && !r.classList.contains('avisa') && !abierto(t);
  };
  const conAlarma = () => ROTULOS.filter(tiene);
  const vista = (n: string) => botonVista(d, n)?.click();
  const cerrarCuadro = (t: string) => { if (abierto(t)) cuadro(t)!.querySelector<HTMLElement>('.c-cab')?.click(); };
  const enPantalla = (t: string) => {
    const r = rotulo(d, t);
    if (!r) return false;
    if (abierto(t)) return true;
    const c = r.getBoundingClientRect();
    return c.width > 0 && c.left >= 0 && c.top >= 0 && c.right <= marco.clientWidth && c.bottom <= marco.clientHeight;
  };
  const tocar = (t: string) => {
    if (!enPantalla(t)) { vista('General'); lugar = 'General'; }
    rotulo(d, t)?.click();
  };
  function alarmas() {
    if (simula()) { raiz.classList.toggle('veral'); return; }
    const l = conAlarma();
    if (l.some((t) => !mostrada(t))) {
      vista('General');
      lugar = 'General';
      ROTULOS.forEach(cerrarCuadro);
      l.filter((t) => !mostrada(t)).forEach((t) => rotulo(d, t)?.click());
    } else {
      l.forEach((t) => { rotulo(d, t)?.click(); cerrarCuadro(t); });
    }
  }
  const arribaDelTodo = () => [0, 300, 900].forEach((ms) => esperas.push(window.setTimeout(() => todos(d, '.cuadro').forEach((c) => { c.scrollTop = 0; }), ms)));
  const BOTONES: Record<BotonGas, () => void> = {
    alarmas,
    dentro: () => el('b-interior').click(),
    cuadros: () => { el('b-todos').click(); lugar = 'General'; arribaDelTodo(); },
    datos: () => {
      if (abierto('CIS')) return cerrarCuadro('CIS');
      for (let i = 0; i < 2 && !abierto('CIS'); i++) tocar('CIS');
    },
    registro: () => (el<HTMLDialogElement>('descargue').open ? el('f-cerrar') : el('b-registro')).click(),
    simulador: () => el('b-mas').click(),
    resumen: () => el('b-resumen').click(),
  };

  return {
    completo,
    leer() {
      if (!completo) return null;
      ocultar();
      const vivo = !simula();
      raiz.classList.toggle('sim', !vivo);
      if (vivo) raiz.classList.remove('veral');
      const simulando = el('cuadros').classList.contains('simulando');
      raiz.classList.toggle('ambar', simulando);
      const tanques = {} as Record<Tanque, TanqueGas>;
      for (const t of TANQUES) {
        const r = rotulo(d, t);
        tanques[t] = { nivel: r?.dataset.nivel ?? '', alarma: grave(r), fuera: !!r?.classList.contains('fuera'), elegido: abierto(t) || mostrada(t) };
      }
      const l = conAlarma();
      const conTodos = el('b-todos').getAttribute('aria-pressed') === 'true';
      return {
        tanques,
        vivo,
        simulando,
        hora: (/\d{1,2}:\d{2}/.exec(el('origen').textContent || '') || [''])[0],
        total: (/[\d.]+ gal/.exec(rotulo(d, 'CIS')?.textContent || '') || ['—'])[0],
        alarmas: l.length + el('graves').querySelectorAll('button').length,
        lugar,
        activo: {
          alarmas: !vivo ? raiz.classList.contains('veral') : l.length > 0 && l.every(mostrada),
          dentro: el('b-interior').getAttribute('aria-pressed') === 'true',
          cuadros: conTodos,
          datos: abierto('CIS') && !conTodos,
          registro: !!el<HTMLDialogElement>('descargue').open,
          simulador: !el('mas').hidden,
          resumen: !el('resumen').hidden,
        },
      };
    },
    accion(a) {
      if (!completo) return;
      if (!('camara' in a) && !el('panel').hidden) el('cerrar').click();
      if ('boton' in a) BOTONES[a.boton]();
      else if ('camara' in a) { vista(a.camara); lugar = a.camara; }
      else if ('lugar' in a) {
        lugar = a.lugar;
        ROTULOS.forEach(cerrarCuadro);
        ROTULOS.filter(mostrada).forEach((t) => { rotulo(d, t)?.click(); cerrarCuadro(t); });
        vista(a.lugar);
      } else tocar(a.tanque);
    },
    /** El diálogo de descargue o el de anotar una lectura */
    formularioAbierto: () => !!d.querySelector('#descargue[open], .cuadro.anota:not([hidden])'),
    botonNueva(visible) { nueva.hidden = !visible; },
    soltar() {
      esperas.forEach(clearTimeout);
      medidas?.disconnect();
      d.removeEventListener('pointerdown', pulsar, true);
      d.removeEventListener('wheel', usar, true);
      d.removeEventListener('click', mirar, true);
      d.removeEventListener('keydown', usar, true);
      nueva.remove();
      estilo.remove();
      todos(d, `[${OCULTO}]`).forEach((x) => x.removeAttribute(OCULTO));
      raiz.classList.remove('vx-sin-arriba', 'sim', 'veral', 'ambar');
    },
  };
}
