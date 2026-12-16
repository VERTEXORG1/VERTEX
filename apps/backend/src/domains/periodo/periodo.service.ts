import * as repo from './periodo.repository';
import type { DatosMomento, FilaLote } from './periodo.repository';

/** Ventana de «ahora» cuando no se pide periodo: ultimos 15 min por llegada (3 ventanas de 5 min). */
export const VENTANA_AHORA_MIN = 15;
/** Tope del momento y de la ficha (dias), igual que series y resumen: Dashboard y Equipos miran varios meses. En local, 5,5 meses: ~0,6 s y ~1,5 s. */
export const MAX_DIAS = 366;

export class ErrorPeriodo extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export interface EntradaMomento {
  linea?: unknown;
  desde?: unknown;
  hasta?: unknown;
}

export function fechaIso(valor: unknown, nombre: string): Date | null {
  if (valor === undefined || valor === '') return null;
  if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}/.test(valor)) throw new ErrorPeriodo(400, `«${nombre}» debe ser una fecha ISO.`);
  // Sin zona explicita se toma como UTC (todo el sistema guarda UTC).
  const conZona = /(Z|[+-]\d{2}:?\d{2})$/.test(valor) || !valor.includes('T') ? valor : `${valor}Z`;
  const f = new Date(valor.includes('T') ? conZona : `${valor}T00:00:00Z`);
  if (Number.isNaN(f.getTime())) throw new ErrorPeriodo(400, `«${nombre}» no es una fecha válida.`);
  return f;
}

export function resolverPeriodo(entrada: EntradaMomento, ahora: Date) {
  const d = fechaIso(entrada.desde, 'desde');
  const h = fechaIso(entrada.hasta, 'hasta');
  if (!d && !h) return { desde: new Date(ahora.getTime() - VENTANA_AHORA_MIN * 60_000), hasta: ahora, esAhora: true };
  if (!d || !h) throw new ErrorPeriodo(400, 'Indique «desde» y «hasta» juntos, o ninguno para «ahora».');
  if (d >= h) throw new ErrorPeriodo(400, '«desde» debe ser anterior a «hasta».');
  if (h.getTime() - d.getTime() > MAX_DIAS * 86_400_000) throw new ErrorPeriodo(400, `El periodo no puede superar ${MAX_DIAS} días.`);
  return { desde: d, hasta: h, esAhora: false };
}

/**
 * Activa por calendario = hay operacion en algun momento del periodo. Sin filas = 24/7 activa (el calendario no se siembra).
 * Solo se considera apagada si filas no-ACTIVA (APAGADA_PROGRAMA / PARO_PROGRAMADO) cubren TODO el periodo.
 */
export function activaPorCalendario(filas: DatosMomento['calendario'], desde: Date, hasta: Date): boolean {
  const apagadas = filas
    .filter((f) => f.estado !== 'ACTIVA')
    .map((f) => [Math.max(f.desde.getTime(), desde.getTime()), Math.min(f.hasta ? f.hasta.getTime() : Infinity, hasta.getTime())])
    .filter(([a, b]) => b > a)
    .sort((x, y) => x[0] - y[0]);
  let cubierto = desde.getTime();
  for (const [a, b] of apagadas) {
    if (a > cubierto) break;
    cubierto = Math.max(cubierto, b);
  }
  return cubierto < hasta.getTime();
}

/** Lote de mayor solape con el periodo (fin NULL = abierto hasta el cierre del periodo). */
function elegirLote(lotes: FilaLote[], desde: Date, hasta: Date) {
  let mejor: { fila: FilaLote; solape: number } | null = null;
  for (const l of lotes) {
    const a = Math.max(l.inicio_real.getTime(), desde.getTime());
    const b = Math.min(l.fin_real ? l.fin_real.getTime() : hasta.getTime(), hasta.getTime());
    const solape = b - a;
    if (!mejor || solape > mejor.solape) mejor = { fila: l, solape };
  }
  return mejor?.fila ?? null;
}

const loteJson = (l: FilaLote) => ({
  codigo: l.codigo,
  producto: l.producto,
  inicio: l.inicio_real.toISOString(),
  fin: l.fin_real ? l.fin_real.toISOString() : null,
});

export async function leerMomento(entrada: EntradaMomento, ahora: Date = new Date()) {
  const ref = typeof entrada.linea === 'string' ? entrada.linea.trim() : '';
  if (!ref) throw new ErrorPeriodo(400, 'Indique la línea (?linea=<código o número>).');
  if (ref.length > 40) throw new ErrorPeriodo(400, 'Línea no válida.');
  const { desde, hasta, esAhora } = resolverPeriodo(entrada, ahora);

  const linea = await repo.buscarLinea(ref);
  if (!linea) throw new ErrorPeriodo(404, 'Línea no encontrada.');
  const datos = await repo.leerMomento(linea.sistema_id, desde, hasta);

  const loteMayor = elegirLote(datos.lotes, desde, hasta);
  const ceros = datos.ceros.map((c) => {
    const activo = (c.ventanas_marcha ?? 0) > 0;
    return {
      equipo_num: c.equipo_num,
      codigo: c.codigo,
      caja_num: c.caja_num,
      cajaCodigo: c.caja_codigo,
      activoEnPeriodo: activo,
      lote: activo && loteMayor ? loteJson(loteMayor) : null,
      horasEnMarcha: Math.round(((c.seg_marcha ?? 0) / 3600) * 100) / 100,
      ultimaLectura: c.ultima_llegada ? c.ultima_llegada.toISOString() : null,
    };
  });
  const cajas = datos.cajas.map((cj) => {
    const n = ceros.filter((c) => c.caja_num === cj.caja_num && c.activoEnPeriodo).length;
    return {
      caja_num: cj.caja_num,
      codigo: cj.codigo,
      orden: cj.posicion,
      esSensorPiezas: !!cj.es_sensor_piezas,
      activaEnPeriodo: n > 0,
      cerosActivos: n,
    };
  });

  return {
    periodo: { desde: desde.toISOString(), hasta: hasta.toISOString(), esAhora },
    linea: {
      sistema_id: linea.sistema_id,
      codigo: linea.codigo,
      activaPorCalendario: activaPorCalendario(datos.calendario, desde, hasta),
    },
    lote: loteMayor ? loteJson(loteMayor) : null,
    lotes: datos.lotes.map(loteJson),
    ceros,
    cajas,
  };
}
