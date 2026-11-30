import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Console guard. The module is imported again per test so DEMO_MODE can change. */

function tokenCon(rol: string[]): string {
  const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
  const exp = Math.floor(Date.now() / 1000) + 3600;
  return `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol, exp })}.x`;
}

beforeEach(() => {
  sessionStorage.clear();
  vi.resetModules();
});

afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe('RequiereAdmin', () => {
  async function pintar() {
    const { RequiereAdmin } = await import('./RequiereAdmin');
    render(
      <RequiereAdmin>
        <p>Contenido de la consola</p>
      </RequiereAdmin>,
    );
  }

  it('muestra el contenido al Administrador', async () => {
    sessionStorage.setItem('vx_token', tokenCon(['ADMINISTRADOR']));
    await pintar();
    expect(screen.getByText('Contenido de la consola')).toBeTruthy();
  });

  it('oculta el contenido a otros roles y sin sesión', async () => {
    sessionStorage.setItem('vx_token', tokenCon(['ING_MANTENIMIENTO']));
    await pintar();
    expect(screen.queryByText('Contenido de la consola')).toBeNull();
    cleanup();
    sessionStorage.clear();
    await pintar();
    expect(screen.queryByText('Contenido de la consola')).toBeNull();
  });
});

describe('puedeVerConsola', () => {
  it('solo el Administrador la ve', async () => {
    const { puedeVerConsola } = await import('./puedeVerConsola');
    sessionStorage.setItem('vx_token', tokenCon(['ADMINISTRADOR']));
    expect(puedeVerConsola()).toBe(true);
    sessionStorage.setItem('vx_token', tokenCon(['ING_MANTENIMIENTO']));
    expect(puedeVerConsola()).toBe(false);
    sessionStorage.clear();
    expect(puedeVerConsola()).toBe(false);
  });
});
