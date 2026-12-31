/*
 * Recorre en orden lo anotado, como lo hace la página, y devuelve lo que guarda gas.guardar_calculo. Puro: sin base.
 * El motor (ESTACION_MOTOR.mjs) llega como parámetro; aquí no se copia ninguna de sus cuentas.
 *
 * punto_partida de cada ajuste: lo que cambió en el estado del motor desde el ajuste anterior. El estado completo se
 * arma sumando en orden los de todos los ajustes, así no crece al cuadrado con el historial.
 */
import * as tr from './calculo.traductor';

// El motor es JavaScript sin tipos
export type Motor = Record<string, any>;
type Dato = Record<string, any>;

export interface Clima {
  traido: number;
  horas: Record<number, number[]>;
}

export interface Entrada {
  filas: tr.Filas;
  clima: Clima | null;
  /** ms */
  ahora: number;
  /** Se guarda desde aquí (inclusive) */
  desde: number;
  /** punto_partida de los ajustes anteriores a `desde`, en orden, y el id del último */
  partida: { puntos: Punto[]; ajusteId: number | null };
  motorVersion: string;
}

export interface Punto {
  lecturas: any[];
  operacion: any[];
  quitados: number[];
  cisternas: tr.Cisterna[];
  descargues: any[];
  visto: tr.Estado;
  chat: number;
}

export interface Salida {
  ajustes: Record<string, unknown>[];
  calculos: Record<string, unknown>[];
  actual: Record<string, unknown> | null;
  avisos: unknown[];
  proyeccion: Record<string, unknown>[];
  /** Para que la página dibuje con su motor desde el mismo punto; no se guarda */
  vista?: Record<string, unknown> | null;
}

const SEG = 1000;
const REJILLA = 5 * 60 * SEG;
const PASO_PROYECCION = 15 * 60 * SEG;
const VENTANA = 24 * 3600 * SEG;
const iso = (t: number) => new Date(t).toISOString();
const red = (v: unknown, d: number) => (typeof v === 'number' && Number.isFinite(v) ? Number(v.toFixed(d)) : null);
const medio = (v: (number | null)[]) => {
  const V = v.filter((x): x is number => x !== null);
  return V.length ? V.reduce((s, x) => s + x, 0) / V.length : null;
};
const copia = <T>(x: T): T => JSON.parse(JSON.stringify(x));

const NADA: tr.Estado = { consumen: [], recirculan: [], deT5: [], deCisterna: [], t5DeCisterna: false, galT5: {}, bombas: [], equipos: {} };

