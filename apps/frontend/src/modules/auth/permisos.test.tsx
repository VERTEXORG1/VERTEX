import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { construirPermisos, ProveedorPermisos, usePermisos } from './permisos';

const RESP = { esAdmin: false, verCostos: false, niveles: { DASHBOARD: 'VER', BANDEJA: 'EDITAR', PRODUCCION: 'NO' } };

function Sonda() {
  const p = usePermisos();
  return <p data-testid="s">{[p.ver('DASHBOARD'), p.editar('DASHBOARD'), p.editar('BANDEJA'), p.ver('PRODUCCION'), p.verCostos, p.esAdmin].join('|')}</p>;
}
const ok = () => ({ ok: true, status: 200, json: async () => RESP }) as Response;

beforeEach(() => { sessionStorage.clear(); });
afterEach(() => { cleanup(); vi.unstubAllGlobals(); vi.restoreAllMocks(); });

describe('ProveedorPermisos', () => {
  it('mientras carga solo «Cargando…»; luego expone ver, editar, verCostos y esAdmin', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => ok()));
    render(<ProveedorPermisos><Sonda /></ProveedorPermisos>);
    expect(screen.getByText('Cargando…')).toBeTruthy();
    expect(screen.queryByTestId('s')).toBeNull();
    expect((await screen.findByTestId('s')).textContent).toBe('true|false|true|false|false|false');
    expect(String((vi.mocked(fetch).mock.calls[0] as unknown[])[0])).toContain('/api/identity/permisos');
  });

  it('si falla: mensaje y Reintentar, sin abrir nada; reintentar carga', async () => {
    const f = vi.fn().mockResolvedValueOnce({ ok: false, status: 500, json: async () => ({}) } as Response).mockResolvedValue(ok());
    vi.stubGlobal('fetch', f);
    render(<ProveedorPermisos><Sonda /></ProveedorPermisos>);
    await screen.findByRole('alert');
    expect(screen.queryByTestId('s')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Reintentar' }));
    await screen.findByTestId('s');
  });

  it('al recuperar el foco vuelve a pedir como máximo una vez por minuto, sin desmontar', async () => {
    const f = vi.fn(async () => ok());
    vi.stubGlobal('fetch', f);
    const ahora = vi.spyOn(Date, 'now');
    ahora.mockReturnValue(1_000_000);
    render(<ProveedorPermisos><Sonda /></ProveedorPermisos>);
    await screen.findByTestId('s');
    const nodo = screen.getByTestId('s');
    ahora.mockReturnValue(1_030_000);
    act(() => { window.dispatchEvent(new Event('focus')); });
    expect(f).toHaveBeenCalledTimes(1);
    ahora.mockReturnValue(1_070_000);
    act(() => { window.dispatchEvent(new Event('focus')); });
    await waitFor(() => expect(f).toHaveBeenCalledTimes(2));
    expect(screen.getByTestId('s')).toBe(nodo);
  });

  it('construirPermisos: sin fila es NO', () => {
    const p = construirPermisos({ esAdmin: false, verCostos: false, niveles: {} });
    expect(p.ver('RED')).toBe(false);
    expect(p.editar('RED')).toBe(false);
    expect(p.area('LINEAS')).toBe('NO');
  });

  it('construirPermisos: áreas del rol; el administrador, todas', () => {
    const p = construirPermisos({ esAdmin: false, verCostos: false, niveles: {}, areas: { INSUMOS_GAS: 'VER' } });
    expect([p.area('INSUMOS_GAS'), p.area('HORNOS')]).toEqual(['VER', 'NO']);
    expect(construirPermisos({ esAdmin: true, verCostos: true, niveles: {} }).area('HORNOS')).toBe('EDITAR');
  });
});
