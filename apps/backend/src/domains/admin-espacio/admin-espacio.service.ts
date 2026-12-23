import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp } from '../admin-planta/admin-planta.db';
import type { FilaCero, FilaLote } from './csv';
import { generarSvg, type PuntoHora, type TramoProduccion } from './grafica-svg';

/*
 * Retención y espacio en disco (F04, Etapa 5, V016). Las reglas viven en los
 * procedimientos; aquí solo se llaman, se pasa de snake_case a camelCase y se
 * arman la gráfica SVG y el CSV.
 */

type Fila = Record<string, unknown>;

export const LINEAS = [1, 2, 3, 4, 5, 6] as const;
export const MES = /^(\d{4})-(0[1-9]|1[0-2])$/;

const UN_DIA = 24 * 60 * 60 * 1000;
const HORAS_COLOMBIA = 5;

const aCamel = (k: string) => k.replace(/_([a-z0-9])/g, (_, c: string) => c.toUpperCase());

/** Fecha → texto ISO; el resto igual */
const valor = (v: unknown) => (v instanceof Date ? v.toISOString() : v);

/** mes (Date del día 1, o texto) → 'YYYY-MM' */
export function textoMes(v: unknown): string | null {
  if (v == null) return null;
  if (v instanceof Date) return v.toISOString().slice(0, 7);
  return String(v).slice(0, 7);
}

/** Fila snake_case → objeto camelCase (los campos `mes*` quedan como YYYY-MM) */
export function camel(f: Fila): Fila {
  const o: Fila = {};
  for (const [k, v] of Object.entries(f)) o[aCamel(k)] = k === 'mes' || k === 'ultima_compilacion' ? textoMes(v) : valor(v);
  return o;
}

/** 'YYYY-MM' → Date UTC del día 1 */
export const mesADate = (mes: string) => new Date(Date.UTC(Number(mes.slice(0, 4)), Number(mes.slice(5, 7)) - 1, 1));

/** Mes anterior al de `ahora`, en hora de Colombia (UTC−5) */
export function mesAnterior(ahora = new Date()): string {
  const c = new Date(ahora.getTime() - HORAS_COLOMBIA * 3_600_000);
  return new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth() - 1, 1)).toISOString().slice(0, 7);
}

export type GrupoEspacioCodigo = 'LECTURAS_INVERSOR' | 'LECTURAS_NODO' | 'CAMBIOS_PAROS' | 'RESUMENES' | 'OTRAS';

export interface GrupoEspacio {
  codigo: GrupoEspacioCodigo;
  nombre: string;
  mb: number;
  filas: number;
}

/** Grupos del boceto: tablas (con sus índices) que cuenta cada uno; «Otras» es el resto de la base */
const GRUPOS: { codigo: Exclude<GrupoEspacioCodigo, 'OTRAS'>; nombre: string; tablas: string[] }[] = [
  { codigo: 'LECTURAS_INVERSOR', nombre: 'LecturasInversor5min', tablas: ['red.LecturasInversor5Min'] },
  { codigo: 'LECTURAS_NODO', nombre: 'LecturasNodo5min', tablas: ['red.LecturasNodo5Min'] },
  { codigo: 'CAMBIOS_PAROS', nombre: 'CambiosEstado y Paros', tablas: ['bandeja.AvisosBandeja', 'bandeja.Paros'] },
  {
    codigo: 'RESUMENES',
    nombre: 'Resúmenes mensuales',
    tablas: ['planta.ResumenDiarioEquipo', 'planta.ResumenDiarioCaja', 'retencion.ArchivosMensuales', 'graficas.GraficasGuardadas'],
  },
];

const lista = (t: string[]) => t.map((x) => `'${x}'`).join(',');

