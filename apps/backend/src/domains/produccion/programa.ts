/*
 * Texto pegado desde Excel (TSV) → filas del programa de producción.
 * No se sube ningún archivo (riesgo de malware): el usuario copia las filas en
 * Excel y las pega en la página. Aquí solo se parte en celdas; las reglas
 * (fechas, formato, línea, m², avisos) viven en sp_vx_produccion_programa_cargar_v2.
 */

export const MAX_FILAS = 500;

/** Una fila tal como se pegó; `fila` es el número de línea en el texto pegado (1 = primera) */
export interface FilaPegada {
  fila: number;
  producto: string;
  formato: string;
  linea: string;
  inicio: string;
  fin: string;
  m2: string;
}

/**
 * Parte texto TSV como lo copia Excel: tabuladores entre celdas, saltos de
 * línea entre filas y comillas dobles en las celdas que traen saltos o comillas.
 * Devuelve cada fila con su número de línea (las filas vacías se saltan).
 */
export function partirTsv(texto: string): { linea: number; celdas: string[] }[] {
  const filas: { linea: number; celdas: string[] }[] = [];
  let celdas: string[] = [];
  let celda = '';
  let linea = 1;
  let inicioFila = 1;
  let i = 0;
  const cerrarFila = () => {
    celdas.push(celda);
    if (celdas.some((c) => c.trim() !== '')) filas.push({ linea: inicioFila, celdas });
    celdas = [];
    celda = '';
  };
  while (i < texto.length) {
    const ch = texto[i];
    if (ch === '"' && celda === '') {
      // Celda entre comillas: "" es una comilla; puede traer saltos de línea
      i++;
      while (i < texto.length) {
        if (texto[i] === '"') {
          if (texto[i + 1] === '"') {
            celda += '"';
            i += 2;
            continue;
          }
          i++;
          break;
        }
        if (texto[i] === '\n') linea++;
        celda += texto[i++];
      }
      continue;
    }
    if (ch === '\t') {
      celdas.push(celda);
      celda = '';
    } else if (ch === '\r') {
      // se ignora (\r\n de Windows)
    } else if (ch === '\n') {
      cerrarFila();
      linea++;
      inicioFila = linea;
    } else {
      celda += ch;
    }
    i++;
  }
  cerrarFila();
  return filas;
}

const quitarTildes = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '');

/** ¿La fila es el encabezado del Excel? (primera celda "Producto") */
function esEncabezado(celdas: string[]): boolean {
  return /^producto\b/.test(quitarTildes(celdas[0] ?? '').trim().toLowerCase());
}

/**
 * Texto pegado → filas en el orden fijo de columnas: Producto, Formato, Línea,
 * Inicio programado, Fin programado, m² programados. Se salta el encabezado.
 */
export function filasDelTexto(texto: string): FilaPegada[] {
  const partes = partirTsv(texto);
  if (partes.length && esEncabezado(partes[0].celdas)) partes.shift();
  return partes.map(({ linea, celdas }) => {
    const c = (n: number) => (celdas[n] ?? '').replace(/\s+/g, ' ').trim().slice(0, 400);
    return { fila: linea, producto: c(0), formato: c(1), linea: c(2), inicio: c(3), fin: c(4), m2: c(5) };
  });
}
