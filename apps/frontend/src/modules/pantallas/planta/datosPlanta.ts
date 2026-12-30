import type { ArbolData, ClaveBanco, TramoHistorialPunto } from '../../../contracts/arbol';
import type { Momento } from '../../../contracts/momento';
import type { EquipoArbol } from '../../dashboard/equipos.service';
import type { Caja, LineaPlanta } from '../../consola/planta.types';

/*
 * Adaptador de datos de la pestaña Planta: arma, con datos reales, las mismas estructuras que el boceto C3 usaba
 * como arreglos de ejemplo (LINEAS, CEROS, CAJA, BANCO, ALLC, NODOS).
 * Fuentes: /api/arbol (líneas, CEROS, estado, nodo, rssi, lote), /api/admin/distribucion (solo administrador:
 * cajas, puntos, inversor, sonda, nodo) y /api/equipos (punto de cada CERO cuando no hay distribución).
 * Todo número que la API no entrega queda en NaN y el dibujo lo muestra como «—».
 */

export type EstadoCeroP = 'marcha' | 'parado' | 'falla' | 'off' | 'sinsenal' | 'adv' | 'banco';

export interface CeroP {
  code: string;
  num: number;
  tipo: 'CERO';
  doble: boolean;
  v: 'A' | 'B';
  perfil: string;
  rol: string;
  estado: EstadoCeroP;
  linea: number | null;
  caja: string | null;
  puntos: number[];
  lugar: string;
  fuente: 'PUNTO' | 'UBICACION';
  temp: number;
  hz: number;
  amp: number;
  kwhMes: number;
  hMes: number;
  dC: number;
  planD: number;
  planH: number;
  hC: number;
  sonda: string;
  revisar: boolean;
  bancoEstado?: string;
  banco?: ClaveBanco;
}

export interface PuntoP {
  t: number;
  inv: { modelo: string; serie: string };
  cero: string | null;
  funcion: 'BOMBA' | 'IMPELLER' | 'ASPAS';
  huerf: boolean;
  /** CEROS que trabajaron en el punto en el periodo (solo si fueron más de uno; modo=periodo) */
  historial?: TramoHistorialPunto[];
}

export interface NodoP {
  code: string;
  rssi: number;
  rmin: number;
  fw: string | null;
  cola: number;
  estado: 'ok' | 'sin';
  reinicios: number;
  causa: string | null;
  mbErr: number;
  vRec: number;
  vEsp: number;
  paquetes: number;
}

export interface CajaP {
  code: string;
  linea: number;
  pos: number;
  /** Caja instalada (false: «posición libre») */
  activa: boolean;
  /** La caja envió datos en el período: al menos un CERO activo (anima el Wi-Fi, los pulsos y el motor) */
  enviando: boolean;
  puntos: PuntoP[];
  nodo: NodoP | null;
  /** Caja con sensor de piezas (es_sensor_piezas); false mientras el backend no lo entregue */
  sensor: boolean;
}

export interface LineaP {
  n: number;
  activa: boolean;
  lado: 1 | 2;
  cajas: number;
  lote: string | null;
  prod: string | null;
  fmt: string;
  ppm: number;
  cajasArr: CajaP[];
}

export interface DatosPlanta {
  LINEAS: LineaP[];
  CEROS: Record<string, CeroP>;
  CAJAS: CajaP[];
  CAJA: Record<string, CajaP>;
  BANCO: { 1: string[]; 2: string[]; disp: string[] };
  ALLC: CeroP[];
  NODOS: CajaP[];
  /** Cifras del boceto que la API aún no trae (se muestran «—») */
  pendientes: string[];
}

type CajaConSensor = Caja & { es_sensor_piezas?: boolean | number | null };
const posDe = (codigo: string): number => {
  const m = /-C(\d+)$/i.exec(codigo);
  return m ? Number(m[1]) : NaN;
};
const numDe = (codigo: string): number => Number(codigo.replace(/\D/g, '')) || 0;
const POSICIONES = 10;

export const BANCO_DE: Record<ClaveBanco, '1' | '2' | 'disp'> = { BANCO_1: '1', BANCO_2: '2', DISPONIBLES: 'disp' };

/**
 * `momentos`: GET /api/periodo/momento por línea. La línea está activa según su calendario, un CERO está en marcha si estuvo
 * activo en el período, y una caja envía datos si tiene al menos un CERO activo. Sin dato de una línea: apagada, sin envío.
 */
