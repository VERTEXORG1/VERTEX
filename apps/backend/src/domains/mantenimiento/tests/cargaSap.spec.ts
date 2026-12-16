import ExcelJS from 'exceljs';
import { describe, expect, it } from 'vitest';
import { ErrorArchivoSap, MAX_FILAS_SAP, MSG_NO_XLSX, codigoCero, fechaDe, leerExcelSap, normalizar, numeroOrden, plantillaSap } from '../cargaSap';

type Celda = string | number | Date | null;
const TIT = ['Orden', 'Equipo', 'Fecha programada', 'Fecha última orden', 'Tipo', 'Descripción'];
const fila = (o: Partial<Record<'n' | 'eq' | 'prog' | 'ult' | 'tipo' | 'desc', Celda>> = {}): Celda[] => {
  const d = { n: '4000001', eq: 'CERO-009', prog: '15/12/2026', ult: '01/09/2026', tipo: 'Eléctrico', desc: 'Preventivo', ...o }; // null explicito = celda vacia
  return [d.n, d.eq, d.prog, d.ult, d.tipo, d.desc];
};

/** Libro con una hoja de datos; `antes` = filas de relleno antes del titulo; `hojaVacia` = una hoja previa sin datos. */
async function libro(titulos: string[], filas: Celda[][], op: { antes?: number; hojaVacia?: boolean } = {}): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  if (op.hojaVacia) wb.addWorksheet('Portada').addRow(['Informe de SAP', 'sin datos de ordenes']);
  const h = wb.addWorksheet('Datos');
  for (let i = 0; i < (op.antes ?? 0); i++) h.addRow([`Reporte SAP PM linea ${i + 1}`]);
  h.addRow(titulos);
  for (const f of filas) h.addRow(f);
  return Buffer.from(await wb.xlsx.writeBuffer());
}

describe('titulos', () => {
  it('titulos de SAP con otros nombres, tildes y signos', async () => {
    const r = await leerExcelSap(await libro(['Nº de orden', 'Equipo', 'Fe.inic.progr.', 'Fecha última orden', 'Clase de orden', 'Texto breve'], [fila()]));
    expect(r.faltan).toEqual([]);
    expect(r.errores).toEqual([]);
    expect(r.reconocidas.map((x) => x.campo)).toEqual(['numero_sap', 'equipo', 'fecha_programada', 'fecha_ultima_sap', 'tipo', 'descripcion']);
    expect(r.filas[0]).toMatchObject({ numeroSap: '4000001', cero: 'CERO-009', especialidad: 'ELECTRICA', fechaProgramada: '2026-12-15', fechaUltima: '2026-09-01', descripcion: 'Preventivo' });
  });
  it('titulos en ingles y en mayusculas, columnas sobrantes (ubicacion) ignoradas, orden de columnas distinto', async () => {
    const r = await leerExcelSap(await libro(['UBICACIÓN TÉCNICA', 'ORDER', 'EQUIPMENT', 'BASIC START DATE', 'LAST ORDER DATE', 'ORDER TYPE'], [['L1-C01', '77', 'CERO 3', '2026-12-01', '2026-10-01', 'MECÁNICO']]));
    expect(r.faltan).toEqual([]);
    expect(r.errores).toEqual([]);
    expect(r.filas[0]).toMatchObject({ numeroSap: '77', cero: 'CERO-003', especialidad: 'MECANICA', fechaProgramada: '2026-12-01', fechaUltima: '2026-10-01', descripcion: null });
    expect(r.reconocidas.some((x) => x.titulo === 'UBICACIÓN TÉCNICA')).toBe(false);
  });
  it('«Fecha última orden» no se confunde con numero de orden ni con fecha programada', async () => {
    const r = await leerExcelSap(await libro(['Fecha última orden', 'Fecha programada', 'Orden', 'Equipo', 'Tipo'], [['01/09/2026', '15/12/2026', '55', '9', 'eléctrico']]));
    expect(r.filas[0]).toMatchObject({ numeroSap: '55', fechaProgramada: '2026-12-15', fechaUltima: '2026-09-01' });
  });
  it('titulos en otra fila (hay filas de reporte antes) y en otra hoja', async () => {
    const a = await leerExcelSap(await libro(TIT, [fila()], { antes: 6 }));
    expect(a.faltan).toEqual([]);
    expect(a.filas).toHaveLength(1);
    expect(a.filas[0].fila).toBe(8); // 6 de relleno + titulo en la 7
    const b = await leerExcelSap(await libro(TIT, [fila(), fila({ n: '4000002' })], { hojaVacia: true }));
    expect(b.faltan).toEqual([]);
    expect(b.filas.map((x) => x.numeroSap)).toEqual(['4000001', '4000002']);
  });
  it('normalizar quita tildes y signos', () => {
    expect(normalizar('  N.º  de ORDEN ')).toBe('n de orden');
    expect(normalizar('Fecha última')).toBe('fecha ultima');
  });
});

