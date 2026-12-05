/*
 * Cierre de un mes ya COMPILADO (F07 · S2 · etapa 4): exporta un archivo por línea (y uno
 * de planta), registra copias simuladas, restaura en una base temporal y compara, archiva
 * y purga. Copias simuladas: solo en VERTEX_PRUEBA (el procedimiento lo exige).
 *
 *   npx tsx --env-file=.env scripts/retencion-cerrar-mes.ts --mes 2025-02 --dir ./archivo --actor <usuario> [--sin-purga]
 *
 * Necesita un login que pueda crear y borrar bases (la temporal VERTEX_RESTAURA_*).
 * Sale con código 1 si la restauración tiene diferencias o algo falla.
 */
import sql from 'mssql';
import { cerrarMes } from '../src/domains/retencion/retencion.service';

function arg(nombre: string): string | undefined {
  const i = process.argv.indexOf(`--${nombre}`);
  const v = i > 0 ? process.argv[i + 1] : undefined;
  return v && !v.startsWith('--') ? v : undefined;
}

function requerida(nombre: string): string {
  const v = process.env[nombre];
  if (!v) throw new Error(`Falta la variable de entorno ${nombre}`);
  return v;
}

async function main() {
  const mes = arg('mes');
  const dir = arg('dir');
  const actor = arg('actor');
  if (!mes || !dir || !actor) throw new Error('Uso: --mes AAAA-MM --dir <carpeta> --actor <usuario> [--sin-purga]');
  await sql.connect({
    server: requerida('DB_SERVER'),
    port: Number(process.env.DB_PORT ?? 1433),
    user: requerida('DB_USER'),
    password: requerida('DB_PASSWORD'),
    database: requerida('DB_NAME'),
    requestTimeout: 600_000,
    options: { encrypt: true, trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE !== 'false' },
  });
  try {
    const u = await new sql.Request().input('u', sql.NVarChar(100), actor).query('SELECT usuario_id FROM dbo.Usuarios WHERE username = @u');
    const actorId = u.recordset[0]?.usuario_id as string | undefined;
    if (!actorId) throw new Error(`No existe el usuario ${actor}`);
    const r = await cerrarMes(actorId, mes, dir, { purgar: !process.argv.includes('--sin-purga') });
    console.log(JSON.stringify(r, null, 2));
    if (r.restauracion.diferencias.length > 0 || !r.archivado) process.exitCode = 1;
  } finally {
    await sql.close();
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : err);
  process.exitCode = 1;
});
