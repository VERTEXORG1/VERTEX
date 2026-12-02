import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Etapa 5: servicio de espacio y retención, barra y ventana «Espacio y retención». */

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const tokenAdmin = () => `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol: ['ADMINISTRADOR'], exp: Math.floor(Date.now() / 1000) + 3600 })}.x`;
const respuesta = (cuerpo: unknown, status = 200) => ({ ok: status < 400, status, json: async () => cuerpo, blob: async () => new Blob(['x']) });

const ESPACIO = {
  datosUsadosMb: 12288,
  datosArchivoMb: 20480,
  logUsadosMb: 256,
  logArchivoMb: 1024,
  discoTotalMb: 200000,
  discoLibreMb: 51200,
  reservaMb: 14336,
  capacidadMb: 51200,
  porcentaje: 24,
  limite: 'EXPRESS_50GB',
  umbralPct: 80,
  ultimaCompilacion: '2026-10-01',
  ultimaPurgaUtc: null,
};
const MES_OCT = { mes: '2026-10', estado: 'COMPILADO', filasDetalle: 1000, filasResumen: 40, compiladoUtc: '2026-11-01T05:00:00Z', purgadoUtc: null, filasPurgadas: null, lineasConGrafica: [1, 2] };

type Cuerpos = { espacio?: unknown; meses?: unknown[] };
function simular({ espacio = ESPACIO, meses = [MES_OCT] }: Cuerpos = {}) {
  const mock = vi.fn(async (url: string, init?: { method?: string }) => {
    if (url.includes('/api/admin/espacio/umbral')) return respuesta({ ok: true });
    if (url.includes('/api/admin/espacio')) return respuesta(espacio);
    if (url.includes('/grafica.svg') || url.includes('/datos.csv')) return respuesta({});
    if (url.includes('/api/admin/compilaciones') && init?.method === 'POST') return respuesta({ ok: true });
    if (url.includes('/api/admin/compilaciones')) return respuesta({ compilaciones: meses });
    return respuesta({}, 404);
  });
  vi.stubGlobal('fetch', mock);
  sessionStorage.setItem('vx_token', tokenAdmin());
  return mock;
}