describe('columnas faltantes', () => {
  it('nombra TODAS las que faltan, no solo la primera, y no lee filas', async () => {
    const r = await leerExcelSap(await libro(['Orden', 'Equipo'], [['1', 'CERO-001']]));
    expect(r.faltan).toEqual(['Fecha programada', 'Fecha de la última orden', 'Tipo de orden (eléctrico o mecánico)']);
    expect(r.filas).toEqual([]);
    expect(r.errores).toEqual([]);
    expect(r.encontradas).toEqual(['Orden', 'Equipo']);
  });
  it('sin ningun titulo reconocible: las 5 obligatorias, y la descripcion/ubicacion nunca se exigen', async () => {
    const r = await leerExcelSap(await libro(['Alfa', 'Beta'], [['x', 'y']]));
    expect(r.faltan).toHaveLength(5);
    expect(r.faltan.join()).not.toMatch(/Descripci|Ubicaci/);
    const solo = await leerExcelSap(await libro(['Orden', 'Equipo', 'Fecha programada', 'Fecha última orden', 'Tipo'], [fila()]));
    expect(solo.faltan).toEqual([]);
    expect(solo.filas).toHaveLength(1);
  });
  it('libro sin datos en ninguna hoja', async () => {
    const wb = new ExcelJS.Workbook();
    wb.addWorksheet('Vacia');
    const r = await leerExcelSap(Buffer.from(await wb.xlsx.writeBuffer()));
    expect(r.faltan).toHaveLength(5);
  });
});

describe('fechas', () => {
  it('Date de Excel, serie, texto dd/mm/aaaa, aaaa-mm-dd y serie en texto', async () => {
    const r = await leerExcelSap(await libro(TIT, [
      fila({ n: '1', prog: new Date(Date.UTC(2026, 11, 15)), ult: new Date(Date.UTC(2026, 8, 1)) }),
      fila({ n: '2', prog: 46371, ult: 46266 }),                 // serie Excel: 15/12/2026 y 01/09/2026
      fila({ n: '3', prog: '15/12/2026', ult: '1/9/2026' }),
      fila({ n: '4', prog: '2026-12-15', ult: '2026-09-01T00:00:00' }),
      fila({ n: '5', prog: '15-12-2026', ult: '01.09.26' }),
      fila({ n: '6', prog: '46371', ult: '46266.0' }),
    ]));
    expect(r.errores).toEqual([]);
    expect(r.filas).toHaveLength(6);
    for (const f of r.filas) expect([f.numeroSap, f.fechaProgramada, f.fechaUltima]).toEqual([f.numeroSap, '2026-12-15', '2026-09-01']);
  });
  it('fechaDe: sin corrimiento de zona y rechaza invalidas', () => {
    expect(fechaDe(new Date('2026-12-15T00:00:00Z'))).toBe('2026-12-15');
    expect(fechaDe('31/02/2026')).toBeNull();
    expect(fechaDe('2026-13-01')).toBeNull();
    expect(fechaDe('abc')).toBeNull();
    expect(fechaDe(12)).toBeNull();
    expect(fechaDe(true)).toBeNull();
    expect(fechaDe(null)).toBeNull();
    expect(fechaDe(new Date('x'))).toBeNull();
  });
  it('fechas invalidas o vacias: un error por fila y por campo, con fila y motivo; ultima posterior a programada', async () => {
    const r = await leerExcelSap(await libro(TIT, [
      fila({ n: '1', prog: 'pronto' }),
      fila({ n: '2', ult: '99/99/2026' }),
      fila({ n: '3', prog: null }),
      fila({ n: '4', ult: null }),
      fila({ n: '5', prog: '01/09/2026', ult: '15/12/2026' }),
    ]));
    expect(r.filas).toEqual([]);
    const m = (f: number) => r.errores.filter((e) => e.fila === f).map((e) => e.motivo).join('|');
    expect(m(2)).toMatch(/fecha programada «pronto» no es válida/);
    expect(m(3)).toMatch(/última orden «99\/99\/2026» no es válida/);
    expect(m(4)).toMatch(/Falta la fecha programada/);
    expect(m(5)).toMatch(/Falta la fecha de la última orden/);
    expect(m(6)).toMatch(/no puede ser posterior/);
    expect(r.errores.every((e) => e.fila !== null && e.motivo.length > 0)).toBe(true);
  });
  it('misma fecha en ultima y programada es valida', async () => {
    const r = await leerExcelSap(await libro(TIT, [fila({ prog: '01/09/2026', ult: '01/09/2026' })]));
    expect(r.errores).toEqual([]);
  });
});

