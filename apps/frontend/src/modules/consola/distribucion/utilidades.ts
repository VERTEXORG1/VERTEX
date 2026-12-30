import { exportarCsv } from '../formato';
import type { LineaPlanta } from '../planta.types';

/** Lista de cajas y puntos de toda la planta, en CSV */
export function exportarDistribucion(lineas: LineaPlanta[]) {
  const filas = lineas.flatMap((l) =>
    l.cajas
      .filter((c) => c.activa)
      .flatMap((c) =>
        (c.puntos.length ? c.puntos : [null]).map((t) => [
          `L${l.linea}`,
          c.caja,
          c.nodo ? (c.nodo.nombre ?? `NODO ${c.caja}`) : 'Sin nodo',
          t ? `P${t.punto}` : '',
          t?.inversor ? `${t.inversor.modelo} ${t.inversor.serie}` : '',
          t?.cero ?? '',
          t?.sonda ? t.sonda.rom : '',
        ]),
      ),
  );
  exportarCsv('distribucion-planta', ['Línea', 'Caja', 'Nodo', 'Punto', 'Inversor', 'CERO', 'Sonda'], filas);
}