/** Tamaño (MB de páginas usadas, con índices y LOB) y filas por tabla de la base actual; tablas fijas del código, sin entrada del usuario */
const SQL_TAMANO_TABLAS = `
  SELECT SCHEMA_NAME(t.schema_id) + '.' + t.name AS tabla,
         CAST(SUM(CASE WHEN p.index_id IN (0, 1) THEN p.rows ELSE 0 END) AS BIGINT) AS filas,
         CAST(SUM(a.used_pages) * 8 / 1024.0 AS DECIMAL(14, 1)) AS mb
  FROM sys.tables t
  JOIN sys.partitions p ON p.object_id = t.object_id
  JOIN sys.allocation_units a ON a.container_id = p.partition_id
  WHERE SCHEMA_NAME(t.schema_id) + '.' + t.name IN (${lista(GRUPOS.flatMap((g) => g.tablas))})
  GROUP BY t.schema_id, t.name`;

/** Tamaño por grupo de tablas; «Otras» = datos usados − suma de los demás grupos. Tablas ausentes cuentan 0 */
export async function gruposEspacio(datosUsadosMb: number): Promise<GrupoEspacio[]> {
  const filas = await ejecutarConsulta(SQL_TAMANO_TABLAS);
  const porTabla = new Map(filas.map((f) => [String(f.tabla), { mb: Number(f.mb ?? 0), filas: Number(f.filas ?? 0) }]));
  const grupos: GrupoEspacio[] = GRUPOS.map((g) => ({
    codigo: g.codigo,
    nombre: g.nombre,
    mb: Math.round(g.tablas.reduce((s, t) => s + (porTabla.get(t)?.mb ?? 0), 0) * 10) / 10,
    filas: g.tablas.reduce((s, t) => s + (porTabla.get(t)?.filas ?? 0), 0),
  }));
  const suma = grupos.reduce((s, g) => s + g.mb, 0);
  grupos.push({ codigo: 'OTRAS', nombre: 'Otras', mb: Math.max(0, Math.round((datosUsadosMb - suma) * 10) / 10), filas: 0 });
  return grupos;
}

/**
 * Espacio de la base (campos del procedimiento en camelCase) + `grupos` (MB por grupo de tablas) y
 * `limiteMb` = capacidadMb (10 240 = 10 GB, `limite` 'LIMITE_10GB'). El total frente al límite es datosUsadosMb / limiteMb.
 */
export async function obtenerEspacio() {
  const r = await ejecutarSp('retencion.obtener_espacio_disco', []);
  const base = camel(r.recordset[0] ?? {});
  const usados = Number(base.datosUsadosMb ?? 0);
  return { ...base, grupos: await gruposEspacio(usados), limiteMb: Number(base.capacidadMb ?? 10240) };
}

export interface CopiaCierre {
  destino: string;
  copiadoEn: string | null;
  verificadoEn: string | null;
  huellaOk: boolean | null;
  referencia: string | null;
  nota: string | null;
}

export interface ArchivoCierre {
  archivoId: number;
  linea: number | null;
  lineaCodigo: string | null;
  tipo: string;
  nombreArchivo: string;
  huellaHex: string;
  tamanoBytes: number;
  filas: number;
  generadoEn: string | null;
  copiasRequeridas: number;
  copiasVerificadas: number;
  destinosFaltantes: string[];
  copias: CopiaCierre[];
}

export interface CierreMes {
  mes: string;
  estado: string;
  archivadoEn: string | null;
  compiladoEn?: string | null;
  /** La restauración con diferencia 0 es requisito para archivar: ARCHIVADO/PURGADO = true; si no, false */
  restauracionOk: boolean;
  filasDetalle: number | null;
  archivos: ArchivoCierre[];
}

const iso = (v: unknown) => (v instanceof Date ? v.toISOString() : v == null ? null : String(v));

