import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';

vi.mock('./cambios/cambiosEstado.service', () => ({
  leerCambios: vi.fn(() => Promise.resolve({ pendientes_total: 2, referencia: null, clave_min: 30, pendientes: [], historial: [], cortes: [] })),
}));

import { BarraConsola } from './BarraConsola';

describe('BarraConsola (barra azul de la consola en el dashboard)', () => {
  it('marca Dashboard como actual y abre cada sección', () => {
    const onSeccion = vi.fn();
    render(<BarraConsola onSeccion={onSeccion} onLogout={() => {}} celular={false} />);
    expect(screen.queryByText("VERTEX")).toBeNull();
    expect(screen.getByRole('button', { name: 'Dashboard' }).getAttribute('aria-current')).toBe('page');
    expect(screen.getByRole('button', { name: 'Distribución' }).getAttribute('aria-current')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Distribución' }));
    fireEvent.click(screen.getByRole('button', { name: /Cambios de estado/ }));
    fireEvent.click(screen.getByRole('button', { name: 'Registro de cambios' }));
    expect(onSeccion.mock.calls.map((c) => c[0])).toEqual(['distribucion', 'cambios', 'registro']);
  });
});
