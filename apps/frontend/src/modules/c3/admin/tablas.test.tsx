import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';

const llamar = vi.hoisted(() => vi.fn());
vi.mock('../../consola/adminApi', async (orig) => ({ ...(await orig<object>()), llamarAdmin: llamar }));

import { AdminC3 } from './AdminC3';
import { ArbolAdmin } from './ArbolAdmin';
import { AdminProvider, useAdmin } from './adminContext';

const CATALOGO = {
  sectores: [
    { codigo: 'ele', nombre: 'Eléctrico', tablas: [{ tabla: 'Inversores', queGuarda: 'equipos', edicion: 'VAE', vaciaPermitida: false, filas: 12 }, { tabla: 'Vacia', queGuarda: 'nada', edicion: 'VAE', vaciaPermitida: true, filas: 0 }] },
    { codigo: 'par', nombre: 'Parámetros', tablas: [{ tabla: 'ParametrosHistorial', queGuarda: 'valor con vigencia', edicion: 'H', vaciaPermitida: false, filas: 3 }] },
  ],
};
const GRILLA = { tabla: 'Inversores', columnas: [{ nombre: 'codigo', tipo: 'varchar', nula: false, esClave: true }, { nombre: 'creado', tipo: 'datetime2', nula: true, esClave: false }], filas: [['INV-1', '2026-12-10T05:00:00Z']], total: 12, limite: 200 };
const PARAM = { filas: [{ id: 1, clave: 'IVA_PCT', valor: '19', ambito: 'GLOBAL', ambitoId: null, vigenteDesde: '2026-12-04T05:00:00Z', vigenteHasta: null, motivo: 'Colombia', cambiadoPor: null }] };

function Ir({ t }: { t: string }) {
  const { setSub, setTabla, abrir } = useAdmin();
  return <button onClick={() => { abrir(); setSub('tablas'); setTabla(t); }}>ir-{t}</button>;
}
function montar(t = 'Inversores') {
  render(
    <AdminProvider>
      <ArbolAdmin />
      <AdminC3 />
      <Ir t={t} />
    </AdminProvider>,
  );
  fireEvent.click(screen.getByText(`ir-${t}`));
}

beforeEach(() => {
  llamar.mockImplementation(async (path: string, init?: { method?: string }) => {
    if (path === '/api/admin/tablas') return CATALOGO;
    if (path === '/api/admin/tablas/Inversores') return GRILLA;
    if (path === '/api/admin/tablas/Vacia') return { ...GRILLA, tabla: 'Vacia', filas: [], total: 0 };
    if (path.startsWith('/api/admin/parametros')) return PARAM;
    throw new Error(`ruta sin simular ${path} ${init?.method ?? ''}`);
  });
});
afterEach(() => { cleanup(); llamar.mockReset(); });

describe('Administración › Tablas', () => {
  it('catálogo por sectores con contador, cabecera y grilla en hora de Colombia', async () => {
    montar();
    expect(await screen.findByText('INV-1')).toBeTruthy();
    expect(screen.getByText('10/12/2026 00:00')).toBeTruthy();
    const nav = screen.getByRole('navigation', { name: 'Tablas por sector' });
    expect(within(nav).getByText('Eléctrico')).toBeTruthy();
    expect(within(nav).getByText('vacía ok')).toBeTruthy();
    expect(screen.getByText('V/A/E')).toBeTruthy();
    expect(within(screen.getByRole('tree')).getByText('Eléctrico')).toBeTruthy();
  });

  it('tabla vacía: «Sin filas · vacía permitida»', async () => {
    montar('Vacia');
    expect(await screen.findByText('Sin filas · vacía permitida')).toBeTruthy();
  });

  it('fuera de ParametrosHistorial Editar y Agregar están deshabilitados', async () => {
    montar();
    await screen.findByText('INV-1');
    for (const n of ['+ Agregar', 'Editar', 'Guardar']) {
      const b = screen.getByRole('button', { name: n });
      expect((b as HTMLButtonElement).disabled).toBe(true);
      expect(b.getAttribute('title')).toBe('Tanda siguiente');
    }
  });

  it('ParametrosHistorial: vigentes, historial y POST de la vigencia', async () => {
    montar('ParametrosHistorial');
    expect(await screen.findByText('IVA_PCT')).toBeTruthy();
    fireEvent.click(screen.getByLabelText('ver historial'));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith(expect.stringContaining('todos=1')));
    fireEvent.click(screen.getByRole('button', { name: '+ Agregar vigencia' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'PORCENTAJE_EVENTO' } });
    fireEvent.change(screen.getByLabelText('Valor'), { target: { value: '5' } });
    fireEvent.change(screen.getByLabelText('Vigente desde'), { target: { value: '2026-12-10' } });
    fireEvent.change(screen.getByLabelText('Motivo'), { target: { value: 'ajuste' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith('/api/admin/parametros', {
      method: 'POST',
      body: { clave: 'PORCENTAJE_EVENTO', ambito: 'GLOBAL', ambitoId: null, valor: '5', vigenteDesde: '2026-12-10T05:00:00Z', motivo: 'ajuste' },
    }));
    await waitFor(() => expect(screen.queryByLabelText('Clave')).toBeNull());
  });

  it('error del POST: aviso con el mensaje y la fila nueva queda', async () => {
    llamar.mockImplementation(async (path: string, init?: { method?: string }) => {
      if (path === '/api/admin/tablas') return CATALOGO;
      if (init?.method === 'POST') throw new Error('Valor fuera de rango');
      if (path.startsWith('/api/admin/parametros')) return PARAM;
      throw new Error(`ruta sin simular ${path}`);
    });
    montar('ParametrosHistorial');
    await screen.findByText('IVA_PCT');
    fireEvent.click(screen.getByRole('button', { name: '+ Agregar vigencia' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'X' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('Valor fuera de rango')).toBeTruthy();
    expect(screen.getByLabelText('Clave')).toBeTruthy();
  });
});
