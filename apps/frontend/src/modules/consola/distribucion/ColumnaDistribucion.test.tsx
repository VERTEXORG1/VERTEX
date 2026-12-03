import { createRef } from 'react';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import type { LineaPlanta } from '../planta.types';
import { ColumnaDistribucion } from './ColumnaDistribucion';

const lineas: LineaPlanta[] = [{ linea: 1, cajas: [] }];

describe('ColumnaDistribucion · Avisos de 24 h', () => {
  it('se despliega con Con señal y Sin señal, aún sin registros', () => {
    render(<ColumnaDistribucion lineas={lineas} disponibles={0} contenedor={createRef()} onLogout={vi.fn()} onAbrir={vi.fn()} />);
    const boton = screen.getByRole('button', { name: /Avisos de 24 h/ });
    expect(boton.getAttribute('aria-expanded')).toBe('false');
    expect(screen.queryByRole('list', { name: 'Disponibilidad de la red' })).toBeNull();

    fireEvent.click(boton);
    expect(boton.getAttribute('aria-expanded')).toBe('true');
    const lista = screen.getByRole('list', { name: 'Disponibilidad de la red' });
    expect(within(lista).getByText('Con señal')).toBeTruthy();
    expect(within(lista).getByText('Sin señal')).toBeTruthy();
    expect(within(lista).getAllByText('Sin registros todavía')).toHaveLength(2);

    fireEvent.click(boton);
    expect(screen.queryByRole('list', { name: 'Disponibilidad de la red' })).toBeNull();
  });
});
