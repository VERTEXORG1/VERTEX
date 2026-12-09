const n0 = new Intl.NumberFormat('es-CO', { maximumFractionDigits: 0 });
const cache = new Map<number, Intl.NumberFormat>();

/** Número con coma decimal y `d` decimales fijos (1.234,50) */
export function fx(v: number, d = 0): string {
  if (d === 0) return n0.format(v);
  let f = cache.get(d);
  if (!f) {
    f = new Intl.NumberFormat('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d });
    cache.set(d, f);
  }
  return f.format(v);
}

/** MB → «1,42 GB» o «186 MB» */
export function tamanoMb(mb: number): string {
  return mb >= 1024 ? `${fx(mb / 1024, 2)} GB` : `${fx(mb, 0)} MB`;
}

/** Bytes → «186 MB», «412 kB» */
export function tamanoBytes(b: number): string {
  if (b >= 1024 ** 3) return `${fx(b / 1024 ** 3, 2)} GB`;
  if (b >= 1024 ** 2) return `${fx(b / 1024 ** 2, 0)} MB`;
  return `${fx(b / 1024, 0)} kB`;
}
