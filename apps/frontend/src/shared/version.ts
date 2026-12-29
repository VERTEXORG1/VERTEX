/**
 * Recarga sola cuando el servidor publica una versión nueva (usuario, 29/12/2026).
 * Compara el paquete de esta página con el que nombra hoy la página de inicio. En desarrollo no hay paquete: no hace nada.
 */
const CADA = 5 * 60_000;
const REVISA = 15_000;
/** Sin tocar nada este rato se puede recargar */
const QUIETO = 60_000;
/** Con algo a medio escribir o una ventana abierta se espera mucho más */
const ABANDONADO = 30 * 60_000;
const CLAVE = 'vx_recarga';
const PAQUETE = /\/assets\/index-[\w-]+\.js/;

export interface Sitio { pestana: string; gas: boolean }
interface Marca { paquete: string; sitio: Sitio | null }

export const paqueteDe = (html: string): string | null => PAQUETE.exec(html)?.[0] ?? null;
const paquetePropio = () => paqueteDe([...document.scripts].map((s) => s.src).join('\n'));

function leerMarca(): Marca | null {
  try {
    return JSON.parse(sessionStorage.getItem(CLAVE) ?? 'null') as Marca | null;
  } catch {
    return null;
  }
}

let actual: Sitio | null = null;
let previo: Sitio | null = leerMarca()?.sitio ?? null;
/** Dónde está el usuario: se guarda solo al recargar por versión nueva */
export const anotarSitio = (s: Sitio | null) => { actual = s; };
/** Dónde estaba antes de esa recarga; vale una vez. Un F5 o una entrada normal empiezan como siempre */
export const sitioPrevio = () => previo;
export function olvidarSitio() {
  previo = null;
  const m = leerMarca();
  if (m?.sitio) guardar({ ...m, sitio: null });
}
function guardar(m: Marca): boolean {
  try {
    sessionStorage.setItem(CLAVE, JSON.stringify(m));
    return true;
  } catch {
    return false; // sin memoria no se recarga: podría repetirse sin fin
  }
}

/** Cuánto hay que esperar sin que nadie toque nada */
export const espera = (ocupado: boolean) => (ocupado ? ABANDONADO : QUIETO);

/** Empieza a vigilar; devuelve cómo parar */
export function vigilarVersion(recargar: () => void = () => location.reload()): () => void {
  const propio = paquetePropio();
  if (!propio) return () => {};
  let nueva: string | null = null;
  let ultimoToque = Date.now();
  let ultimaConsulta = Date.now();
  let consultando = false;
  const vistos = new Map<Document, () => void>();
  let escritos: (HTMLInputElement | HTMLTextAreaElement)[] = [];

  const toque = () => { ultimoToque = Date.now(); };
  const escribe = (ev: Event) => {
    toque();
    const x = ev.target as HTMLInputElement | null;
    if (x && typeof x.value === 'string' && !escritos.includes(x)) escritos.push(x);
  };
  // La estación de GLP va en un iframe: lo que se toca allá no llega a esta página
  const documentos = () => {
    const D = [document];
    for (const f of document.querySelectorAll('iframe')) {
      try {
        if (f.contentDocument) D.push(f.contentDocument);
      } catch {
        // de otro origen
      }
    }
    return D;
  };
  const escuchar = () => {
    const D = documentos();
    for (const [d, parar] of vistos) if (!D.includes(d)) { parar(); vistos.delete(d); }
    for (const d of D) {
      if (vistos.has(d)) continue;
      const tipos = ['pointerdown', 'pointermove', 'keydown', 'wheel', 'touchstart'];
      for (const t of tipos) d.addEventListener(t, toque, { capture: true, passive: true });
      d.addEventListener('input', escribe, true);
      vistos.set(d, () => {
        for (const t of tipos) d.removeEventListener(t, toque, true);
        d.removeEventListener('input', escribe, true);
      });
    }
    return D;
  };
  // Segundo seguro, sin depender de lo que se haya visto escribir: el cursor en una casilla con texto
  const cursorEnTexto = (d: Document) => {
    const x = d.activeElement as HTMLInputElement | null;
    return !!x?.matches('textarea,input:not([type=checkbox],[type=radio],[type=range],[type=button],[type=submit])') && x.value.trim() !== '';
  };
  const ocupado = (D: Document[]) => {
    escritos = escritos.filter((x) => x.isConnected && D.includes(x.ownerDocument) && x.value.trim() !== '');
    return escritos.length > 0 || D.some((d) => cursorEnTexto(d) || d.querySelector('[aria-modal="true"],dialog[open]'));
  };
  const consultar = async () => {
    if (consultando || nueva) return;
    consultando = true;
    ultimaConsulta = Date.now();
    try {
      const r = await fetch('/', { cache: 'no-store' });
      const p = r.ok ? paqueteDe(await r.text()) : null;
      if (!p || p === propio || leerMarca()?.paquete === p) return; // ya se recargó por ella y no cambió: no insiste
      // En pleno despliegue la página puede nombrar un paquete que aún no está
      const j = await fetch(p, { method: 'HEAD', cache: 'no-store' });
      if (j.ok && /javascript/.test(j.headers.get('content-type') ?? '')) nueva = p;
    } catch {
      // sin red: se intenta en la próxima
    } finally {
      consultando = false;
    }
  };
  const revisar = () => {
    const D = escuchar();
    if (!nueva && Date.now() - ultimaConsulta >= CADA) void consultar();
    if (!nueva || Date.now() - ultimoToque < espera(ocupado(D))) return;
    const paquete = nueva;
    nueva = null;
    if (guardar({ paquete, sitio: actual })) recargar();
  };
  const alVolver = () => {
    if (document.visibilityState === 'visible') void consultar();
  };
  escuchar();
  const reloj = setInterval(revisar, REVISA);
  document.addEventListener('visibilitychange', alVolver);
  return () => {
    clearInterval(reloj);
    document.removeEventListener('visibilitychange', alVolver);
    for (const parar of vistos.values()) parar();
    vistos.clear();
  };
}