export function construirDatos(arbol: ArbolData, planta: LineaPlanta[] | null, equipos: EquipoArbol[] | null, momentos: Record<number, Momento> | null = null): DatosPlanta {
  const CEROS: Record<string, CeroP> = {};
  const CAJAS: CajaP[] = [];
  const CAJA: Record<string, CajaP> = {};
  const BANCO = { 1: [] as string[], 2: [] as string[], disp: [] as string[] };
  const puntoDe = (cod: string) => equipos?.find((e) => e.codigo === cod)?.punto ?? null;

  const LINEAS: LineaP[] = [];
  for (let n = 1; n <= 6; n++) {
    const la = arbol.lineas.find((l) => l.numero === n);
    const ceros = la?.ceros ?? [];
    const mom = momentos?.[n] ?? null;
    const activa = mom?.linea.activaPorCalendario === true;
    const activoDe = new Map((mom?.ceros ?? []).map((c) => [c.codigo, c.enMarchaAlCierre ?? c.activoEnPeriodo]));
    const enviaDe = new Map((mom?.cajas ?? []).map((k) => [k.codigo, k.activaEnPeriodo]));
    const L: LineaP = {
      n, activa, lado: n === 3 || n === 4 || n === 5 ? 2 : 1, cajas: 0,
      lote: mom?.lote?.codigo ?? null, prod: mom?.lote?.producto ?? null, fmt: '', ppm: NaN, cajasArr: [],
    };

    // Cajas conocidas: distribución (administrador) o, si no, las que citan los CEROS y los tramos del árbol
    const adm = planta?.find((p) => p.linea === n)?.cajas ?? [];
    const porPos = new Map<number, CajaP>();
    const nodoDeCaja = (cod: string, mac: string | null, nombre: string | null, fw: string | null): NodoP | null => {
      if (!mac && !nombre) return null;
      const rs = ceros.filter((c) => c.caja_codigo === cod && c.rssi != null).map((c) => c.rssi as number);
      return {
        code: nombre || (mac as string), rssi: rs.length ? rs[0] : NaN, rmin: NaN, fw, cola: NaN, estado: 'ok',
        reinicios: NaN, causa: null, mbErr: NaN, vRec: NaN, vEsp: NaN, paquetes: NaN,
      };
    };
    for (const c of adm) {
      const pos = c.posicion;
      const cj: CajaP = {
        code: c.caja, linea: n, pos, activa: c.activa, enviando: enviaDe.get(c.caja) === true, puntos: [],
        nodo: c.activa ? nodoDeCaja(c.caja, c.nodo?.mac ?? null, c.nodo?.nombre ?? null, c.nodo?.firmware_version ?? null) : null,
        sensor: (c as CajaConSensor).es_sensor_piezas === true || (c as CajaConSensor).es_sensor_piezas === 1,
      };
      const porPunto = new Map(c.puntos.map((t) => [t.punto, t]));
      for (let t = 1; t <= 2; t++) {
        const tm = porPunto.get(t);
        cj.puntos.push({ t, inv: { modelo: tm?.inversor?.modelo ?? '—', serie: tm?.inversor?.serie ?? '—' }, cero: tm?.cero ?? null, funcion: 'BOMBA', huerf: false });
      }
      porPos.set(pos, cj);
    }
    if (!adm.length) {
      const codigos = new Set<string>();
      for (const t of la?.tramos ?? []) if (t.caja_codigo) codigos.add(t.caja_codigo);
      for (const c of ceros) if (c.caja_codigo) codigos.add(c.caja_codigo);
      for (const cod of codigos) {
        const pos = posDe(cod);
        if (!(pos >= 1 && pos <= POSICIONES)) continue;
        const delC = ceros.find((c) => c.caja_codigo === cod && c.nodo_mac);
        const mac = delC?.nodo_mac ?? la?.tramos.find((t) => t.caja_codigo === cod)?.nodo_mac ?? null;
        const cj: CajaP = { code: cod, linea: n, pos, activa: true, enviando: enviaDe.get(cod) === true, puntos: [], nodo: nodoDeCaja(cod, mac, null, null), sensor: false };
        const suyos = ceros.filter((c) => c.caja_codigo === cod);
        const libres = [1, 2].filter((t) => !suyos.some((c) => puntoDe(c.codigo) === t));
        const asig = new Map<number, string>();
        suyos.forEach((c) => {
          const t = puntoDe(c.codigo);
          const u = t === 1 || t === 2 ? t : (libres.shift() ?? 2);
          asig.set(u, c.codigo);
        });
        for (let t = 1; t <= 2; t++) cj.puntos.push({ t, inv: { modelo: '—', serie: '—' }, cero: asig.get(t) ?? null, funcion: 'BOMBA', huerf: false });
        porPos.set(pos, cj);
      }
    }
    for (let k = 1; k <= POSICIONES; k++) {
      const cj = porPos.get(k) ?? { code: `L${n}-C${String(k).padStart(2, '0')}`, linea: n, pos: k, activa: false, enviando: false, puntos: [], nodo: null, sensor: false };
      // Caja activa sin nodo: el dibujo la muestra «sin señal»
      if (cj.activa && !cj.nodo) cj.nodo = { code: '—', rssi: NaN, rmin: NaN, fw: null, cola: NaN, estado: 'sin', reinicios: NaN, causa: null, mbErr: NaN, vRec: NaN, vEsp: NaN, paquetes: NaN };
      L.cajasArr.push(cj);
      CAJAS.push(cj);
      CAJA[cj.code] = cj;
    }
    L.cajas = L.cajasArr.filter((c) => c.activa).length;
    for (const h of la?.cajas_historial ?? []) {
      for (const p of h.puntos) {
        const tm = CAJA[h.caja_codigo]?.puntos.find((t) => t.t === p.posicion_en_caja);
        if (tm && p.historial.length > 1) tm.historial = [...p.historial].sort((a, b) => a.desde.localeCompare(b.desde));
      }
    }

    // CEROS de la línea
    for (const c of ceros) {
      const cj = c.caja_codigo ? CAJA[c.caja_codigo] : null;
      const puntos = cj ? cj.puntos.filter((t) => t.cero === c.codigo).map((t) => t.t) : [];
      const doble = c.motores != null ? c.motores === 2 : puntos.length === 2;
      const sondaTm = planta?.find((p) => p.linea === n)?.cajas.flatMap((x) => x.puntos).find((t) => t.cero === c.codigo && t.sonda)?.sonda;
      CEROS[c.codigo] = {
        code: c.codigo, num: numDe(c.codigo), tipo: 'CERO', doble, v: doble ? 'A' : 'B', perfil: doble ? 'A · doble' : 'B · simple', rol: '—',
        estado: activoDe.get(c.codigo) === true ? 'marcha' : !activa ? 'off' : 'parado', linea: n, caja: c.caja_codigo, puntos, lugar: `Línea ${n}`, fuente: 'PUNTO',
        temp: NaN, hz: NaN, amp: NaN, kwhMes: NaN, hMes: NaN, dC: NaN, planD: NaN, planH: NaN, hC: NaN,
        sonda: sondaTm ? sondaTm.alias || sondaTm.rom : '—', revisar: false,
      };
      if (cj && puntos.length === 2) { cj.puntos[0].funcion = 'IMPELLER'; cj.puntos[1].funcion = 'ASPAS'; }
    }
    LINEAS.push(L);
  }

  // Fuera de línea
  for (const f of arbol.fuera) {
    const k = BANCO_DE[f.clave];
    for (const c of f.ceros) {
      CEROS[c.codigo] = {
        code: c.codigo, num: numDe(c.codigo), tipo: 'CERO', doble: c.motores === 2, v: c.motores === 2 ? 'A' : 'B', perfil: '—', rol: '—', estado: 'banco', linea: null, caja: null, puntos: [],
        lugar: f.nombre, fuente: 'UBICACION', temp: NaN, hz: NaN, amp: NaN, kwhMes: NaN, hMes: NaN, dC: NaN, planD: NaN, planH: NaN, hC: NaN,
        sonda: '—', revisar: false, bancoEstado: k === 'disp' ? 'Reparado' : 'En mantenimiento', banco: f.clave,
      };
      BANCO[k].push(c.codigo);
    }
  }

  const ALLC = Object.values(CEROS).sort((a, b) => a.num - b.num);
  const NODOS = CAJAS.filter((k) => k.activa);
  const pendientes = ['Paquetes recibidos hoy', 'Temperatura, frecuencia y corriente del motor', 'Horas desde mantenimiento y día SAP', 'Energía del mes', 'Formato y piezas/min del lote', 'RSSI mínimo, reinicios, errores Modbus y cola del nodo'];
  if (!planta) pendientes.push('Inversor y sonda por punto (solo administrador)');
  if (!planta || !planta.some((l) => l.cajas.some((c) => (c as CajaConSensor).es_sensor_piezas !== undefined))) pendientes.push('Sensor de piezas por caja (es_sensor_piezas)');
  return { LINEAS, CEROS, CAJAS, CAJA, BANCO, ALLC, NODOS, pendientes };
}
