/*
 * De las filas de gas.leer_datos_calculo a lo que entiende el motor. Puro: sin base ni reloj.
 * La base ya entrega solo filas vigentes, así que nunca se generan eventos «corrige».
 */

export type Fila = Record<string, unknown>;

export const TANQUES = ['T2', 'T3', 'T4', 'T5'] as const; // T1 y las bombas no entran en el cálculo
const CISTERNA = 'GLP-CIS';

export interface Filas {
  lecturas: Fila[];
  estados: Fila[];
  descargues: Fila[];
}

export interface Lectura {
  t: number;
  /** del operario o «solo compara»: nunca es base */
  operario: boolean;
  estimado: boolean;
  /** { T2: [izquierdo, derecho, psi] } */
  real: Record<string, [number | null, number | null, number | null]>;
  mag: Record<string, number>;
  temp: Record<string, number>;
}

export interface Cisterna {
  tipo: 'cisterna';
  cuando: string;
  nivel: number;
  psi?: number;
  galones?: number;
  propano?: number;
  t5?: number;
  otros?: string[];
  termina?: boolean;
}

/** Descargue anotado sin lecturas de la cisterna: en la página es «llegó la cisterna» */
export interface Descargue {
  inicio: number;
  fin: number | null;
  propano: number | null;
}

export interface Gasto {
  porcentaje: number | null;
  consumo: number | null;
}

export interface Bomba {
  de: string;
  a: string;
  gal: number | null;
}

/** Lo anotado que está vigente en un instante */
export interface Estado {
  consumen: string[];
  recirculan: string[];
  /** tanques que reciben líquido de T5 */
  deT5: string[];
  /** gal/h anotados de esas entradas; la que no está, Normal */
  galT5: Record<string, number>;
  /** bombas entre tanques; sin `gal`, el caudal de fábrica del motor */
  bombas: Bomba[];
  /** T2 a T4 que reciben de la cisterna */
  deCisterna: string[];
  t5DeCisterna: boolean;
  /** equipos encendidos, por nombre; el que no está, apagado */
  equipos: Record<string, Gasto>;
}

const ms = (v: unknown): number => (v instanceof Date ? v.getTime() : Date.parse(String(v)));
const msONull = (v: unknown): number | null => (v == null ? null : ms(v));
const num = (v: unknown): number | null => (v == null ? null : Number(v));
const iso = (t: number) => new Date(t).toISOString();

export function tanqueDe(codigo: unknown): string | null {
  const t = /^GLP-(T\d)$/.exec(String(codigo))?.[1];
  return t && (TANQUES as readonly string[]).includes(t) ? t : null;
}

const NOMBRES: Record<string, string> = { ATOM: 'Atomizador', HORNO: 'Horno', SECADERO: 'Secadero' };
export function equipoDe(codigo: unknown): string | null {
  const m = /^(ATOM|HORNO|SECADERO)-(\d+)$/.exec(String(codigo));
  return m ? `${NOMBRES[m[1]]} ${m[2]}` : null;
}

export function estadoEn(estados: Fila[], t: number): Estado {
  const vigentes = estados.filter((f) => ms(f.inicio) <= t && (f.fin == null || ms(f.fin) > t));
  const consumen = new Set<string>();
  const recirculan = new Set<string>();
  const deT5 = new Set<string>();
  const deCisterna = new Set<string>();
  const equipos: Record<string, Gasto> = {};
  const galT5: Record<string, number> = {};
  const bombas: Bomba[] = [];
  for (const f of vigentes) {
    const tanque = tanqueDe(f.equipo_codigo);
    const equipo = equipoDe(f.equipo_codigo);
    const estado = Number(f.estado);
    if (equipo && estado === 1) equipos[equipo] = { porcentaje: num(f.porcentaje), consumo: num(f.consumo_m3h) };
    if (!tanque) continue;
    if (estado === 1) consumen.add(tanque);
    if (estado !== 3) continue;
    if (f.tipo_evento === 'RECIRCULA') recirculan.add(tanque);
    if (f.tipo_evento === 'RECIBE_LIQUIDO') {
      const gal = num(f.caudal_gal_h);
      const origen = tanqueDe(f.contraparte_codigo);
      if (origen === 'T5') {
        deT5.add(tanque);
        if (gal !== null) galT5[tanque] = gal;
      } else if (origen && origen !== tanque && tanque !== 'T5') bombas.push({ de: origen, a: tanque, gal });
      if (f.contraparte_codigo === CISTERNA) deCisterna.add(tanque);
    }
  }
  const orden = (s: Set<string>) => TANQUES.filter((id) => s.has(id)) as string[];
  return {
    consumen: orden(consumen),
    recirculan: orden(recirculan),
    deT5: orden(deT5),
    deCisterna: orden(deCisterna).filter((id) => id !== 'T5'),
    t5DeCisterna: deCisterna.has('T5'),
    galT5,
    bombas,
    equipos,
  };
}

