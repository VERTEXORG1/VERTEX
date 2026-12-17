import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    // New *.spec.ts files must be added here
    include: [
      'src/domains/identity/tests/**/*.spec.ts',
      'src/domains/equipos/tests/**/*.spec.ts',
      'src/domains/admin-sondas/tests/**/*.spec.ts',
      'src/domains/admin-planta/tests/**/*.spec.ts',
      'src/domains/arbol/tests/**/*.spec.ts',
      'src/domains/periodo/tests/**/*.spec.ts',
      'src/domains/bandeja/tests/**/*.spec.ts',
      'src/domains/mantenimiento/tests/**/*.spec.ts',
      'src/domains/energia/tests/**/*.spec.ts',
      'src/domains/red/tests/**/*.spec.ts',
      'src/domains/graficas/tests/**/*.spec.ts',
      'src/domains/series/tests/**/*.spec.ts',
      'src/domains/cambios-estado/tests/**/*.spec.ts',
      'src/domains/auditoria/tests/**/*.spec.ts',
      'src/domains/produccion/tests/**/*.spec.ts',
      'src/domains/admin-espacio/tests/**/*.spec.ts',
      'src/domains/admin-modelos/tests/**/*.spec.ts',
      'src/domains/admin-roles/tests/**/*.spec.ts',
      'src/domains/admin-tablas/tests/**/*.spec.ts',
      'src/domains/retencion/tests/**/*.spec.ts',
      'src/domains/captura/tests/**/*.spec.ts',
      'src/__tests__/*.spec.ts',
      'src/__tests__/e2e/auth-permissions.e2e.spec.ts'],
    // Test-only signing key; the real one comes from apps/backend/.env
    env: { JWT_SECRET: 'clave-solo-para-pruebas' },
    // Permisos por pestaña falsos (sin base) para las pruebas de rutas
    setupFiles: ['src/__tests__/setup-permisos.ts'],
    // bcrypt with 12 rounds: a few hundred ms per hash
    testTimeout: 30_000,
  },
});
