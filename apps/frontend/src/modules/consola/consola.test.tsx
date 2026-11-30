import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Console guard and option selector. The module is imported again per test so DEMO_MODE can change. */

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

describe('SelectorOpcion', () => {
  const actual = { opcion: 'A' as const, desde: '2026-11-01T00:00:00Z' };

  async function pintar(soloLectura = false) {
    const { SelectorOpcion } = await import('./SelectorOpcion');
    const onCambio = vi.fn();
    render(<SelectorOpcion actual={actual} soloLectura={soloLectura} onCambio={onCambio} />);
    return onCambio;
  }

  it('pide un motivo y solo guarda con él', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      status: 200,
      json: async () => ({ opcion: 'B', desde: '2026-11-29T10:00:00Z' }),
    });
    vi.stubGlobal('fetch', fetchMock);
    sessionStorage.setItem('vx_token', tokenCon(['ADMINISTRADOR']));
    const onCambio = await pintar();

    fireEvent.click(screen.getByRole('button', { name: /Opción B/ }));
    const confirmar = screen.getByRole('button', { name: 'Confirmar cambio' }) as HTMLButtonElement;
    expect(confirmar.disabled).toBe(true);

    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: '   ' } });
    expect(confirmar.disabled).toBe(true);
    expect(fetchMock).not.toHaveBeenCalled();

    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'Cambio de planta' } });
    expect(confirmar.disabled).toBe(false);
    fireEvent.click(confirmar);

    await waitFor(() => expect(onCambio).toHaveBeenCalledWith({ opcion: 'B', desde: '2026-11-29T10:00:00Z' }));
    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toContain('/api/admin/opcion');
    expect(init.method).toBe('PUT');
    expect(JSON.parse(init.body)).toEqual({ opcion: 'B', motivo: 'Cambio de planta' });
  });

  it('en la demo queda deshabilitado con el aviso', async () => {
    await pintar(true);
    expect(screen.getByText('En la demo no se guardan cambios')).toBeTruthy();
    expect((screen.getByRole('button', { name: /Opción B/ }) as HTMLButtonElement).disabled).toBe(true);
  });
});
