import { leerFilas, leerHistorialPuntos, type FilaCero, type FilaHistorialPunto } from './arbol.repository';
import { ErrorPeriodo } from '../periodo/periodo.service';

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

export interface TramoHistorial {
  codigo: string;
  desde: string;
  hasta: string;
}
export interface CajaHistorial {
  caja_codigo: string;
  puntos: { posicion_en_caja: number; historial: TramoHistorial[] }[];
}

/** Agrupa por linea > caja > punto; une tramos contiguos del mismo CERO (p. ej. dos movimientos seguidos en el mismo punto). */
function agruparHistorial(filas: FilaHistorialPunto[]): Map<number, CajaHistorial[]> {
  const porLinea = new Map<number, CajaHistorial[]>();
  for (const f of filas) {
    const cajas = porLinea.get(Number(f.linea)) ?? [];
    porLinea.set(Number(f.linea), cajas);
    let caja = cajas.find((c) => c.caja_codigo === f.caja_codigo);
    if (!caja) cajas.push((caja = { caja_codigo: f.caja_codigo, puntos: [] }));
    let punto = caja.puntos.find((p) => p.posicion_en_caja === Number(f.posicion_en_caja));
    if (!punto) caja.puntos.push((punto = { posicion_en_caja: Number(f.posicion_en_caja), historial: [] }));
    const d = new Date(f.desde).toISOString();
    const h = new Date(f.hasta).toISOString();
    const ult = punto.historial[punto.historial.length - 1];
    if (ult && ult.codigo === f.codigo && d <= ult.hasta) {
      if (h > ult.hasta) ult.hasta = h;
    } else punto.historial.push({ codigo: f.codigo, desde: d, hasta: h });
  }
  for (const cajas of porLinea.values()) for (const c of cajas) for (const p of c.puntos) p.historial.sort((a, b) => a.desde.localeCompare(b.desde) || a.codigo.localeCompare(b.codigo));
  return porLinea;
}

export type ModoArbol = 'cierre' | 'periodo';

export function modoArbol(valor: unknown): ModoArbol {
  if (valor === undefined || valor === '' || valor === 'cierre') return 'cierre';
  if (valor === 'periodo') return 'periodo';
  throw new ErrorPeriodo(400, '«modo» debe ser «cierre» o «periodo».');
}

export async function leerArbol(hasta: Date | null = null, desde: Date | null = null, modo: ModoArbol = 'cierre') {
  if (modo === 'periodo' && (!desde || !hasta || desde.getTime() >= hasta.getTime())) {
    throw new ErrorPeriodo(400, 'El modo «periodo» exige «desde» y «hasta» (desde < hasta).');
  }
  const historial = modo === 'periodo' ? agruparHistorial(await leerHistorialPuntos(desde!, hasta!)) : null;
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
      ...(historial ? { cajas_historial: historial.get(n) ?? [] } : {}),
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