export function calcular(motor: Motor, e: Entrada): Salida {
  const salida: Salida = { ajustes: [], calculos: [], actual: null, avisos: [], proyeccion: [], vista: null };
  const fabrica = motor.inicial();
  const equipos: any[] = fabrica.operacion[0].equipos;
  const m3: Record<string, number> = Object.fromEntries(equipos.map((q) => [q.nombre, q.m3]));
  const grupos = tr.lecturas(e.filas.lecturas);
  const cis = tr.cisternas(e.filas);

  let dato: Dato;
  let chat: tr.Cisterna[];
  let visto: tr.Estado;
  /** instante de la lectura de la que se retoma o arranca */
  let corte: number;
  // Lo ya escrito en puntos de partida anteriores
  const previo = { lecturas: new Map<number, string>(), operacion: new Map<number, string>(), cisternas: new Set<string>() };

  const punto = (): Punto => {
    const cambiados = (lista: any[], mapa: Map<number, string>) =>
      lista.filter((x) => {
        const s = JSON.stringify(x);
        if (mapa.get(x.cuando) === s) return false;
        mapa.set(x.cuando, s);
        return true;
      });
    const lecturas = cambiados(dato.lecturas, previo.lecturas);
    const operacion = cambiados(dato.operacion, previo.operacion);
    const hay = new Set(dato.operacion.map((o: any) => o.cuando));
    const quitados = [...previo.operacion.keys()].filter((t) => !hay.has(t));
    for (const t of quitados) previo.operacion.delete(t);
    const corteCis = dato.lecturas[dato.lecturas.length - 1].cuando;
    const nuevas = chat.filter((c) => Date.parse(c.cuando) <= corteCis && !previo.cisternas.has(JSON.stringify(c)));
    for (const c of nuevas) previo.cisternas.add(JSON.stringify(c));
    return copia({ lecturas, operacion, quitados, cisternas: nuevas, descargues: dato.descargues, visto, chat: dato.chat ?? 0 });
  };

  const ajuste = (l: any) => {
    const f = l.factor;
    const d = f?.despues;
    const p = punto();
    if (l.cuando < e.desde) return;
    salida.ajustes.push({
      ref: salida.ajustes.length + 1,
      instante: iso(l.cuando),
      desde: l.desde == null ? null : iso(l.desde),
      factor_consumo: d?.f ?? null,
      factor_calor: d?.h ?? null,
      var_consumo: d?.P?.[0] ?? null,
      var_cruzada: d?.P?.[1] ?? null,
      var_calor: d?.P?.[2] ?? null,
      dif_nivel: f?.E ?? null,
      dif_psi: f?.Ep ?? null,
      estado: f?.estado ?? null,
      motivo: (f?.motivo ?? l.corte ?? null)?.slice(0, 400) ?? null,
      motor_version: e.motorVersion,
      punto_partida: p,
    });
  };

  const puntos = e.partida.puntos;
  if (puntos.length) {
    const L = new Map<number, any>();
    const O = new Map<number, any>();
    const C = new Map<string, tr.Cisterna>();
    for (const p of puntos) {
      for (const t of p.quitados) O.delete(t);
      for (const x of p.lecturas) L.set(x.cuando, x);
      for (const x of p.operacion) O.set(x.cuando, x);
      for (const x of p.cisternas) C.set(x.cuando, x);
    }
    const ultimo = puntos[puntos.length - 1];
    const orden = (m: Map<number, any>) => [...m.values()].sort((a, b) => a.cuando - b.cuando);
    dato = copia({ lecturas: orden(L), operacion: orden(O), programados: [], descargues: ultimo.descargues, chat: ultimo.chat });
    visto = ultimo.visto;
    corte = dato.lecturas[dato.lecturas.length - 1].cuando;
    for (const x of dato.lecturas) previo.lecturas.set(x.cuando, JSON.stringify(x));
    for (const x of dato.operacion) previo.operacion.set(x.cuando, JSON.stringify(x));
    for (const x of C.values()) previo.cisternas.add(JSON.stringify(x));
    // De lo anterior al corte manda lo guardado: las filas de entonces ya no vienen completas
    for (const x of cis.cisternas) if (Date.parse(x.cuando) > corte) C.set(x.cuando, x);
    // Descargue que ya venía con lecturas de cisterna y terminó después del corte
    for (const d of cis.descargues) {
      if (d.fin === null || d.fin <= corte) continue;
      const suya = [...C.keys()].some((k) => Date.parse(k) >= d.inicio && Date.parse(k) <= d.fin!);
      if (suya) C.set(iso(d.fin), tr.finDeCisterna(e.filas, d.fin));
    }
    chat = [...C.values()].sort((a, b) => Date.parse(a.cuando) - Date.parse(b.cuando));
  } else {
    // Arranca en la primera lectura con nivel y presión de los cuatro tanques; sin ella no hay qué calcular
    const base = grupos.find((g) => !g.operario && g.t <= e.ahora && tr.TANQUES.every((id) => g.real[id] && g.real[id][2] !== null && medio(g.real[id].slice(0, 2)) !== null));
    if (!base) return salida;
    corte = base.t;
    visto = tr.estadoEn(e.filas.estados, corte);
    const tanques: Dato = {};
    const real: Dato = {};
    for (const id of tr.TANQUES) {
      const [izq, der, psi] = base.real[id];
      const nivel = medio([izq, der]);
      const T = base.temp[id];
      tanques[id] = { nivel, psi, mezcla: fabrica.lecturas[0].tanques[id].mezcla, ...(T === undefined ? {} : { T }) };
      real[id] = { lados: [izq, der], nivel, psi, ...(base.mag[id] === undefined ? {} : { mag: base.mag[id] }), ...(T === undefined ? {} : { T }) };
    }
    dato = {
      lecturas: [{ cuando: corte, desde: null, tanques, real, calculado: null }],
      operacion: [{
        cuando: corte,
        consumen: visto.consumen,
        recirculan: visto.recirculan,
        equipos: equipos.map((q) => ({ ...q, ...tr.marchaDe(visto.equipos[q.nombre], q.m3) })),
      }],
      programados: [],
      descargues: [],
      chat: 0,
    };
    chat = cis.cisternas;
    // El pase que ya estuviera abierto entra enseguida como evento
    visto = { ...visto, deT5: [], deCisterna: [], t5DeCisterna: false, galT5: {}, bombas: [] };
  }

  const op = (ahora: number) => motor.operar({ dato, clima: e.clima, ahora, chat });
  const sueltos = cis.descargues.filter((d) => d.inicio >= dato.lecturas[0].cuando && !chat.some((c) => Date.parse(c.cuando) >= d.inicio && (d.fin === null || Date.parse(c.cuando) <= d.fin)));
  /** Los descargues sin lecturas de cisterna entran a `dato` cuando empiezan */
  const anotarDescargues = (t: number) => {
    for (const d of sueltos) {
      if (d.inicio > t) continue;
      let x = dato.descargues.find((y: any) => y.inicio === d.inicio);
      if (!x) dato.descargues.push((x = { inicio: d.inicio, fin: null }));
      if (x.fin === null && d.fin !== null && d.fin <= t) x.cierra = d.fin;
    }
  };

  /** El ajuste de una fila es el último de instante <= al suyo */
  const enlace = (t: number) => {
    const a = [...salida.ajustes].reverse().find((x) => (x.instante as string) <= iso(t));
    return a ? { ajuste_ref: a.ref } : { ajuste_id: e.partida.ajusteId };
  };

  // Rehacer más de un día instante por instante no cabe en el tiempo del hilo: ahí cada tramo se calcula de una vez
  const enBloque = e.ahora - e.desde > VENTANA;

  /** Filas de cada tanque en esos instantes, con lo que se sabe hasta aquí */
  const filas = (instantes: number[]) => {
    if (!instantes.length) return;
    const o = op(instantes[0]);
    const l = o.lectura();
    const g = o.actual();
    if (o.frena(instantes[0])) return;
    const hasta = o.util();
    const entra = g.tramos.some((c: any) => c.entra) || (g.cisterna && !g.cisterna.fin);
    const T = instantes.filter((t) => t <= hasta);
    if (!T.length) return;
    const con = (t: number) => ({ ...g, ahora: t, capas: op(t).capas(l) });
    const fin = T[T.length - 1];
    const juntos = enBloque ? motor.proyectar(con(fin), T) : null;
    for (const [i, t] of T.entries()) {
      const ot = op(t);
      const f = juntos ? juntos[i] : motor.proyectar(con(t), [t])[0];
      if (f.sinCalculo) continue;
      const mezcla = entra ? ot.mezclas(l, t) : null;
      const tramo = g.tramos.findLast((c: any) => c.cuando <= t + 500);
      for (const id of tr.TANQUES) {
        const x = f.tanques[id];
        salida.calculos.push({
          equipo: `GLP-${id}`,
          instante: iso(t),
          nivel: red(x.nivel, 2),
          nivel_bajo: red(x.bajo, 2),
          nivel_alto: red(x.alto, 2),
          presion_psi: red(x.psi, 1),
          presion_baja: red(x.psiBajo, 1),
          presion_alta: red(x.psiAlto, 1),
          capa_psi: red(x.capa, 1),
          temperatura_c: red(x.T, 1),
          mezcla_propano: red(mezcla ? mezcla[id] : g.tanques[id].mezcla, 1),
          caudal_gal_h: red(entraA(tramo, id) ?? (id === 'T5' && g.cisterna && !g.cisterna.fin ? g.cisterna.ritmo : null), 1),
          ...enlace(t),
        });
      }
    }
  };

  const aplicar = (x: tr.Fila, t: number) => {
    const o = op(t);
    const id = (dato.chat ?? 0) + 1;
    // El motor descarta un cambio a la misma hora de la lectura de inicio: entra un segundo después
    const cuando = t <= o.lectura().cuando ? o.lectura().cuando + SEG : t;
    o.aplicarEvento({ ...x, id, cuando: iso(cuando) });
  };

  const asentar = (g: tr.Lectura) => {
    const o = op(g.t);
    const antes = new Set(dato.lecturas);
    const d = dato.descargues.find((x: any) => x.fin === null && x.cierra !== undefined && x.cierra <= g.t);
    if (d && !g.operario) {
      // Primera lectura después de un descargue sin lecturas de cisterna: como al guardarla en la página
      const real = Object.fromEntries(Object.entries(g.real).map(([id, [p, q, psi]]) => [id, { lados: [p, q], nivel: medio([p, q]), psi, ...(g.mag[id] === undefined ? {} : { mag: g.mag[id] }) }]));
      const G = o.actual();
      const l = o.lectura();
      const propano = sueltos.find((x) => x.inicio === d.inicio)?.propano ?? null;
      delete d.cierra;
      o.asentarLectura(g.t, real, o.situar(g.t, real, { g: G, l, D: d }), { g: G, l, D: d, p: propano });
    } else {
      const id = (dato.chat ?? 0) + 1;
      o.aplicarEvento({
        id, tipo: 'lectura', cuando: iso(g.t), real: g.real,
        ...(Object.keys(g.mag).length ? { mag: g.mag } : {}),
        ...(g.operario ? { origen: 'operario' } : {}),
        ...(g.estimado ? { estimado: true } : {}),
      });
    }
    for (const l of dato.lecturas.filter((x: any) => !antes.has(x))) {
      for (const [id, T] of Object.entries(g.temp)) {
        l.tanques[id].T = T;
        l.real[id].T = T;
      }
      ajuste(l);
    }
  };

  const porInstante = new Map<number, tr.Lectura[]>();
  for (const g of grupos) if (g.t > corte && g.t <= e.ahora) porInstante.set(g.t, [...(porInstante.get(g.t) ?? []), g]);
  const desdeCorte = (t: number) => (puntos.length ? t >= corte : t > corte);
  const instantes = [...new Set([
    corte,
    ...porInstante.keys(),
    ...tr.cambios(e.filas.estados).filter((t) => desdeCorte(t) && t <= e.ahora),
    ...chat.map((c) => Date.parse(c.cuando)).filter((t) => t > corte && t <= e.ahora),
    ...sueltos.flatMap((d) => [d.inicio, d.fin ?? 0]).filter((t) => t > corte && t <= e.ahora),
  ])].sort((a, b) => a - b);

  if (!puntos.length) ajuste(dato.lecturas[0]);

  instantes.forEach((t, i) => {
    anotarDescargues(t);
    // A la misma hora: primero lo que se cierra, luego la lectura y después lo demás. La base no guarda otro orden.
    const estado = tr.estadoEn(e.filas.estados, t);
    const L = tr.eventos(visto, estado, t, m3);
    const conLectura = porInstante.get(t) ?? [];
    if (conLectura.length) for (const x of L.filter((x) => x.tipo === 'cierre')) aplicar(x, t);
    for (const g of conLectura) asentar(g);
    for (const x of L) if (!conLectura.length || x.tipo !== 'cierre') aplicar(x, t);
    visto = estado;

    const siguiente = instantes[i + 1] ?? e.ahora + 1;
    const T: number[] = [];
    if (porInstante.has(t) || (!puntos.length && i === 0)) T.push(t);
    for (let r = Math.ceil(Math.max(t, e.desde) / REJILLA) * REJILLA; r < siguiente && r <= e.ahora; r += REJILLA) if (r !== T[0]) T.push(r);
    filas(T.filter((x) => x >= e.desde));
  });

  // Cambios programados: el motor solo los admite de equipos
  let antes = visto;
  for (const t of tr.cambios(e.filas.estados).filter((x) => x > e.ahora)) {
    const estado = tr.estadoEn(e.filas.estados, t);
    for (const x of tr.eventos(antes, estado, t, m3)) if (x.tipo === 'equipo') dato.programados.push({ cuando: t, equipo: x.equipo, estado: x.estado });
    antes = estado;
  }
  situacion(motor, op(e.ahora), dato, e, salida);
  return salida;
}

