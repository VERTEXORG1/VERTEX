import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { CargaRepuestos } from './CargaRepuestos';

const VALIDA = {
  nuevos: [{ fila: 2, codigo: 'R-1', nombre: 'Rodamiento', precio: 1000 }],
  cambiados: [{ fila: 3, codigo: 'R-2', nombre: 'Correa', precioActual: 100, precioNuevo: 110 }],
  iguales: 4,
  errores: [{ fila: 5, mensaje: 'Precio inválido' }],
};
const json = (status: number, body: unknown) => Promise.resolve(new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } }));
const archivo = () => new File(['x'], 'hoja.xlsx');

beforeEach(() => { vi.stubGlobal('fetch', vi.fn()); });
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

const elegir = () => {
  const input = document.querySelector('input[type=file]') as HTMLInputElement;
  fireEvent.change(input, { target: { files: [archivo()] } });
};

describe('CargaRepuestos', () => {
  it('muestra la comparación y guarda con la clave; reintenta si la clave es mala', async () => {
    const f = vi.mocked(fetch);
    f.mockImplementationOnce(() => json(200, VALIDA))
      .mockImplementationOnce(() => json(401, { mensaje: 'Clave incorrecta' }))
      .mockImplementationOnce(() => json(200, { creados: 1, actualizados: 1 }));
    const guardado = vi.fn();
    render(<CargaRepuestos onGuardado={guardado} />);
    elegir();
    await screen.findByText('Nuevos (1)');
    expect(screen.getByText('Precio cambiado (1)')).toBeTruthy();
    expect(screen.getByText('Sin cambio (4)')).toBeTruthy();
    expect(screen.getByText('+10 %')).toBeTruthy();
    expect(screen.getByText('Fila 5: Precio inválido')).toBeTruthy();
    expect(guardado).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    const dialogo = screen.getByRole('dialog');
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'mala' } });
    fireEvent.click(within(dialogo).getByRole('button', { name: 'Guardar' }));
    await screen.findByText('Clave incorrecta');
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'buena' } });
    fireEvent.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Guardar' }));
    await screen.findByText('1 creados, 1 actualizados · registrado en auditoría');
    expect(guardado).toHaveBeenCalledTimes(1);
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(screen.queryByText('Nuevos (1)')).toBeNull(); // se limpió la vista previa
    expect(screen.queryByText('Archivo:')).toBeNull();
    const cuerpo = JSON.parse(String((f.mock.calls[2][1] as RequestInit).body));
    expect(cuerpo.password_actual).toBe('buena');
    expect(cuerpo.nuevos).toHaveLength(1);
  });

  it('deshabilita Guardar si no hay nuevos ni cambiados', async () => {
    vi.mocked(fetch).mockImplementationOnce(() => json(200, { nuevos: [], cambiados: [], iguales: 3, errores: [] }));
    render(<CargaRepuestos onGuardado={() => {}} />);
    elegir();
    await waitFor(() => expect(screen.getByText('Sin cambio (3)')).toBeTruthy());
    expect((screen.getByRole('button', { name: 'Guardar' }) as HTMLButtonElement).disabled).toBe(true);
  });

  it('Borrar limpia el archivo y la vista previa', async () => {
    vi.mocked(fetch).mockImplementationOnce(() => json(200, VALIDA));
    render(<CargaRepuestos onGuardado={() => {}} />);
    elegir();
    await screen.findByText('Nuevos (1)');
    fireEvent.click(screen.getByRole('button', { name: 'Borrar' }));
    expect(screen.queryByText('Nuevos (1)')).toBeNull();
    expect(screen.getByText('Arrastra aquí tu archivo de repuestos')).toBeTruthy();
  });
});
