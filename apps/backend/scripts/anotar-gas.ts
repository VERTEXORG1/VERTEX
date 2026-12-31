/* Guarda en VERTEX_DEMO lo dicho por el chat. Corre en el servidor: lo llama por SSH anotar.mjs de la página de GLP (eventos en JSON por stdin). Todo o nada; con --ensayo hace todo y lo deshace. */
import { createHash } from 'node:crypto';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import sql from 'mssql';
import * as calculo from '../src/domains/gas/calculo.repository';
import * as des from '../src/domains/gas/descargues.repository';
import * as est from '../src/domains/gas/estados.repository';
import * as lec from '../src/domains/gas/lecturas.repository';

export type Evento = Record<string, any>;
export interface Lectura { id: number; equipo: string; instante: number; nivelIzq: number | null; nivelDer: number | null; magnatel: number | null; presionPsi: number | null; temperaturaC: number | null; estimado: boolean; soloCompara: boolean; delOperario: boolean }
export interface Tramo { id: number; equipo: string; estado: number; inicio: number; fin: number | null; tipoEvento: string | null; contraparte: string | null; consumoM3h: number | null; porcentaje: number | null; caudalGalH: number | null; descargueId: number | null }
export interface Cisterna { id: number; inicio: number; fin: number | null; galones: number | null; propanoPct: number | null }
/** `porLeer`: horas de las lecturas de la misma orden, aunque aún no estén guardadas */
export interface Vigente { lecturas: Lectura[]; estados: Tramo[]; descargues: Cisterna[]; porLeer?: { instante: number; equipo: string }[] }
export type Llamada =
  | { que: 'lectura'; equipo: string; datos: lec.Medidas }
  | { que: 'corregirLectura'; id: number; datos: lec.Medidas }
  | { que: 'estado'; equipo: string; datos: est.Estado }
  | { que: 'corregirEstado'; id: number; datos: est.Estado }
  | { que: 'descargue'; datos: des.Descargue }
  | { que: 'corregirDescargue'; id: number; datos: des.Descargue };

/** Hora de Colombia, "2026-12-26T15:12" */
export const horaColombia = (s: string) => {
  const t = Date.parse(`${s}:00-05:00`);
  if (Number.isNaN(t)) throw new Error(`Hora mala: ${s}`);
  return t;
};

const ordenado = (v: unknown): unknown => Array.isArray(v) ? v.map(ordenado)
  : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => (a < b ? -1 : 1)).map(([k, x]) => [k, ordenado(x)])) : v;