beforeEach(() => {
  sessionStorage.clear();
  vi.resetModules();
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe('espacio.service', () => {
  it('mesAnterior usa la hora de Colombia y cruza el año', async () => {
    const { mesAnterior } = await import('./espacio.service');
    expect(mesAnterior(new Date('2026-12-02T12:00:00Z'))).toBe('2026-11');
    expect(mesAnterior(new Date('2026-01-01T02:00:00Z'))).toBe('2025-11'); // aún es 31/12 en Colombia
  });

  it('en modo demo da un valor fijo y rechaza las escrituras', async () => {
    vi.stubEnv('VITE_DEMO_MODE', 'true');
    const fetchMock = vi.fn();
    vi.stubGlobal('fetch', fetchMock);
    const s = await import('./espacio.service');
    expect((await s.leerEspacio()).capacidadMb).toBe(51200);
    expect(await s.leerCompilaciones()).toEqual([]);
    await expect(s.guardarUmbral(80, 'motivo')).rejects.toThrow('Solo lectura');
    await expect(s.compilarMes('2026-11')).rejects.toThrow('Solo lectura');
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('guardarUmbral envía umbralPct y motivo con el token', async () => {
    const mock = simular();
    const s = await import('./espacio.service');
    await s.guardarUmbral(null, 'Sin purga por ahora');
    const [url, init] = mock.mock.calls[0] as unknown as [string, { method: string; body: string; headers: Record<string, string> }];
    expect(url).toContain('/api/admin/espacio/umbral');
    expect(init.method).toBe('PUT');
    expect(JSON.parse(init.body)).toEqual({ umbralPct: null, motivo: 'Sin purga por ahora' });
    expect(init.headers.Authorization).toMatch(/^Bearer /);
  });
});

describe('formato', () => {
  it('el color depende de la cercanía al umbral', async () => {
    const { nivelEspacio } = await import('./formato');
    expect(nivelEspacio(40, 80)).toBe('ok');
    expect(nivelEspacio(66, 80)).toBe('atencion');
    expect(nivelEspacio(77, 80)).toBe('alto');
    expect(nivelEspacio(90, null)).toBe('alto');
  });
});

describe('BarraEspacio', () => {
  async function pintar() {
    const { BarraEspacio } = await import('./BarraEspacio');
    render(<BarraEspacio />);
  }

  it('muestra el porcentaje, una sola marca (la del umbral) y un título con los datos', async () => {
    simular();
    await pintar();
    const medidor = await screen.findByRole('meter');
    await waitFor(() => expect(medidor.getAttribute('aria-valuenow')).toBe('24'));
    expect(medidor.getAttribute('title')).toMatch(/12,0 GB de 50,0 GB/);
    expect(medidor.getAttribute('title')).toMatch(/log 256 MB/);
    expect(medidor.getAttribute('title')).toMatch(/disco libre 50,0 GB/);
    expect(medidor.getAttribute('title')).toMatch(/50 GB de SQL Server Express/);
    expect(screen.getAllByTestId('marca-umbral')).toHaveLength(1);
    expect(screen.getByTestId('marca-umbral').style.left).toBe('80%');
  });

  it('sin marca cuando el umbral es «nunca»', async () => {
    simular({ espacio: { ...ESPACIO, umbralPct: null } });
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    expect(screen.queryByTestId('marca-umbral')).toBeNull();
  });

  it('se refresca cada 5 minutos', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const mock = simular();
    await pintar();
    await waitFor(() => expect(mock).toHaveBeenCalledTimes(1));
    await act(async () => {
      await vi.advanceTimersByTimeAsync(5 * 60_000);
    });
    expect(mock.mock.calls.filter((c) => String(c[0]).endsWith('/api/admin/espacio')).length).toBe(2);
  });

  it('el clic abre la ventana; guardar el umbral exige motivo y envía el cambio', async () => {
    const mock = simular();
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    fireEvent.click(screen.getByRole('meter'));
    const dialogo = await screen.findByRole('dialog', { name: 'Espacio y retención' });
    expect(dialogo).toBeTruthy();
    const guardar = screen.getByRole('button', { name: 'Guardar umbral' });
    expect((guardar as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(screen.getByLabelText(/Purgar cuando/), { target: { value: '90' } });
    expect((guardar as HTMLButtonElement).disabled).toBe(true); // falta el motivo
    fireEvent.change(screen.getByLabelText(/Motivo/), { target: { value: 'Más margen en planta' } });
    expect((guardar as HTMLButtonElement).disabled).toBe(false);
    fireEvent.click(guardar);
    await screen.findByText(/Umbral guardado/);
    const put = mock.mock.calls.find((c) => String(c[0]).includes('/umbral')) as unknown as [string, { body: string }];
    expect(JSON.parse(put[1].body)).toEqual({ umbralPct: 90, motivo: 'Más margen en planta' });
  });

  it('lista los meses con descargas en las 6 líneas y descarga con el token', async () => {
    const mock = simular();
    const clic = vi.fn();
    vi.stubGlobal('URL', Object.assign(URL, { createObjectURL: () => 'blob:x', revokeObjectURL: () => undefined }));
    vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(clic);
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    fireEvent.click(screen.getByRole('meter'));
    await screen.findByText(/octubre/i);
    expect((screen.getByRole('button', { name: /gráfica de la línea 3/ }) as HTMLButtonElement).disabled).toBe(false);
    fireEvent.click(screen.getByRole('button', { name: /gráfica de la línea 1/ }));
    await waitFor(() => expect(clic).toHaveBeenCalled());
    const llamada = mock.mock.calls.find((c) => String(c[0]).includes('/lineas/1/grafica.svg')) as unknown as [string, { headers: Record<string, string> }];
    expect(llamada[0]).toContain('/api/admin/compilaciones/2026-10/lineas/1/grafica.svg');
    expect(llamada[1].headers.Authorization).toMatch(/^Bearer /);
  });

  it('ofrece «Compilar mes anterior» solo si falta', async () => {
    const { mesAnterior } = await import('./espacio.service');
    simular({ meses: [{ ...MES_OCT, mes: mesAnterior() }] });
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    fireEvent.click(screen.getByRole('meter'));
    await screen.findByText(/Compilado/);
    expect(screen.queryByRole('button', { name: /Compilar mes anterior/ })).toBeNull();
    cleanup();

    const mock = simular({ meses: [MES_OCT] });
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    fireEvent.click(screen.getByRole('meter'));
    const boton = await screen.findByRole('button', { name: /Compilar mes anterior/ });
    fireEvent.click(boton);
    await waitFor(() => expect(mock.mock.calls.some((c) => (c[1] as { method?: string } | undefined)?.method === 'POST')).toBe(true));
  });

  it('en modo demo muestra el valor fijo y no deja guardar', async () => {
    vi.stubEnv('VITE_DEMO_MODE', 'true');
    const mock = vi.fn();
    vi.stubGlobal('fetch', mock);
    await pintar();
    await waitFor(() => expect(screen.getByRole('meter').getAttribute('aria-valuenow')).toBe('24'));
    fireEvent.click(screen.getByRole('meter'));
    await screen.findByRole('dialog');
    expect((screen.getByRole('button', { name: 'Guardar umbral' }) as HTMLButtonElement).disabled).toBe(true);
    expect(mock).not.toHaveBeenCalled();
  });
});
