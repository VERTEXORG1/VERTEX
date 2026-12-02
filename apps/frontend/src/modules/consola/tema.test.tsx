import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { logout } from '../auth/auth.service';
import { SelectorTema } from './comun';
import { CLAVE_TEMA, guardarTema, leerTema, useTema } from './tema';

/* Modo claro u oscuro (02/12/2026): inicia en claro y luego sigue la elección del usuario. */

function Muestra() {
  return <div data-testid="raiz" data-tema={useTema()} />;
}

beforeEach(() => localStorage.clear());
afterEach(cleanup);

describe('Modo claro u oscuro', () => {
  it('inicia en claro sin elección guardada', () => {
    expect(leerTema()).toBe('claro');
    render(<Muestra />);
    expect(screen.getByTestId('raiz').dataset.tema).toBe('claro');
  });

  it('el interruptor cambia el tema, lo guarda y lo aplica', () => {
    render(
      <>
        <SelectorTema />
        <Muestra />
      </>,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Cambiar a modo oscuro' }));
    expect(localStorage.getItem(CLAVE_TEMA)).toBe('oscuro');
    expect(screen.getByTestId('raiz').dataset.tema).toBe('oscuro');
    fireEvent.click(screen.getByRole('button', { name: 'Cambiar a modo claro' }));
    expect(screen.getByTestId('raiz').dataset.tema).toBe('claro');
  });

  it('cerrar sesión conserva la elección (la clave no lleva el prefijo vx_)', () => {
    act(() => guardarTema('oscuro'));
    localStorage.setItem('vx_ruta', 'x');
    logout();
    expect(localStorage.getItem('vx_ruta')).toBeNull();
    expect(leerTema()).toBe('oscuro');
  });
});
