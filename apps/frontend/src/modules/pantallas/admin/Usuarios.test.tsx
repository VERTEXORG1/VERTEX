import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';

const apiFetch = vi.hoisted(() => vi.fn());
vi.mock('../../auth/auth.service', async (orig) => ({
  ...(await orig<typeof import('../../auth/auth.service')>()),
  apiFetch,
  leerSesion: () => ({ userId: 'u1', username: 'admin', rol: ['ADMINISTRADOR'] }),
}));

import { Usuarios } from './Usuarios';

const base = { email: null, activo: true, debe_cambiar_password: false, bloqueado: false, ultimo_acceso: null };
const USUARIOS = [
  { ...base, usuario_id: 'u1', username: 'admin', nombre: 'Administrador', roles: ['ADMINISTRADOR'] },
  { ...base, usuario_id: 'u2', username: 'ana.demo', nombre: 'Ana Demo', email: 'ana@demo.co', roles: ['TECNICO'] },
  { ...base, usuario_id: 'u3', username: 'luis.demo', nombre: 'Luis Demo', roles: ['CONSULTA'], activo: false },
];
const ROLES = ['ADMINISTRADOR', 'CONSULTA', 'TECNICO'].map((codigo) => ({ codigo, nombre: codigo }));
let borrado = true;
let lista = USUARIOS;

beforeEach(() => {
  borrado = true;
  lista = USUARIOS;
  apiFetch.mockReset();
  apiFetch.mockImplementation(async (ruta: string, init?: { method?: string }) => {
    if (init?.method === 'DELETE') return { borrado };
    if (init?.method === 'POST' && ruta === '/api/identity/usuarios') return { usuario_id: 'u4', password_temporal: 'temporal' };
    if (ruta.endsWith('/restablecer')) return { usuario_id: 'u2', password_temporal: 'nueva-temporal' };
    if (init?.method) return { ok: true };
    return ruta.endsWith('/roles') ? { roles: ROLES } : { usuarios: lista };
  });
});
afterEach(cleanup);

const montar = async () => {
  render(<Usuarios />);
  await screen.findByText('ana.demo');
};
const boton = (name: string) => screen.getByRole('button', { name }) as HTMLButtonElement;
const confirmar = async () => {
  fireEvent.change(await screen.findByLabelText('Tu contraseña'), { target: { value: 'clave' } });
  fireEvent.click(boton('Confirmar'));
  await waitFor(() => expect(screen.queryByLabelText('Tu contraseña')).toBeNull());
};
const envios = () => apiFetch.mock.calls.filter((c) => c[1]?.method);

