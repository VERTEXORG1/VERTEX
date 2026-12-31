/**
 * Puente con la estación de GLP (maqueta en 3D dentro de un iframe del mismo origen).
 * Toda la lectura y los clics dentro de la maqueta viven solo aquí. Solo se ocultan los controles
 * que VERTEX ya tiene, uno a uno: lo que la maqueta añada se sigue viendo y se puede pulsar.
 */

export const TANQUES = ['T1', 'T2', 'T3', 'T4', 'T5'] as const;
export type Tanque = (typeof TANQUES)[number];
export const CAMARAS = ['General', 'Frente', 'Arriba', 'Atrás'] as const;
export const LUGARES = ['Bombas', 'Regulación', 'Descargue'] as const;
/** «Aislar» y «Recircular»: se eligen en la barra de VERTEX y la guía la pone la maqueta (usuario, 28/12) */
export type Modo = 'aislar' | 'recircular';
const MODOS: Modo[] = ['aislar', 'recircular'];
/** Lo que ya está en el árbol o en la barra */
const IDS_OCULTOS = ['b-resumen', 'b-datos', 'b-todos', 'b-mas', 'b-interior', 'b-alarmas'];
const VISTAS: string[] = [...CAMARAS, ...TANQUES, ...LUGARES];
const IDS_NECESARIOS = [...IDS_OCULTOS, 'b-registro', 'resumen', 'arriba', 'vistas', 'senales', 'graves', 'origen', 'cuadros', 'mas', 'panel', 'cerrar', 'descargue', 'f-cerrar', 'n-mandos', 'guias', 'g-menu'];
const OCULTO = 'data-vertex-oculto';
/** General, Frente, Arriba y Atrás: al pie de la dona en el computador; en el celular, solo en el árbol */
const CAMARA = 'data-vertex-camara';
/** T1, fuera de servicio: no va en el contenedor de la dona (usuario, 29/12) */
const SIN_T1 = 'data-vertex-t1';

export type BotonGas = 'alarmas' | 'dentro' | 'cuadros' | 'datos' | 'registro' | 'simulador' | 'resumen';
/** Botón de la maqueta que corresponde a cada uno; la maqueta deja uno solo encendido y lo dice en <html data-vista> */
const BOTONES: Record<BotonGas, { id: string; vista: string }> = {
  alarmas: { id: 'b-alarmas', vista: 'alarmas' },
  dentro: { id: 'b-interior', vista: 'dentro' },
  cuadros: { id: 'b-todos', vista: 'todos' },
  datos: { id: 'b-datos', vista: 'datos' },
  registro: { id: 'b-registro', vista: 'registro' },
  simulador: { id: 'b-mas', vista: 'opciones' },
  resumen: { id: 'b-resumen', vista: 'resumen' },
};
/** `guia`: enciende o apaga el modo (vacío: lo cancela); con el modo encendido, tocar un tanque empieza su guía */
export type AccionGas = { boton: BotonGas } | { vista: string } | { tanque: Tanque } | { guia: Modo | '' };

/** Lo decide la maqueta: rojo, alarma o zona roja del reloj; ámbar, aviso; verde, normal. Vacío: sin datos de la planta */
export type ColorGas = 'rojo' | 'ambar' | 'verde' | '';
export interface TanqueGas { nivel: string; color: ColorGas; fuera: boolean; elegido: boolean }
export interface EstadoGas {
  tanques: Record<Tanque, TanqueGas>;
  vivo: boolean;
  simulando: boolean;
  hora: string;
  total: string;
  alarmas: number;
  lugar: string;
  activo: Record<BotonGas, boolean>;
  modo: Modo | '';
  /** Tanques que tienen guía en el modo encendido, según la maqueta */
  conGuia: string[];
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
    return !!x?.startsWith(t);
  });
}
const botonGuia = (d: Document, m: Modo) => d.querySelector<HTMLElement>(`#guias [data-menu="${m}"]`);
const botonVista = (d: Document, n: string) => todos<HTMLButtonElement>(d, '#vistas button').find((x) => x.textContent === n);