/** Estado de un equipo como lo guarda el motor; `m3`: su consumo a plena marcha en el motor */
export function marchaDe(g: Gasto | undefined, m3: number): { estado: string; pct?: number } {
  if (!g) return { estado: 'apagado' };
  const real = (g.consumo ?? m3) * ((g.porcentaje ?? 100) / 100);
  return Math.abs(real - m3) < 1 ? { estado: 'encendido' } : { estado: 'reducido', pct: (real / m3) * 100 };
}

/** Instantes en que empieza o termina un tramo */
export function cambios(estados: Fila[]): number[] {
  const t = estados.flatMap((f) => [ms(f.inicio), msONull(f.fin)]).filter((x): x is number => x !== null);
  return [...new Set(t)].sort((a, b) => a - b);
}

/** Lo que cambió entre dos estados, en los eventos de la página (sin id) */
export function eventos(antes: Estado, ahora: Estado, t: number, m3: Record<string, number>): Fila[] {
  const cuando = iso(t);
  const L: Fila[] = [];
  const distinto = (a: string[], b: string[]) => a.join() !== b.join();
  for (const [equipo, pleno] of Object.entries(m3)) {
    const a = marchaDe(antes.equipos[equipo], pleno);
    const b = marchaDe(ahora.equipos[equipo], pleno);
    if (a.estado !== b.estado || a.pct !== b.pct) L.push({ tipo: 'equipo', cuando, equipo, ...b });
  }
  if (distinto(antes.consumen, ahora.consumen)) L.push({ tipo: 'vapor', cuando, a: ahora.consumen });
  // Lo que llega de la cisterna también es un pase; si T5 no recibe, su lectura lleva además `otros`
  const pase = (e: Estado) => [...e.deT5, ...e.deCisterna.filter((id) => !e.deT5.includes(id))];
  // Lo guardado de un cálculo anterior puede no traer `bombas` ni `galT5`
  const bombasAntes = antes.bombas ?? [];
  const galAntes = antes.galT5 ?? {};
  const misma = (L: Bomba[], b: Bomba) => L.find((x) => x.de === b.de && x.a === b.a);
  const aNormal = (id: string) => galAntes[id] !== undefined && ahora.deT5.includes(id) && ahora.galT5[id] === undefined;
  // El `cierre` del motor cierra todas las entradas del tanque: lo que siga abierto se emite otra vez
  const cierra = [...new Set([
    ...pase(antes).filter((id) => !pase(ahora).includes(id) || aNormal(id)),
    ...bombasAntes.filter((b) => !misma(ahora.bombas, b)).map((b) => b.a),
  ])];
  if (cierra.length) L.push({ tipo: 'cierre', cuando, a: cierra });
  const abre = pase(ahora).filter((id) => !pase(antes).includes(id) || cierra.includes(id) || (ahora.galT5[id] !== undefined && ahora.galT5[id] !== galAntes[id]));
  const deCis = abre.filter((id) => !ahora.deT5.includes(id));
  const deT5 = abre.filter((id) => ahora.deT5.includes(id));
  const galDe = (pares: [string, number | null | undefined][]) => {
    const con = pares.filter(([, v]) => v != null);
    return con.length ? { gal: Object.fromEntries(con) } : {};
  };
  if (deT5.length) L.push({ tipo: 'pase', cuando, a: deT5, ...galDe(deT5.map((id) => [id, ahora.galT5[id]])) });
  if (deCis.length) L.push({ tipo: 'pase', cuando, a: deCis, desde: 'cisterna' });
  const bombea = ahora.bombas.filter((b) => cierra.includes(b.a) || misma(bombasAntes, b)?.gal !== b.gal);
  for (const de of new Set(bombea.map((b) => b.de))) {
    const suyas = bombea.filter((b) => b.de === de);
    L.push({ tipo: 'pase', cuando, a: suyas.map((b) => b.a), desde: de, ...galDe(suyas.map((b) => [b.a, b.gal])) });
  }
  // Al final: con un pase abierto el motor no recircula y olvidaría lo indicado antes de cerrarlo
  if (distinto(antes.recirculan, ahora.recirculan)) L.push({ tipo: 'recircula', cuando, a: ahora.recirculan });
  return L;
}

