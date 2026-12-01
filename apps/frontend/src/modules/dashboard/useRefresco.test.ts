import { act, renderHook } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { REFRESCO_MS, useRefresco } from './useRefresco';
import { useBackend } from './useBackend';

let visibilidad: DocumentVisibilityState = 'visible';

function cambiarVisibilidad(v: DocumentVisibilityState) {
  visibilidad = v;
  document.dispatchEvent(new Event('visibilitychange'));
}

beforeEach(() => {
  vi.useFakeTimers();
  visibilidad = 'visible';
  vi.spyOn(document, 'visibilityState', 'get').mockImplementation(() => visibilidad);
});

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('useRefresco', () => {
  it('sube cada 5 minutos con la pestaña visible', () => {
    const { result } = renderHook(() => useRefresco());
    expect(result.current).toBe(0);
    act(() => vi.advanceTimersByTime(REFRESCO_MS - 1));
    expect(result.current).toBe(0);
    act(() => vi.advanceTimersByTime(1));
    expect(result.current).toBe(1);
    act(() => vi.advanceTimersByTime(REFRESCO_MS));
    expect(result.current).toBe(2);
  });

  it('se pausa en segundo plano y actualiza al volver si ya pasaron 5 min', () => {
    const { result } = renderHook(() => useRefresco());
    act(() => cambiarVisibilidad('hidden'));
    act(() => vi.advanceTimersByTime(REFRESCO_MS * 3));
    expect(result.current).toBe(0);
    act(() => cambiarVisibilidad('visible'));
    expect(result.current).toBe(1);
  });

  it('al volver antes de 5 min espera solo lo que falta', () => {
    const { result } = renderHook(() => useRefresco());
    act(() => vi.advanceTimersByTime(REFRESCO_MS - 60_000));
    act(() => cambiarVisibilidad('hidden'));
    act(() => cambiarVisibilidad('visible'));
    expect(result.current).toBe(0);
    act(() => vi.advanceTimersByTime(60_000));
    expect(result.current).toBe(1);
  });
});

describe('useBackend con refresco', () => {
  it('conserva los datos mientras recarga y si la recarga falla', async () => {
    const load = vi
      .fn<(s: AbortSignal) => Promise<string>>()
      .mockResolvedValueOnce('uno')
      .mockReturnValueOnce(new Promise(() => {}).then(() => 'nunca'))
      .mockRejectedValueOnce(new Error('falla'))
      .mockResolvedValueOnce('dos');
    const { result, rerender } = renderHook(({ r }) => useBackend('clave', load, r), { initialProps: { r: 0 } });
    await act(async () => {});
    expect(result.current).toEqual({ status: 'data', data: 'uno' });

    // Reloading: the old data stays
    rerender({ r: 1 });
    await act(async () => {});
    expect(result.current).toEqual({ status: 'data', data: 'uno' });

    // The reload fails: the old data stays, no error
    rerender({ r: 2 });
    await act(async () => {});
    expect(result.current).toEqual({ status: 'data', data: 'uno' });

    rerender({ r: 3 });
    await act(async () => {});
    expect(result.current).toEqual({ status: 'data', data: 'dos' });
    expect(load).toHaveBeenCalledTimes(4);
  });
});