/** Desde la última lectura: con esto la página repite el cálculo del servidor */
function vista(o: any, dato: Dato, e: Entrada, g: unknown, l: any): Record<string, unknown> {
  const vigente: number = dato.operacion.findLast((x: any) => x.cuando <= l.cuando)?.cuando ?? l.cuando;
  const d = e.filas.descargues.find((x) => x.fin == null);
  const num = (v: unknown) => (v == null ? null : Number(v));
  return copia({
    instante: e.ahora, g, lectura: l, ultimo: o.ultimo(),
    lecturas: dato.lecturas.filter((x: any) => x.cuando >= l.cuando),
    operacion: dato.operacion.filter((x: any) => x.cuando >= vigente),
    programados: dato.programados,
    descargues: dato.descargues.filter((x: any) => x.fin === null),
    marcas: o.marcas(),
    descargue: d
      ? { descargueId: num(d.descargue_id), inicio: new Date(d.inicio as Date).toISOString(), galones: num(d.galones), propanoPct: num(d.propano_pct) }
      : null,
  });
}

/** gal/h que le entran a un tanque en el tramo, por el desvío y por bomba; null si no hay nada anotado */
function entraA(tramo: any, id: string): number | null {
  const bombas = (tramo?.bombea ?? []).filter((b: any) => b.a === id);
  if (!bombas.length) return tramo?.pasa?.[id] ?? null;
  return bombas.reduce((s: number, b: any) => s + b.gal, tramo.pasa?.[id] ?? 0);
}

