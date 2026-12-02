/*
 * Gráfica mensual de una línea (Etapa 5): SVG puro, sin dependencias.
 * Un panel por variable con la banda mín–máx y la línea del promedio por hora,
 * franjas de color por tramo de producción (con el producto), título
 * «Línea N · mes AAAA», eje de días y leyenda. Todo son funciones puras.
 */

export interface PuntoHora {
  variable: string;
  nombre: string;
  unidad: string;
  hora: Date;
  minimo: number | null;
  promedio: number | null;
  maximo: number | null;
}

export interface TramoProduccion {
  producto: string;
  formato: string | null;
  lote: string | null;
  desde: Date;
  hasta: Date;
}

export interface EntradaGrafica {
  mes: string; // YYYY-MM
  linea: number;
  puntos: PuntoHora[];
  tramos: TramoProduccion[];
}

export const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

const ANCHO = 1200;
const MARGEN = { izq: 70, der: 20, sup: 92, inf: 36 };
const ALTO_PANEL = 150;
const SEPARACION = 34;
const PALETA = ['#4e79a7', '#f28e2b', '#59a14f', '#b07aa1', '#edc948', '#76b7b2', '#e15759', '#9c755f'];

export function escaparXml(s: string): string {
  return s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' })[c] as string);
}

/** Título «Línea N · <mes> <año>» */
export function titulo(mes: string, linea: number): string {
  const [a, m] = mes.split('-').map(Number);
  return `Línea ${linea} · ${MESES[m - 1]} ${a}`;
}

/** Inicio (inclusive) y fin (exclusivo) del mes YYYY-MM en UTC */
export function rangoMes(mes: string): { inicio: number; fin: number; dias: number } {
  const [a, m] = mes.split('-').map(Number);
  const inicio = Date.UTC(a, m - 1, 1);
  const fin = Date.UTC(a, m, 1);
  return { inicio, fin, dias: Math.round((fin - inicio) / 86_400_000) };
}

/** Redondea el rango a valores «bonitos» para el eje vertical */
export function escalaY(min: number, max: number): { min: number; max: number; marcas: number[] } {
  if (!Number.isFinite(min) || !Number.isFinite(max)) return { min: 0, max: 1, marcas: [0, 0.5, 1] };
  if (max === min) {
    const d = Math.abs(max) > 0 ? Math.abs(max) * 0.1 : 1;
    min -= d;
    max += d;
  }
  const paso0 = (max - min) / 3;
  const pot = 10 ** Math.floor(Math.log10(paso0));
  const f = paso0 / pot;
  const paso = (f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10) * pot;
  const lo = Math.floor(min / paso) * paso;
  const hi = Math.ceil(max / paso) * paso;
  const marcas: number[] = [];
  for (let v = lo; v <= hi + paso / 2; v += paso) marcas.push(Number(v.toPrecision(12)));
  return { min: lo, max: hi, marcas };
}

const num = (n: number) => String(Math.round(n * 10) / 10);
const etiqueta = (v: number) => (Math.abs(v) >= 100 ? String(Math.round(v)) : String(Math.round(v * 100) / 100));

/** Color estable por producto (mismo producto, mismo color) */
export function colorProducto(producto: string, orden: string[]): string {
  const i = orden.indexOf(producto);
  return PALETA[(i < 0 ? 0 : i) % PALETA.length];
}

