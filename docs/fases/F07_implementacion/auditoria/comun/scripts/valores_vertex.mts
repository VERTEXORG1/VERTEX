// Valores que ENTREGA VERTEX (servicios del backend, solo lectura) para los mismos periodos que usaria una persona en pantalla.
// Uso (desde apps/backend): node_modules/.bin/tsx <este archivo> <carpeta_json_scratchpad> <salida_csv>
import { createRequire } from 'node:module';
import fs from 'node:fs';
const B = 'C:/Users/ISLENDER/Desktop/MARCO_DE_TRABAJO_VERTEX/06_PROYECTO/apps/backend';
const AUD = 'C:/Users/ISLENDER/Desktop/MARCO_DE_TRABAJO_VERTEX/06_PROYECTO/docs/fases/F07_implementacion/auditoria';
const JS = process.argv[2], OUTCSV = process.argv[3];
fs.mkdirSync(JS, { recursive: true });
const sql = createRequire(B + '/package.json')('mssql');
const env: Record<string, string> = {};
for (const l of fs.readFileSync(B + '/.env', 'utf8').split(/\r?\n/)) { const m = l.match(/^([A-Z_]+)=(.*)$/); if (m) env[m[1]] = m[2]; }
await sql.connect({ server: env.DB_SERVER, port: Number(env.DB_PORT ?? 1433), user: env.DB_USER, password: env.DB_PASSWORD, database: 'VERTEX_V2', requestTimeout: 180000, options: { encrypt: true, trustServerCertificate: true } });
const R = 'file:///' + B + '/src/domains/';
const AHORA = new Date('2026-12-14T12:00:00Z'); // el dia en que se hizo la auditoria
const prod = await import(R + 'produccion/c3.service.ts'), en = await import(R + 'energia/energia.service.ts'), mt = await import(R + 'mantenimiento/mantenimiento.service.ts');
const ba = await import(R + 'bandeja/bandeja.service.ts'), rd = await import(R + 'red/red.service.ts'), fi = await import(R + 'equipos/ficha.service.ts');
const se = await import(R + 'series/series.service.ts'), pe = await import(R + 'periodo/periodo.service.ts'), ar = await import(R + 'arbol/arbol.service.ts');