/** Estado de ahora, avisos y proyección, como en la página. No se guardan. */
function situacion(motor: Motor, o: any, dato: Dato, e: Entrada, salida: Salida) {
  const { ahora } = e;
  const l = o.lectura();
  const motivo: string | null = o.frena(ahora);
  salida.actual = { instante: iso(ahora), lectura: iso(l.cuando), motivo, tanques: [] };
  const g = o.actual();
  salida.vista = vista(o, dato, e, g, l);
  if (motivo) return;
  const a = Math.max(ahora, g.cuando);
  const b = Math.max(a, Math.min(a + VENTANA, o.util()));
  const H = [a];
  for (let t = a + PASO_PROYECCION; t < b - 60 * SEG; t += PASO_PROYECCION) H.push(t);
  H.push(b);
  const F = motor.proyectar(g, H);
  // «Ahora» se calcula solo, igual que las filas guardadas
  const [hoy] = motor.proyectar(g, [a]);
  if (hoy.sinCalculo) {
    salida.actual.motivo = 'Sin cálculo confiable: hace falta otra lectura.';
    return;
  }
  const tanques = (f: any) => tr.TANQUES.map((id) => {
    const x = f.tanques[id];
    return {
      equipo: `GLP-${id}`, nivel: red(x.nivel, 2), nivelBajo: red(x.bajo, 2), nivelAlto: red(x.alto, 2), galones: red(x.gal, 0),
      presionPsi: red(x.psi, 1), presionBaja: red(x.psiBajo, 1), presionAlta: red(x.psiAlto, 1), temperaturaC: red(x.T, 1),
      sinSaber: Boolean(x.viejo || x.suelto),
    };
  });
  salida.actual.tanques = tanques(hoy);
  const reloj = (t: number) => motor.reloj(t, ahora);
  // Presión y nivel bajos, como en la página: no cuenta el tanque que se está llenando
  const c = g.tramos.findLast((x: any) => x.cuando <= F[0].cuando + 500) ?? g.tramos[0];
  const llenando = tr.TANQUES.filter((id) => (entraA(c, id) ?? 0) > 0) as string[];
  if (g.cisterna && !g.cisterna.fin && !llenando.includes('T5')) llenando.push('T5');
  salida.avisos = [...(motor.bajas?.(c, F, reloj, llenando) ?? []), ...motor.avisos(g, F, reloj)];
  salida.proyeccion = F.filter((f: any) => !f.sinCalculo).map((f: any) => ({ instante: iso(f.cuando), tanques: tanques(f) }));
}