function panel(variable: PuntoHora[], x: (t: number) => number, y0: number, ancho: number): string {
  const { nombre, unidad } = variable[0];
  const valores = variable.flatMap((p) => [p.minimo, p.maximo, p.promedio]).filter((v): v is number => v != null && Number.isFinite(v));
  const esc = escalaY(valores.length ? Math.min(...valores) : 0, valores.length ? Math.max(...valores) : 1);
  const y = (v: number) => y0 + ALTO_PANEL - ((v - esc.min) / (esc.max - esc.min)) * ALTO_PANEL;
  const s: string[] = [];
  s.push(`<g class="panel" data-variable="${escaparXml(variable[0].variable)}">`);
  s.push(`<rect x="${MARGEN.izq}" y="${y0}" width="${ancho}" height="${ALTO_PANEL}" fill="none" stroke="#bbb"/>`);
  s.push(`<text x="${MARGEN.izq}" y="${y0 - 6}" font-size="13" font-weight="bold" fill="#222">${escaparXml(nombre)}${unidad ? ` (${escaparXml(unidad)})` : ''}</text>`);
  for (const m of esc.marcas) {
    s.push(`<line x1="${MARGEN.izq}" x2="${MARGEN.izq + ancho}" y1="${num(y(m))}" y2="${num(y(m))}" stroke="#ddd" stroke-dasharray="3 3"/>`);
    s.push(`<text x="${MARGEN.izq - 6}" y="${num(y(m) + 4)}" font-size="11" text-anchor="end" fill="#555">${etiqueta(m)}</text>`);
  }
  const ordenados = [...variable].sort((a, b) => a.hora.getTime() - b.hora.getTime());
  // Banda mín–máx: un tramo continuo por cada racha de horas consecutivas
  const rachas: PuntoHora[][] = [];
  for (const p of ordenados) {
    const ult = rachas[rachas.length - 1];
    if (ult && p.hora.getTime() - ult[ult.length - 1].hora.getTime() <= 3_600_000 * 1.5) ult.push(p);
    else rachas.push([p]);
  }
  for (const r of rachas) {
    const cb = r.filter((p) => p.minimo != null && p.maximo != null);
    if (cb.length) {
      const arriba = cb.map((p) => `${num(x(p.hora.getTime()))},${num(y(p.maximo as number))}`);
      const abajo = cb.map((p) => `${num(x(p.hora.getTime()))},${num(y(p.minimo as number))}`).reverse();
      s.push(`<polygon class="banda" points="${[...arriba, ...abajo].join(' ')}" fill="#4e79a7" fill-opacity="0.25" stroke="#4e79a7" stroke-opacity="0.35" stroke-width="0.5"/>`);
    }
    const cp = r.filter((p) => p.promedio != null);
    if (cp.length === 1) {
      s.push(`<circle cx="${num(x(cp[0].hora.getTime()))}" cy="${num(y(cp[0].promedio as number))}" r="1.5" fill="#1f3b5c"/>`);
    } else if (cp.length > 1) {
      s.push(`<polyline class="promedio" points="${cp.map((p) => `${num(x(p.hora.getTime()))},${num(y(p.promedio as number))}`).join(' ')}" fill="none" stroke="#1f3b5c" stroke-width="1.2"/>`);
    }
  }
  if (!valores.length) s.push(`<text x="${MARGEN.izq + ancho / 2}" y="${y0 + ALTO_PANEL / 2}" font-size="12" text-anchor="middle" fill="#888">Sin datos</text>`);
  s.push('</g>');
  return s.join('\n');
}

