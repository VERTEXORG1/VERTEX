import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Errores del minado: «Cambiar estado del lote» en errores de ProduccionLotes. */

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const tokenAdmin = () => `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'admin.demo', rol: ['ADMINISTRADOR'], exp: Math.floor(Date.now() / 1000) + 3600 })}.x`;
const respuesta = (cuerpo: unknown, status = 200) => ({ ok: status < 400, status, json: async () => cuerpo });

const ERROR = {
  errorId: 7,
  filaId: 7,
  codigo: 'PL01',
  tabla: 'ProduccionLotes',
  clave: '2',
  fechaDato: '2026-07-10T12:00:00.000Z',
  detalle: 'Fin antes del inicio',
  descripcion: 'Fechas del lote',
  explicacion: null,
  accionSugerida: null,
  estado: 'ABIERTO',
  creado: null,
  usuario: null,
  accion: null,
  valorAnterior: null,
  valorNuevo: null,
};
const LOTE = { lote_id: 2, codigo: 'LT-00002', estado: 'EN_PROCESO', condicion: 'EN_TRANSICION', estado_codigo: 'EN_TRANSICION', estado_mostrado: 'En transición' };

let llamadas: { url: URL; init?: RequestInit }[] = [];

beforeEach(() => {
  sessionStorage.clear();
  sessionStorage.setItem('vx_token', tokenAdmin());
  vi.resetModules();
  llamadas = [];
  vi.stubGlobal(
    'fetch',
    vi.fn(async (entrada: string, init?: RequestInit) => {
      const url = new URL(entrada);
      llamadas.push({ url, init });
      if (url.pathname.endsWith('/minado/resumen')) return respuesta([]);
      if (url.pathname.endsWith('/minado/errores')) return respuesta([ERROR]);
      if (url.pathname.endsWith('/minado/columnas-fecha')) return respuesta({});
      if (url.pathname === '/api/produccion/lotes/2' && init?.method !== 'POST') return respuesta({ lote: LOTE, tramos: [], movimientos: [] });
      if (url.pathname === '/api/produccion/lotes/2/accion') return respuesta({ estado: 'DETENIDO', tramo_numero: 1 });
      return respuesta({ error: 'no' }, 404);
    }),
  );
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe('Errores del minado · lotes', () => {
  it('muestra el estado del lote y cambia su estado con nota y clave', async () => {
    const { ErroresMinadoPage } = await import('./ErroresMinadoPage');
    render(<ErroresMinadoPage />);
    await screen.findByText('Fechas del lote');
    fireEvent.click(screen.getByText('Fechas del lote'));
    expect(await screen.findByText('EN TRANSICIÓN')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Cambiar estado del lote' }));
    const accion = await screen.findByLabelText('Acción');
    const opciones = Array.from((accion as HTMLSelectElement).options).map((o) => o.textContent);
    expect(opciones).toEqual(['Suspender', 'Cerrar', 'Cancelar']);
    fireEvent.change(screen.getByLabelText(/Nota/), { target: { value: 'corta' } });
    fireEvent.change(screen.getByLabelText('Tu clave'), { target: { value: 'secreta' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
    expect((await screen.findByRole('alert')).textContent).toMatch(/nota es obligatoria/);
    fireEvent.change(screen.getByLabelText(/Nota/), { target: { value: 'Lote cruzó de mes, se suspende' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2/accion')).toBe(true));
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/lotes/2/accion')!;
    expect(JSON.parse(String(envio.init?.body))).toEqual({ accion: 'DETENER', nota: 'Lote cruzó de mes, se suspende', password_actual: 'secreta' });
  });
});
