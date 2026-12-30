// @ts-nocheck
/*
 * Reproducción fiel de la pestaña Planta del boceto C3 (boceto_C3_trabajo.html, aprobado):
 * las funciones devuelven las MISMAS cadenas SVG/HTML que el boceto (lineaSVG, bancoSVG, escena, vistaLinea,
 * vistaFuera, vistaCaja, fichas…). Solo cambian los datos: salen de DatosPlanta (datosPlanta.ts) y no de los
 * arreglos de ejemplo del boceto. Código portado casi literal: se deja sin comprobación de tipos a propósito
 * para que siga siendo comparable línea a línea con el boceto.
 */
import type { DatosPlanta } from './datosPlanta';
import { conM, marcaM } from '../motores';

/** «1M» / «2M» junto al código del CERO dentro de un <text> SVG (vacío si no se conoce) */
const tspM = (codigo) => { const m = marcaM(codigo); return m ? `<tspan font-size="11" fill="#22d3ee"> ${m}</tspan>` : ''; };

export interface EstadoPlanta {
  caja: string | null;
  linea: number | null;
  fuera: string | null;
  guia: number;
  ficha: string | null;
  sel: { cero: string | null };
  /** true durante los 3 s de parpadeo de la caja o el CERO elegido */
  flash: boolean;
}

export const DEFS_PLANTA = `<svg width="0" height="0" style="position:absolute" aria-hidden="true">
  <defs>
    <pattern id="hatch" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="10" stroke="#3A4A50" stroke-width="2"/></pattern>
    <pattern id="hatchA" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="8" stroke="rgba(246,184,60,.55)" stroke-width="2"/></pattern>
    <filter id="gl" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
    <!-- dibujo oficial del CERO (C2_cero, aprobado) -->
    <linearGradient id="gSteel" x1="0" x2="1"><stop offset="0" stop-color="#6c7680"/><stop offset=".16" stop-color="#c3cbd2"/><stop offset=".3" stop-color="#f3f6f8"/><stop offset=".55" stop-color="#b3bcc4"/><stop offset=".85" stop-color="#7a848d"/><stop offset="1" stop-color="#586169"/></linearGradient>
    <linearGradient id="gSteelV" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e9eef2"/><stop offset=".45" stop-color="#aeb8c1"/><stop offset="1" stop-color="#6b757e"/></linearGradient>
    <linearGradient id="gCone" x1="0" x2="1"><stop offset="0" stop-color="#5b646d"/><stop offset=".3" stop-color="#a9b3bb"/><stop offset=".5" stop-color="#cdd5db"/><stop offset=".75" stop-color="#8d98a1"/><stop offset="1" stop-color="#4f5860"/></linearGradient>
    <linearGradient id="gBlue" x1="0" x2="1"><stop offset="0" stop-color="#0e2d63"/><stop offset=".22" stop-color="#2a63bd"/><stop offset=".38" stop-color="#7fb0f5"/><stop offset=".6" stop-color="#2d68c4"/><stop offset="1" stop-color="#0b2552"/></linearGradient>
    <linearGradient id="gBlueD" x1="0" x2="1"><stop offset="0" stop-color="#1a2f55"/><stop offset=".4" stop-color="#4a74b8"/><stop offset="1" stop-color="#14264a"/></linearGradient>
    <linearGradient id="gCast" x1="0" x2="1"><stop offset="0" stop-color="#3d4852"/><stop offset=".35" stop-color="#9aa8b4"/><stop offset=".6" stop-color="#6f7d89"/><stop offset="1" stop-color="#37424b"/></linearGradient>
    <linearGradient id="gBrass" x1="0" x2="1"><stop offset="0" stop-color="#7a5a1a"/><stop offset=".4" stop-color="#e9c46a"/><stop offset="1" stop-color="#7a5a1a"/></linearGradient>
    <radialGradient id="gLid" cx=".4" cy=".35" r=".8"><stop offset="0" stop-color="#f6f9fb"/><stop offset=".6" stop-color="#b9c3cb"/><stop offset="1" stop-color="#7d8892"/></radialGradient>
    <linearGradient id="gGlaze" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f6ead0"/><stop offset="1" stop-color="#d4c394"/></linearGradient>
    <linearGradient id="gGlass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".22"/><stop offset=".4" stop-color="#fff" stop-opacity=".02"/><stop offset=".6" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity=".1"/></linearGradient>
    <filter id="glowHl" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="0" stdDeviation="4" flood-color="#22d3ee" flood-opacity=".9"/></filter>
    <filter id="glowSel" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="0" stdDeviation="5" flood-color="#fbbf24" flood-opacity=".95"/></filter>
    <filter id="glowErr" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="0" stdDeviation="6" flood-color="#ef4444" flood-opacity="1"/></filter>
    <clipPath id="clipWin"><rect x="905" y="492" width="285" height="140" rx="18"/></clipPath>
    <clipPath id="clipCone"><polygon points="880,644 1120,644 1034,702 966,702"/></clipPath>
    <clipPath id="clipBell"><rect x="968" y="424" width="64" height="24"/></clipPath>
    <clipPath id="clipLupa"><circle cx="780" cy="295" r="128"/></clipPath>
    <g id="caster">
      <rect x="-18" y="0" width="36" height="9" rx="3" fill="#7d8791"/>
      <rect x="-6" y="9" width="12" height="76" fill="url(#gSteel)" stroke="#59636c" stroke-width=".8"/>
      <rect x="-20" y="82" width="40" height="8" rx="3" fill="#5f6a74"/>
      <path d="M-25 90 H25 V112 H15 V104 H-15 V112 H-25Z" fill="url(#gSteelV)" stroke="#59636c" stroke-width=".8"/>
      <circle cx="0" cy="130" r="27" fill="#ece8de" stroke="#b3ad9d" stroke-width="2"/>
      <circle cx="0" cy="130" r="17" fill="none" stroke="#cfc9ba" stroke-width="1.5"/>
      <circle cx="0" cy="130" r="8" fill="#6b757e" stroke="#3b444c"/>
    </g>
  </defs>
</svg>`;

