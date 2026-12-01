import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ArbolEquipos } from './ArbolEquipos';
import { COLOR_ENCENDIDO, COLOR_SONDA } from './colores';
import { construirJerarquia, RUTA_BUSCADOR } from './jerarquiaDemo';

describe('buscador del árbol', () => {
  it('la fila se llama "Buscar" y la casilla lleva "CERO #"', () => {
    render(
      <ArbolEquipos
        nodos={construirJerarquia([])}
        ruta={RUTA_BUSCADOR}
        onRutaChange={vi.fn()}
        verificacion={{ status: 'idle' }}
        ceroBuscado={null}
        onBuscar={vi.fn()}
      />,
    );
    const casilla = screen.getByLabelText('Buscar CERO por número') as HTMLInputElement;
    expect(casilla.placeholder).toBe('CERO #');
  });
});

describe('verde de Encendido', () => {
  it('es #4CAF50 en la dona y en el punto de Sonda', () => {
    expect(COLOR_ENCENDIDO).toBe('#4CAF50');
    expect(COLOR_SONDA.verde).toBe(COLOR_ENCENDIDO);
  });
});
