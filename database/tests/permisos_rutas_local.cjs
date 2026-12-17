/* Comprobación real contra el servidor local (localhost:3100, VERTEX_V2) con los siete usuarios de prueba. Solo lee; las escrituras van con cuerpo inválido (no guardan).
 * Uso, desde 06_PROYECTO/database:  node tests/permisos_rutas_local.cjs   (las claves salen de respaldos/usuarios_prueba.txt y no se imprimen) */
const fs = require('node:fs'), path = require('node:path');
const API = 'http://localhost:3100';
const us = fs.readFileSync(path.join(__dirname, '../respaldos/usuarios_prueba.txt'), 'utf8').split(/\r?\n/).slice(1).filter(Boolean).map((l) => l.split('  /  '));
const OPE = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'PRODUCCION', 'ENERGIA', 'RED'], TEC = [...OPE, 'MANTENIMIENTO', 'BANDEJA'], TODO = [...TEC, 'GRAFICAS'];
const ESP = {
  TECNICO_OPERATIVO: [OPE, [], false], TECNICO_MECANICO: [TEC, ['BANDEJA'], false], TECNICO_ELECTRICO: [TEC, ['BANDEJA'], false],
  ING_MANT_MECANICO: [TODO, [], true], ING_MANT_ELECTRICO: [TODO, [], true], GERENTE: [TODO, [], true],
  DIRECTOR_PRODUCCION: [[...OPE, 'BANDEJA', 'GRAFICAS'], ['PRODUCCION'], true],
};
const R = '?desde=2026-11-01T05:00:00.000Z&hasta=2026-12-01T05:00:00.000Z';
const LEE = [['DASHBOARD', '/api/dashboard/resumen' + R + '&cero=CERO-001'], ['EQUIPOS', '/api/equipos/CERO-001/ficha'], ['BANDEJA', '/api/bandeja' + R], ['MANTENIMIENTO', '/api/mantenimiento'],
  ['PRODUCCION', '/api/produccion/c3' + R], ['ENERGIA', '/api/energia/c3' + R], ['RED', '/api/red/c3' + R], ['GRAFICAS', '/api/graficas/objetos'], ['*', '/api/arbol'], ['ADMINISTRACION', '/api/admin/roles'], ['ADMINISTRACION', '/api/identity/usuarios']];
const ESC = [['BANDEJA', 'POST', '/api/bandeja/caso/EV:0/gestionar'], ['MANTENIMIENTO', 'POST', '/api/mantenimiento/ordenes/sap'], ['PRODUCCION', 'POST', '/api/produccion/programa'], ['GRAFICAS', 'POST', '/api/graficas/vistas'], ['ADMINISTRACION', 'PUT', '/api/admin/roles/rol/GERENTE']];
// Campos en pesos con valor en cualquier nivel de la respuesta
const PESOS = /^(copKwh|copM2|cop|manoObraCop|repuestosCop|tarifaVigente|precioM2)$/;
const conPesos = (o, k = '') => (o && typeof o === 'object' ? Object.entries(o).reduce((n, [c, v]) => n + conPesos(v, Array.isArray(o) ? k : c), 0) : PESOS.test(k) && o !== null ? 1 : 0);
(async () => {
  let n = 0, mal = 0;
  const ver = (ok, t) => { n += 1; if (!ok) { mal += 1; console.log('FALLO', t); } };
  for (const [u, c, rol] of us) {
    const l = await fetch(API + '/api/identity/login', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ credential: u, password: c }) });
    const s = await l.json(); ver(l.status === 200 && s.token, `${u} entra: ${l.status} ${s.error ?? Object.keys(s)}`); if (!s.token) continue;
    const h = { authorization: `Bearer ${s.token}` }, [vis, edi, pesos] = ESP[rol];
    const p = await (await fetch(API + '/api/identity/permisos', { headers: h })).json();
    ver(Object.entries(p.niveles).every(([k, v]) => v === (edi.includes(k) ? 'EDITAR' : vis.includes(k) ? 'VER' : 'NO')) && p.verCostos === pesos, `${u} permisos`);
    const det = [];
    for (const [t, ruta] of LEE) {
      const r = await fetch(API + ruta, { headers: h }), esp = t === '*' || vis.includes(t) ? 200 : 403;
      const b = await r.json().catch(() => null); ver(r.status === esp, `${u} GET ${ruta}: ${r.status}, se esperaba ${esp} ${r.status >= 400 ? b?.error : ''}`);
      if (esp === 200 && ['ENERGIA', 'BANDEJA'].includes(t)) { const k = conPesos(b); det.push(`${t} pesos=${k}`); ver(pesos ? k > 0 : k === 0, `${u} ${t}: campos con pesos ${k}`); }
    }
    for (const [t, m, ruta] of ESC) {
      const r = await fetch(API + ruta, { method: m, headers: { ...h, 'content-type': 'application/json' }, body: '{}' });
      ver(edi.includes(t) ? r.status === 400 || r.status === 404 : r.status === 403, `${u} ${m} ${ruta}: ${r.status}`);
    }
    console.log('RES', u, rol, det.join(' · '));
  }
  console.log(`TOTAL ${n} comprobaciones, ${mal} fallos`);
})();