/** espera: aún no abre · error: llegó un JSON u otra cosa en vez de la estación · incompleta: abrió, pero falta algún control */
export function inspeccionar(marco: HTMLIFrameElement): 'espera' | 'error' | 'incompleta' | 'completa' {
  try {
    const d = marco.contentDocument;
    if (!d) return 'error';
    if (d.URL === 'about:blank' || !d.body) return 'espera';
    if (d.contentType.includes('json')) return d.readyState === 'complete' ? 'error' : 'espera';
    if (IDS_NECESARIOS.every((id) => d.getElementById(id)) && MODOS.every((m) => botonGuia(d, m)) && VISTAS.every((n) => botonVista(d, n)) && TANQUES.every((t) => rotulo(d, t))) return 'completa';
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

/** Celular acostado: el control del computador, en pequeño */
const ACOSTADO = '(min-width:600px) and (max-height:480px)';
const ANCHA = `(min-width:900px),${ACOSTADO}`;

const CSS_MARCO = `
[${OCULTO}],#guias>span:has([${OCULTO}]),#origen.vivo,[${CAMARA}]{display:none!important}
#senales{max-width:min(430px,calc(100% - 350px))!important}
@media(max-width:899px) and (min-height:481px),(max-width:599px){#senales{max-width:calc(100% - 116px)!important}}
@media ${ANCHA}{
body:has(#n-mandos #vistas):not(:has(#nave.cerrada)){--nav:153px!important}
#n-mandos:has(#vistas){flex-wrap:wrap;width:var(--lado);box-sizing:border-box;justify-content:space-between}
#n-mandos #vistas{flex:0 0 100%;display:grid;grid-template-columns:repeat(5,1fr);gap:4px;padding:6px 0 0;border-top:1px solid #d5e0ea;pointer-events:auto}
#n-mandos #vistas button{height:26px;border:0;border-radius:5px;background:#e8f0f7;color:#1f3864;font-size:12px;font-weight:600}
#n-mandos #vistas button:hover{background:var(--celeste)}#n-mandos #vistas button.vx-va{background:#1f3864;color:#fff}}
@media(min-width:900px) and (pointer:coarse){
body:has(#n-mandos #vistas):not(:has(#nave.cerrada)){--nav:197px!important}
#n-mandos #vistas button{height:36px}}
@media(min-width:900px) and (min-height:481px){
body:has(#n-mandos #vistas):not(:has(#nave.cerrada)){--nav:calc(var(--dona,120px) + 69px)!important}
#n-mandos #vistas{grid-template-columns:repeat(4,1fr)}
#n-mandos #vistas button{height:26px;font-size:13px}
#n-mandos #vistas button[${CAMARA}]{display:block!important;order:1;font-size:12px}#n-mandos #vistas button[${SIN_T1}]{display:none}}
@media(min-width:900px) and (min-height:481px) and (pointer:coarse){
body:has(#n-mandos #vistas):not(:has(#nave.cerrada)){--nav:calc(var(--dona,152px) + 89px)!important}
#n-mandos #vistas button{height:36px}}
@media ${ACOSTADO}{
body:has(#n-mandos #vistas):not(:has(#nave.cerrada)){--nav:164px!important}
#n-mandos #vistas{grid-template-columns:repeat(4,1fr);gap:3px;padding-top:5px}
#n-mandos #vistas button{height:23px;font-size:11.5px;padding:0}
#n-mandos #vistas button[${CAMARA}]{display:block!important;order:1;font-size:11px}#n-mandos #vistas button[${SIN_T1}]{display:none}
#senales{max-width:calc(100% - 250px)!important}}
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
  '.c-mas', '#b-registro', '#descargue', '.c-corrige', '.c-anula', '.c-cola',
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
  /** Se levantó el dedo o el ratón dentro de la estación: vale como toque para la pantalla completa */
  alSoltar?: () => void;
  alNueva: () => void;
  /** El tanque se tocó dentro del iframe o se canceló el modo allí */
  alCambiar: () => void;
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
  const suelta = () => avisos.alSoltar?.();
  /** El lugar también cambia con los botones de movimiento de la maqueta */
  const mirar = (e: Event) => { const b = (e.target as Element | null)?.closest?.('#vistas button'); if (b) lugar = b.textContent || lugar; };
  let modo: Modo | '' = '';
  let conGuia: string[] = [];
  /** Clics que hace el propio puente sobre un rótulo: no eligen tanque */
  let propio = false;
  /** Los que tienen guía: abre y cierra de una vez el menú de la maqueta */
  const leerConGuia = (m: Modo) => {
    const b = botonGuia(d, m);
    b?.click();
    const t = todos(d, '#g-menu button[data-t]:not([disabled])').map((x) => x.dataset.t ?? '');
    b?.click();
    return t;
  };
  /** Sin guía para ese tanque no empieza nada y el modo sigue encendido */
  const empezar = (t: Tanque) => {
    if (!modo) return;
    const b = botonGuia(d, modo);
    b?.click();
    const x = d.querySelector<HTMLElement>(`#g-menu button[data-t="${t}"]:not([disabled])`);
    if (!x) return b?.click();
    modo = '';
    x.click();
  };
  /** Con el modo encendido, el letrero o el botón de un tanque empieza su guía: ni abre su cuadro ni mueve la cámara */
  const elegirTanque = (e: Event) => {
    if (!modo || propio) return;
    const x = (e.target as Element | null)?.closest?.('.rot, #vistas button');
    const t = x && TANQUES.find((k) => rotulo(d, k) === x || x.textContent === k);
    if (!t) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    empezar(t);
    avisos.alCambiar();
  };
  /** El cuerpo del tanque en el 3D: se ve cuál cambió, se le deja como estaba y empieza su guía. Un arrastre no cambia ninguno */
  const enLienzo = (e: Event) => {
    if (!modo || (e.target as Element | null)?.tagName !== 'CANVAS') return;
    const antes = TANQUES.map(elegido);
    setTimeout(() => {
      // con el panel abierto se tocó otra pieza
      if (!modo || !el('panel').hidden) return;
      const cambiados = TANQUES.filter((t, i) => elegido(t) !== antes[i]);
      const t = cambiados.find(elegido) ?? cambiados[0];
      if (!t) return;
      propio = true;
      // si tenía alarma, el primer clic abre el cuadro y el segundo lo cierra
      for (let i = 0; i < 2 && elegido(t) !== antes[TANQUES.indexOf(t)]; i++) rotulo(d, t)?.click();
      propio = false;
      empezar(t);
      avisos.alCambiar();
    }, 0);
  };
  const escapar = (e: KeyboardEvent) => {
    if (e.key !== 'Escape' || !modo) return;
    modo = '';
    avisos.alCambiar();
  };
  // Antes que «mirar»: con el modo encendido el clic de un tanque no cambia el lugar
  d.addEventListener('click', elegirTanque, true);
  d.addEventListener('pointerup', enLienzo, true);
  d.addEventListener('keydown', escapar, true);
  d.addEventListener('click', mirar, true);
  d.addEventListener('pointerdown', pulsar, true);
  d.addEventListener('pointerup', suelta, true);
  d.addEventListener('wheel', usar, { capture: true, passive: true });
  d.addEventListener('keydown', usar, true);

  /** Ventana ancha: los tanques y las vistas van al pie del contenedor de la dona; angosta, en su sitio */
  const vistas = d.getElementById('vistas');
  const casa = vistas && { padre: vistas.parentNode!, sigue: vistas.nextSibling };
  const ancha = d.defaultView?.matchMedia?.(ANCHA);
  const devolver = () => {
    if (!vistas || !casa || vistas.parentNode === casa.padre) return;
    casa.padre.insertBefore(vistas, casa.sigue?.parentNode === casa.padre ? casa.sigue : null);
  };
  const colocar = () => {
    if (!ancha?.matches) return devolver();
    if (vistas) d.getElementById('n-mandos')?.append(vistas);
  };
  if (completo) {
    colocar();
    ancha?.addEventListener('change', colocar);
  }

  /** Oculta lo conocido; un contenedor solo si no le queda ningún control visible (se repite en cada lectura) */
  function ocultar() {
    IDS_OCULTOS.forEach((id) => el(id)?.setAttribute(OCULTO, ''));
    // uno a uno: lo que la maqueta añada a #guias o a #vistas se sigue viendo
    // el tercero es «Guías», el que junta los dos en el celular
    [...MODOS, 'aislar recircular'].forEach((m) => d.querySelector(`#guias [data-menu="${m}"]`)?.setAttribute(OCULTO, ''));
    LUGARES.forEach((n) => botonVista(d, n)?.setAttribute(OCULTO, ''));
    CAMARAS.forEach((n) => botonVista(d, n)?.setAttribute(CAMARA, ''));
    botonVista(d, 'T1')?.setAttribute(SIN_T1, '');
    const c = el('arriba');
    c.toggleAttribute(OCULTO, [...c.children].every((h) => h.hasAttribute(OCULTO) || (h as HTMLElement).hidden));
  }
  if (completo) ocultar();

  let lugar = 'General';
  const cuadro = (t: string) => d.querySelector<HTMLElement>(`.cuadro[data-id="${t}"]`);
  const abierto = (t: string) => { const c = cuadro(t); return !!c && !c.hidden; };
  const simula = () => { const o = el('origen'); return !(o.classList.contains('vivo') || o.hidden); };
  const colorDe = (n?: HTMLElement): ColorGas => (simula() ? '' : ((n?.dataset.color ?? '') as ColorGas));
  const mostrada = (t: string) => !simula() && rotulo(d, t)?.dataset.alarma === 'vista';
  const elegido = (t: string) => abierto(t) || mostrada(t);
  const vista = (n: string) => botonVista(d, n)?.click();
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
  return {
    completo,
    leer() {
      if (!completo) return null;
      ocultar();
      const vivo = !simula();
      const simulando = el('cuadros').classList.contains('simulando');
      raiz.classList.toggle('ambar', simulando);
      const tanques = {} as Record<Tanque, TanqueGas>;
      CAMARAS.forEach((v) => botonVista(d, v)?.classList.toggle('vx-va', lugar === v));
      for (const t of TANQUES) {
        const r = rotulo(d, t);
        tanques[t] = { nivel: r?.dataset.nivel ?? '', color: colorDe(r), fuera: !!r?.classList.contains('fuera'), elegido: elegido(t) };
        botonVista(d, t)?.classList.toggle('vx-va', lugar === t);
      }
      const elegida = raiz.dataset.vista ?? '';
      return {
        tanques,
        vivo,
        simulando,
        hora: (/\d{1,2}:\d{2}/.exec(el('origen').textContent || '') || [''])[0],
        total: el('b-datos').dataset.total || '—',
        alarmas: Number(el('b-alarmas').dataset.cuantas) || 0,
        lugar,
        // uno solo encendido: con el modo, se apaga el de la vista
        activo: Object.fromEntries(Object.entries(BOTONES).map(([k, b]) => [k, !modo && b.vista === elegida])) as Record<BotonGas, boolean>,
        modo,
        conGuia: modo ? conGuia : [],
      };
    },
    accion(a) {
      if (!completo) return;
      if (!('vista' in a) && !el('panel').hidden) el('cerrar').click();
      if ('guia' in a) {
        modo = a.guia === modo ? '' : a.guia;
        if (modo) conGuia = leerConGuia(modo);
      } else if ('boton' in a) {
        modo = '';
        el(BOTONES[a.boton].id).click();
        if (a.boton === 'cuadros' || a.boton === 'alarmas') lugar = 'General';
      }
      else if ('vista' in a) { vista(a.vista); lugar = a.vista; }
      else if (modo) empezar(a.tanque);
      else tocar(a.tanque);
    },
    /** El diálogo de descargue o el de anotar una lectura */
    formularioAbierto: () => !!d.querySelector('#descargue[open], .cuadro.anota:not([hidden])'),
    botonNueva(visible) { nueva.hidden = !visible; },
    soltar() {
      modo = '';
      ancha?.removeEventListener('change', colocar);
      devolver();
      todos(d, '.vx-va').forEach((x) => x.classList.remove('vx-va'));
      d.removeEventListener('click', elegirTanque, true);
      d.removeEventListener('pointerup', enLienzo, true);
      d.removeEventListener('keydown', escapar, true);
      d.removeEventListener('pointerdown', pulsar, true);
      d.removeEventListener('pointerup', suelta, true);
      d.removeEventListener('wheel', usar, true);
      d.removeEventListener('click', mirar, true);
      d.removeEventListener('keydown', usar, true);
      nueva.remove();
      estilo.remove();
      [OCULTO, CAMARA, SIN_T1].forEach((m) => todos(d, `[${m}]`).forEach((x) => x.removeAttribute(m)));
      raiz.classList.remove('ambar');
    },
  };
}