/** UUID fijo por fila: contenido del evento (sin id, anotado ni m3), hora, equipo y operación */
export function claveDe(e: Evento, t: number, equipo: string, operacion: string): string {
  const { id, anotado, m3, ...contenido } = e;
  const h = createHash('sha256').update(JSON.stringify([ordenado(contenido), t, equipo, operacion])).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-5${h.slice(13, 16)}-a${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

const CISTERNA = 'GLP-CIS';
const TANQUES = ['T2', 'T3', 'T4'];
const codigo = (nombre: string) => {
  const m = /^(Atomizador|Horno|Secadero) (\d+)$/.exec(nombre);
  if (!m) throw new Error(`Equipo sin código en la base: ${nombre}`);
  return `${m[1] === 'Atomizador' ? 'ATOM' : m[1].toUpperCase()}-${m[2]}`;
};
const r1 = (v: number) => Math.round(v * 10) / 10;
const cubre = (x: { inicio: number; fin: number | null }, t: number) => x.inicio <= t && (x.fin === null || x.fin > t);
const estadoEn = (v: Vigente, equipo: string, t: number) => v.estados.find((x) => x.equipo === equipo && x.estado !== 3 && cubre(x, t));
const eventoEn = (v: Vigente, equipo: string, tipo: string, t: number) => v.estados.filter((x) => x.equipo === equipo && x.tipoEvento === tipo && cubre(x, t));
const CAMPOS = ['nivelIzq', 'nivelDer', 'magnatel', 'presionPsi', 'temperaturaC', 'estimado', 'soloCompara', 'delOperario'] as const;

/** La del motor de la página: gal/h de cada entrada de T5 según la apertura y cuántas quedan abiertas */
export type GalApertura = (apertura: 'normal' | 'minima', abiertas: number) => number;

/** Convierte un evento en llamadas, según lo vigente en la base. No escribe nada. */
export function llamadas(e: Evento, v: Vigente, galApertura?: GalApertura): Llamada[] {
  const L: Llamada[] = [];
  const base = horaColombia(e.cuando);
  const hayLectura = (t: number) => !!v.porLeer?.some((l) => l.instante === t) || v.lecturas.some((l) => l.instante === t);
  // un cambio a la hora de una lectura va un segundo después
  const despues = (t: number) => (hayLectura(t) ? t + 1000 : t);
  const t = despues(base);

  const lectura = (equipo: string, m: Partial<lec.Medidas>, previa?: Lectura) => {
    const datos: lec.Medidas = {
      instante: new Date(base), origen: 'CHAT', clave: claveDe(e, base, equipo, previa ? `corregir ${previa.id}` : 'lectura'),
      nivelIzq: null, nivelDer: null, magnatel: null, presionPsi: null, temperaturaC: null, estimado: false, soloCompara: false, delOperario: false, ...m,
    };
    if (v.lecturas.some((l) => l.equipo === equipo && l.instante === base && CAMPOS.every((c) => l[c] === datos[c]))) return;
    L.push(previa ? { que: 'corregirLectura', id: previa.id, datos } : { que: 'lectura', equipo, datos });
  };
  const nuevo = (equipo: string, estado: number, inicio: number, mas: Partial<est.Estado> = {}) =>
    L.push({ que: 'estado', equipo, datos: { estado, inicio: new Date(inicio), fin: null, tipoEvento: null, contraparte: null, consumoM3h: null, porcentaje: null, caudalGalH: null,
      clave: claveDe(e, inicio, equipo, `estado ${estado} ${mas.tipoEvento ?? ''}`), ...mas } });
  const corregir = (x: Tramo, cambios: Partial<est.Estado>) =>
    L.push({ que: 'corregirEstado', id: x.id, datos: { estado: x.estado, inicio: new Date(x.inicio), fin: x.fin === null ? null : new Date(x.fin), tipoEvento: x.tipoEvento,
      contraparte: x.contraparte, consumoM3h: x.consumoM3h, porcentaje: x.porcentaje, caudalGalH: x.caudalGalH, clave: claveDe(e, t, x.equipo, `corregir ${x.id}`), ...cambios } });
  const termina = (equipo: string, tipo: string) => {
    for (const x of eventoEn(v, equipo, tipo, t)) if (x.inicio < t) corregir(x, { fin: new Date(t) });
  };

  switch (e.tipo) {
    case 'lectura':
      for (const [id, [izq, der, psi]] of Object.entries<(number | null)[]>(e.real)) {
        const equipo = `GLP-${id}`;
        // `corrige` con una hora: la lectura estaba anotada a esa otra
        const era = typeof e.corrige === 'string' ? horaColombia(e.corrige) : base;
        const hay = v.lecturas.filter((l) => l.equipo === equipo && l.instante === era);
        const previa = e.corrige ? (hay.find((l) => !l.soloCompara) ?? hay[0]) : undefined;
        if (e.corrige && !previa) throw new Error(`No hay lectura de ${id} a las ${era === base ? e.cuando : e.corrige} para corregir.`);
        lectura(equipo, { nivelIzq: izq, nivelDer: der, presionPsi: psi, magnatel: e.mag?.[id] ?? previa?.magnatel ?? null, temperaturaC: e.temp?.[id] ?? previa?.temperaturaC ?? null,
          estimado: !!e.estimado, delOperario: e.origen === 'operario' }, previa);
      }
      break;
    case 'equipo': {
      const equipo = codigo(e.equipo);
      const estado = e.estado === 'apagado' ? 2 : 1;
      if (e.estado === 'reducido' && !(e.m3 > 0)) throw new Error(`Falta el consumo de ${e.equipo}.`);
      const consumoM3h = e.estado === 'reducido' ? r1((e.m3 * e.pct) / 100) : null;
      const igual = (x?: Tramo) => !!x && x.estado === estado && x.consumoM3h === consumoM3h;
      if (e.corrige) {
        const x = v.estados.find((y) => y.equipo === equipo && y.estado !== 3 && (y.inicio === base || y.inicio === base + 1000));
        if (!x) throw new Error(`No hay un cambio de ${e.equipo} a las ${e.cuando} para corregir.`);
        if (!igual(x)) corregir(x, { estado, consumoM3h, porcentaje: null });
      } else if (!igual(estadoEn(v, equipo, t))) nuevo(equipo, estado, t, { consumoM3h });
      break;
    }
    case 'paro': {
      const equipo = codigo(e.equipo);
      const hasta = despues(horaColombia(e.hasta));
      const antes = estadoEn(v, equipo, t);
      if (antes?.estado === 2 && (antes.fin === null || antes.fin >= hasta)) break;
      if (v.estados.some((x) => x.equipo === equipo && x.estado !== 3 && x.inicio > t && x.inicio <= hasta))
        throw new Error(`${e.equipo} tiene otro cambio dentro del paro de ${e.cuando} a ${e.hasta}.`);
      nuevo(equipo, 2, t);
      nuevo(equipo, antes?.estado ?? 1, hasta, { consumoM3h: antes?.consumoM3h ?? null, porcentaje: antes?.porcentaje ?? null });
      break;
    }
    case 'vapor':
      for (const id of TANQUES) {
        const estado = e.a.includes(id) ? 1 : 2;
        if ((estadoEn(v, `GLP-${id}`, t)?.estado ?? 2) !== estado) nuevo(`GLP-${id}`, estado, t);
      }
      break;
    case 'recircula':
      for (const id of TANQUES) {
        if (!e.a.includes(id)) termina(`GLP-${id}`, 'RECIRCULA');
        else if (!eventoEn(v, `GLP-${id}`, 'RECIRCULA', t).length) nuevo(`GLP-${id}`, 3, t, { tipoEvento: 'RECIRCULA' });
      }
      break;
    case 'pase': {
      for (const id of TANQUES) termina(`GLP-${id}`, 'RECIRCULA');
      const contraparte = e.desde === 'cisterna' ? CISTERNA : `GLP-${e.desde ?? 'T5'}`;
      const suyo = (q: string) => eventoEn(v, q, 'RECIBE_LIQUIDO', t).find((x) => x.contraparte === contraparte);
      if (e.apertura !== undefined && (e.desde || !['normal', 'minima'].includes(e.apertura))) throw new Error(`Apertura mala: es 'normal' o 'minima' y solo va en el paso desde T5.`);
      const faltan: string[] = e.a.map((id: string) => `GLP-${id}`).filter((q: string) => !suyo(q));
      if (contraparte !== CISTERNA) {
        let minima: (abiertas: number) => number = () => 0;
        if (e.apertura === 'minima') {
          if (!galApertura) throw new Error('Falta el motor de GLP para calcular la apertura mínima.');
          minima = (n) => r1(galApertura('minima', n));
        }
        // la apertura mínima depende de cuántas entradas quedan abiertas desde T5
        const abiertas = new Set<string>([...TANQUES.map((id) => `GLP-${id}`).filter((q) => suyo(q)), ...e.a.map((id: string) => `GLP-${id}`)]).size;
        for (const id of e.a) {
          const q = `GLP-${id}`;
          const x = suyo(q);
          const gal: number | null = e.apertura === 'minima' ? minima(abiertas) : e.gal?.[id] != null ? r1(e.gal[id]) : null;
          const mas = { tipoEvento: 'RECIBE_LIQUIDO', contraparte, caudalGalH: gal };
          if (!x) {
            nuevo(q, 3, t, mas);
            continue;
          }
          // sin `gal` ni `apertura` se deja como está; la mínima de otro número de entradas sigue siendo mínima
          const igual = e.apertura === 'minima' ? TANQUES.some((_, i) => minima(i + 1) === x.caudalGalH)
            : e.apertura === 'normal' || gal !== null ? x.caudalGalH === gal : true;
          if (igual) continue;
          if (x.inicio < t) {
            corregir(x, { fin: new Date(t) });
            nuevo(q, 3, t, { ...mas, fin: x.fin === null ? null : new Date(x.fin) });
          } else corregir(x, { caudalGalH: gal });
        }
      }
      else if (faltan.length) {
        // los tanques de la cisterna son destinos del descargue: va la lista completa
        const d = v.descargues.find((x) => cubre(x, t));
        if (!d) throw new Error(`No hay descargue abierto a las ${e.cuando}.`);
        const iso = (x: number) => new Date(x).toISOString();
        const destinos = [
          ...v.estados.filter((x) => x.descargueId === d.id && x.estado === 3).map((x) => ({ equipo: x.equipo, inicio: iso(x.inicio), fin: x.fin === null ? undefined : iso(x.fin), caudal_gal_h: x.caudalGalH ?? undefined })),
          ...faltan.map((equipo) => ({ equipo, inicio: iso(t) })),
        ];
        L.push({ que: 'corregirDescargue', id: d.id, datos: { inicio: new Date(d.inicio), fin: d.fin === null ? null : new Date(d.fin), galones: d.galones, propanoPct: d.propanoPct,
          destinos: JSON.stringify(destinos), clave: claveDe(e, t, CISTERNA, `corregir ${d.id}`) } });
      }
      break;
    }
    case 'cierre':
      for (const id of e.a) termina(`GLP-${id}`, 'RECIBE_LIQUIDO');
      break;
    case 'cisterna': {
      const d = v.descargues.find((x) => x.inicio <= base && (x.fin === null || base <= x.fin));
      const galones = e.galones ?? d?.galones ?? null;
      const propanoPct = e.propano ?? d?.propanoPct ?? null;
      if (!d) {
        const destinos = JSON.stringify(e.otros ? [] : [{ equipo: 'GLP-T5' }]);
        L.push({ que: 'descargue', datos: { inicio: new Date(base), fin: e.termina ? new Date(base + 1000) : null, galones, propanoPct, destinos, clave: claveDe(e, base, CISTERNA, 'descargue') } });
      } else {
        if (e.otros) for (const x of v.estados) if (x.descargueId === d.id && x.equipo === 'GLP-T5' && x.estado === 3 && cubre(x, t) && x.inicio < t) corregir(x, { fin: new Date(t) });
        const fin = d.fin === null && e.termina ? t : d.fin;
        if (fin !== d.fin || galones !== d.galones || propanoPct !== d.propanoPct)
          L.push({ que: 'corregirDescargue', id: d.id, datos: { inicio: new Date(d.inicio), fin: fin === null ? null : new Date(fin), galones, propanoPct, destinos: null,
            clave: claveDe(e, base, CISTERNA, `corregir ${d.id}`) } });
      }
      // la misma hora completa la lectura anterior de la cisterna
      const previa = v.lecturas.find((l) => l.equipo === CISTERNA && l.instante === base);
      // vacía: la base no admite nivel 0, pero la presión sí se guarda
      if (e.nivel > 0 || e.psi != null) lectura(CISTERNA, { nivelIzq: e.nivel > 0 ? e.nivel : previa?.nivelIzq ?? null, presionPsi: e.psi ?? previa?.presionPsi ?? null, estimado: !!e.estimado }, previa);
      if (e.t5 != null && !v.lecturas.some((l) => l.equipo === 'GLP-T5' && l.instante === base) && !v.porLeer?.some((l) => l.instante === base && l.equipo === 'GLP-T5')) lectura('GLP-T5', { nivelIzq: e.t5, soloCompara: true });
      break;
    }
    default:
      throw new Error(`Tipo de evento desconocido: ${e.tipo}`);
  }
  return L;
}

const ms = (x: unknown) => (x instanceof Date ? x.getTime() : null);
const num = (x: unknown) => (x == null ? null : Number(x));

async function leerVigente(): Promise<Vigente> {
  const { filas } = await calculo.leerDatos(new Date('2000-01-01T00:00:00Z'), true);
  return {
    lecturas: (filas.lecturas as any[]).map((f) => ({ id: Number(f.lectura_id), equipo: f.equipo_codigo, instante: ms(f.instante)!, nivelIzq: num(f.nivel_izq), nivelDer: num(f.nivel_der),
      magnatel: num(f.magnatel), presionPsi: num(f.presion_psi), temperaturaC: num(f.temperatura_c), estimado: !!f.estimado, soloCompara: !!f.solo_compara, delOperario: !!f.del_operario })),
    estados: (filas.estados as any[]).map((f) => ({ id: Number(f.estado_id), equipo: f.equipo_codigo, estado: Number(f.estado), inicio: ms(f.inicio)!, fin: ms(f.fin), tipoEvento: f.tipo_evento,
      contraparte: f.contraparte_codigo, consumoM3h: num(f.consumo_m3h), porcentaje: num(f.porcentaje), caudalGalH: num(f.caudal_gal_h), descargueId: num(f.descargue_id) })),
    descargues: (filas.descargues as any[]).map((f) => ({ id: Number(f.descargue_id), inicio: ms(f.inicio)!, fin: ms(f.fin), galones: num(f.galones), propanoPct: num(f.propano_pct) })),
  };
}

const enviar = (A: string, c: Llamada) => {
  switch (c.que) {
    case 'lectura': return lec.registrarLectura(A, null, c.equipo, c.datos);
    case 'corregirLectura': return lec.corregirLectura(A, null, c.id, c.datos);
    case 'estado': return est.registrarEstado(A, null, c.equipo, c.datos);
    case 'corregirEstado': return est.corregirEstado(A, null, c.id, c.datos);
    case 'descargue': return des.registrarDescargue(A, null, c.datos);
    case 'corregirDescargue': return des.corregirDescargue(A, null, c.id, c.datos);
  }
};

async function principal() {
  let texto = '';
  for await (const trozo of process.stdin.setEncoding('utf8')) texto += trozo;
  const eventos: Evento[] = JSON.parse(texto);
  process.loadEnvFile(path.join(__dirname, '../.env'));
  const p = process.env;
  const ensayo = process.argv.includes('--ensayo');
  if (p.DB_NAME !== 'VERTEX_DEMO') throw new Error(`Solo se anota en VERTEX_DEMO, desde el servidor (aquí es ${p.DB_NAME}).`);
  if (!['localhost', '127.0.0.1', '::1', '.', '(local)'].includes((p.DB_SERVER ?? '').split('\\')[0].toLowerCase())) throw new Error('La base debe estar en la misma máquina.');
  const pool = await sql.connect({ server: p.DB_SERVER!, port: Number(p.DB_PORT), user: p.DB_USER, password: p.DB_PASSWORD, database: p.DB_NAME,
    options: { trustServerCertificate: p.DB_TRUST_SERVER_CERTIFICATE === 'true' } });
  try {
    const actor = (await pool.request().input('u', sql.NVarChar(200), 'admin').query('SELECT usuario_id FROM seguridad.Usuarios WHERE username = @u AND activo = 1')).recordset[0];
    if (!actor) throw new Error('No existe el usuario admin activo.');
    const tx = new sql.Transaction(pool);
    await tx.begin();
    // los repositorios usan `new sql.Request()`: así todos quedan dentro de la transacción
    const Real = sql.Request;
    (sql as any).Request = function () { return new Real(tx); };
    try {
      const porLeer = eventos.filter((e) => e.tipo === 'lectura').flatMap((e) => Object.keys(e.real).map((id) => ({ instante: horaColombia(e.cuando), equipo: `GLP-${id}` })));
      // el motor solo hace falta para convertir la apertura mínima en gal/h
      const galApertura: GalApertura | undefined = eventos.some((e) => e.apertura === 'minima')
        ? (await import(pathToFileURL(path.join(p.GLP_DIR ?? '', 'ESTACION_MOTOR.mjs')).href)).galApertura
        : undefined;
      let n = 0;
      for (const e of eventos) for (const c of llamadas(e, { ...(await leerVigente()), porLeer }, galApertura)) { await enviar(actor.usuario_id, c); n++; }
      if (ensayo) await tx.rollback(); else await tx.commit();
      console.log(`${ensayo ? 'ENSAYO, deshecho' : 'VERTEX_DEMO'}: ${eventos.length} eventos, ${n} escrituras.`);
    } catch (err) {
      await tx.rollback().catch(() => {}); // XACT_ABORT puede haberla deshecho ya
      throw err;
    } finally {
      (sql as any).Request = Real;
    }
  } finally {
    await pool.close();
  }
}

if (process.argv[1]?.replace(/\\/g, '/').endsWith('scripts/anotar-gas.ts'))
  principal().catch((err) => { console.error(err instanceof Error ? err.message : String(err)); process.exitCode = 1; });