export function generarSvg(e: EntradaGrafica): string {
  const { inicio, fin, dias } = rangoMes(e.mes);
  const ancho = ANCHO - MARGEN.izq - MARGEN.der;
  const x = (t: number) => MARGEN.izq + ((Math.min(Math.max(t, inicio), fin) - inicio) / (fin - inicio)) * ancho;

  const porVariable = new Map<string, PuntoHora[]>();
  for (const p of e.puntos) {
    if (!porVariable.has(p.variable)) porVariable.set(p.variable, []);
    porVariable.get(p.variable)!.push(p);
  }
  const variables = [...porVariable.values()];
  const paneles = Math.max(variables.length, 1);
  const productos = [...new Set(e.tramos.map((t) => t.producto))];
  const alto = MARGEN.sup + paneles * (ALTO_PANEL + SEPARACION) + MARGEN.inf + 28 + Math.ceil((productos.length + 2) / 4) * 18;
  const bajoPaneles = MARGEN.sup + paneles * (ALTO_PANEL + SEPARACION) - SEPARACION;
  const t = titulo(e.mes, e.linea);

  const s: string[] = [];
  s.push(`<svg xmlns="http://www.w3.org/2000/svg" width="${ANCHO}" height="${alto}" viewBox="0 0 ${ANCHO} ${alto}" font-family="Arial, Helvetica, sans-serif">`);
  s.push(`<title>${escaparXml(t)}</title>`);
  s.push(`<rect width="${ANCHO}" height="${alto}" fill="#ffffff"/>`);
  s.push(`<text x="${MARGEN.izq}" y="26" font-size="20" font-weight="bold" fill="#111">${escaparXml(t)}</text>`);
  s.push(`<text x="${MARGEN.izq}" y="44" font-size="11" fill="#666">Banda: mínimo a máximo por hora · línea: promedio por hora · franjas: producto en producción · horas UTC</text>`);

  // Franjas de producción (detrás de los paneles, en toda la altura)
  s.push('<g class="franjas">');
  for (const tr of e.tramos) {
    const x1 = x(tr.desde.getTime());
    const x2 = x(tr.hasta.getTime());
    if (x2 <= x1) continue;
    const c = colorProducto(tr.producto, productos);
    s.push(
      `<rect x="${num(x1)}" y="${MARGEN.sup - 4}" width="${num(x2 - x1)}" height="${bajoPaneles - MARGEN.sup + 8}" fill="${c}" fill-opacity="0.14"><title>${escaparXml(`${tr.producto}${tr.formato ? ` · ${tr.formato}` : ''}${tr.lote ? ` · lote ${tr.lote}` : ''}`)}</title></rect>`,
    );
    if (x2 - x1 > 40) s.push(`<text x="${num(x1 + 3)}" y="${MARGEN.sup - 8}" font-size="10" fill="${c}">${escaparXml(tr.producto.slice(0, Math.max(3, Math.floor((x2 - x1) / 6))))}</text>`);
  }
  s.push('</g>');

  if (!variables.length) {
    s.push(`<text x="${ANCHO / 2}" y="${MARGEN.sup + ALTO_PANEL / 2}" font-size="14" text-anchor="middle" fill="#888">Sin datos en este mes</text>`);
  }
  variables.forEach((v, i) => s.push(panel(v, x, MARGEN.sup + i * (ALTO_PANEL + SEPARACION), ancho)));

  // Eje de días
  s.push('<g class="eje-dias">');
  for (let d = 1; d <= dias; d++) {
    const px = x(inicio + (d - 1) * 86_400_000);
    s.push(`<line x1="${num(px)}" x2="${num(px)}" y1="${bajoPaneles}" y2="${bajoPaneles + 4}" stroke="#666"/>`);
    s.push(`<text x="${num(px)}" y="${bajoPaneles + 16}" font-size="10" text-anchor="middle" fill="#444">${d}</text>`);
  }
  s.push(`<text x="${MARGEN.izq + ancho / 2}" y="${bajoPaneles + 30}" font-size="11" text-anchor="middle" fill="#666">Día del mes</text>`);
  s.push('</g>');

  // Leyenda
  const ly = bajoPaneles + 48;
  s.push('<g class="leyenda">');
  s.push(`<rect x="${MARGEN.izq}" y="${ly - 9}" width="14" height="10" fill="#4e79a7" fill-opacity="0.25" stroke="#4e79a7"/><text x="${MARGEN.izq + 20}" y="${ly}" font-size="11" fill="#333">Mínimo–máximo</text>`);
  s.push(`<line x1="${MARGEN.izq + 130}" x2="${MARGEN.izq + 144}" y1="${ly - 4}" y2="${ly - 4}" stroke="#1f3b5c" stroke-width="1.5"/><text x="${MARGEN.izq + 150}" y="${ly}" font-size="11" fill="#333">Promedio por hora</text>`);
  productos.forEach((p, i) => {
    const col = (i + 2) % 4;
    const fila = Math.floor((i + 2) / 4);
    const px = MARGEN.izq + col * 280;
    const py = ly + fila * 18;
    s.push(`<rect x="${px}" y="${py - 9}" width="14" height="10" fill="${colorProducto(p, productos)}" fill-opacity="0.4"/><text x="${px + 20}" y="${py}" font-size="11" fill="#333">${escaparXml(p)}</text>`);
  });
  s.push('</g>');
  s.push('</svg>');
  return s.join('\n');
}
