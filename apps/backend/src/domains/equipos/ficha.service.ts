import { ErrorPeriodo, resolverPeriodo } from '../periodo/periodo.service';
import * as repo from './ficha.repository';
import { cicloDeCero } from '../mantenimiento/mantenimiento.service';
import type { FilaMotor, FilaSonda, FilaPunto } from './ficha.repository';

/** Sin periodo: ultimas 24 h (el tope de dias y desde/hasta juntos los valida resolverPeriodo). */
export const VENTANA_FICHA_H = 24;
/** Maximo de puntos de la serie; si el periodo trae mas ventanas de 5 min, se agrega por hora. */
export const MAX_PUNTOS_SERIE = 2016;
const VENTANA_MS = 5 * 60_000;

const redondear = (v: number | null | undefined, dec: number): number | null =>
  v === null || v === undefined || Number.isNaN(Number(v)) ? null : Math.round(Number(v) * 10 ** dec) / 10 ** dec;
const iso = (d: Date | null | undefined) => (d ? d.toISOString() : null);
const bool = (v: boolean | number | null | undefined) => (v === null || v === undefined ? null : !!v);

export function resolverPeriodoFicha(entrada: { desde?: unknown; hasta?: unknown }, ahora: Date) {
  const sin = (v: unknown) => v === undefined || v === '';
  if (sin(entrada.desde) && sin(entrada.hasta)) {
    return { desde: new Date(ahora.getTime() - VENTANA_FICHA_H * 3_600_000), hasta: ahora };
  }
  const { desde, hasta } = resolverPeriodo(entrada, ahora);
  return { desde, hasta };
}

/** Resumen de la placa como texto (la tabla Motores no tiene un campo «placa»); null si no hay ningun dato. */
export function textoPlaca(m: FilaMotor): string | null {
  const partes = [
    m.potencia_kw != null ? `${Number(m.potencia_kw)} kW` : null,
    m.corriente_nominal_a != null ? `${Number(m.corriente_nominal_a)} A` : null,
    m.voltaje_nominal_v != null ? `${Number(m.voltaje_nominal_v)} V` : null,
    m.frecuencia_nominal_hz != null ? `${Number(m.frecuencia_nominal_hz)} Hz` : null,
    m.rpm_nominal != null ? `${Number(m.rpm_nominal)} rpm` : null,
  ].filter((p): p is string => p !== null);
  return partes.length ? partes.join(' · ') : null;
}

/** Punto (inversor) del motor: por motor_id; si no, por funcion; si la fila no nombra motor y hay un solo motor, esa. */
function puntoDe(m: FilaMotor, puntos: FilaPunto[], totalMotores: number): FilaPunto | null {
  return (
    puntos.find((t) => t.motor_id !== null && t.motor_id === m.motor_id) ??
    puntos.find((t) => !t.motor_id && t.funcion_motor_id === m.funcion_motor_id) ??
    (totalMotores === 1 ? (puntos.find((t) => !t.motor_id) ?? null) : null)
  );
}

function sondaDe(m: FilaMotor, sondas: FilaSonda[], totalMotores: number): FilaSonda | null {
  return sondas.find((s) => s.funcion_motor_id === m.funcion_motor_id) ?? (totalMotores === 1 ? (sondas[0] ?? null) : null);
}