/** Un mes por fila (compilaciones) con sus archivos y el estado de cada copia (DRIVE, CORREO_1, CORREO_2, USB). Sin datos → [] */
export async function listarCierres(): Promise<CierreMes[]> {
  const [comp, arch] = await Promise.all([ejecutarSp('retencion.listar_compilaciones', []), ejecutarSp('retencion.listar_archivos_mensuales', [['mes', sql.Date, null], ['planta_num', sql.TinyInt, null]])]);
  const [archivos = [], copias = []] = arch.recordsets;
  const copiasDe = new Map<number, CopiaCierre[]>();
  for (const k of copias) {
    const id = Number(k.archivo_id);
    const l = copiasDe.get(id) ?? [];
    l.push({ destino: String(k.destino), copiadoEn: iso(k.copiado_en), verificadoEn: iso(k.verificado_en), huellaOk: k.huella_ok == null ? null : Boolean(k.huella_ok), referencia: txt(k.referencia), nota: txt(k.nota) });
    copiasDe.set(id, l);
  }
  const porMes = new Map<string, ArchivoCierre[]>();
  for (const a of archivos) {
    const mes = textoMes(a.mes) ?? '';
    const l = porMes.get(mes) ?? [];
    l.push({
      archivoId: Number(a.archivo_id),
      linea: num(a.linea),
      lineaCodigo: txt(a.linea_codigo),
      tipo: String(a.tipo),
      nombreArchivo: String(a.nombre_archivo),
      huellaHex: String(a.huella_hex ?? '').toLowerCase(),
      tamanoBytes: Number(a.tamano_bytes ?? 0),
      filas: Number(a.filas ?? 0),
      generadoEn: iso(a.generado_en),
      copiasRequeridas: Number(a.copias_requeridas ?? 0),
      copiasVerificadas: Number(a.copias_verificadas ?? 0),
      destinosFaltantes: String(a.destinos_faltantes ?? '').split(',').filter(Boolean),
      copias: copiasDe.get(Number(a.archivo_id)) ?? [],
    });
    porMes.set(mes, l);
  }
  return comp.recordset.map((c) => {
    const mes = textoMes(c.mes) ?? '';
    const estado = String(c.estado);
    return {
      mes,
      estado,
      archivadoEn: iso(c.archivado_en),
      compiladoEn: iso(c.compilado_utc),
      restauracionOk: estado === 'ARCHIVADO' || estado === 'PURGADO',
      filasDetalle: num(c.filas_detalle),
      archivos: porMes.get(mes) ?? [],
    };
  });
}

export async function guardarUmbral(actorId: string, umbralPct: number | null, motivo: string) {
  await ejecutarSp('retencion.guardar_umbral_purga', [
    ['umbral_pct', sql.Int, umbralPct],
    ['usuario_id', sql.UniqueIdentifier, actorId],
    ['motivo', sql.NVarChar(400), motivo],
  ]);
  return obtenerEspacio();
}

export async function listarCompilaciones() {
  const r = await ejecutarSp('retencion.listar_compilaciones', []);
  return r.recordset.map((f) => {
    const c = camel(f);
    const l = f.lineas_con_grafica;
    c.lineasConGrafica = typeof l === 'string' ? l.split(',').map((x) => Number(x.trim())).filter((n) => n >= 1 && n <= 6) : Array.isArray(l) ? l.map(Number) : [];
    return c;
  });
}

/** Cuántas gráficas tiene un mes, según lo que devuelva la lista (número, lista o texto «1,2,3») */
function cuantasGraficas(f: Fila): number {
  const g = f.graficas ?? f.lineas_con_grafica ?? f.n_graficas;
  if (Array.isArray(g)) return g.length;
  if (typeof g === 'number') return g;
  if (typeof g === 'string') return g.split(',').filter((x) => x.trim()).length;
  return 0;
}

const num = (v: unknown) => (v == null ? null : Number(v));
const fecha = (v: unknown) => (v instanceof Date ? v : new Date(String(v)));
const txt = (v: unknown) => (v == null ? null : String(v));

export interface DatosLinea {
  puntos: PuntoHora[];
  tramos: TramoProduccion[];
  filas: FilaCero[];
  lotes: FilaLote[];
}

