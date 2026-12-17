import sql from 'mssql';
import type { Valor } from './archivo-formato';

/*
 * Carga masiva de la restauración de prueba: convierte los valores del archivo (texto) al valor JS
 * que espera `mssql` bulk, con el tipo EXACTO de la columna destino. La restauración compara después
 * con CHECKSUM por fila: nada puede cambiar. Si un tipo o valor no tiene conversión segura, se lanza
 * un error (mejor fallar que cambiar datos). Fechas: el archivo trae ISO UTC sin zona; se construye
 * un Date en UTC y el pool usa useUTC = true (valor por defecto de mssql/tedious).
 */

export interface ColumnaDestino {
  name: string;
  tipo: string;
  max_length: number;
  precision: number;
  scale: number;
  is_nullable: boolean | number;
}

export const SQL_COLUMNAS_DESTINO = (base: string) =>
  `SELECT c.name, ty.name AS tipo, c.max_length, c.precision, c.scale, c.is_nullable
   FROM [${base}].sys.columns c JOIN [${base}].sys.types ty ON ty.user_type_id = c.user_type_id
   WHERE c.object_id = OBJECT_ID(@obj)`;

const largo = (c: ColumnaDestino) => (c.max_length < 0 ? sql.MAX : c.tipo === 'nvarchar' ? c.max_length / 2 : c.max_length);

/** Tipo de mssql idéntico al de la columna destino */
export function tipoMssql(c: ColumnaDestino): sql.ISqlType | (() => sql.ISqlType) {
  switch (c.tipo) {
    case 'int': return sql.Int;
    case 'bigint': return sql.BigInt;
    case 'smallint': return sql.SmallInt;
    case 'tinyint': return sql.TinyInt;
    case 'bit': return sql.Bit;
    case 'decimal': return sql.Decimal(c.precision, c.scale);
    case 'numeric': return sql.Numeric(c.precision, c.scale);
    case 'float': return sql.Float;
    case 'real': return sql.Real;
    case 'datetime2': return sql.DateTime2(c.scale);
    case 'datetime': return sql.DateTime;
    case 'date': return sql.Date;
    case 'time': return sql.Time(c.scale);
    case 'uniqueidentifier': return sql.UniqueIdentifier;
    case 'varchar': return sql.VarChar(largo(c));
    case 'nvarchar': return sql.NVarChar(largo(c));
    case 'char': return sql.Char(c.max_length);
    case 'nchar': return sql.NChar(c.max_length / 2);
    case 'varbinary': return sql.VarBinary(largo(c));
    case 'binary': return sql.VarBinary(c.max_length); // mssql no tiene Binary; el valor se exige de largo exacto
    default: throw new Error(`Tipo de columna sin conversión segura: ${c.tipo} (${c.name})`);
  }
}

const ENTERO = /^-?\d+$/;
const DECIMAL = /^-?\d+(\.\d+)?$/;
const FECHA = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?$/;

function falla(c: ColumnaDestino, v: unknown): never {
  throw new Error(`Valor no convertible para ${c.name} (${c.tipo}): ${JSON.stringify(v)}`);
}

/** Valor del archivo → valor JS para el bulk de mssql */
export function convertirValor(v: Valor, c: ColumnaDestino): unknown {
  if (v === null) {
    if (!c.is_nullable) throw new Error(`NULL en la columna ${c.name}, que no admite NULL`);
    return null;
  }
  const binario = c.tipo === 'varbinary' || c.tipo === 'binary';
  if (typeof v === 'object') {
    if (!binario || !/^([0-9A-Fa-f]{2})*$/.test(v.hex)) falla(c, v);
    const b = Buffer.from(v.hex, 'hex');
    if (c.tipo === 'binary' && b.length !== c.max_length) falla(c, v);
    return b;
  }
  if (binario) falla(c, v);
  switch (c.tipo) {
    case 'int': case 'smallint': case 'tinyint': case 'bigint': {
      if (!ENTERO.test(v)) falla(c, v);
      const n = Number(v);
      if (!Number.isSafeInteger(n)) falla(c, v);
      return n;
    }
    case 'bit':
      if (v === '1') return true;
      if (v === '0') return false;
      return falla(c, v);
    case 'decimal': case 'numeric': {
      if (!DECIMAL.test(v)) falla(c, v);
      const [entera, frac = ''] = v.replace('-', '').split('.');
      // doble precisión exacta solo hasta 15 cifras; con más cifras o escala distinta cambiaría el valor
      if (entera.replace(/^0+(?=\d)/, '').length + frac.length > 15 || frac.length > c.scale) falla(c, v);
      return Number(v);
    }
    case 'float': case 'real': {
      const n = Number(v);
      if (v.trim() === '' || !Number.isFinite(n)) falla(c, v);
      return n;
    }
    case 'datetime2': case 'datetime': case 'date': case 'time': {
      if (!FECHA.test(v)) falla(c, v);
      if (c.tipo === 'datetime2' && c.scale > 3) throw new Error(`datetime2(${c.scale}) en ${c.name}: el archivo solo guarda milisegundos`);
      const d = new Date(`${v}Z`);
      if (Number.isNaN(d.getTime())) falla(c, v);
      return d;
    }
    case 'uniqueidentifier': case 'varchar': case 'nvarchar': case 'char': case 'nchar':
      return v;
    default:
      throw new Error(`Tipo de columna sin conversión segura: ${c.tipo} (${c.name})`);
  }
}

/** Arma un lote como sql.Table (sin crearla: ya existe en la base temporal) */
export function armarTabla(nombreCompleto: string, columnasArchivo: string[], destino: ColumnaDestino[], filas: Valor[][]): sql.Table {
  const defs = columnasArchivo.map((n) => {
    const d = destino.find((x) => x.name.toLowerCase() === n.toLowerCase());
    if (!d) throw new Error(`La columna ${n} no existe en ${nombreCompleto}`);
    return d;
  });
  const tabla = new sql.Table(nombreCompleto);
  tabla.create = false;
  defs.forEach((d, i) => tabla.columns.add(columnasArchivo[i], tipoMssql(d), { nullable: !!d.is_nullable }));
  for (const f of filas) tabla.rows.add(...(defs.map((d, i) => convertirValor(f[i], d)) as (string | number | boolean | Buffer | Date | null)[]));
  return tabla;
}