describe('numero de orden', () => {
  it('repetido: error que nombra las dos filas; se acumulan los errores de todas las filas', async () => {
    const r = await leerExcelSap(await libro(TIT, [fila({ n: '500' }), fila({ n: '501' }), fila({ n: 500 }), fila({ n: '', eq: 'zzz' })]));
    expect(r.errores.find((e) => e.fila === 4)?.motivo).toMatch(/500 está repetido.*filas 2 y 4/);
    expect(r.errores.some((e) => e.fila === 5 && /Falta el número de orden/.test(e.motivo))).toBe(true);
    expect(r.errores.some((e) => e.fila === 5 && /no se reconoce como un CERO/.test(e.motivo))).toBe(true);
    expect(r.filas.map((f) => f.numeroSap)).toEqual(['500', '501']);
  });
  it('numeroOrden: quita .0, conserva ceros a la izquierda en texto; mas de 20 caracteres es error', async () => {
    expect(numeroOrden(4000123456)).toBe('4000123456');
    expect(numeroOrden('4000123456.0')).toBe('4000123456');
    expect(numeroOrden('000123')).toBe('000123');
    expect(numeroOrden(null)).toBe('');
    const r = await leerExcelSap(await libro(TIT, [fila({ n: '1'.repeat(21) })]));
    expect(r.errores[0].motivo).toMatch(/supera 20 caracteres/);
  });
});

describe('equipo', () => {
  it('«9», «CERO 9», «cero009», «CERO-009», 9 numerico y «Cero_9» -> CERO-009', async () => {
    const r = await leerExcelSap(await libro(TIT, ['9', 'CERO 9', 'cero009', 'CERO-009', 9, 'Cero_9', ' 009 ', 'CERO-70'].map((eq, i) => fila({ n: String(i + 1), eq }))));
    expect(r.errores).toEqual([]);
    expect(r.filas.map((f) => f.cero)).toEqual(['CERO-009', 'CERO-009', 'CERO-009', 'CERO-009', 'CERO-009', 'CERO-009', 'CERO-009', 'CERO-070']);
  });
  it('no reconocidos: texto, 4 digitos, otro prefijo, vacio', () => {
    for (const v of ['ABC', '1000', 'BOMBA-9', 'CERO-', 'CERO-9A', null]) expect(codigoCero(v)).toBeNull();
  });
  it('equipo invalido: error con fila y el texto original', async () => {
    const r = await leerExcelSap(await libro(TIT, [fila({ eq: 'MT-4' }), fila({ n: '2', eq: null })]));
    expect(r.errores).toEqual([
      { fila: 2, motivo: expect.stringContaining('«MT-4» no se reconoce como un CERO') },
      { fila: 3, motivo: 'Falta el equipo.' },
    ]);
  });
});

describe('tipo', () => {
  it('electrico/mecanico con tildes, mayusculas y frases; ambiguo, vacio o desconocido -> error', async () => {
    const r = await leerExcelSap(await libro(TIT, [
      fila({ n: '1', tipo: 'ELÉCTRICO' }), fila({ n: '2', tipo: 'mecanico' }), fila({ n: '3', tipo: 'Mantenimiento Mecánico' }), fila({ n: '4', tipo: 'Electrica' }),
      fila({ n: '5', tipo: 'Electromecánico' }), fila({ n: '6', tipo: 'Eléctrico y mecánico' }), fila({ n: '7', tipo: 'Civil' }), fila({ n: '8', tipo: null }),
    ]));
    expect(r.filas.map((f) => f.especialidad)).toEqual(['ELECTRICA', 'MECANICA', 'MECANICA', 'ELECTRICA']);
    expect(r.errores.map((e) => e.fila)).toEqual([6, 7, 8, 9]);
    expect(r.errores[0].motivo).toMatch(/eléctrico y mecánico a la vez/);
    expect(r.errores[1].motivo).toMatch(/a la vez/);
    expect(r.errores[2].motivo).toMatch(/«Civil» no es eléctrico ni mecánico/);
    expect(r.errores[3].motivo).toMatch(/Falta el tipo/);
  });
});