/** retencion.obtener_datos_compilacion: (1) promedios por hora y variable, (2) tramos, (3) detalle por CERO y hora */
export async function datosLinea(mes: string, linea: number): Promise<DatosLinea> {
  const r = await ejecutarSp('retencion.obtener_datos_compilacion', [
    ['mes', sql.Date, mesADate(mes)],
    ['linea', sql.Int, linea],
  ]);
  const [horas = [], tramos = [], detalle = []] = r.recordsets;
  const variable = (f: Fila) => String(f.variable_codigo ?? f.variable ?? f.codigo ?? '');
  return {
    puntos: horas.map((f) => ({
      variable: variable(f),
      nombre: String(f.variable_nombre ?? f.nombre ?? variable(f)),
      unidad: String(f.unidad ?? ''),
      hora: fecha(f.hora),
      minimo: num(f.minimo),
      promedio: num(f.promedio),
      maximo: num(f.maximo),
    })),
    tramos: tramos.map((f) => ({
      producto: String(f.producto ?? ''),
      formato: txt(f.formato),
      lote: txt(f.lote ?? f.lote_codigo),
      desde: fecha(f.desde),
      hasta: fecha(f.hasta),
    })),
    filas: detalle.map((f) => ({
      cero: String(f.cero ?? f.cero_codigo ?? ''),
      variable: variable(f),
      hora: fecha(f.hora),
      minimo: num(f.minimo),
      promedio: num(f.promedio),
      maximo: num(f.maximo),
      muestras: num(f.muestras),
    })),
    lotes: tramos.map((f) => ({
      lote: txt(f.lote ?? f.lote_codigo),
      producto: String(f.producto ?? ''),
      formato: txt(f.formato),
      desde: fecha(f.desde),
      hasta: fecha(f.hasta),
    })),
  };
}

export async function graficaSvg(mes: string, linea: number): Promise<string> {
  const d = await datosLinea(mes, linea);
  return generarSvg({ mes, linea, puntos: d.puntos, tramos: d.tramos });
}

/** Genera y guarda la gráfica de cada línea 1–6; devuelve las que quedaron guardadas */
export async function generarGraficas(mes: string): Promise<number[]> {
  const hechas: number[] = [];
  for (const linea of LINEAS) {
    const svg = await graficaSvg(mes, linea);
    await ejecutarSp('graficas.guardar_grafica_mensual', [
      ['mes', sql.Date, mesADate(mes)],
      ['linea', sql.Int, linea],
      ['svg', sql.NVarChar(sql.MAX), svg],
    ]);
    hechas.push(linea);
  }
  return hechas;
}

/** Compila el mes (idempotente) y genera las 6 gráficas */
export async function compilarMes(mes: string) {
  const r = await ejecutarSp('retencion.compilar_mes', [['mes', sql.Date, mesADate(mes)]]);
  const graficas = await generarGraficas(mes);
  return { mes, resultado: r.recordset[0] ? camel(r.recordset[0]) : null, graficas };
}

export async function purgar() {
  const r = await ejecutarSp('retencion.ejecutar_purga', [
    ['lote_filas', sql.Int, 20000],
    ['forzar', sql.Bit, false],
  ]);
  return r.recordset[0] ? camel(r.recordset[0]) : null;
}

let enCurso = false;

/**
 * Tarea diaria: compila el mes anterior si falta (con sus 6 gráficas) y llama a la
 * purga, que se omite sola si el umbral es «nunca». Devuelve null si ya hay una en curso.
 */
export async function tareaDiaria(ahora = new Date()) {
  if (enCurso) return null;
  enCurso = true;
  try {
    const mes = mesAnterior(ahora);
    const fila = (await ejecutarSp('retencion.listar_compilaciones', [])).recordset.find((f) => textoMes(f.mes) === mes);
    let compilado = false;
    if (!fila) {
      await compilarMes(mes);
      compilado = true;
    } else if (cuantasGraficas(fila) < LINEAS.length) {
      await generarGraficas(mes);
    }
    const purga = await purgar();
    return { mes, compilado, purga };
  } finally {
    enCurso = false;
  }
}

/**
 * Temporizador del backend: una vuelta al arrancar y otra cada 24 h. Un fallo solo
 * se anota; la siguiente vuelta lo reintenta. Solo se llama desde main.ts (las
 * pruebas no lo arrancan) y `enCurso` evita dos vueltas a la vez.
 */
export function iniciarTareaDiaria(intervaloMs = UN_DIA): NodeJS.Timeout {
  const vuelta = async () => {
    try {
      const r = await tareaDiaria();
      if (r) console.log(`Retención: ${JSON.stringify(r)}`);
    } catch (err) {
      console.warn(`Retención: tarea diaria fallida (${err instanceof Error ? err.message : String(err)})`);
    }
  };
  void vuelta();
  const t = setInterval(vuelta, intervaloMs);
  t.unref();
  return t;
}