describe('gestión de usuarios', () => {
  it('cuatro iconos por fila con su nombre; en la propia, suspender y papelera desactivados', async () => {
    await montar();
    for (const n of ['Editar a ana.demo', 'Suspender a ana.demo', 'Restablecer la contraseña de ana.demo', 'Retirar a ana.demo']) expect(boton(n).title).toBe(n);
    expect(boton('Editar a admin').disabled).toBe(false);
    expect(boton('Suspender a admin').disabled).toBe(true);
    expect(boton('Retirar a admin').disabled).toBe(true);
    expect(screen.getByText('Suspendido')).toBeTruthy();
  });

  it('editar: cambia el rol, sin el nombre de usuario; al cancelar la clave vuelve con lo escrito', async () => {
    await montar();
    fireEvent.click(boton('Editar a ana.demo'));
    fireEvent.change(within(screen.getByRole('dialog')).getByLabelText('Rol'), { target: { value: 'CONSULTA' } });
    fireEvent.change(within(screen.getByRole('dialog')).getByLabelText('Correo (opcional)'), { target: { value: '' } });
    fireEvent.click(boton('Guardar'));
    fireEvent.click(boton('Cancelar'));
    expect((within(screen.getByRole('dialog')).getByLabelText('Rol') as HTMLSelectElement).value).toBe('CONSULTA');
    fireEvent.click(boton('Guardar'));
    await confirmar();
    expect(envios()).toEqual([['/api/identity/usuarios/u2', { method: 'PUT', body: { nombre: 'Ana Demo', email: '', rol: 'CONSULTA', password_actual: 'clave' } }]]);
  });

  it('en tu propia fila el rol no se cambia', async () => {
    await montar();
    fireEvent.click(boton('Editar a admin'));
    expect((within(screen.getByRole('dialog')).getByLabelText('Rol') as HTMLSelectElement).disabled).toBe(true);
  });

  it('suspender y reactivar', async () => {
    await montar();
    fireEvent.click(boton('Suspender a ana.demo'));
    await confirmar();
    fireEvent.click(boton('Reactivar a luis.demo'));
    await confirmar();
    expect(envios().map((c) => c[0])).toEqual(['/api/identity/usuarios/u2/suspender', '/api/identity/usuarios/u3/reactivar']);
  });

  it.each([[true, 'se borró del todo'], [false, 'se conserva su registro']])('papelera: borrado=%s dice «%s»', async (valor, texto) => {
    borrado = valor;
    await montar();
    fireEvent.click(boton('Retirar a ana.demo'));
    expect(screen.getByRole('dialog').textContent).toContain('Si no tiene historial se borra del todo');
    await confirmar();
    expect(screen.getByRole('status').textContent).toContain(texto);
  });

  it('crear: envía solo las pestañas elegidas', async () => {
    await montar();
    await waitFor(() => expect(boton('Crear usuario').disabled).toBe(false));
    fireEvent.click(boton('Crear usuario'));
    fireEvent.change(screen.getByLabelText('Usuario'), { target: { value: 'eva.demo' } });
    fireEvent.change(screen.getByLabelText('Nombre completo'), { target: { value: 'Eva Demo' } });
    fireEvent.change(screen.getByLabelText('Mantenimiento'), { target: { value: 'VER' } });
    fireEvent.click(boton('Crear'));
    fireEvent.click(boton('Cancelar'));
    expect((screen.getByLabelText('Usuario') as HTMLInputElement).value).toBe('eva.demo');
    fireEvent.click(boton('Crear'));
    await confirmar();
    expect(envios()[0][1].body).toMatchObject({ username: 'eva.demo', rol: 'CONSULTA', pestanas: [{ pestana: 'MANTENIMIENTO', nivel: 'VER' }] });
    // La clave temporal se ve una vez: Escape no la cierra
    expect(screen.getByRole('dialog', { name: 'Usuario eva.demo creado' }).textContent).toContain('temporal');
    fireEvent.keyDown(window, { key: 'Escape' });
    fireEvent.click(boton('Ya la entregué'));
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('restablecer: muestra la contraseña temporal', async () => {
    await montar();
    fireEvent.click(boton('Restablecer la contraseña de ana.demo'));
    await confirmar();
    expect(screen.getByRole('dialog', { name: 'Contraseña de ana.demo restablecida' }).textContent).toContain('nueva-temporal');
  });

  it('tras retirar, la lista y el contador se refrescan', async () => {
    await montar();
    expect(screen.getByText('3')).toBeTruthy();
    lista = USUARIOS.filter((u) => u.usuario_id !== 'u2');
    fireEvent.click(boton('Retirar a ana.demo'));
    await confirmar();
    expect(await screen.findByText('2')).toBeTruthy();
    expect(screen.queryByText('ana.demo')).toBeNull();
  });

  it('si el servidor rechaza la acción, el mensaje sale en el diálogo', async () => {
    await montar();
    apiFetch.mockRejectedValueOnce(new Error('Contraseña incorrecta'));
    fireEvent.click(boton('Suspender a ana.demo'));
    fireEvent.change(screen.getByLabelText('Tu contraseña'), { target: { value: 'mala' } });
    fireEvent.click(boton('Confirmar'));
    expect((await screen.findByRole('alert')).textContent).toContain('Contraseña incorrecta');
  });
});