describe('archivo y tamano', () => {
  it('.xls antiguo, .csv, vacio y basura -> ErrorArchivoSap 400 con el mensaje', async () => {
    const xls = Buffer.concat([Buffer.from([0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]), Buffer.alloc(512)]);
    const csv = Buffer.from('Orden;Equipo;Fecha programada\n1;CERO-001;01/01/2026\n', 'utf8');
    for (const b of [xls, csv, Buffer.alloc(0), Buffer.from('PK'), Buffer.from('PK\x03\x04no es un zip valido')]) {
      const e = await leerExcelSap(b).catch((x) => x);
      expect(e).toBeInstanceOf(ErrorArchivoSap);
      expect(e).toMatchObject({ status: 400, message: MSG_NO_XLSX });
    }
    expect(MSG_NO_XLSX).toMatch(/\.xlsx/);
  });
  it('2000 filas pasan; 2001 -> un error sin fila y se corta la lectura', async () => {
    const muchas = (n: number) => Array.from({ length: n }, (_, i) => fila({ n: String(100000 + i), eq: String((i % 70) + 1) }));
    expect(MAX_FILAS_SAP).toBe(2000);
    const ok = await leerExcelSap(await libro(TIT, muchas(2000)));
    expect(ok.errores).toEqual([]);
    expect(ok.filas).toHaveLength(2000);
    const mas = await leerExcelSap(await libro(TIT, muchas(2001)));
    expect(mas.errores).toEqual([{ fila: null, motivo: expect.stringContaining('más de 2000 filas') }]);
    expect(mas.filas).toHaveLength(2000);
  }, 60_000);
  it('filas totalmente vacias se saltan sin error', async () => {
    const r = await leerExcelSap(await libro(TIT, [fila(), [null, null, null, null, null, null], fila({ n: '4000002' })]));
    expect(r.errores).toEqual([]);
    expect(r.filas.map((f) => f.fila)).toEqual([2, 4]);
  });
  it('celdas con formula (resultado), texto enriquecido y espacios duros', async () => {
    const wb = new ExcelJS.Workbook();
    const h = wb.addWorksheet('Datos');
    h.addRow(TIT);
    h.addRow([{ formula: '2+2', result: 4 }, { richText: [{ text: 'CERO' }, { text: '-009' }] }, new Date(Date.UTC(2026, 11, 15)), '01/09/2026', 'Eléctrico ', 'x']);
    const r = await leerExcelSap(Buffer.from(await wb.xlsx.writeBuffer()));
    expect(r.errores).toEqual([]);
    expect(r.filas[0]).toMatchObject({ numeroSap: '4', cero: 'CERO-009', especialidad: 'ELECTRICA' });
  });
});

describe('plantilla', () => {
  it('se descarga como xlsx valido con hojas Órdenes y Ayuda; vacia no da filas ni errores ni faltantes', async () => {
    const buf = await plantillaSap();
    expect(buf.subarray(0, 2).toString()).toBe('PK');
    const r = await leerExcelSap(buf);
    expect(r).toMatchObject({ faltan: [], errores: [], filas: [] });
    expect(r.reconocidas).toHaveLength(6);
  });
  it('llenada y vuelta a leer: lee la hoja Órdenes (no la de Ayuda), formatos de fecha dd/mm/aaaa', async () => {
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load((await plantillaSap()) as unknown as ArrayBuffer);
    expect(wb.worksheets.map((h) => h.name)).toEqual(['Órdenes', 'Ayuda']);
    const h = wb.getWorksheet('Órdenes') as ExcelJS.Worksheet;
    h.addRow(['4000200001', 'CERO-001', new Date(Date.UTC(2026, 11, 15)), new Date(Date.UTC(2026, 8, 1)), 'Eléctrico', 'uno']);
    h.addRow(['4000200002', '2', new Date(Date.UTC(2027, 0, 5)), new Date(Date.UTC(2026, 9, 5)), 'Mecánico', null]);
    const r = await leerExcelSap(Buffer.from(await wb.xlsx.writeBuffer()));
    expect(r.errores).toEqual([]);
    expect(r.filas).toEqual([
      { fila: 2, numeroSap: '4000200001', cero: 'CERO-001', especialidad: 'ELECTRICA', fechaProgramada: '2026-12-15', fechaUltima: '2026-09-01', descripcion: 'uno' },
      { fila: 3, numeroSap: '4000200002', cero: 'CERO-002', especialidad: 'MECANICA', fechaProgramada: '2027-01-05', fechaUltima: '2026-10-05', descripcion: null },
    ]);
  });
  it('el ejemplo de la hoja Ayuda es una fila valida si estuviera en la hoja de datos', async () => {
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load((await plantillaSap()) as unknown as ArrayBuffer);
    const ej = (wb.getWorksheet('Ayuda') as ExcelJS.Worksheet).getRow(2).values as Celda[];
    const dest = wb.getWorksheet('Órdenes') as ExcelJS.Worksheet;
    dest.addRow(ej.slice(1));
    const r = await leerExcelSap(Buffer.from(await wb.xlsx.writeBuffer()));
    expect(r.errores).toEqual([]);
    expect(r.filas[0]).toMatchObject({ numeroSap: '4000123456', cero: 'CERO-009', especialidad: 'ELECTRICA', fechaProgramada: '2026-12-15', fechaUltima: '2026-09-01' });
  });
});
