import { createApp } from './app';
import { iniciarTareaDiaria } from './domains/admin-espacio/admin-espacio.service';
import { iniciarDetector } from './domains/cambios-estado/cambios-estado.service';
import { iniciarCalculoGas } from './domains/gas/calculo.service';
import { iniciarConfirmadorHoras, iniciarRecalculoFinTentativo } from './domains/produccion/produccion.service';
import { iniciarResumenDiario } from './domains/retencion/resumenDiario.tarea';
import { conectarConReintentos } from './shared/db';

// 3000 on the PC; the server sets PORT because Synerbot already uses 3000
const PORT = Number(process.env.PORT ?? 3000);

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Falta la variable de entorno ${name} (ver apps/backend/.env.example)`);
  }
  return value;
}

async function main() {
  // Fail fast: the login cannot sign tokens without it
  requireEnv('JWT_SECRET');

  const config = {
    server: requireEnv('DB_SERVER'),
    port: Number(process.env.DB_PORT ?? 1433),
    user: requireEnv('DB_USER'),
    password: requireEnv('DB_PASSWORD'),
    database: requireEnv('DB_NAME'),
    // Default 15 s. planta.resumen_estados over all the data takes ~2 s, but
    // the first call after SQL Server restarts (empty cache) can take ~10 s
    requestTimeout: 30_000,
    // Conexiones siempre abiertas: con min 0 (por defecto) se cierran a los 30 s sin uso y la siguiente pestaña tarda ~0,6 s más en reabrirlas
    pool: { max: 10, min: 8, idleTimeoutMillis: 30_000 },
    options: {
      encrypt: true,
      // Local SQL Server uses a self-signed certificate; set to "false"
      // against a server with a trusted certificate
      trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE !== 'false',
    },
  };

  // The port opens at once: until SQL Server answers, /health reports
  // db "sin conexión" and the data routes answer 503
  // HOST=127.0.0.1 on the server: only nginx (local) may reach the API
  const HOST = process.env.HOST ?? '0.0.0.0';
  createApp().listen(PORT, HOST, () => {
    console.log(`VERTEX backend escuchando en http://${HOST}:${PORT}`);
  });

  // Global pool (services use `new sql.Request()` on it), retried until it connects
  await conectarConReintentos(config);

  // "Cambió de estado" (V013): revisa los puntos cada 5 min
  iniciarDetector();

  // Programa de producción (V015): confirma horas reales y sella tramos cada 5 min
  iniciarConfirmadorHoras();

  // Fin tentativo de los lotes (dec. 121): recalcula al inicio de cada hora
  iniciarRecalculoFinTentativo();

  // Resumen diario (V098): cada 5 min los últimos días; de noche lo compara con las lecturas
  iniciarResumenDiario();

  // Cálculo de GLP (V111): al arrancar, cada 5 min y al anotar; trae el clima cada hora
  iniciarCalculoGas();

  // Retención (V016): al arrancar y cada 24 h compila el mes anterior y purga
  iniciarTareaDiaria();
}

main().catch((err: unknown) => {
  console.error('No se pudo iniciar el servidor:', err instanceof Error ? err.message : err);
  process.exit(1);
});
