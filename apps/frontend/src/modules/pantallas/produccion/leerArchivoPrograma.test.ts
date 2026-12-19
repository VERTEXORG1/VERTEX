import { describe, expect, it } from 'vitest';
import JSZip from 'jszip';
import { aTextoCanonico, leerArchivoPrograma, unirProgramas } from './leerArchivoPrograma';

const ENC = 'Producto\tFormato\tLínea\tInicio\tFin\tm²';
async function archivo(nombre: string, ficheros: Record<string, string>) {
  const z = new JSZip();
  for (const [k, v] of Object.entries(ficheros)) z.file(k, v);
  const buf = await z.generateAsync({ type: 'arraybuffer' });
  return new File([buf], nombre);
}

describe('leerArchivoPrograma', () => {
  it('xlsx: sharedStrings, fecha serial, otro orden y columna extra', async () => {
    const f = await archivo('x.xlsx', {
      'xl/workbook.xml': '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="H" sheetId="1" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
      'xl/sharedStrings.xml': '<sst><si><t>Línea</t></si><si><t>Producto</t></si><si><t>Piezas/min</t></si><si><t>Inicio</t></si><si><t>Fin</t></si><si><t>m²</t></si><si><t>Mármol</t></si></sst>',
      'xl/worksheets/sheet1.xml': '<worksheet><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="D1" t="s"><v>2</v></c><c r="E1" t="s"><v>3</v></c><c r="F1" t="s"><v>4</v></c><c r="G1" t="s"><v>5</v></c></row><row r="2"><c r="A2"><v>1</v></c><c r="B2" t="s"><v>6</v></c><c r="D2"><v>12</v></c><c r="E2"><v>46023</v></c><c r="F2"><v>46030.5</v></c><c r="G2"><v>1234.5</v></c></row></sheetData></worksheet>',
    });
    expect(await leerArchivoPrograma(f)).toBe(`${ENC}\nMármol\t\t1\t01/01/2026\t08/01/2026 12:00\t1234,5`);
  });
  it('docx con tabla', async () => {
    const c = (t: string) => `<w:tc><w:p><w:r><w:t>${t}</w:t></w:r></w:p></w:tc>`;
    const tr = (...t: string[]) => `<w:tr>${t.map(c).join('')}</w:tr>`;
    const f = await archivo('x.docx', {
      'word/document.xml': `<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:tbl>${tr('Producto', 'Formato', 'Línea', 'Desde', 'Hasta', 'm2')}${tr('Gris', '60x60', 'L2', '02/01/2026', '05/01/2026', '900')}</w:tbl></w:body></w:document>`,
    });
    expect(await leerArchivoPrograma(f)).toBe(`${ENC}\nGris\t60x60\tL2\t02/01/2026\t05/01/2026\t900`);
  });
  it('csv con ; y comillas', async () => {
    const f = new File(['\uFEFFProducto;Formato;Linea;Inicio;Fin;m2\n"Beige; claro";60x60;1;01/01/2026;02/01/2026;"1.000,5"\n'], 'x.csv');
    expect(await leerArchivoPrograma(f)).toBe(`${ENC}\nBeige; claro\t60x60\t1\t01/01/2026\t02/01/2026\t1.000,5`);
  });
  it('txt con tabuladores y orden viejo sin encabezado', async () => {
    const f = new File(['1\tGris\t60x60\t01/01/2026\t02/01/2026\t500\n'], 'x.txt');
    expect(await leerArchivoPrograma(f)).toBe(`${ENC}\nGris\t60x60\t1\t01/01/2026\t02/01/2026\t500`);
  });
  it('aTextoCanonico y unirProgramas', () => {
    expect(aTextoCanonico('sin\tencabezado')).toBe('sin\tencabezado');
    const a = aTextoCanonico('Producto;Formato;Línea;Inicio;Fin;m²\nA;1;1;x;y;2');
    const u = unirProgramas([a, `${ENC}\nB\t1\t2\tx\ty\t3\n\n`]);
    expect(u).toBe(`${ENC}\nA\t1\t1\tx\ty\t2\nB\t1\t2\tx\ty\t3`);
  });
  it('extensión no admitida', async () => {
    await expect(leerArchivoPrograma(new File(['x'], 'x.pdf'))).rejects.toThrow('Formato no admitido: usa .xlsx, .docx, .csv o .txt');
  });
});