export function crearPlanta(D: DatosPlanta, S: EstadoPlanta) {
  const { LINEAS, CEROS, CAJA, BANCO, ALLC, NODOS } = D;
  const quieto = typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const $ = (s, r = document) => r.querySelector(s);
  const pad = (n, l = 3) => String(n).padStart(l, '0');
  /* sin dato (NaN, null) se muestra «—» */
  const fx = (n, d = 0) => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const LCOLV = ['', '#2BE0F0', '#FFEB3B', '#B28CFF', '#F6B83C', '#FF6FA8', '#FF8A4C'];
  const lsGet = (k) => { try { return localStorage.getItem(k); } catch (e) { return null; } };
  const LIN = (n) => LINEAS.find((l) => l.n === n);
  /* selección global (boceto 08/12): marca la caja o el CERO elegido; parpadea 3 s y queda resaltado */
  const selC = () => (S.sel.cero ? CEROS[S.sel.cero] : null);
  const marcaT = () => (S.flash ? ' parpa' : ' marca');
  const marcaSel = (code) => { const c = selC(); return c && c.caja === code ? marcaT() : ''; };
  const marcaCero = (code) => (S.sel.cero === code ? marcaT() : '');

  function anillo(cx, cy, r, w, frac, color, fondo = '#1F3038') {
    const C = 2 * Math.PI * r, f = Math.max(0, Math.min(1, frac));
    return `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${fondo}" stroke-width="${w}"/>` +
      `<circle class="sweep" cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${color}" stroke-width="${w}" stroke-dasharray="${(C * f).toFixed(1)} ${C.toFixed(1)}" transform="rotate(-90 ${cx} ${cy})"/>`;
  }
  function arco(cx, cy, r, a0, a1) {
    const p = a => [cx + r * Math.cos(a), cy + r * Math.sin(a)];
    const [x0, y0] = p(a0), [x1, y1] = p(a1);
    return `M${x0.toFixed(1)} ${y0.toFixed(1)}A${r} ${r} 0 ${a1 - a0 > Math.PI ? 1 : 0} 1 ${x1.toFixed(1)} ${y1.toFixed(1)}`;
  }
  const colEstado = e => ({ marcha: '#5FE29A', parado: '#5B7880', falla: '#FF5468', off: '#3D4E54', sinsenal: '#FF5468', adv: '#F6B83C', banco: '#A98BFF' }[e] || '#5B7880');
  const txtEstado = e => ({ marcha: 'En marcha', parado: 'Detenido', falla: 'Falla', off: 'Línea apagada', sinsenal: 'Sin señal', adv: 'Advertencia', banco: 'Fuera de línea' }[e] || e);
  const estOf = c => !c ? 'off' : c.estado === 'marcha' || c.estado === 'sinsenal' ? 'ok' : c.estado === 'adv' ? 'warn' : c.estado === 'falla' || c.estado === 'parado' ? 'stop' : 'off';
  // Punto del árbol: verde en marcha, gris detenido o apagado, rojo con alarma (falla, advertencia, sin señal)
  const colPunto = e => ({ marcha: '#5FE29A', falla: '#FF5468', adv: '#FF5468', sinsenal: '#FF5468' }[e] || '#7D8F91');
  const run = c => c && (c.estado === 'marcha' || c.estado === 'adv' || c.estado === 'sinsenal');
  function motorGlyph(x, y, r, marcha, color = '#8CC4D6') {
    return `<circle cx="${x}" cy="${y}" r="${r}" fill="#0B1418" stroke="${color}" stroke-width="1.4"/>` +
      `<g class="${marcha ? 'rot' : ''}"><path d="M${x - r * .62} ${y}H${x + r * .62}M${x} ${y - r * .62}V${y + r * .62}" stroke="${color}" stroke-width="1.6"/></g>`;
  }
  function paquete(path, dur, beg, color = '#A98BFF', r = 3.5) {
    if (quieto) return '';
    return `<circle r="${r}" fill="${color}" opacity="0"><animateMotion dur="${dur}s" begin="${beg}s" repeatCount="indefinite" path="${path}"/><animate attributeName="opacity" dur="${dur}s" begin="${beg}s" repeatCount="indefinite" values="0;1;1;0" keyTimes="0;.08;.9;1"/></circle>`;
  }
  function cintaSVG(x0, x1, y, h, activa, id, glazeX) {
    let tiles = '';
    for (let x = x0 - 44; x < x1 + 44; x += 44) tiles += `<rect x="${x}" y="${y - h / 2 + 5}" width="30" height="${h - 10}" rx="1"/>`;
    let s = `<defs><clipPath id="cb${id}"><rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}"/></clipPath>`;
    if (glazeX) s += `<clipPath id="cr${id}"><rect x="${x0}" y="${y - h / 2}" width="${glazeX - x0}" height="${h}"/></clipPath><clipPath id="cg${id}"><rect x="${glazeX}" y="${y - h / 2}" width="${x1 - glazeX}" height="${h}"/></clipPath>`;
    s += `</defs><rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}" class="cinta${activa ? '' : ' off'}"/>`;
    if (glazeX) {
      s += `<g clip-path="url(#cr${id})"><g class="${activa ? 'belt' : ''}"><g class="tile p">${tiles}</g></g></g>`;
      s += `<g clip-path="url(#cg${id})"><g class="${activa ? 'belt' : ''}"><g class="tile g">${tiles}</g></g></g>`;
    } else s += `<g clip-path="url(#cb${id})"><g class="${activa ? 'belt' : ''}"><g class="tile${activa ? ' p' : ''}">${tiles}</g></g></g>`;
    if (!activa) s += `<rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}" fill="url(#hatch)" opacity=".55"/>`;
    return s;
  }

  const PZ = {
    postdata: { n: 'Postdata (filtro + sensor de volumen)', s: 'Filtro y sensor de volumen con PLC propio; su alarma de viscosidad lleva al PLC o al operario a cambiar la frecuencia del inversor.', comp: 'POSTDATA', f: [['Lleva postdata', 'Equipos.tiene_postdata = 1 (en la demo: los CEROS dobles)'], ['Alarma', 'VISCOSIDAD → motivo del cambio de frecuencia (Bandeja)'], ['Origen del cambio', 'TECLADO_INVERSOR / PLC_POSTDATA / DESCONOCIDO'], ['Caudal (L/h)', 'no adquirido (EventosInversor.caudal_lh vacío)'], ['Marca / modelo', null]] },
    tanque: { n: 'Tanque de esmalte', s: 'Cuerpo cilíndrico de acero inoxidable con fondo cónico y ventana de nivel (corte).', f: [['Material', 'Acero inoxidable (según foto)'], ['Capacidad', null], ['Diámetro', null], ['Altura', null], ['Fondo', 'Cónico, salida central con válvula'], ['Identificación', 'CERO-<num>']] },
    tapa: { n: 'Tapa', s: 'Tapa de acero inoxidable con cierre lateral; sobre ella se monta la motorización.', f: [['Material', 'Acero inoxidable'], ['Cierre', 'Pestillo lateral'], ['Aperturas', 'Eje del impeller, eje del aspa, sonda'], ['Diámetro', null]] },
    motorImp: { n: 'Motor vertical grande', s: 'Variante A: mueve el impeller de abajo por un eje largo por el centro del tanque. Variante B: motor único, va al reductor 2K por el pin elástico.', comp: 'MOTOR_BOMBA', f: [['Marca / modelo', '—'], ['Placa', '—']] },
    motorAspa: { n: 'Motor horizontal pequeño (aspa)', s: 'Variante A: mueve el aspa del agitador por su caja reductora (punto T2).', comp: 'MOTOR_AGITADOR', f: [['Marca / modelo', '—'], ['Placa', '—']] },
    cajaAspa: { n: 'Caja reductora del aspa (A)', s: 'Baja la velocidad del motor horizontal y transmite al eje hueco central de las aspas.', f: [['Marca / modelo', null], ['Relación', null], ['Velocidad del aspa', null]] },
    reductor: { n: 'Reductor 2K (B)', s: 'Variante B: recibe el giro del motor por el pin elástico y baja ~1700 rpm a 48–52 rpm para el aspa.', comp: 'REDUCTOR_2K', f: [['Entrada', '≈ 1700 rpm (motor)'], ['Salida', '48–52 rpm (aspa)'], ['Relación aprox.', '≈ 34 : 1 (calculada)'], ['Marca / modelo', null], ['Lubricante', null]] },
    pin: { n: 'Pin elástico (B)', s: 'Transmite el giro del eje del motor al reductor 2K.', f: [['Función', 'Transmitir giro motor → reductor'], ['Material', null], ['Intervalo de cambio', null]] },
    acople: { n: 'Acople / brida azul (A)', s: 'Carcasa entre el motor vertical y la tapa; aloja el acople del eje del impeller.', f: [['Material', 'Aluminio / fundición pintada azul'], ['Tipo de acople', null]] },
    impeller: { n: 'Impeller (abajo, en la voluta)', s: 'Rodete dentro de la cámara de bomba, bajo la salida del tanque; impulsa el esmalte por la manguera.', comp: 'CUERPO_BOMBA', f: [['Posición', 'Salida inferior del tanque, en corte'], ['A · accionamiento', 'Motor vertical por eje largo'], ['B · accionamiento', 'transmisión por confirmar'], ['Diámetro', null], ['N.º de álabes', null]] },
    bomba: { n: 'Cámara de bomba (voluta)', s: 'Carcasa en corte bajo el fondo cónico; aloja el impeller y entrega a la válvula y a la manguera.', comp: 'CUERPO_BOMBA', f: [['Material', null], ['Salida', 'Lateral, hacia válvula y manguera'], ['Sello del eje', null]] },
    aspa: { n: 'Aspas / eje del agitador', s: 'Solo las aspas van dentro del tanque (todos los CEROS llevan agitador); evitan que el esmalte sedimente.', f: [['Velocidad', 'A: motor horizontal · B: 48–52 rpm'], ['Posición', 'Centradas en el eje del tanque, eje hueco concéntrico al del impeller'], ['Material', null]] },
    sondaMotor: { n: 'Sonda DS18B20 del motor', s: 'Sonda de temperatura sobre la carcasa del motor; su cable 1-Wire llega al ESP32 de la caja.', f: [['Tipo', 'DS18B20 (1-Wire): −55 a +125 °C, ±0,5 °C'], ['Mide', 'Temperatura de la carcasa del motor'], ['Consulta', 'Rombo ámbar sube, punto cian vuelve con los °C'], ['Fijación', null]] },
    ble: { n: 'Baliza Bluetooth BLE del motor', s: 'Emisor pequeño sobre el motor; el ESP32 lo escucha para saber la ubicación del CERO en planta.', f: [['Función', 'Ubicación del CERO en planta'], ['Receptor', 'ESP32 de la caja'], ['Identificador', null]] },
    esp32: { n: 'ESP32 de la caja', s: 'Encima de la caja de inversores. Lee los GA500 por RS-485, la sonda por 1-Wire y escucha la baliza BLE; envía por Wi-Fi.', f: [['Entradas', 'RS-485 (GA500), DS18B20 (1-Wire), BLE'], ['Consulta', 'Pregunta = rombo ámbar · respuesta = punto cian'], ['Salida', 'Wi-Fi de planta, 1 paquete cada 5 min'], ['Alimentación', 'Fuente 110→5 V de la caja']] },
    sondaEsm: { n: 'Sonda de esmalte · futura', s: 'Sonda de temperatura del esmalte dentro del tanque. Aún no existe.', f: [['Estado', 'Pendiente'], ['Tipo', null]] },
    manguera: { n: 'Manguera de esmalte', s: 'Lleva el esmalte desde la voluta y la válvula del CERO hasta el cabezal de la vela.', f: [['Material', null], ['Diámetro', null], ['Sentido', 'Impeller inferior → manguera → vela']] },
    embudo: { n: 'Embudo de retorno', s: 'Recibe el esmalte sobrante de la vela y lo devuelve al tanque.', f: [['Material', 'Acero inoxidable'], ['Diámetro', null]] },
    valvula: { n: 'Válvula de corte', s: 'Válvula de bola en el tramo recto de la manguera, sujeta al costado del CERO: corta el paso del esmalte hacia la vela.', f: [['Tipo', 'Bola, manija roja'], ['Ubicación', 'Costado del CERO, entre dos tramos de manguera'], ['Diámetro', null]] },
    ruedas: { n: 'Ruedas giratorias', s: 'Cuatro ruedas con soporte giratorio; permiten mover el CERO.', f: [['Cantidad', '4'], ['Freno', null]] },
    caja: { n: 'Caja de inversores', s: 'Modelo oficial de la consola: dos puntos lado a lado, cada uno con un inversor GA500; el ESP32 va encima.', f: [['Variante A', 'T1·GA500 = impeller · T2·GA500 = aspas (mismo CERO)'], ['Variante B', 'Un CERO por punto'], ['Datos', 'Bus RS-485 · Modbus (violeta)']] },
    inversor: { n: 'Inversor GA500', s: 'Recibe la energía fija del tablero y entrega al motor tensión y frecuencia variables (0–60 Hz).', f: [['Modelo', 'Yaskawa GA500'], ['Protocolo', 'Modbus RTU · 19 200 8E1']] },
    potencia: { n: 'Cable de potencia', s: 'Lleva la energía del inversor al motor (pulso naranja).', f: [['Sale de', 'Punto de la caja'], ['Llega a', 'Motor del CERO']] },
    wifi: { n: 'Wi-Fi de planta', s: 'Cada 5 min el ESP32 arma un paquete y lo envía; si no hay red lo guarda en su memoria y lo manda después.', f: [['Ventana', '1 paquete cada 5 min'], ['Sin red', 'cola en la memoria flash']] }
  };
  function txO(mir) { return (x, y, a, c) => `<text class="t" x="${x}" y="${y}" ${mir ? `transform="translate(${2 * x},0) scale(-1,1)"` : ''} ${a}>${c}</text>`; }
  const HOSE = 'M1134,752 C1190,758 1235,745 1235,640 L1235,230 C1235,110 1150,62 1000,66 C860,70 700,66 620,92';
  /* o = {c (CERO o null), v, est, mir, num, temp, lupa, fail:{}, warn:{}, aviso, ghost} */
  function ceroG(o) {
    const A = o.v === 'A', T = txO(o.mir), code = o.c ? o.c.code : '';
    const pz = (p, k) => `class="pz${(o.fail && o.fail[k]) ? ' falla' : ''}${(o.warn && o.warn[k]) ? ' avisa' : ''}" data-pz="${p}" data-k="${k}" data-c="${code}"`;
    const stop = o.est === 'stop' || o.est === 'off';
    let s = `<g class="cero-o" data-est="${o.est}" data-v="${o.v}" data-mir="${o.mir ? 1 : 0}" ${o.mir ? 'transform="translate(2840,0) scale(-1,1)"' : ''} ${o.ghost ? 'opacity=".55"' : ''}>`;
    s += `<use href="#caster" transform="translate(925,668) scale(.9)" opacity=".8"/><use href="#caster" transform="translate(1075,668) scale(.9)" opacity=".8"/>`;
    s += `<path d="M790,640 L962,708 L1038,708 L1210,640Z" fill="url(#gCone)" stroke="#59636c"/>`;
    s += `<g clip-path="url(#clipCone)"><polygon points="880,644 1120,644 1034,702 966,702" fill="#0f1a25"/><polygon points="896,655 1104,655 1034,702 966,702" fill="url(#gGlaze)" opacity=".95"/><rect x="996" y="640" width="8" height="66" fill="url(#gSteel)" stroke="#4a545d" stroke-width=".8"/><polygon points="880,644 1120,644 1034,702 966,702" fill="url(#gGlass)"/></g>`;
    s += `<polygon points="880,644 1120,644 1034,702 966,702" fill="none" stroke="#4d5963" stroke-width="5" stroke-linejoin="round"/>`;
    s += `<g ${pz('bomba', 'bom')}><rect x="982" y="698" width="36" height="20" rx="3" fill="#0f1a25" stroke="#59636c" stroke-width="2"/><rect x="1040" y="743" width="98" height="18" rx="3" fill="url(#gCast)" stroke="#2b343c"/><circle cx="1000" cy="752" r="50" fill="url(#gCast)" stroke="#2b343c" stroke-width="2"/><g fill="#cdd9e8" stroke="#33475f" stroke-width=".8"><circle cx="1000" cy="709" r="3.2"/><circle cx="1043" cy="752" r="3.2"/><circle cx="957" cy="752" r="3.2"/><circle cx="1000" cy="795" r="3.2"/></g><circle cx="1000" cy="752" r="40" fill="#0f1a25" stroke="#1d242a"/><path d="M960,752 A40,40 0 0 0 1040,752 Q1040,738 1000,738 Q960,738 960,752Z" fill="url(#gGlaze)" opacity=".92"/></g>`;
    s += `<g ${pz('impeller', 'bom')}><rect x="996" y="716" width="8" height="36" fill="url(#gSteel)" stroke="#4a545d" stroke-width=".8"/>${[0, 1, 2, 3].map(() => `<rect class="ib" y="744" height="16" x="990" width="10" rx="2" fill="#56636f" stroke="#c3ccd4" stroke-width="1.2"/>`).join('')}<circle cx="1000" cy="752" r="9" fill="#58646f" stroke="#2e373e"/></g>`;
    s += `<ellipse cx="1000" cy="752" rx="40" ry="40" fill="url(#gGlass)" pointer-events="none"/>`;
    s += `<g ${pz('manguera', 'man')}><path d="${HOSE}" fill="none" stroke="#9fb6c4" stroke-width="18" stroke-linecap="round" opacity=".55"/><path d="${HOSE}" fill="none" stroke="#dff0f8" stroke-width="14" stroke-linecap="round" opacity=".35"/><path class="hf" d="${HOSE}" fill="none" stroke="#f3e5b8" stroke-width="9" stroke-linecap="round" stroke-dasharray="16 18"/><path d="M604,100 L626,78 L634,104Z" fill="#9fb6c4"/>${T(660, 132, 'font-size="15" fill="#9aa8b4"', 'a la vela')}</g>`;
    /* válvula de corte en el tramo recto de la manguera, sujeta al costado del CERO: la manguera entra por abajo y sale por arriba */
    s += `<g ${pz('valvula', 'bom')}><rect x="1208" y="483" width="16" height="14" rx="2" fill="url(#gSteel)" stroke="#4a545d"/><rect x="1219" y="458" width="32" height="10" rx="3" fill="#a98428" stroke="#5a4210"/><rect x="1219" y="512" width="32" height="10" rx="3" fill="#a98428" stroke="#5a4210"/><rect x="1221" y="466" width="28" height="48" rx="9" fill="url(#gBrass)" stroke="#5a4210"/><rect x="1251" y="485" width="12" height="10" fill="#a98428" stroke="#5a4210"/><path d="M1262,490 L1296,466" stroke="#d62b2b" stroke-width="9" stroke-linecap="round"/><circle cx="1298" cy="465" r="8" fill="#e84040" stroke="#8a1616"/></g>`;
    s += `<g ${pz('embudo', 'tan')}><path d="M738,468 L796,506 L796,522 L730,490Z" fill="url(#gSteelV)" stroke="#59636c"/><path d="M690,488 V570 Q690,592 712,592 H800" fill="none" stroke="#59636c" stroke-width="20" stroke-linecap="round"/><path d="M690,488 V570 Q690,592 712,592 H800" fill="none" stroke="url(#gSteel)" stroke-width="16" stroke-linecap="round"/><path d="M636,442 L670,490 H710 L744,442Z" fill="url(#gSteel)" stroke="#59636c"/><ellipse cx="690" cy="442" rx="54" ry="11" fill="url(#gSteelV)" stroke="#59636c"/><ellipse cx="690" cy="443" rx="46" ry="7" fill="#e7dcc2"/></g>`;
    s += `<g ${pz('ruedas', 'tan')}><use href="#caster" transform="translate(850,646)"/><use href="#caster" transform="translate(1150,646)"/></g>`;
    s += `<g ${pz('tanque', 'tan')}><rect x="790" y="468" width="420" height="172" fill="url(#gSteel)" stroke="#59636c"/><rect x="786" y="632" width="428" height="10" rx="5" fill="url(#gSteelV)" stroke="#59636c"/><rect x="786" y="520" width="8" height="40" fill="#6b757e"/><rect x="1206" y="520" width="8" height="40" fill="#6b757e"/><rect x="800" y="550" width="90" height="62" rx="6" fill="#000" opacity=".06"/>${T(845, 598, 'font-size="38" font-weight="700" fill="#d23a2e" opacity=".93"', esc(o.num))}</g>`;
    const sed = o.est === 'ok' ? .15 : o.est === 'warn' ? .6 : .85;
    s += `<g clip-path="url(#clipWin)"><rect x="905" y="492" width="285" height="140" fill="#0f1a25"/><rect x="905" y="492" width="285" height="14" fill="#1b2a38"/><path class="wv" d="M905,534 L1190,534 L1190,640 L905,640Z" fill="url(#gGlaze)" opacity=".96"/><rect x="905" y="606" width="285" height="26" fill="#a98f5a" opacity="${sed}"/><rect x="995" y="466" width="10" height="150" fill="url(#gSteel)" stroke="#4a545d" stroke-width=".8"/>
      <g ${pz('aspa', 'mot')}><g transform="translate(1000,0)"><rect x="-10" y="466" width="20" height="104" fill="url(#gSteel)" stroke="#4a545d" stroke-width=".8"/>${[0, 1, 2, 3].map(k => `<rect class="ab" y="${k < 2 ? 532 : 556}" height="20" x="-10" width="20" rx="2" fill="#56636f" stroke="#c3ccd4" stroke-width="1.2"/>`).join('')}<circle cx="0" cy="560" r="8" fill="#58646f" stroke="#2e373e"/></g></g>
      <g ${pz('sondaEsm', 'son')} opacity=".9"><rect x="1138" y="582" width="70" height="8" rx="4" fill="none" stroke="#8a97a3" stroke-width="2" stroke-dasharray="5 4"/><circle cx="1137" cy="586" r="6" fill="none" stroke="#8a97a3" stroke-width="2" stroke-dasharray="3 3"/></g>
      ${T(1160, 566, 'font-size="15" fill="#9aa8b4"', '— °C')}<rect x="905" y="492" width="285" height="140" fill="url(#gGlass)" pointer-events="none"/></g>`;
    s += `<rect x="905" y="492" width="285" height="140" rx="18" fill="none" stroke="#4d5963" stroke-width="6" pointer-events="none"/><rect x="908" y="495" width="279" height="134" rx="16" fill="none" stroke="#dfe6eb" stroke-width="1.5" opacity=".7" pointer-events="none"/><g fill="#8e99a3" stroke="#3b444c" stroke-width=".8" pointer-events="none"><circle cx="918" cy="504" r="3"/><circle cx="1177" cy="504" r="3"/><circle cx="918" cy="620" r="3"/><circle cx="1177" cy="620" r="3"/></g><rect x="996" y="630" width="8" height="16" fill="url(#gSteel)" stroke="#4a545d" stroke-width=".8" pointer-events="none"/><rect x="1203" y="577" width="16" height="18" rx="3" fill="#59636c" stroke="#8a97a3" stroke-dasharray="3 2" pointer-events="none"/>`;
    s += `<g ${pz('tapa', 'tan')}><rect x="788" y="468" width="424" height="14" fill="url(#gSteel)" stroke="#59636c"/><ellipse cx="1000" cy="468" rx="212" ry="15" fill="url(#gLid)" stroke="#59636c"/><ellipse cx="1000" cy="467" rx="186" ry="10" fill="none" stroke="#fff" stroke-opacity=".55"/><rect x="1196" y="462" width="22" height="24" rx="3" fill="#7d8791" stroke="#3b444c"/><rect x="1203" y="466" width="9" height="12" fill="#2b3640"/><rect x="780" y="464" width="22" height="16" rx="3" fill="#7d8791" stroke="#3b444c"/><rect x="860" y="458" width="40" height="8" rx="4" fill="#59636c"/></g>`;
    s += `<g class="vib">`;
    if (A) {
      s += `<g ${pz('cajaAspa', 'mot')}><rect x="1036" y="412" width="72" height="54" rx="6" fill="url(#gCast)" stroke="#2b343c"/><rect x="1030" y="458" width="84" height="10" rx="2" fill="url(#gCast)" stroke="#2b343c"/><circle cx="1075" cy="439" r="10" fill="#4d5963" stroke="#1d242a"/><circle cx="1075" cy="439" r="4" fill="#aab6c0"/></g>`;
      s += `<g ${pz('motorAspa', 'mot')}><rect x="1106" y="414" width="98" height="50" rx="8" fill="url(#gBlue)" stroke="#0b2552" class="shell"/><g stroke="#0a2147" stroke-opacity=".55" stroke-width="2"><path d="M1118 418V460M1128 418V460M1138 418V460M1148 418V460M1158 418V460M1168 418V460M1178 418V460"/></g><rect x="1204" y="420" width="14" height="38" rx="6" fill="#273244" stroke="#10151b"/><rect x="1148" y="402" width="36" height="14" rx="3" fill="#1d2630" stroke="#0e1319"/></g>`;
      s += `<g ${pz('acople', 'mot')}><path d="M948,396 H1052 L1042,460 H958Z" fill="url(#gBlueD)" stroke="#0b2552"/><rect x="964" y="458" width="72" height="10" rx="3" fill="url(#gBlue)" stroke="#0b2552"/><rect x="966" y="422" width="68" height="28" rx="3" fill="#0a1019"/><g clip-path="url(#clipBell)" stroke="#7fb0f5" stroke-width="5">${[0, 1, 2, 3, 4].map(k => `<line class="vn" x1="${970 + k * 14}" x2="${970 + k * 14}" y1="424" y2="448"/>`).join('')}</g><circle cx="956" cy="464" r="3" fill="#cdd9e8"/><circle cx="1044" cy="464" r="3" fill="#cdd9e8"/></g>`;
    } else {
      s += `<g ${pz('reductor', 'mot')}><path d="M944,412 H1056 L1066,458 H934Z" fill="url(#gCast)" stroke="#2b343c"/><rect x="926" y="456" width="148" height="12" rx="3" fill="url(#gCast)" stroke="#2b343c"/><g stroke="#2b343c" stroke-opacity=".6" stroke-width="2"><path d="M958 418V452M974 418V452M990 418V452M1006 418V452M1022 418V452M1038 418V452"/></g><rect x="968" y="428" width="64" height="18" rx="3" fill="#0f1a25" stroke="#1d242a"/>${T(1000, 442, 'font-size="14" font-weight="700" fill="#cfe2f3"', '2K')}</g>`;
      s += `<g ${pz('pin', 'mot')}><rect x="950" y="396" width="100" height="16" rx="3" fill="#6b757e" stroke="#2b343c"/><rect x="978" y="397" width="44" height="14" rx="4" fill="url(#gBrass)" stroke="#5a4210"/><path d="M996 398 L1004 410" stroke="#3b2b0a" stroke-width="2"/></g>`;
    }
    s += `<g ${pz('motorImp', 'mot')}><rect x="930" y="252" width="140" height="146" rx="10" fill="url(#gBlue)" stroke="#0b2552" class="shell"/><g stroke="#0a2147" stroke-opacity=".55" stroke-width="3"><path d="M944 258V392M958 258V392M972 258V392M986 258V392M1000 258V392M1014 258V392M1028 258V392M1042 258V392M1056 258V392"/></g><g stroke="#bcd8ff" stroke-opacity=".35" stroke-width="1.5"><path d="M947 258V392M961 258V392M975 258V392M989 258V392M1003 258V392M1017 258V392M1031 258V392M1045 258V392"/></g><rect x="920" y="392" width="160" height="14" rx="3" fill="url(#gBlue)" stroke="#0b2552"/><g fill="#cdd9e8" stroke="#33475f" stroke-width=".8"><circle cx="930" cy="399" r="4"/><circle cx="970" cy="399" r="4"/><circle cx="1030" cy="399" r="4"/><circle cx="1070" cy="399" r="4"/></g><path d="M938,256 V240 Q938,222 958,222 H1042 Q1062,222 1062,240 V256Z" fill="#2c3b52" stroke="#10151b"/><g stroke="#0e141c" stroke-width="2"><path d="M952 228V252M964 228V252M976 228V252M988 228V252M1000 228V252M1012 228V252M1024 228V252M1036 228V252M1048 228V252"/></g><path d="M1000,222 v-8 a8,8 0 1 1 0.1,0" fill="none" stroke="#8e99a3" stroke-width="4"/><rect x="1066" y="298" width="46" height="56" rx="5" fill="#2a3340" stroke="#10151b"/><rect x="1072" y="304" width="34" height="44" rx="3" fill="#3a4658"/><g fill="#aab6c0"><circle cx="1076" cy="308" r="2.4"/><circle cx="1102" cy="308" r="2.4"/><circle cx="1076" cy="344" r="2.4"/><circle cx="1102" cy="344" r="2.4"/></g><rect x="1110" y="320" width="8" height="12" rx="2" fill="#10151b"/></g>`;
    s += `<g ${pz('sondaMotor', 'son')}><rect x="1070" y="285" width="18" height="9" rx="3" fill="#9aa5af" stroke="#3d464e"/><circle cx="1071" cy="289.5" r="4.5" fill="#fbbf24" stroke="#7a5a07"/></g>`;
    s += `<g ${pz('ble', 'son')}><path d="M1046,262 V252" stroke="#22d3ee" stroke-width="2"/><circle cx="1046" cy="250" r="3" fill="#22d3ee"/><rect x="1034" y="262" width="34" height="20" rx="4" fill="#0d1b26" stroke="#22d3ee" stroke-width="2"/><circle cx="1061" cy="267" r="2.8" fill="#22d3ee"/><path d="M1040,276 h14" stroke="#22d3ee" stroke-opacity=".6"/></g>`;
    const ba = Math.atan2(85 - 272, 1420 - 1051);
    if (!stop) s += `<g fill="none" stroke="#22d3ee" stroke-linecap="round" stroke-width="2.5" pointer-events="none">${[70, 150, 230].map(rr => { const a1 = ba - .22, a2 = ba + .22; return `<path class="blew" d="M${(1051 + rr * Math.cos(a1)).toFixed(1)},${(272 + rr * Math.sin(a1)).toFixed(1)} A${rr},${rr} 0 0 1 ${(1051 + rr * Math.cos(a2)).toFixed(1)},${(272 + rr * Math.sin(a2)).toFixed(1)}"/>`; }).join('')}</g>`;
    if (o.temp != null) s += `<g class="ttag" opacity="0" pointer-events="none"><rect x="1030" y="176" width="110" height="24" rx="6" fill="#06222b" stroke="#22d3ee"/>${T(1085, 193, 'font-size="15" fill="#67e8f9"', 'motor ' + fx(o.temp, 1) + ' °C')}</g>`;
    s += `</g>`;
    /* cables propios del CERO (nativos: salen de T1 y del ESP32; en espejo salen de T2) */
    const pr = o.fail && o.fail.pow, sr = o.fail && o.fail.son;
    s += `<g ${pz('potencia', 'pow')} fill="none" stroke-linecap="round"><path class="c-p1" d="M1349,326 V384 H1160 V326 H1118" stroke="${pr ? '#7a2630' : '#3a4a5a'}" stroke-width="4"/>${stop || pr ? '' : `<path class="pf" d="M1349,326 V384 H1160 V326 H1118" stroke="#fb923c" stroke-width="4" stroke-dasharray="6 20"/>`}${pr ? `<path d="M1349,326 V384 H1160 V326 H1118" stroke="#ef4444" stroke-width="4" stroke-dasharray="10 8"/>` : ''}`;
    if (A) s += `<path class="c-p2" d="M1491,326 V400 H1180 V414" stroke="${pr ? '#7a2630' : '#3a4a5a'}" stroke-width="4"/>${stop || pr ? '' : `<path class="pf" d="M1491,326 V400 H1180 V414" stroke="#fb923c" stroke-width="4" stroke-dasharray="6 20"/>`}${pr ? `<path d="M1491,326 V400 H1180 V414" stroke="#ef4444" stroke-width="4" stroke-dasharray="10 8"/>` : ''}`;
    s += `</g>`;
    s += `<g ${pz('sondaMotor', 'son')}><path class="c-son" d="M1350,85 H1255 V289 H1088" fill="none" stroke="${sr ? '#ef4444' : '#3b7a96'}" stroke-width="${sr ? 4 : 3}" stroke-dasharray="${sr ? '8 6' : '2 6'}" stroke-linecap="round"/></g>`;
    if (o.lupa && !A) {
      s += `<g pointer-events="none"><path d="M900,356 L948,424" stroke="#8aa0b5" stroke-width="1.5" stroke-dasharray="4 4"/><circle cx="780" cy="295" r="130" fill="#0a131c" stroke="#8aa0b5" stroke-width="3"/>
        <g clip-path="url(#clipLupa)"><rect x="660" y="160" width="260" height="270" fill="#0f1c28"/><rect x="684" y="262" width="58" height="104" rx="4" fill="#25313c" stroke="#59636c"/><circle cx="838" cy="300" r="58" fill="#25313c" stroke="#59636c" stroke-width="3"/><circle cx="838" cy="300" r="47" fill="#0c141c" stroke="#9aa8b4" stroke-width="7"/><circle cx="838" cy="300" r="41" fill="none" stroke="#9aa8b4" stroke-width="6" stroke-dasharray="5 4"/>
        <g class="${stop ? '' : 'rot-g'}" style="animation-duration:6s"><circle cx="838" cy="300" r="30" fill="#1c2a37" stroke="#4d6479"/>${[0, 1, 2].map(k => { const a = k * 2 * Math.PI / 3; return `<circle cx="${(838 + 21 * Math.cos(a)).toFixed(1)}" cy="${(300 + 21 * Math.sin(a)).toFixed(1)}" r="9" fill="#9fb6c4" stroke="#3d464e"/>`; }).join('')}</g>
        <circle cx="838" cy="300" r="11" fill="#fbbf24" stroke="#7a5a07"/><rect x="701" y="190" width="24" height="170" rx="2" fill="none" stroke="#aab6c0" stroke-width="2"/><rect x="690" y="222" width="46" height="40" rx="3" fill="#3a2f12" stroke="#7a5a07"/><rect x="684" y="236" width="58" height="12" rx="6" fill="url(#gBrass)" stroke="#5a4210"/></g>
        <circle cx="780" cy="295" r="130" fill="none" stroke="#8aa0b5" stroke-width="3"/>${T(780, 150, 'font-size="16" font-weight="700" fill="#cfe2f3"', 'Corte · reductor 2K')}${T(790, 212, 'font-size="13" fill="#fbbf24"', 'entrada ≈1700 rpm')}${T(805, 236, 'font-size="13" fill="#fcd34d"', 'pin elástico')}${T(790, 404, 'font-size="13" fill="#34d399"', 'salida 48–52 rpm')}${T(838, 380, 'font-size="13" fill="#8aa0b5"', '≈ 34 : 1')}</g>`;
    }
    if (o.aviso) { const col = o.est === 'stop' ? ['#3a0d0d', '#ef4444', '#fecaca'] : ['#3a2a06', '#fbbf24', '#fde68a']; s += `<g pointer-events="none"><rect x="850" y="150" width="250" height="34" rx="8" fill="${col[0]}" stroke="${col[1]}" stroke-width="2"/>${T(975, 173, `font-size="17" fill="${col[2]}"`, esc(o.aviso))}<path d="M975,184 V222" stroke="${col[1]}" stroke-width="2" stroke-dasharray="4 4"/></g>`; }
    return s + `</g>`;
  }
  /* caja oficial: tile = {c, fn, est} | {libre:true} | {huerf:true} */
  let preguntasCaja = ''; /* «?» de la caja: se dibujan al final de la escena para quedar delante de todo */
  function cajaG(o) {
    const icoCol = e => ({ ok: '#34d399', warn: '#fbbf24', stop: '#ef4444', off: '#5b6b70' }[e] || '#5b6b70');
    const fp = o.fail || {};
    /* historial del punto (más de un CERO en el periodo): una línea por CERO debajo del panel, que crece lo justo */
    const MES = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    const diaCo = iso => { const d = new Date(iso); /* días UTC, como el periodo (1 nov 00:00Z no debe salir «31 oct») */ return [d.getUTCDate(), MES[d.getUTCMonth()]]; };
    const histOf = tl => (tl && tl.c && tl.hist && tl.hist.length > 1 ? tl.hist : null);
    /* «?» que titila junto al ventilador; al pasar el ratón, un recuadro con cada CERO y sus fechas (fin a las 00:00 = día anterior) */
    const finDia = iso => { const t = new Date(iso).getTime(); return new Date(t % 86400000 === 0 ? t - 1 : t).toISOString(); };
    const fechaH = iso => { const [d, m] = diaCo(iso); return `${d} ${m}`; };
    const pregunta = (tl, n, x) => {
      const hh = histOf(tl); if (!hh) return '';
      const qx = x + 63 + 36, qy = 200, w = 290, alto = 18 + 26 * hh.length, tx = 1275, ty = qy + 20;
      const filas = hh.map((h, i) => `<text x="${tx + 14}" y="${ty + 30 + 26 * i}" font-size="17" font-weight="600" fill="#e0fbff">${esc(h.codigo)} · ${fechaH(h.desde)} → ${fechaH(finDia(h.hasta))}</text>`).join('');
      return `<g class="hpq"><circle class="titila-q" cx="${qx}" cy="${qy}" r="13" fill="#3a2a06" stroke="#fbbf24" stroke-width="2.5"/><text class="t titila-q" x="${qx}" y="${qy + 6}" font-size="17" font-weight="700" fill="#fbbf24">?</text><g class="hpq-tip" opacity="0" pointer-events="none"><rect x="${tx}" y="${ty}" width="${w}" height="${alto}" rx="6" fill="#041318" stroke="#22d3ee" stroke-width="2.5"/>${filas}</g></g>`;
    };
    const tile = (tl, n, x) => {
      const cx = x + 63;
      if (!tl || tl.libre) return `<g class="pz" data-pz="inversor" data-k="inv" data-c=""><rect x="${x}" y="168" width="126" height="158" rx="6" fill="#101922" stroke="#5c7686" stroke-width="1.5" stroke-dasharray="6 5"/><text class="t" x="${cx}" y="189" font-size="13" fill="#6f8798">T${n}·GA500</text><text class="t" x="${cx}" y="250" font-size="17" fill="#8aa0b5">Disponible</text><text class="t" x="${cx}" y="272" font-size="13" fill="#6f8798">sin CERO</text></g>`;
      if (tl.huerf) return `<g class="pz${fp.son ? ' falla' : ''}" data-pz="inversor" data-k="inv" data-c=""><rect x="${x}" y="168" width="126" height="158" rx="6" fill="#1d1608" stroke="#fbbf24" stroke-width="2" stroke-dasharray="6 4"/><text class="t" x="${cx}" y="189" font-size="13" fill="#fbbf24">T${n}·GA500</text><text class="t" x="${cx}" y="246" font-size="34" font-weight="700" fill="#fbbf24">¿?</text><text class="t" x="${cx}" y="276" font-size="14" font-weight="700" fill="#fde68a">HUÉRFANA</text><text class="t" x="${cx}" y="296" font-size="12" fill="#d7ebf1">41,6 Hz sin equipo</text></g>`;
      const c = tl.c, col = fp.pow ? '#ef4444' : icoCol(tl.est), gira = tl.est === 'ok' || tl.est === 'warn';
      const glifo = n === 1 ? `M${cx - 12},214 L${cx + 12},238 M${cx + 12},214 L${cx - 12},238` : `M${cx - 14},226 H${cx + 14} M${cx},212 V240`;
      return `<g class="pz${fp.pow ? ' falla' : ''}" data-pz="inversor" data-k="inv" data-c="${c.code}"><rect x="${x}" y="168" width="126" height="158" rx="6" fill="#12293a" stroke="${fp.pow ? '#ef4444' : '#1f4556'}"/><text class="t" x="${cx}" y="189" font-size="13" fill="#a9c9d3">T${n}·GA500</text>
        <circle cx="${cx}" cy="226" r="24" fill="#0e1b27" stroke="${col}" stroke-width="3"/><g class="${gira && !fp.pow ? 'rot-g' : ''}"><path d="${glifo}" stroke="${col}" stroke-width="3.5" stroke-linecap="round" fill="none"/></g>
        <text class="t" x="${cx}" y="276" font-size="16" font-weight="700" fill="#fff">${c.code}${tspM(c.code)}</text><text class="t" x="${cx}" y="295" font-size="13" fill="#d7ebf1">${tl.fn} · ${fx(c.temp, 1)} °C</text><text class="t" x="${cx}" y="313" font-size="13" fill="#8aa0b5">${gira ? (tl.fn === 'aspas' ? '1715 rpm · 1,6 A' : fx(c.hz * 28, 0) + ' rpm · ' + fx(c.amp, 1) + ' A') : 'detenido'}</text><circle cx="${cx}" cy="350" r="9" fill="#0e1b27" stroke="${col}" stroke-width="2.5"/></g>`;
    };
    let s = `<g class="caja-o"><g class="pz${fp.pow ? ' falla' : ''}" data-pz="caja" data-k="inv" data-c=""><rect x="1270" y="120" width="300" height="256" rx="14" fill="#0e1b27" stroke="${fp.pow ? '#ef4444' : '#2c4a60'}" stroke-width="2"/><text class="t" x="1320" y="147" font-size="19" font-weight="700" fill="#e8f0f6">${o.code}</text></g>`;
    s += tile(o.t1, 1, 1286) + tile(o.t2, 2, 1428);
    preguntasCaja = pregunta(o.t1, 1, 1286) + pregunta(o.t2, 2, 1428);
    s += `<g fill="none" stroke="#a78bfa" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round" pointer-events="none"><path class="c-m1" d="M1420,108 V156 H1349 V168"/><path class="c-m2" d="M1420,108 V156 H1491 V168"/></g><g fill="#a78bfa" pointer-events="none"><circle cx="1420" cy="156" r="3.5"/><circle cx="1349" cy="168" r="3.5"/><circle cx="1491" cy="168" r="3.5"/></g><text class="t" x="1512" y="143" font-size="12" font-weight="700" fill="#c4b5fd">RS-485 · Modbus</text>`;
    const sin = o.esp && o.esp.sin;
    s += `<g class="pz${fp.esp ? ' falla' : ''}" data-pz="esp32" data-k="esp" data-c=""><g stroke="#22d3ee" stroke-width="2"><path d="M1370,62 v-6 M1390,62 v-6 M1410,62 v-6 M1430,62 v-6 M1450,62 v-6 M1470,62 v-6"/></g><path d="M1490,85 h8 v-14 h6 v28 h6 v-28 h6 v14 h8" fill="none" stroke="#22d3ee" stroke-width="2.5" stroke-linejoin="round"/>
      <rect x="1350" y="62" width="140" height="46" rx="6" fill="#102a3a" stroke="${sin ? '#ef4444' : '#22d3ee'}" stroke-width="2"/><text class="t" x="1420" y="82" font-size="14" font-weight="700" fill="#cfe2f3">${o.proto ? 'ESP32 prototipo' : 'Nodo ESP32'}</text><text class="t" x="1420" y="100" font-size="13" fill="${sin ? '#fca5a5' : '#67e8f9'}">${sin ? 'SIN SEÑAL' : 'Wi-Fi ' + fx(o.esp ? o.esp.rssi : -62) + ' dBm'}</text></g>`;
    s += `<g class="pz wfa${fp.esp ? ' falla' : ''}" data-pz="wifi" data-k="ap" data-c="" fill="none" stroke="${sin ? '#ef4444' : '#e0f7ff'}" stroke-linecap="round" stroke-width="2.5">${sin ? '' : [14, 26, 38].map(r => `<path d="M${(1420 + r * Math.cos(-2.36)).toFixed(1)},${(54 + r * Math.sin(-2.36)).toFixed(1)} A${r},${r} 0 0 1 ${(1420 + r * Math.cos(-.78)).toFixed(1)},${(54 + r * Math.sin(-.78)).toFixed(1)}"/>`).join('')}</g>`;
    if (sin) s += `<g class="blink" pointer-events="none"><path d="M1406,14 l28,28 M1434,14 l-28,28" stroke="#ef4444" stroke-width="5" stroke-linecap="round"/></g><text class="t" x="1420" y="5" font-size="14" fill="#fca5a5">${fx(o.esp.cola)} ventanas en la memoria del nodo</text>`;
    s += `<text class="t" x="1300" y="76" font-size="13" fill="#8aa0b5">1-Wire</text>`;
    return s + '</g>';
  }
  /* escena: caja + CERO(s) + señales (sin vela). o = {cj, c (solo un CERO), fail, warn, aviso, lupa, lab, ceroSolo} */
  function escena(o) {
    preguntasCaja = '';
    // cajaObj: la caja como estaba en el instante del caso (Bandeja), si sus puntos cambiaron después
    const cj = o.cajaObj ?? (o.cj ? CAJA[o.cj] : null);
    const parts = []; let x0 = 590, x1 = 1600, mirSolo = false;
    const est = c => (o.estF && o.estF[c.code]) || estOf(c);
    const tileOf = tm => { if (!tm) return { libre: true }; if (tm.huerf) return { huerf: true }; const c = CEROS[tm.cero]; if (!c) return { libre: true }; return { c, fn: tm.funcion === 'IMPELLER' ? 'impeller' : tm.funcion === 'ASPAS' ? 'aspas' : 'motor', est: est(c), hist: tm.historial }; };
    if (!cj) {
      const c = o.c; x1 = 1250;
      parts.push(ceroG({ c, v: c.v, est: est(c), mir: false, num: pad(c.num), temp: c.temp, lupa: o.lupa, fail: o.fail, warn: o.warn, aviso: o.aviso }));
    } else {
      const t1 = cj.puntos[0], t2 = cj.puntos[1], c1 = t1 && CEROS[t1.cero], c2 = t2 && CEROS[t2.cero];
      const solo = o.c ? o.c.code : null;
      if (c1 && c1.doble) {
        parts.push(ceroG({ c: c1, v: 'A', est: est(c1), mir: false, num: pad(c1.num), temp: c1.temp, lupa: false, fail: o.fail, warn: o.warn, aviso: o.aviso }));
      } else {
        const d1 = c1 && (!solo || solo === c1.code), d2 = (c2 && (!solo || solo === c2.code)) || (t2 && t2.huerf && o.huerf);
        if (!d1) x0 = 1240;
        mirSolo = !d1 && !!d2;
        if (d1) parts.push(ceroG({ c: c1, v: 'B', est: est(c1), mir: false, num: pad(c1.num), temp: c1.temp, lupa: o.lupa && !d2, fail: o.fail, warn: o.warn, aviso: solo === c1.code ? o.aviso : null }));
        if (d2) { x1 = 2250; parts.push(c2 ? ceroG({ c: c2, v: 'B', est: est(c2), mir: true, num: pad(c2.num), temp: c2.temp, fail: o.fail, warn: o.warn, aviso: solo === c2.code ? o.aviso : null }) : ceroG({ c: null, v: 'B', est: 'ok', mir: true, num: '¿?', ghost: true, fail: o.fail, aviso: null })); }
        if (!d1 && !d2) x0 = 1240;
      }
      parts.push(cajaG({ code: cj.code, t1: tileOf(t1), t2: (c1 && c1.doble) ? { c: c1, fn: 'aspas', est: est(c1) } : tileOf(t2), esp: { sin: cj.nodo.estado === 'sin', rssi: cj.nodo.rssi, cola: cj.nodo.cola }, fail: o.fail, proto: false }));
    }
    if (o.datos) {
      /* lecturas del inversor debajo de la caja (o donde iría la caja si el CERO está fuera de línea) */
      if (!cj) x1 = Math.max(x1, 1600);
      const y0 = cj ? 534 : 120, hh = 26 + o.datos.length * 30;
      parts.push(`<g class="eqdat" pointer-events="none"><rect x="1270" y="${y0}" width="300" height="${hh}" rx="10" fill="#0b1720" stroke="#2c4a60" stroke-width="1.5"/><text x="1288" y="${y0 + 22}" font-size="12" font-weight="700" letter-spacing="2" fill="#6f8798">${o.datosTit ?? 'AHORA · INVERSOR'}</text>${o.datos.map(([k, v, lv], i) => `<text x="1288" y="${y0 + 50 + i * 30}" font-size="15" fill="#8aa0b5">${k}</text><text x="1552" y="${y0 + 50 + i * 30}" font-size="16" font-weight="600" text-anchor="end" fill="${lv ? '#2BE0F0' : '#dce7ea'}" font-family="Consolas,monospace" ${lv ? `data-live="${lv}"` : ''}>${v}</text>`).join('')}</g>`);
    }
    let rot = '';
    if (o.lab) rot = `<g class="rotulos" pointer-events="none">${[['Motor vertical', 1165, 240, 1112, 262], ['Caja de inversores', 1420, 420, 1420, 378], ['Motor del aspa / reductor', 1150, 500, 1100, 458], ['Tapa', 860, 430, 900, 470], ['Embudo', 620, 420, 654, 444], ['Válvula', 1330, 445, 1290, 462], ['Tanque', 1000, 665, 1000, 640], ['Aspas', 1075, 488, 1040, 530], ['Bomba · impeller', 880, 800, 962, 770], ['Manguera', 1300, 440, 1240, 440], ['Sonda + BLE del motor', 1185, 300, 1074, 283], ['ESP32', 1560, 40, 1500, 70]].map(r => { const X = v => mirSolo && !/Caja|ESP32/.test(r[0]) ? 2840 - v : v; return `<path class="rl" d="M${X(r[1])},${r[2] + 4} L${X(r[3])},${r[4]}"/><text class="t rt" x="${X(r[1])}" y="${r[2]}">${r[0]}</text>`; }).join('')}</g>`;
    return `<svg class="sheet esc${o.lab ? ' lab' : ''}${o.guia ? ' guia' : ''}" viewBox="${x0} 30 ${x1 - x0} 800" role="img" aria-label="Dibujo oficial: caja y CERO" style="${o.maxh ? 'max-height:' + o.maxh : ''}">
      <ellipse cx="${(x0 + x1) / 2}" cy="812" rx="${(x1 - x0) / 2 - 20}" ry="12" fill="#000" opacity=".28"/>${parts.join('')}${preguntasCaja}
      <polygon class="tk-r" points="0,-9 8,0 0,9 -8,0" fill="#fbbf24" stroke="#7a5a07" opacity="0" pointer-events="none"/><circle class="tk-d" r="6" fill="#22d3ee" stroke="#0e7490" stroke-width="2" opacity="0" pointer-events="none"/>${rot}</svg>`;
  }
  const ESC = [];
  function montarEscenas(raiz) {
    ESC.length = 0;
    $$('svg.esc', raiz).forEach(svg => {
      const ceros = $$('.cero-o', svg).map(g => ({ g, est: g.dataset.est, v: g.dataset.v, mir: g.dataset.mir === '1', ib: $$('.ib', g), ab: $$('.ab', g), vn: $$('.vn', g), wv: $('.wv', g), hf: $('.hf', g), pf: $$('.pf', g), vib: $('.vib', g), tt: $('.ttag', g), son: $('.c-son', g), an: { imp: 0, asp: 0 }, sp: { imp: 0, asp: 0, fl: 0 } }));
      const seq = [];
      const m1 = $('.c-m1', svg), m2 = $('.c-m2', svg);
      if (m1) { seq.push([m1, 0, 0]); seq.push([m1, 1, 0]); }
      if (m2) { seq.push([m2, 0, 0]); seq.push([m2, 1, 0]); }
      if (m1) ceros.forEach((c, i) => { if (c.son && !c.g.getAttribute('opacity')) { seq.push([c.son, 0, c.mir, i]); seq.push([c.son, 1, c.mir, i]); } });
      ESC.push({ svg, ceros, seq, t: 0, dia: $('.tk-r', svg), dot: $('.tk-d', svg), lens: seq.map(s => s[0].getTotalLength()) });
    });
  }
  let lastT = performance.now(); let parar = true; let rafId = 0;
  function iniciarAnim() { if (!parar) return; parar = false; lastT = performance.now(); rafId = requestAnimationFrame(frame); }
  function detenerAnim() { parar = true; if (rafId) cancelAnimationFrame(rafId); rafId = 0; }
  function frame(now) {
    if (!parar) rafId = requestAnimationFrame(frame); /* se agenda primero: un error en una escena no detiene el movimiento de las demás */
    const dt = quieto ? 0 : Math.min(.05, (now - lastT) / 1000); lastT = now;
    ESC.forEach(E => { try { frameEsc(E, dt); } catch (err) { if (!E.err) { E.err = 1; console.warn('Escena:', err); } } });
  }
  function frameEsc(E, dt) {
    {
      if (!E.svg.isConnected) return;
      E.t += dt;
      E.ceros.forEach(c => {
        const e = c.est, K = .02;
        const tgI = e === 'stop' || e === 'off' ? 0 : (e === 'warn' ? 1580 : 1680) * K, tgA = e === 'stop' || e === 'off' ? 0 : (e === 'warn' ? 46 : 50) * K, tgF = e === 'stop' || e === 'off' ? 0 : e === 'warn' ? .55 : 1;
        const kk = Math.min(1, dt * 3); c.sp.imp += (tgI - c.sp.imp) * kk; c.sp.asp += (tgA - c.sp.asp) * kk; c.sp.fl += (tgF - c.sp.fl) * kk;
        if (!dt && !c.init) { c.sp.imp = tgI; c.sp.asp = tgA; c.sp.fl = tgF; c.init = 1; }
        c.an.imp += c.sp.imp * dt; c.an.asp += c.sp.asp * dt;
        c.ib.forEach((b, k) => { const a = c.an.imp + k * Math.PI / 2, s = Math.sin(a), w = 4 + 14 * Math.abs(s); b.setAttribute('x', (1000 + 30 * Math.cos(a) - w / 2).toFixed(1)); b.setAttribute('width', w.toFixed(1)); b.setAttribute('fill', s > 0 ? '#7b8995' : '#3e4953'); });
        c.ab.forEach((b, k) => { const a = c.an.asp + (k % 2) * Math.PI + (k >= 2 ? Math.PI / 2 : 0), s = Math.sin(a), w = 4 + 18 * Math.abs(s); b.setAttribute('x', (30 * Math.cos(a) - w / 2).toFixed(1)); b.setAttribute('width', w.toFixed(1)); b.setAttribute('fill', s > 0 ? '#7b8995' : '#3e4953'); });
        c.vn.forEach((l, k) => { let vx = 968 + ((k * 14 + c.an.imp * 9) % 70); if (vx > 1032) vx -= 70; l.setAttribute('x1', vx.toFixed(1)); l.setAttribute('x2', vx.toFixed(1)); });
        if (c.hf) c.hf.setAttribute('stroke-dashoffset', (-E.t * 70 * c.sp.fl).toFixed(1));
        c.pf.forEach(p => p.setAttribute('stroke-dashoffset', (-E.t * 60).toFixed(1)));
        if (c.wv) { const amp = e === 'stop' || e === 'off' ? .4 : e === 'warn' ? 3.5 : 2; let d = 'M905,534'; for (let x = 905; x <= 1190; x += 15) d += ' L' + x + ',' + (534 + amp * Math.sin(x * .045 + E.t * 2.4) + amp * .6 * Math.sin(x * .11 - E.t * 3.1)).toFixed(1); c.wv.setAttribute('d', d + ' L1190,640 L905,640Z'); }
        if (c.vib) c.vib.setAttribute('transform', e === 'warn' && dt ? `translate(${(Math.sin(E.t * 70) * 1.1).toFixed(2)},${(Math.cos(E.t * 83) * .6).toFixed(2)})` : '');
      });
      /* señales: el ESP32 pregunta (rombo ámbar) y el equipo responde (punto cian) */
      if (E.seq.length && E.dia) {
        const n = E.seq.length, cyc = n + 1.6, c = E.t % cyc, k = Math.floor(c);
        E.dia.setAttribute('opacity', 0); E.dot.setAttribute('opacity', 0);
        E.ceros.forEach(z => z.tt && z.tt.setAttribute('opacity', 0));
        if (k < n) {
          const [p, rev, mir] = E.seq[k], u = c - k, L = E.lens[k], q = p.getPointAtLength((rev ? 1 - u : u) * L), el = rev ? E.dot : E.dia;
          const x = mir ? 2840 - q.x : q.x; el.setAttribute('transform', `translate(${x.toFixed(1)},${q.y.toFixed(1)})`); el.setAttribute('opacity', 1);
          E.fase = k;
        } else E.ceros.forEach(z => z.tt && z.tt.setAttribute('opacity', 1));
      }
    }
  }
  function pasoSenal() { ESC.forEach(E => { if (!E.seq.length) return; const cyc = E.seq.length + 1.6; E.t = (Math.floor(E.t % cyc) + 1) % Math.ceil(cyc) + .5 + Math.floor(E.t / cyc) * cyc; }); }
  function cajaLineaSVG(cj, x, act, i) {
    /* caja en el estilo oficial de la consola (ref. caja_oficial_consola.png) */
    const nd = cj.nodo, sin = nd.estado === 'sin';
    const conCero = cj.puntos.some((t) => t.cero && CEROS[t.cero]);
    let s = `<g class="cj${conCero ? '' : ' sinCero'}${marcaSel(cj.code)}"${conCero ? ` data-caja="${cj.code}" tabindex="0" role="button"` : ''} aria-label="Caja ${cj.code}">
      <rect class="cjbox" x="${x}" y="8" width="136" height="108" rx="7" fill="#0e1b27" stroke="${sin ? '#FF5468' : '#2c4a60'}" stroke-width="1.6"/>
      <text x="${x + 8}" y="25" font-size="13" font-weight="700" fill="#e8f0f6">${cj.code}</text>
      <rect x="${x + 88}" y="13" width="40" height="15" rx="4" fill="#06222b" stroke="${sin ? '#FF5468' : '#22d3ee'}" class="${sin ? 'blink' : ''}"/><text x="${x + 108}" y="24" text-anchor="middle" font-size="8.5" fill="${sin ? '#FF5468' : '#67e8f9'}" font-family="Consolas,monospace">ESP32</text>`;
    if (!sin && cj.enviando) s += `<path d="M${x + 124} 12a6 6 0 0 1 6 -6M${x + 122} 9a11 11 0 0 1 11 -6" stroke="#A98BFF" stroke-width="1.3" fill="none" class="wifi" style="animation-delay:${(i * .37).toFixed(2)}s"/>`;
    cj.puntos.forEach((tm, j) => {
      const tx = x + 6 + j * 64, c = CEROS[tm.cero], cx = tx + 30;
      if (c) {
        const st = c.estado, rr = run(c), col = colEstado(st);
        s += `<g class="tm" data-ficha="cero:${c.code}" role="button" tabindex="0" aria-label="${c.code}"><rect class="tb" x="${tx}" y="34" width="60" height="76" rx="4" fill="#12293a" stroke="#1f4556"/>
          <text x="${cx}" y="45" text-anchor="middle" font-size="7.5" fill="#a9c9d3">T${tm.t}·GA500</text>
          <circle cx="${cx}" cy="62" r="11" fill="#0e1b27" stroke="${col}" stroke-width="2"/><g class="${rr && cj.enviando && !quieto ? 'rot' : ''}"><path d="${j === 0 ? `M${cx - 6} 56L${cx + 6} 68M${cx + 6} 56L${cx - 6} 68` : `M${cx - 7} 62H${cx + 7}M${cx} 55V69`}" stroke="${col}" stroke-width="2" stroke-linecap="round"/></g>
          <text x="${cx}" y="86" text-anchor="middle" font-size="9.5" font-weight="700" fill="#fff" font-family="Consolas,monospace">${c.code}</text>${marcaM(c.code) ? `<text x="${cx}" y="108" text-anchor="middle" font-size="8" font-weight="700" fill="#22d3ee">${marcaM(c.code)}</text>` : ''}
          <text x="${cx}" y="100" text-anchor="middle" font-size="8.5" fill="#d7ebf1">${tm.funcion === 'ASPAS' ? 'aspas' : fx(c.temp, 0) + ' °C'}</text>
          <title>${c.code}${conM(c.code)} · ${txtEstado(st)} · ${tm.funcion.toLowerCase()}</title></g>`;
      } else if (tm.huerf) {
        s += `<g class="tm" data-ficha="huerf:${cj.code}"><rect class="tb" x="${tx}" y="34" width="60" height="76" rx="4" fill="#1d1608" stroke="#F6B83C" stroke-dasharray="5 3"/><text x="${cx}" y="45" text-anchor="middle" font-size="7.5" fill="#F6B83C">T${tm.t}·GA500</text><text x="${cx}" y="76" text-anchor="middle" font-size="18" font-weight="700" fill="#F6B83C">¿?</text><text x="${cx}" y="98" text-anchor="middle" font-size="8.5" fill="#F6B83C">HUÉRFANA</text><title>Inversor en marcha sin equipo asignado</title></g>`;
      } else s += `<g class="tmLibre" data-nada="1"><rect x="${tx}" y="34" width="60" height="76" rx="4" class="libre"/><text x="${cx}" y="76" text-anchor="middle" class="lbl">Disponible</text></g>`;
    });
    return s + '</g>';
  }
  function lineaSVG(L) {
    const W = 1600, cy = 172, act = L.activa;
    let s = `<svg class="sheet" viewBox="0 0 ${W} 198" role="img" aria-label="Esquema de la línea ${L.n}">`;
    s += cintaSVG(78, W - 8, cy, 26, act, 'L' + L.n);
    s += `<text x="82" y="${cy + 26}" class="lbl">CINTA L${L.n} ${act ? '→ avanza' : '· detenida'}</text>`;
    s += `<text x="8" y="40" font-size="30" font-weight="700" fill="${act ? LCOLV[L.n] : '#4A5A60'}" font-family="Consolas,monospace">L${L.n}</text>`;
    s += `<text x="8" y="58" class="lbl">${act ? 'ACTIVA' : 'APAGADA'}</text><text x="8" y="72" class="lbl">${L.cajas}/10 cajas</text>`;
    L.cajasArr.forEach((cj, i) => {
      const x = 96 + i * 150;
      if (!cj.activa) { s += `<rect x="${x}" y="8" width="136" height="108" rx="7" class="libre"/><text x="${x + 68}" y="66" text-anchor="middle" class="lbl">C${pad(cj.pos, 2)} · posición libre</text>`; return; }
      cj.puntos.forEach((tm, j) => {
        const c = CEROS[tm.cero], cx = x + 36 + j * 64;
        if (!c && !tm.huerf) return;
        const rr = c ? run(c) : true;
        s += `<path d="M${cx} 116V${cy - 26}" class="wire"/>`;
        if (rr && cj.enviando) s += `<path d="M${cx} 116V${cy - 26}" class="pulse" style="animation-delay:${((i + j) * .23).toFixed(2)}s"/>`;
        s += motorGlyph(cx, cy - 22, 7, rr && cj.enviando && !quieto, c ? colEstado(c.estado) : '#F6B83C');
      });
      s += cajaLineaSVG(cj, x, act, i);
    });
    if (!act) s += `<rect x="92" y="4" width="${W - 100}" height="116" fill="url(#hatch)" opacity=".35" pointer-events="none"/><text x="${W / 2}" y="${cy + 4}" text-anchor="middle" fill="#8AA0A6" font-size="12" letter-spacing="3">APAGADA POR PROGRAMA · CALENDARIO DE LÍNEAS</text>`;
    return s + '</svg>';
  }
  function lineaHead(L, k) {
    const cs = ALLC.filter(c => c.linea === L.n);
    const rr = cs.filter(run).length;
    return `<div class="lhead">
      ${L.activa && L.lote ? `<span>Lote <b class="mono" style="font-size:12px">${L.lote}</b> · ${L.prod || '—'}${L.fmt ? ' ' + L.fmt : ''} · ${fx(L.ppm)} piezas/min</span>` : '<span>Sin lote en curso</span>'}
      <span>${cs.length} CEROS · <span class="live">${rr} en marcha</span></span>
      ${k ? `<span class="hoja">HOJA ${k}/6 · LADO BANCO ${L.lado}</span>` : ''}</div>`;
  }
  const FUERA_NOM = { 1: 'Banco 1', 2: 'Banco 2', disp: 'Disponibles' };
  function bancoSVG(b) {
    const list = BANCO[b].map(c => CEROS[c]);
    const W = 1600, col0 = b === 'disp' ? '#5FE29A' : '#A98BFF';
    let s = `<svg class="sheet" viewBox="0 0 ${W} 120" role="img" aria-label="${FUERA_NOM[b]}"><rect x="78" y="88" width="${W - 90}" height="10" fill="#1A2A30" stroke="#35505A"/>
      <path d="M110 98v18M${W - 40} 98v18" stroke="#35505A" stroke-width="3"/>
      <text x="8" y="40" font-size="20" font-weight="700" fill="${col0}" font-family="Consolas,monospace">${b === 'disp' ? 'DISP' : 'B' + b}</text><text x="8" y="58" class="lbl">${FUERA_NOM[b].toUpperCase()}</text><text x="8" y="72" class="lbl">${list.length} CEROS</text>`;
    list.forEach((c, i) => {
      const x = 120 + i * 190;
      const col = c.revisar ? '#F6B83C' : c.bancoEstado === 'Reparado' ? '#5FE29A' : '#FF8A4C';
      s += `<g class="tm${marcaCero(c.code)}" data-ficha="cero:${c.code}" role="button" tabindex="0"><rect class="tb" x="${x}" y="14" width="160" height="70" rx="4" fill="#0B1418" stroke="${col}"/>
        ${motorGlyph(x + 24, 49, 13, false, col)}<text x="${x + 46}" y="40" font-family="Consolas,monospace" font-size="15" font-weight="700" fill="#DCE6E2">${c.code}${tspM(c.code)}</text>
        <text x="${x + 46}" y="56" class="lbl" fill="${col}">${(c.bancoEstado === 'Reparado' ? 'Reparado · sin línea' : c.bancoEstado).toUpperCase()}</text><text x="${x + 46}" y="72" class="lblm">${fx(c.hC)} h · día ${fx(c.dC)} SAP</text></g>`;
    });
    return s + '</svg>';
  }

  /* ---------- Planta ---------- */
  function stripPlanta() {
    const enPunto = ALLC.filter((c) => c.linea).length;
    const fuera = ALLC.length - enPunto;
    const apag = LINEAS.filter((l) => !l.activa).map((l) => 'L' + l.n);
    const apagLista = apag.length > 1 ? apag.slice(0, -1).join(', ') + ' y ' + apag[apag.length - 1] : apag.join('');
    const apagTxt = apag.length ? ` · ${apagLista} ${apag.length > 1 ? 'apagadas' : 'apagada'}` : '';
    return `<div class="strip"><div><small>Líneas activas</small><b>${LINEAS.filter((l) => l.activa).length}</b><i>de ${LINEAS.length}${apagTxt}</i></div>
    <div><small>Cajas con nodo</small><b>${NODOS.length}</b><i>de ${LINEAS.length * 10} posiciones</i></div>
    <div><small>CEROS en punto</small><b>${enPunto}</b><i>+ ${fuera} fuera de línea</i></div>
    <div><small>En marcha ahora</small><b class="live">${ALLC.filter(run).length}</b></div>
    <div><small>Paquetes recibidos hoy</small><b class="live">—</b></div></div>`;
  }
  function vistaPlanta() {
    if (S.caja) return vistaCaja(CAJA[S.caja]);
    if (S.linea) return vistaLinea(LIN(S.linea));
    if (S.fuera) return vistaFuera(S.fuera);
    const lado1 = [1, 2, 6], lado2 = [3, 4, 5];
    let h = `<div class="sec secpl">Lado del banco 1 · L1 · L2 · L6</div>`;
    lado1.forEach((n, i) => { h += lineaHead(LIN(n), i + 1) + lineaSVG(LIN(n)); });
    h += `<div class="sec secpl">Pasillo · fuera de línea: Banco 1 y Banco 2 (en mantenimiento) · Disponibles (reparados, sin línea)</div>` + bancoSVG(1) + bancoSVG(2) + bancoSVG('disp');
    h += `<div class="sec secpl">Lado del banco 2 · L3 · L4 · L5</div>`;
    lado2.forEach((n, i) => { h += lineaHead(LIN(n), i + 4) + lineaSVG(LIN(n)); });
    return h;
  }
  function vistaLinea(L) {
    const filas = L.cajasArr.filter((k) => k.activa).flatMap((cj) => cj.puntos.map((tm) => ({ cj, tm, c: CEROS[tm.cero] })));
    let h = `<div class="plin"><div class="marco" style="padding:6px">${lineaSVG(L)}</div>`;
    h += `<div class="sec">Desglose de la línea ${L.n} · punto, inversor, sonda y caja de cada CERO</div><div class="lista" style="padding:4px 8px"><table class="tabla tlin"><thead><tr><th>Caja</th><th>Punto</th><th>CERO</th><th>Función</th><th>Inversor (modelo · serie)</th><th>Sonda (ID)</th><th>Estado</th><th class="r">Nodo · RSSI</th></tr></thead><tbody>` +
      filas.map(({ cj, tm, c }) => `<tr ${c ? `class="ck" data-ficha="cero:${c.code}"` : ''}><td>${cj.code}</td><td>T${tm.t}</td><td>${c ? c.code + conM(c.code) : tm.huerf ? '¿? huérfana' : '— disponible'}</td><td class="f">${c ? tm.funcion.toLowerCase() : '—'}</td><td>${tm.inv.modelo} · ${tm.inv.serie}</td><td>${c && !(c.doble && tm.t === 2) ? c.sonda : '—'}</td><td style="color:${c ? colEstado(c.estado) : '#86999A'}">${c ? txtEstado(c.estado) : '—'}</td><td class="r" style="color:${cj.nodo.estado === 'sin' ? 'var(--err)' : cj.nodo.rssi < -75 ? 'var(--warn)' : 'inherit'}">${cj.nodo.estado === 'sin' ? 'sin señal' : fx(cj.nodo.rssi) + ' dBm'}</td></tr>`).join('') + `</tbody></table></div></div>`;
    return h;
  }
  function vistaFuera(b) {
    const list = BANCO[b].map((k) => CEROS[k]);
    return `<div class="row" style="margin-bottom:8px"><button class="btn" data-go="planta">← Toda la planta</button></div><div class="marco" style="padding:6px">${bancoSVG(b)}</div>
    <div class="sec">${FUERA_NOM[b]} · ${b === 'disp' ? 'reparados, listos para volver a una línea' : 'CEROS en mantenimiento'}</div><div class="lista" style="padding:4px 8px"><table class="tabla"><thead><tr><th>CERO</th><th>Perfil</th><th>Estado</th><th class="r">Horas desde mant.</th><th class="r">Día SAP</th><th>Ubicación (fuente)</th></tr></thead><tbody>${list.map((c) => `<tr class="ck" data-ficha="cero:${c.code}"><td>${c.code}${conM(c.code)}</td><td>${c.perfil}</td><td class="f">${c.bancoEstado}</td><td class="r">${fx(c.hC)}</td><td class="r">${fx(c.dC)}</td><td>${c.lugar} (${c.fuente})</td></tr>`).join('')}</tbody></table></div>`;
  }
  const GUIA = [
    ['inv', 'Cada punto de la caja tiene un inversor GA500: recibe energía fija del tablero y entrega al motor tensión y frecuencia variables (0–60 Hz).'],
    ['pow', 'Por el cable de potencia (pulso naranja) baja la energía del punto al motor del CERO.'],
    ['mot', 'El motor vertical gira (≈1.700 rpm). En B, por el pin elástico y el reductor 2K baja a 48–52 rpm para las aspas; en A, un segundo motor (punto T2) mueve las aspas.'],
    ['bom', 'Abajo, en la voluta, el impeller empuja el esmalte hacia la válvula y la manguera.'],
    ['man', 'El esmalte sube por la manguera hasta la vela, que lo deja caer sobre las piezas.'],
    ['son', 'La sonda DS18B20 está pegada a la carcasa del motor; la baliza BLE dice dónde está el CERO.'],
    ['esp', 'El ESP32 de la caja pregunta (rombo ámbar) a cada GA500 por RS-485 (violeta) y a cada sonda por 1-Wire; cada uno responde (punto cian).'],
    ['ap', 'Cada 5 minutos el ESP32 arma un paquete y lo envía por Wi-Fi. Si no hay red, lo guarda en su memoria y lo manda después.']
  ];
  function vistaCaja(cj) {
    const L = LIN(cj.linea);
    let h = `<div class="row" style="margin-bottom:8px"><button class="btn" data-linea="${L.n}">← Línea ${L.n}</button>
      <button class="btn ${S.guia >= 0 ? 'pri' : ''}" data-guia="${S.guia >= 0 ? 'fin' : '0'}">${S.guia >= 0 ? 'Terminar recorrido' : '▶ Recorrido guiado: cómo funciona'}</button>
      <span style="flex:1"></span><button class="btn" data-toast="Boceto: Cambiar nodo registra AsignacionNodoCaja">Cambiar nodo</button><button class="btn" data-toast="Boceto: + Punto crea una fila en Puntos">+ Punto</button><button class="btn" data-toast="Boceto: Trasladar sonda cierra y abre AsignacionSondaCero">Trasladar sonda</button></div>`;
    h += `<div class="marco" style="padding:6px"><span class="mt">Caja ${cj.code} · lugar Cúcuta / Líneas / Línea ${L.n} · dibujo oficial</span>${escena({ cj: cj.code, guia: S.guia >= 0, huerf: true, maxh: 'calc(100vh - 290px)' })}</div>`;
    if (S.guia >= 0) h += `<div class="cap"><b>${S.guia + 1}/${GUIA.length}</b><p>${GUIA[S.guia][1]}</p><button class="btn" data-guia="${Math.max(0, S.guia - 1)}">←</button><button class="btn pri" data-guia="${S.guia + 1 < GUIA.length ? S.guia + 1 : 'fin'}">${S.guia + 1 < GUIA.length ? 'Siguiente →' : 'Terminar'}</button></div>`;
    else h += `<div class="row" style="margin-top:8px;color:var(--mute);font-size:11.5px;gap:18px">${leyendaItems()}<span>· clic en cualquier pieza: su ficha técnica</span></div>`;
    return h;
  }
  function leyendaItems() {
    return `<span><svg width="30" height="10"><path d="M0 5H30" stroke="#fb923c" stroke-width="3" stroke-dasharray="6 6"/></svg> Potencia al motor</span>
    <span><svg width="30" height="10"><path d="M0 5H30" stroke="#a78bfa" stroke-width="3"/></svg> RS-485 · Modbus</span>
    <span><svg width="30" height="10"><path d="M0 5H30" stroke="#3b7a96" stroke-width="3" stroke-dasharray="2 4"/></svg> 1-Wire (sonda)</span>
    <span><svg width="14" height="14"><path d="M7 1L13 7L7 13L1 7Z" fill="#F6B83C"/></svg> ESP32 pregunta</span>
    <span><svg width="14" height="14"><circle cx="7" cy="7" r="4.5" fill="#2BE0F0"/></svg> Responde</span>`;
  }

  /* ---------- cabecera (boceto: renderHd) ---------- */
  function encabezado() {
    // Con caja, línea o banco a la vista el título ya no se pinta aquí: la información sube a la franja (infoFranja)
    if (S.caja || S.linea || S.fuera) return '';
    return stripPlanta();
  }
  /** Información general de la vista para la franja común (HTML); vacío en la vista de todas las líneas */
  function infoFranja() {
    if (S.caja) { const cj = CAJA[S.caja]; return `<b>Caja ${S.caja}</b><span>Línea ${cj.linea}</span>`; }
    if (S.linea) { const l = LIN(+S.linea), cs = ALLC.filter((c) => c.linea === l.n); return `<b>Línea ${S.linea}</b><span>${l.activa && l.lote ? `Lote <b class="mono">${l.lote}</b> · ${l.prod || '—'}${l.fmt ? ' ' + l.fmt : ''} · ${fx(l.ppm)} piezas/min · ` : 'Sin lote en curso · '}${cs.length} CEROS · <span class="live">${cs.filter(run).length} en marcha</span></span>`; }
    if (S.fuera) return `<b>${FUERA_NOM[S.fuera]}</b><span>Fuera de línea</span>`;
    return '';
  }

  /* ---------- fichas (cajón lateral) ---------- */
  function fichaCero(c) {
    return `<div class="fh"><small>Ficha · equipo ${c.tipo}${c.perfil === '—' ? '' : ' · variante ' + c.v}</small><h2>${c.code}${conM(c.code)}</h2><button class="fx" data-cerrar="1" aria-label="Cerrar">×</button></div><div class="fb">
      <div class="row"><span class="chip" style="color:${colEstado(c.estado)};border-color:${colEstado(c.estado)}">${txtEstado(c.estado)}</span><span class="chip">${c.rol}</span>${c.perfil === '—' ? '' : c.doble ? '<span class="chip c">doble motorización</span>' : '<span class="chip">motor único + 2K</span>'}${c.revisar ? '<span class="chip w">revisar antes de usar</span>' : ''}</div>
      <dl class="kv" style="margin-top:12px"><dt>Lugar</dt><dd>${c.linea ? 'Línea ' + c.linea : c.lugar} <span class="chip ${c.fuente === 'PUNTO' ? 'c' : 'v'}">${c.fuente}</span></dd><dt>Caja · punto</dt><dd>${c.caja ? c.caja + ' · T' + c.puntos.join(', T') : '—'}</dd>
      <dt>Inversor</dt><dd>${c.caja ? c.puntos.map(t => CAJA[c.caja].puntos[t - 1].inv.serie).join(' · ') : '—'}</dd><dt>Sonda</dt><dd>${c.sonda}</dd><dt>Temperatura</dt><dd class="live" data-live="t-${c.code}">${fx(c.temp, 1)} °C</dd><dt>Frecuencia · corriente</dt><dd class="live" data-live="hz-${c.code}">${fx(c.hz, 1)} Hz · ${fx(c.amp, 1)} A</dd>
      <dt>SAP</dt><dd>día ${fx(c.dC)} de ${fx(c.planD)}</dd><dt>Horas desde mant.</dt><dd>${fx(c.hC)} / ${fx(c.planH)} h</dd><dt>Energía del mes</dt><dd>${fx(c.kwhMes)} kWh</dd></dl>
      <div class="row" style="margin-top:12px"><button class="btn pri" data-eq="${c.code}">Ficha completa y vida →</button>${c.caja ? `<button class="btn" data-caja="${c.caja}">Ver su caja</button>` : ''}</div></div>`;
  }
  function fichaNodo(cj) {
    const n = cj.nodo, sin = n.estado === 'sin';
    return `<div class="fh"><small>Ficha · nodo ESP32</small><h2>${n.code}</h2><button class="fx" data-cerrar="1" aria-label="Cerrar">×</button></div><div class="fb">
    <div class="es"><div class="in"><b>ENTRA</b>Respuestas de inversores (RS-485), sondas (1-Wire) y balizas BLE</div><div class="out"><b>SALE</b>Un paquete por ventana de 5 min por Wi-Fi (con número de secuencia)</div></div>
    <dl class="kv"><dt>Caja</dt><dd>${cj.code}</dd><dt>Estado</dt><dd style="color:${sin ? 'var(--err)' : 'var(--ok)'}">${sin ? 'sin señal' : 'con señal'}</dd><dt>RSSI</dt><dd>${fx(n.rssi)} dBm (meta −67 <code class="col">RSSI_META_DBM</code>)</dd><dt>RSSI mínimo (mes)</dt><dd>${fx(n.rmin)} dBm</dd><dt>Firmware</dt><dd>${n.fw || '—'}</dd>
    <dt>Ventanas hoy</dt><dd>${fx(n.vRec)} / ${fx(n.vEsp)}</dd><dt>En memoria flash</dt><dd>${fx(n.cola)} ventanas</dd><dt>Reinicios (mes)</dt><dd>${fx(n.reinicios)} · último: ${n.causa || '—'}</dd><dt>Errores Modbus</dt><dd>${fx(n.mbErr)}</dd><dt>Paquetes recibidos</dt><dd class="live">${fx(n.paquetes)}</dd></dl>
    <div class="row" style="margin-top:12px"><button class="btn" data-caja="${cj.code}">Ver la caja</button></div></div>`;
  }
  function fichaPZ(key, code) {
    const p = PZ[key]; if (!p) return '';
    const c = CEROS[code];
    return `<div class="fh"><small>Ficha · pieza${c ? ' de ' + c.code : ''}</small><h2 style="font-family:var(--f)">${esc(p.n)}</h2><button class="fx" data-cerrar="1" aria-label="Cerrar">×</button></div><div class="fb"><p>${esc(p.s)}</p>
      <dl class="kv">${c && key === 'sondaMotor' ? `<dt>Sonda</dt><dd>${c.sonda}</dd><dt>Lectura</dt><dd class="live" data-live="t-${c.code}">${fx(c.temp, 1)} °C</dd>` : ''}${c && (key === 'motorImp' || key === 'inversor') ? `<dt>Ahora</dt><dd class="live" data-live="hz-${c.code}">${fx(c.hz, 1)} Hz · ${fx(c.amp, 1)} A</dd>` : ''}
      ${p.f.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${v === null ? `<span class="ed" contenteditable="true" data-edk="${esc(key + '.' + k)}">${esc(lsGet('vx.pantallas.' + key + '.' + k) || '— (editable)')}</span>` : esc(String(v).replace('<num>', c ? pad(c.num) : '000'))}</dd>`).join('')}</dl>
      ${c ? `<div class="row" style="margin-top:12px"><button class="btn" data-eq="${c.code}">Ver ${c.code} →</button></div>` : ''}</div>`;
  }
  function fichaHtml() {
    if (!S.ficha) return '';
    const [k, a, b] = S.ficha.split(':');
    if (k === 'cero') return CEROS[a] ? fichaCero(CEROS[a]) : '';
    if (k === 'nodo') return CAJA[a] ? fichaNodo(CAJA[a]) : '';
    if (k === 'pz') return fichaPZ(a, b);
    if (k === 'huerf') return `<div class="fh"><small>Sesión huérfana</small><h2>${a} · T2</h2><button class="fx" data-cerrar="1">×</button></div><div class="fb"><p>El inversor está en marcha pero el punto no tiene equipo asignado. Hay que decir qué CERO está conectado.</p><button class="btn pri" data-tab="bandeja">Resolver en la Bandeja →</button></div>`;
    return '';
  }

  return { vistaPlanta, encabezado, infoFranja, fichaHtml, montarEscenas, iniciarAnim, detenerAnim, GUIA, ESC, lsGet, escena, PZ, anillo, arco };
}