export async function leerFicha(ref: string, entrada: { desde?: unknown; hasta?: unknown }, ahora: Date = new Date()) {
  const clave = ref.trim();
  if (!clave || clave.length > 40) throw new ErrorPeriodo(404, 'CERO no encontrado.');
  const { desde, hasta } = resolverPeriodoFicha(entrada, ahora);

  const cero = await repo.buscarCero(clave);
  if (!cero) throw new ErrorPeriodo(404, 'CERO no encontrado.');

  const porHora = (hasta.getTime() - desde.getTime()) / VENTANA_MS > MAX_PUNTOS_SERIE;
  const [d, ciclo] = await Promise.all([repo.leerFicha(cero, desde, hasta, porHora), cicloDeCero(cero.equipo_num, hasta, ahora)]);

  const motores = d.motores.map((m) => {
    const sonda = sondaDe(m, d.sondas, d.motores.length);
    const punto = puntoDe(m, d.puntos, d.motores.length);
    return {
      funcion: m.funcion,
      motorId: m.motor_id,
      serie: m.codigo, // Motores no tiene columna de serie: se usa su codigo
      modelo: m.modelo,
      marca: m.marca ?? m.fabricante,
      placa: textoPlaca(m),
      placaVerificada: bool(m.placa_verificada),
      desde: iso(m.desde),
      sonda: sonda ? { codigo: sonda.alias ?? sonda.rom, desde: iso(sonda.desde) } : null,
      punto: punto
        ? {
            cajaCodigo: punto.caja_codigo,
            inversorNum: punto.inversor_num,
            punto: punto.punto,
            inversor: punto.inversor_modelo || punto.inversor_serie ? { modelo: punto.inversor_modelo, serie: punto.inversor_serie } : null,
            desde: iso(punto.desde),
          }
        : null,
    };
  });

  const conexion = d.puntos.find((t) => t.caja_codigo) ?? null;
  const lugarVigente =
    d.lugarVigente?.lugar || conexion
      ? {
          lugar: d.lugarVigente?.lugar ?? conexion?.caja_codigo ?? null,
          sistema: conexion?.sistema_codigo ?? null,
          cajaCodigo: conexion?.caja_codigo ?? null,
          desde: iso(d.lugarVigente?.desde ?? conexion?.desde ?? null),
        }
      : null;

  const s = d.senales;
  const hayLecturas = !!s && (s.ventanas ?? 0) > 0;
  const senales = {
    frecuenciaHz: hayLecturas ? redondear(s.frec_hz, 2) : null,
    corrienteA: hayLecturas ? redondear(s.corr_a, 2) : null,
    potenciaKw: hayLecturas ? redondear(s.pot_kw, 3) : null,
    temperaturaC: hayLecturas ? redondear(s.temp_c, 1) : null,
    busDcV: hayLecturas ? redondear(s.bus_v, 0) : null,
    energiaKwh: hayLecturas && s.energia_wh != null ? redondear(Number(s.energia_wh) / 1000, 3) : null,
    horasMarcha: hayLecturas ? redondear(Number(s.seg_marcha ?? 0) / 3600, 2) : null,
    ultimaLectura: hayLecturas ? iso(s.ultima_llegada) : null,
  };

  // Nombre del motor: la funcion de su punto vigente (si el CERO ya cambió de caja, «Motor n» por orden de inversor)
  const nombreMotor = (inversorNum: number, i: number, total: number) =>
    motores.find((m) => m.punto?.inversorNum === inversorNum)?.funcion ?? (total > 1 ? `Motor ${i + 1}` : 'Motor');

  // Última lectura por motor
  const ultimas = (d.ultimas ?? []).map((u, i, todas) => ({
    motor: nombreMotor(u.inversor_num, i, todas.length),
    inversorNum: u.inversor_num,
    instante: iso(u.instante),
    enMarcha: (u.seg_marcha ?? 0) > 0,
    frecuenciaHz: redondear(u.frec_hz, 2),
    corrienteA: redondear(u.corr_a, 2),
    potenciaKw: redondear(u.pot_kw, 3),
    temperaturaC: redondear(u.temp_c, 1),
  }));

  const serie = d.serie.map((p) => ({
    t: p.t.toISOString(),
    frecuenciaHz: redondear(p.frec_hz, 2),
    corrienteA: redondear(p.corr_a, 2),
    potenciaKw: redondear(p.pot_kw, 3),
    temperaturaC: redondear(p.temp_c, 1),
    segMarcha: p.seg_marcha ?? 0,
  }));

  // Serie por motor (orden por inversor, como `ultimas`); si el motor ya sale en `ultimas`, se reutiliza su nombre
  const porMotor = new Map<number, typeof d.serie>();
  for (const p of d.serieMotor ?? []) (porMotor.get(p.inversor_num) ?? porMotor.set(p.inversor_num, []).get(p.inversor_num)!).push(p);
  const nombreUltima = new Map(ultimas.map((u) => [u.inversorNum, u.motor]));
  const seriesMotor = [...porMotor.entries()]
    .sort((a, b) => a[0] - b[0])
    .map(([inversorNum, pts], i, todas) => ({
      motor: nombreUltima.get(inversorNum) ?? nombreMotor(inversorNum, i, todas.length),
      puntos: pts.map((p) => ({
        t: p.t.toISOString(),
        frecuenciaHz: redondear(p.frec_hz, 2),
        corrienteA: redondear(p.corr_a, 2),
        potenciaKw: redondear(p.pot_kw, 3),
        temperaturaC: redondear(p.temp_c, 1),
        segMarcha: p.seg_marcha ?? 0,
      })),
    }));

  const mant = d.mantenimiento;
  const mantenimiento = {
    plan: mant && (mant.cada_horas != null || mant.cada_dias != null) ? { horasPlan: mant.cada_horas ?? null, diasPlan: mant.cada_dias ?? null } : null,
    ultimaOrden: d.ultimaOrden ? { codigo: d.ultimaOrden.codigo, fecha: iso(d.ultimaOrden.fecha), tipo: d.ultimaOrden.tipo } : null,
    // al corte `hasta` (sin pasar de ahora), con el mismo criterio que la pantalla de Mantenimiento
    horasDesdeMant: redondear(ciclo.horasCiclo, 2),
    diasCiclo: ciclo.diasCiclo,
  };

  return {
    cero: {
      equipoNum: cero.equipo_num,
      codigo: cero.codigo,
      tienePostdata: bool(cero.tiene_postdata),
      rol: d.rol,
    },
    motores,
    baliza: d.baliza
      ? { mac: d.baliza.mac, codigo: d.baliza.mac, desde: iso(d.baliza.desde), pila: d.baliza.pila_pct ?? null, ultimaVez: iso(d.baliza.ultima_senal) }
      : null,
    lugar: {
      vigente: lugarVigente,
      historial: d.lugarHistorial.map((l) => ({ lugar: l.lugar, desde: iso(l.desde), hasta: iso(l.hasta) })),
    },
    sondaHistorial: (d.sondaHistorial ?? []).map((s) => ({ motor: s.funcion, numero: s.rom, desde: iso(s.desde), hasta: iso(s.hasta) })),
    puntoHistorial: d.puntoHistorial.map((t) => ({ cajaCodigo: t.caja_codigo, inversorNum: t.inversor_num, punto: t.punto, desde: iso(t.desde), hasta: iso(t.hasta) })),
    senales,
    ultimas,
    serie,
    seriesMotor,
    mantenimiento,
    ultimaMarcha: iso(d.ultimaMarcha),
    // horas del componente: sin columna de horas acumuladas en la base, queda null
    componentes: d.componentes.map((c) => ({ tipo: c.tipo, serie: c.serie, desde: iso(c.desde), horas: null as number | null })),
  };
}
