import { leerFilas, type FilaCero } from './arbol.repository';

/** Une las filas planas en el arbol del contrato: lineas 1..6 (20 tramos cada una) + fuera de linea */

const FUERA = [
  { clave: 'BANCO_1', nombre: 'Banco 1' },
  { clave: 'BANCO_2', nombre: 'Banco 2' },
  { clave: 'DISPONIBLES', nombre: 'Disponibles' },
] as const;

const iso = (d: Date | string | null) => (d == null ? null : new Date(d).toISOString());

function cero(f: FilaCero) {
  return {
    codigo: f.codigo,
    motores: f.motores == null ? null : Number(f.motores),
    caja_codigo: f.caja_codigo ?? null,
    nodo_mac: f.nodo_mac ?? null,
    estado: f.estado ?? null,
    lote: f.lote_codigo ? { codigo: f.lote_codigo, producto: f.lote_producto ?? null } : null,
    rssi: f.rssi ?? null,
    rssi_ts: iso(f.rssi_ts),
  };
}

export async function leerArbol(hasta: Date | null = null, desde: Date | null = null) {
  const ahora = new Date();
  const { lineas, tramos, ceros, datosHasta, apagadas, nodos } = await leerFilas(ahora, hasta, desde);
  return {
    actualizado: ahora.toISOString(),
    datosHasta: iso(datosHasta ?? null),
    lineas: [1, 2, 3, 4, 5, 6].map((n) => ({
      numero: n,
      nombre: lineas.find((l) => l.numero === n)?.nombre ?? `Línea ${n}`,
      apagada: (apagadas ?? []).includes(n),
      nodos: Number(nodos?.find((x) => x.linea === n)?.nodos ?? 0),
      nodosConSenal: Number(nodos?.find((x) => x.linea === n)?.con_senal ?? 0),
      ceros: ceros.filter((c) => c.lugar === `LINEA_${n}`).map(cero),
      tramos: Array.from({ length: 20 }, (_, i) => {
        const t = tramos.find((x) => x.linea === n && x.numero === i + 1);
        return {
          numero: i + 1,
          activo: t ? Boolean(t.activo) : false,
          caja_codigo: t?.caja_codigo ?? null,
          nodo_mac: t?.nodo_mac ?? null,
          equipo_codigo: t?.equipo_codigo ?? null,
        };
      }),
    })),
    fuera: FUERA.map((f) => ({ ...f, ceros: ceros.filter((c) => c.lugar === f.clave).map(cero) })),
  };
}