const rows: string[][] = [];
const csvq = (s: any) => { s = String(s ?? ''); return /[;"\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };
const num = (x: any) => (typeof x === 'number' ? Math.round(x * 1e6) / 1e6 : x);
let caso = '', ctx = '', pd = '', ph = '';
const add = (pest: string, clave: string, valor: any, fuente: string, nota = '') => rows.push([caso, ctx, pd, ph, pest, clave, valor == null ? '' : String(num(valor)), fuente, nota]);
const guardar = (nombre: string, obj: any) => fs.writeFileSync(`${JS}/${nombre.replace(/[^A-Za-z0-9_.-]+/g, '_')}.json`, JSON.stringify(obj));
async function call<T>(nombre: string, f: () => Promise<T>): Promise<any> {
  try { const r = await f(); guardar(`${caso}_${ctx}_${nombre}`, r); return r; } catch (e: any) { add('ERROR', nombre, 'ERR ' + e.message, nombre); return null; }
}
const DIA = 864e5;
const dia5 = (d: string) => `${d}T05:00:00Z`; // dia de Colombia que empieza
const mas1 = (d: string) => new Date(new Date(d + 'T00:00:00Z').getTime() + DIA).toISOString().slice(0, 10);
const finEx = (d: string) => dia5(mas1(d)); // 'Hasta' inclusivo -> 05:00Z del dia siguiente

function leerCsv(ruta: string): Record<string, string>[] {
  const t = fs.readFileSync(ruta, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean); const h = t[0].split(';');
  return t.slice(1).map((l) => { const c = l.split(';'); return Object.fromEntries(h.map((k, i) => [k, c[i]])); });
}
const dec = (s: string) => Number(String(s).replace(',', '.'));

const lotesDb = (await new sql.Request().query(`SELECT lote_id, codigo FROM v2.ProduccionLotes`)).recordset as { lote_id: number; codigo: string }[];
const loteId = (c: string) => lotesDb.find((l) => l.codigo === c)?.lote_id;
const arbol = await call('arbol', () => ar.leerArbol());

const LINEAS = [
  { n: 6, dir: 'L6_ago', caso: 'Línea 6 · agosto', d0: '2026-08-01', d1: '2026-08-31', mes: '2026-08' },
  { n: 2, dir: 'L2_sep', caso: 'Línea 2 · septiembre', d0: '2026-09-01', d1: '2026-09-30', mes: '2026-09' },
  { n: 3, dir: 'L3_oct', caso: 'Línea 3 · octubre', d0: '2026-10-01', d1: '2026-10-31', mes: '2026-10' },
  { n: 5, dir: 'L5_nov', caso: 'Línea 5 · noviembre', d0: '2026-11-01', d1: '2026-11-30', mes: '2026-11' },
  { n: 4, dir: 'L4_dic', caso: 'Línea 4 · diciembre', d0: '2026-12-01', d1: '2026-12-11', mes: '2026-12' },
];

/** Todo lo que muestran las pestañas para una linea y un periodo (dias de pantalla). */
async function periodoLinea(L: number, d0: string, d1: string, ceros: string[], cMain: string | null, lote: string | null) {
  const desde = dia5(d0), hasta = finEx(d1); pd = d0; ph = d1;
  const F = `periodo ${d0}..${d1}`;
  // Producción › Flujo
  const p = await call('produccion', () => prod.leerProduccionC3({ desde, hasta }, AHORA));
  const fila = p?.flujo?.filas?.find((f: any) => f.linea === L);
  if (fila) {
    add('Producción', 'flujo.lote', fila.lote?.codigo ?? '', 'produccion/c3 flujo.filas[linea].lote.codigo');
    add('Producción', 'flujo.producto', fila.lote?.producto ?? '', 'idem .producto');
    add('Producción', 'flujo.kwh', fila.kwh, 'flujo.filas[linea].kwh (CEROS y tramos)');
    add('Producción', 'flujo.m2Total', fila.m2Total, 'flujo.filas[linea].m2Total');
    add('Producción', 'flujo.kwhPorM2', fila.kwhPorM2, 'flujo.filas[linea].kwhPorM2');
    add('Producción', 'flujo.ppm', fila.ppm, 'flujo.filas[linea].ppm (piezas/min del período)');
    for (const c of fila.lote?.ceros ?? []) { add('Producción', `flujo.cero.${c.cero}.kwh`, c.kwh, 'flujo.filas[linea].lote.ceros'); add('Producción', `flujo.cero.${c.cero}.horas`, c.horas, 'idem'); }
  }
  add('Producción', 'flujo.m2Total_planta', p?.flujo?.m2Total, 'produccion/c3 flujo.m2Total (caja «m² del mes»)');
  add('Producción', 'lotes_de_la_linea_en_tabla', p?.lotes?.filter((l: any) => l.linea === L).length, 'produccion/c3 lotes[] con linea');
  // Energía
  const e = await call('energia', () => en.leerEnergiaC3({ desde, hasta }, true, AHORA));
  const eq = (e?.equipos ?? []).filter((x: any) => x.linea === L);
  add('Energía y costos', 'linea.kwh', e?.flujo?.lineas?.find((x: any) => x.linea === L)?.kwh, 'energia flujo.lineas[linea].kwh');
  add('Energía y costos', 'ceros.kwh', eq.filter((x: any) => x.tipo === 'CERO').reduce((s: number, x: any) => s + (x.kwh ?? 0), 0), 'suma energia equipos[tipo CERO, linea]');
  add('Energía y costos', 'tramos.kwh', eq.filter((x: any) => x.tipo !== 'CERO').reduce((s: number, x: any) => s + (x.kwh ?? 0), 0), 'suma energia equipos[tipo TRAMO, linea]');
  add('Energía y costos', 'ceros.cantidad', eq.filter((x: any) => x.tipo === 'CERO').length, 'cantidad equipos tipo CERO de la linea');
  add('Energía y costos', 'tramos.cantidad', eq.filter((x: any) => x.tipo !== 'CERO').length, 'cantidad equipos tipo TRAMO de la linea');
  for (const x of eq) add('Energía y costos', `${x.tipo === 'CERO' ? 'cero' : 'tramo'}.${x.codigo}.kwh`, x.kwh, 'energia equipos[]');
  const med = e?.medidores?.find((m: any) => m.linea === L && m.ambito === 'LINEA');
  const lec = (med?.lecturas ?? []).filter((x: any) => x.mes === d0.slice(0, 7));
  add('Energía y costos', 'medidor.suma_mes', lec.reduce((s: number, x: any) => s + x.kwh, 0), 'energia medidores[linea].lecturas del mes: SUMA (cálculo propio)', 'si la pantalla muestra solo la primera lectura, ver D-03');
  add('Energía y costos', 'medidor.primera_lectura_mes', lec[0]?.kwh, 'energia medidores[linea].lecturas[0] del mes');
  add('Energía y costos', 'medidor.lecturas_del_mes', lec.length, 'cantidad de lecturas semanales del mes');
  const inf = e?.informe?.find((x: any) => x.linea === L);
  add('Energía y costos', 'informe.kwh', inf?.kwh, 'energia informe[linea].kwh'); add('Energía y costos', 'informe.energiaCop', inf?.energiaCop, 'energia informe[linea].energiaCop');
  add('Energía y costos', 'lotes_en_lista', (e?.lotes ?? []).filter((l: any) => l.codigo.startsWith(`L${L}-`)).map((l: any) => l.codigo).join(' '), 'energia lotes[] (lista «Por lote / producto»)');
  // Mantenimiento
  const m = await call('mantenimiento', () => mt.leerMantenimiento({ desde, hasta }, AHORA));
  for (const c of ceros) { const x = m?.ceros?.find((z: any) => z.cero === c); if (x) { add('Mantenimiento', `ciclo.${c}.horasCiclo`, x.horasCiclo, 'mantenimiento ceros[].horasCiclo'); add('Mantenimiento', `ciclo.${c}.caja`, x.caja, 'mantenimiento ceros[].caja'); add('Mantenimiento', `ciclo.${c}.grupo`, x.grupo, 'mantenimiento ceros[].grupo'); } }
  add('Mantenimiento', 'ordenes_de_la_linea', (m?.ordenes ?? []).filter((o: any) => (m.ceros.find((z: any) => z.cero === o.cero)?.linea) === L).map((o: any) => `${o.cero} ${o.tipo} ${o.horas} h`).join(' | '), 'mantenimiento ordenes[]');
  // Bandeja
  const b = await call('bandeja', () => ba.leerBandeja({ linea: String(L), desde, hasta }, AHORA));
  for (const r of b?.pareto ?? []) add('Bandeja', `pareto.${r.causa}`, r.minutos, 'bandeja pareto[].minutos');
  const gr: Record<string, number> = {}; for (const c of b?.casos ?? []) gr[c.grupo ?? '?'] = (gr[c.grupo ?? '?'] ?? 0) + 1;
  for (const [g, n] of Object.entries(gr)) add('Bandeja', `casos.${g}`, n, 'bandeja casos[].grupo (cuenta)');
  // Planta / Red
  const mo = await call('momento', () => pe.leerMomento({ linea: String(L), desde, hasta }, AHORA));
  add('Planta', 'momento.lote', mo?.lote?.codigo ?? '', 'periodo/momento lote.codigo'); add('Planta', 'momento.producto', mo?.lote?.producto ?? '', 'periodo/momento lote.producto');
  for (const c of mo?.ceros ?? []) { add('Planta', `caja.${c.codigo}`, c.cajaCodigo, 'periodo/momento ceros[].cajaCodigo (ubicación VIGENTE HOY, ver D-09)'); add('Dashboard', `momento.${c.codigo}.horasEnMarcha`, c.horasEnMarcha, 'periodo/momento ceros[].horasEnMarcha'); }
  const a = (arbol?.lineas ?? []).find((x: any) => x.numero === L);
  add('Planta', 'arbol.ceros_en_linea_hoy', (a?.ceros ?? []).length, 'arbol lineas[].ceros (hoy)');
  for (const c of a?.ceros ?? []) add('Planta', `arbol.${c.codigo}.caja`, c.caja_codigo, 'arbol lineas[].ceros[].caja_codigo (hoy)');
  add('Árbol', 'arbol.nodosConSenal', a?.nodosConSenal, 'arbol lineas[].nodosConSenal (D-16: se compara con la fecha de los datos)'); add('Árbol', 'arbol.nodos', a?.nodos, 'arbol lineas[].nodos');
  const r = await call('red', () => rd.leerRedC3({ desde, hasta }, AHORA));
  for (const nd of (r?.nodos ?? []).filter((x: any) => x.linea === L && x.tipo === 'CAJA')) {
    add('Red y nodos', `${nd.caja}.rssiProm`, nd.rssiProm, 'red nodos[].rssiProm'); add('Red y nodos', `${nd.caja}.rssiMin`, nd.rssiMin, 'red nodos[].rssiMin');
    add('Red y nodos', `${nd.caja}.rssiAhora`, nd.rssiAhora, 'red nodos[].rssiAhora'); add('Red y nodos', `${nd.caja}.ventanas`, nd.ventanasRecibidas, 'red nodos[].ventanasRecibidas');
  }
  add('Red y nodos', 'resumen.nodos_con_senal', r?.resumen?.conSenal, 'red resumen.conSenal');
  // Dashboard por CERO
  for (const c of ceros) await dash(c, desde, hasta, F, '');
  // Equipos
  if (cMain) await ficha(cMain, desde, hasta);
  // Kpi mantenimiento del mes (solo si el periodo es un mes de pantalla)
  if (lote === null) {
    const k = await call('kpi', () => mt.leerKpi({ mes: d0.slice(0, 7) }));
    const pl = k?.porLinea?.find((x: any) => x.etiqueta === `L${L}`);
    add('Mantenimiento', 'kpi.linea.horasMarcha', pl?.horasMarcha, 'mantenimiento/kpi porLinea[].horasMarcha'); add('Mantenimiento', 'kpi.linea.fallas', pl?.fallas, 'kpi porLinea[].fallas'); add('Mantenimiento', 'kpi.linea.mttr', pl?.mttr, 'kpi porLinea[].mttr'); add('Mantenimiento', 'kpi.linea.mtbf', pl?.mtbf, 'kpi porLinea[].mtbf');
    for (const c of ceros) { const x = k?.porCero?.find((z: any) => z.etiqueta === c); add('Mantenimiento', `kpi.${c}.horasMarcha`, x?.horasMarcha, 'kpi porCero[].horasMarcha'); add('Mantenimiento', `kpi.${c}.fallas`, x?.fallas, 'kpi porCero[].fallas'); add('Mantenimiento', `kpi.${c}.mttr`, x?.mttr, 'kpi porCero[].mttr'); }
  }
}
async function dash(c: string, desde: string, hasta: string, F: string, pref: string) {
  const s = await call(`resumen_${c}`, () => se.leerResumen({ cero: c, desde, hasta }));
  if (!s) return;
  const h = s.horas ?? {};
  add('Dashboard', `${pref}${c}.encendido`, h.ENCENDIDO, 'dashboard/resumen horas.ENCENDIDO'); add('Dashboard', `${pref}${c}.evento`, h.EVENTO, 'dashboard/resumen horas.EVENTO');
  add('Dashboard', `${pref}${c}.encendido_mas_evento`, (h.ENCENDIDO ?? 0) + (h.EVENTO ?? 0), 'SUMA en pantalla: ENCENDIDO + EVENTO (cálculo del frontend)', 'lo suma el navegador');
  add('Dashboard', `${pref}${c}.mantenimiento`, h.MANTENIMIENTO, 'dashboard/resumen horas.MANTENIMIENTO'); add('Dashboard', `${pref}${c}.apagado`, h.APAGADO, 'dashboard/resumen horas.APAGADO');
  add('Dashboard', `${pref}${c}.eventos`, (s.linea_tiempo ?? []).filter((t: any) => t[0] === 'EVENTO').length, 'dashboard/resumen linea_tiempo: cantidad de bloques EVENTO (cuenta propia)');
  add('Dashboard', `${pref}${c}.ubicacion`, s.ubicacion?.caja_codigo ?? s.ubicacion?.ubicacion_nombre ?? '', 'dashboard/resumen ubicacion (HOY, ver D-09)');
}
async function ficha(c: string, desde: string, hasta: string) {
  const f = await call(`ficha_${c}`, () => fi.leerFicha(c, { desde, hasta }, AHORA));
  if (!f) return; const s = f.senales ?? {};
  add('Equipos', `${c}.horasMarcha`, s.horasMarcha, 'equipos/ficha senales.horasMarcha (Horas en marcha · período)'); add('Equipos', `${c}.energiaKwh`, s.energiaKwh, 'ficha senales.energiaKwh');
  add('Equipos', `${c}.frecuenciaHz`, s.frecuenciaHz, 'ficha senales.frecuenciaHz («Ahora»: promedio del período, ver D-11)'); add('Equipos', `${c}.corrienteA`, s.corrienteA, 'ficha senales.corrienteA');
  add('Equipos', `${c}.lugar`, f.lugar?.vigente?.cajaCodigo ?? '', 'ficha lugar.vigente.cajaCodigo'); add('Equipos', `${c}.motores`, (f.motores ?? []).map((x: any) => `${x.funcion}/T${x.toma?.toma}`).join(' '), 'ficha motores[]');
}

// ------------------------------------------------------------------ lineas por mes y por lote
for (const Lc of LINEAS) {
  const base = `${AUD}/${Lc.dir}`;
  const eq = leerCsv(`${base}/equipos_por_corte.csv`).filter((r) => r.corte.startsWith('Mes ') && r.tipo === 'CERO');
  const horas: Record<string, number> = {}; for (const r of eq) horas[r.equipo] = Math.max(horas[r.equipo] ?? 0, dec(r.horas_marcha));
  const ceros = Object.entries(horas).filter(([, h]) => h > 0).map(([c]) => c).sort();
  const cMain = Object.entries(horas).sort((a, b) => b[1] - a[1])[0]?.[0] ?? null;
  caso = Lc.caso; ctx = 'mes';
  await periodoLinea(Lc.n, Lc.d0, Lc.d1, ceros, cMain, null);
  const cortes = leerCsv(`${base}/cortes_linea.csv`).filter((r) => r.corte.endsWith(' completo'));
  for (const c of cortes) {
    const cod = c.corte.replace(' completo', ''); const a = c.desde_col.slice(0, 10), z = c.hasta_col.slice(0, 10);
    ctx = `lote ${cod}`; const id = loteId(cod); pd = a; ph = z;
    const cl = leerCsv(`${base}/equipos_por_corte.csv`).filter((r) => r.corte === c.corte && r.tipo === 'CERO' && dec(r.horas_marcha) > 0).map((r) => r.equipo);
    await periodoLinea(Lc.n, a, z, [...new Set(cl)].sort(), null, cod);
    if (id) {
      const d = await call('detalle', () => prod.leerDetalleLoteC3(id, { desde: dia5(a), hasta: finEx(z) }, AHORA));
      const loc = (iso: string) => new Date(new Date(iso).getTime() - 5 * 3600e3).toISOString().slice(0, 16).replace('T', ' ');
      add('Producción', 'detalle.inicio', d?.lote?.inicio ? loc(d.lote.inicio) : '', 'produccion/lote detalle lote.inicio (hora Colombia)'); add('Producción', 'detalle.fin', d?.lote?.fin ? loc(d.lote.fin) : '', 'detalle lote.fin (hora Colombia)');
      for (const x of d?.ceros ?? []) { add('Producción', `detalle.${x.cero}.kwh`, x.kwh, 'detalle ceros[].kwh'); add('Producción', `detalle.${x.cero}.horas`, x.horas, 'detalle ceros[].horas (suma de motores, D-01)'); add('Producción', `detalle.${x.cero}.arranques`, x.arranques, 'detalle ceros[].arranques'); }
      const dias = d?.dias ?? []; add('Producción', 'detalle.piezas_dias', dias.reduce((s: number, x: any) => s + (x.piezas ?? 0), 0), 'detalle dias[].piezas (suma)');
      const el = await call('energia_lote', () => en.leerEnergiaC3({ desde: dia5(a), hasta: finEx(z), lote: id }, true, AHORA));
      add('Energía y costos', 'porlote.kwh_linea', el?.flujo?.lineas?.find((x: any) => x.linea === Lc.n)?.kwh, 'energia ?lote= flujo.lineas[linea].kwh');
    }
  }
}

// ------------------------------------------------------------------ 7 ventanas de CERO
const VENT = leerCsv(`${AUD}/CEROS/cero_resumen.csv`);
for (const v of VENT) {
  const c = v.cero, a = v.desde_col.slice(0, 10), zEx = v.hasta_col.slice(0, 10), z = new Date(new Date(zEx + 'T00:00:00Z').getTime() - DIA).toISOString().slice(0, 10);
  const lin = Number(v.linea.replace('L', ''));
  const f = (s: string) => `${s.slice(8, 10)}/${s.slice(5, 7)}`;
  caso = `${c} · ${f(a)}–${f(z)}/${a.slice(5, 7)}`; ctx = 'ventana'; pd = a; ph = z;
  const desde = dia5(a), hasta = finEx(z);
  await dash(c, desde, hasta, '', ''); await ficha(c, desde, hasta);
  const e = await call('energia', () => en.leerEnergiaC3({ desde, hasta }, true, AHORA));
  const x = e?.equipos?.find((q: any) => q.codigo === c); add('Energía y costos', `cero.${c}.kwh`, x?.kwh, 'energia equipos[CERO].kwh (ventana)', 'anota si la pantalla muestra los 5 días o todo el mes');
  const ec = e?.flujo?.ceros?.find((q: any) => q.cero === c); add('Energía y costos', `cero.${c}.horas`, ec?.horas, 'energia flujo.ceros[].horas'); add('Energía y costos', `cero.${c}.linea`, ec?.linea ?? x?.linea, 'energia flujo.ceros[].linea');
  const mo = await call('momento', () => pe.leerMomento({ linea: String(lin), desde, hasta }, AHORA));
  add('Producción', 'producto_del_periodo', mo?.lote ? `${mo.lote.codigo} · ${mo.lote.producto}` : '', 'periodo/momento lote (lote de mayor solape en la línea)');
  add('Producción', 'lotes_de_la_linea_en_periodo', (mo?.lotes ?? []).map((l: any) => `${l.codigo} ${l.producto}`).join(' | '), 'periodo/momento lotes[]');
  const cm = mo?.ceros?.find((q: any) => q.codigo === c); add('Planta', `caja.${c}`, cm?.cajaCodigo ?? '', 'periodo/momento ceros[].cajaCodigo (vacío si no estaba en la línea elegida)');
  const b = await call('bandeja', () => ba.leerBandeja({ linea: String(lin), cero: c, desde, hasta }, AHORA));
  for (const r of b?.pareto ?? []) add('Bandeja', `pareto.${r.causa}`, r.minutos, 'bandeja pareto[] con filtro CERO');
  // por mes: cada mes que toca la ventana
  const meses = [...new Set([a.slice(0, 7), z.slice(0, 7)])];
  for (const ms of meses) {
    const [Y, M] = ms.split('-').map(Number); const d0 = `${ms}-01`, d1 = new Date(Date.UTC(Y, M, 0)).toISOString().slice(0, 10);
    const ctxA = ctx; ctx = `ventana · mes ${ms}`; pd = d0; ph = d1;
    const em = await call('energia_mes', () => en.leerEnergiaC3({ desde: dia5(d0), hasta: finEx(d1) }, true, AHORA));
    add('Energía y costos', `cero.${c}.kwh_mes`, em?.equipos?.find((q: any) => q.codigo === c)?.kwh, 'energia mes equipos[CERO].kwh');
    const k = await call('kpi', () => mt.leerKpi({ mes: ms })); const kz = k?.porCero?.find((q: any) => q.etiqueta === c);
    add('Mantenimiento', `kpi.${c}.horasMarcha_mes`, kz?.horasMarcha, 'mantenimiento/kpi porCero[].horasMarcha'); add('Mantenimiento', `kpi.${c}.fallas_mes`, kz?.fallas, 'kpi porCero[].fallas');
    await dash(c, dia5(d0), finEx(d1), '', 'mes.');
    ctx = ctxA; pd = a; ph = z;
  }
}
const cab = ['caso', 'contexto', 'desde', 'hasta', 'pestana', 'clave', 'valor', 'fuente', 'nota'];
fs.writeFileSync(OUTCSV, '\uFEFF' + [cab, ...rows].map((r) => r.map(csvq).join(';')).join('\n'));
console.log('filas', rows.length, 'errores', rows.filter((r) => r[4] === 'ERROR').length);
await sql.close();