/** Junta en una sola lectura las filas de los tanques del mismo instante (las del operario van aparte) */
export function lecturas(filas: Fila[]): Lectura[] {
  const grupos = new Map<string, Lectura>();
  const conCisterna = new Set(filas.filter((f) => f.equipo_codigo === CISTERNA).map((f) => ms(f.instante)));
  for (const f of filas) {
    const id = tanqueDe(f.equipo_codigo);
    if (!id) continue;
    const t = ms(f.instante);
    // T5 anotado solo para comparar junto a la cisterna va en la lectura de ella (`t5`)
    if (id === 'T5' && f.solo_compara && conCisterna.has(t)) continue;
    const operario = Boolean(f.del_operario) || Boolean(f.solo_compara);
    const clave = `${t}:${operario ? 1 : 0}`;
    const g = grupos.get(clave) ?? { t, operario, estimado: false, real: {}, mag: {}, temp: {} };
    grupos.set(clave, g);
    const antes = g.real[id] ?? [null, null, null];
    g.real[id] = [num(f.nivel_izq) ?? antes[0], num(f.nivel_der) ?? antes[1], num(f.presion_psi) ?? antes[2]];
    if (f.magnatel != null) g.mag[id] = Number(f.magnatel);
    if (f.temperatura_c != null) g.temp[id] = Number(f.temperatura_c);
    g.estimado ||= Boolean(f.estimado);
  }
  // La propia va antes que la del operario del mismo instante
  return [...grupos.values()].sort((a, b) => a.t - b.t || Number(a.operario) - Number(b.operario));
}

/** % de T5 leído en ese instante, si lo hay */
function t5En(f: Filas, t: number): { t5?: number } {
  const x = f.lecturas.find((y) => y.equipo_codigo === 'GLP-T5' && ms(y.instante) === t);
  const N = x ? [num(x.nivel_izq), num(x.nivel_der)].filter((v): v is number => v !== null) : [];
  return N.length ? { t5: N.reduce((s, v) => s + v, 0) / N.length } : {};
}

/** Fin de un descargue sin lectura de la cisterna a esa hora: quedó vacía (la base no admite anotar el nivel 0) */
export const finDeCisterna = (f: Filas, fin: number): Cisterna => ({ tipo: 'cisterna', cuando: iso(fin), nivel: 0, ...t5En(f, fin), termina: true });

/** Lecturas de la cisterna (con los datos de su descargue) y, aparte, los descargues que no las tienen */
export function cisternas(f: Filas): { cisternas: Cisterna[]; descargues: Descargue[] } {
  const filas = f.lecturas.filter((x) => x.equipo_codigo === CISTERNA && (x.nivel_izq ?? x.nivel_der) != null);
  const porInstante = new Map<number, Cisterna>();
  for (const x of filas) {
    const t = ms(x.instante);
    const e = estadoEn(f.estados, t);
    porInstante.set(t, {
      tipo: 'cisterna',
      cuando: iso(t),
      nivel: Number(x.nivel_izq ?? x.nivel_der),
      ...(x.presion_psi == null ? {} : { psi: Number(x.presion_psi) }),
      ...t5En(f, t),
      ...(!e.t5DeCisterna && e.deCisterna.length ? { otros: e.deCisterna } : {}),
    });
  }
  const sueltos: Descargue[] = [];
  for (const d of f.descargues) {
    const inicio = ms(d.inicio);
    const fin = msONull(d.fin);
    const suyas = [...porInstante.keys()].filter((t) => t >= inicio && (fin === null || t <= fin)).sort((a, b) => a - b);
    if (!suyas.length) {
      sueltos.push({ inicio, fin, propano: num(d.propano_pct) });
      continue;
    }
    const primera = porInstante.get(suyas[0])!;
    if (d.galones != null) primera.galones = Number(d.galones);
    if (d.propano_pct != null) primera.propano = Number(d.propano_pct);
    if (fin === null) continue;
    const ultima = porInstante.get(fin);
    if (ultima) ultima.termina = true;
    else porInstante.set(fin, finDeCisterna(f, fin));
  }
  return { cisternas: [...porInstante.entries()].sort((a, b) => a[0] - b[0]).map((x) => x[1]), descargues: sueltos };
}
