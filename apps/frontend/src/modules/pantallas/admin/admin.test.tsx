import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { useEffect } from 'react';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';

const llamar = vi.hoisted(() => vi.fn());
vi.mock('../../consola/adminApi', async (orig) => ({ ...(await orig<object>()), llamarAdmin: llamar }));

vi.mock('../../consola/ConsolaPage', () => ({
  ConsolaPage: ({ embebida }: { embebida?: boolean }) => <div data-testid="consola-stub">{embebida ? 'Distribución' : 'sin embeber'}</div>,
}));

vi.mock('../../auth/auth.service', async (orig) => ({
  ...(await orig<object>()),
  apiFetch: async (ruta: string) => (ruta.endsWith('/roles') ? { roles: [{ codigo: 'ADMINISTRADOR', nombre: 'Administrador' }, { codigo: 'CONSULTA', nombre: 'Consulta' }] } : USUARIOS),
}));

import { PantallaAdmin } from './PantallaAdmin';
import { ArbolAdmin } from './ArbolAdmin';
import { AdminProvider, useAdmin } from './adminContext';
import { estadoDestino } from './pantallaAdmin.service';
import type { Cierre, DestinoCopia } from './pantallaAdmin.service';
import { Cierres, pasosDe } from './Cierres';
import { fx } from './formato';

const REG = { filas: [], contadores: { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 }, porArea: { todo: 12, SEG: 5, PLA: 3, AJU: 2, PRO: 1, MAN: 1 }, desplazar: 0, tam: 50 };
const ESPACIO = {
  datosUsadosMb: 2610, datosArchivoMb: 0, logUsadosMb: 10, logArchivoMb: 0, discoTotalMb: null, discoLibreMb: null, reservaMb: 0, capacidadMb: 10240, porcentaje: 25.5,
  limite: 'LIMITE_10GB', umbralPct: 80, metaPct: 50, ultimaCompilacion: null, ultimaPurgaUtc: null, limiteMb: 10240,
  grupos: [{ codigo: 'INV', nombre: 'LecturasInversor5min', mb: 1454, filas: 100 }, { codigo: 'NODO', nombre: 'LecturasNodo5min', mb: 389, filas: 10 }],
};
const MODELOS = {
  modelos: [
    { modeloInversorId: 1, marca: 'Yaskawa', modelo: 'GA500', protocolo: 'MODBUS_RTU', funcionesModbus: '3,6', baudios: 19200, paridad: 'E', notas: null, activo: true, inversores: 120,
      registros: [{ mapaId: 1, variableCodigo: 'FRECUENCIA_SALIDA', variableNombre: 'Frecuencia', unidad: 'Hz', registro: 36, registroAlto: null, tipoDato: 'UINT16', escala: 0.01, columnaLectura: 'frecuencia', confirmado: true, vigenteDesde: '2026-07-01' }] },
    { modeloInversorId: 2, marca: 'ABB', modelo: 'ACS', protocolo: 'MODBUS_RTU', funcionesModbus: null, baudios: 9600, paridad: 'N', notas: null, activo: false, inversores: 0,
      registros: [{ mapaId: 2, variableCodigo: 'BUS_DC', variableNombre: null, unidad: 'V', registro: 49, registroAlto: null, tipoDato: 'UINT16', escala: 1, columnaLectura: null, confirmado: false, vigenteDesde: null }] },
  ],
};
const USUARIOS = { usuarios: [{ usuario_id: 'u1', username: 'admin.demo', nombre: 'Administración', email: null, activo: true, roles: ['ADMINISTRADOR'], debe_cambiar_password: false, bloqueado: false, ultimo_acceso: '2026-12-09T15:00:00Z', creado_en: null }] };

const ROLES_RESP = {
  areas: [{ codigo: 'LINEAS', nombre: 'Líneas de esmaltado', orden: 1 }, { codigo: 'INSUMOS_GAS', nombre: 'Insumos de gas', orden: 2 }],
  pestanas: [{ codigo: 'DASHBOARD', nombre: 'Dashboard', orden: 1 }, { codigo: 'PRODUCCION', nombre: 'Producción', orden: 2 }, { codigo: 'ADMINISTRACION', nombre: 'Administración', orden: 3 }],
  filas: [
    { usuarioId: 'u1', username: 'admin.demo', rolBase: 'ADMINISTRADOR', esAdmin: true, verCostos: true, cargarOrdenes: true, niveles: { DASHBOARD: 'EDITAR', PRODUCCION: 'EDITAR', ADMINISTRACION: 'EDITAR' }, gas: { propio: null, rol: 'EDITAR' } },
    { usuarioId: 'u2', username: 'tec.l2', rolBase: 'TECNICO', esAdmin: false, verCostos: false, cargarOrdenes: false, niveles: { DASHBOARD: 'VER', PRODUCCION: 'VER', ADMINISTRACION: 'NO' }, gas: { propio: null, rol: 'VER' } },
  ],
  roles: [
    { codigo: 'ADMINISTRADOR', nombre: 'Administrador', esAdmin: true, verCostos: true, cargarOrdenes: true, areas: { LINEAS: 'EDITAR', INSUMOS_GAS: 'EDITAR' } },
    { codigo: 'TECNICO', nombre: 'Técnico', esAdmin: false, verCostos: false, cargarOrdenes: false, areas: { LINEAS: 'VER' } },
  ],
};
const respuestas: Record<string, unknown> = {
  '/api/admin/cierres': { cierres: [] },
  '/api/admin/compilaciones': { compilaciones: [] },
  '/api/admin/espacio': ESPACIO,
  '/api/admin/modelos': MODELOS,
  '/api/admin/roles': ROLES_RESP,
};

function Cambiar({ a }: { a: Parameters<ReturnType<typeof useAdmin>['setSub']>[0] }) {
  const { setSub, abrir } = useAdmin();
  return <button onClick={() => { abrir(); setSub(a); }}>ir-{a}</button>;
}
function Abrir() {
  const { abrir } = useAdmin();
  useEffect(() => abrir(), [abrir]);
  return null;
}
const montar = (extra?: React.ReactNode) =>
  render(
    <AdminProvider>
      <Abrir />
      <ArbolAdmin />
      <PantallaAdmin />
      {extra}
    </AdminProvider>,
  );

beforeEach(() => {
  llamar.mockImplementation(async (path: string) => {
    if (path.startsWith('/api/admin/auditoria')) return REG;
    const clave = path.split('?')[0];
    if (clave in respuestas) return respuestas[clave];
    throw new Error(`ruta sin simular ${path}`);
  });
});
afterEach(() => {
  cleanup();
  llamar.mockReset();
});

describe('Administración de las pantallas', () => {
  it('árbol con las subvistas en el orden del boceto', () => {
    montar();
    const nombres = within(screen.getByRole('tree')).getAllByRole('button').map((b) => b.textContent);
    expect(nombres.slice(0, 5)).toEqual(['Cierres mensuales', 'Espacio (copias de seguridad)', 'Modelos', 'Usuarios', 'Roles']);
    const i = nombres.findIndex((n) => n?.startsWith('▶Registros'));
    expect(i).toBe(5);
    expect(nombres[nombres.length - 1]).toMatch(/Tablas$/);
  });

  it('Cierres mensuales vacío: aviso, 5 pasos en gris y nada inventado', async () => {
    montar();
    expect(await screen.findByText(/Aún no hay meses cerrados/)).toBeTruthy();
    const dibujo = screen.getByRole('img', { name: 'Cierre mensual' });
    expect(within(dibujo as unknown as HTMLElement).getByText('Purgar detalle')).toBeTruthy();
    expect(dibujo.querySelectorAll('circle')).toHaveLength(5);
    expect(dibujo.textContent).not.toContain('✓');
  });

  it('Espacio: indicadores con coma decimal y leyenda por grupo', async () => {
    montar();
    fireEvent.click(screen.getByText('Espacio (copias de seguridad)'));
    expect(await screen.findByText('2,55')).toBeTruthy();
    expect(screen.getByText(/LecturasInversor5min 1,42 GB/)).toBeTruthy();
    expect(screen.getAllByText(/Aún no hay meses cerrados/).length).toBeGreaterThan(0);
  });

  it('Modelos: el clic en la fila cambia el mapa de registros', async () => {
    montar();
    fireEvent.click(screen.getByText('Modelos'));
    expect(await screen.findByText('FRECUENCIA_SALIDA')).toBeTruthy();
    expect(screen.getByText('0024')).toBeTruthy();
    fireEvent.click(screen.getByText('ABB'));
    expect(screen.getByText('BUS_DC')).toBeTruthy();
    expect(screen.queryByText('FRECUENCIA_SALIDA')).toBeNull();
    expect(screen.getByText('por confirmar')).toBeTruthy();
  });

  it('Usuarios: la lista trae sus iconos y «Crear usuario», con el árbol a la vista', async () => {
    montar();
    fireEvent.click(screen.getByRole('tree').querySelectorAll('button')[3]);
    await screen.findByText('admin.demo');
    expect(screen.getByRole('button', { name: 'Editar a admin.demo' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Gestionar usuarios' })).toBeNull();
    fireEvent.click(await screen.findByRole('button', { name: 'Crear usuario' }));
    expect(screen.getByRole('dialog', { name: 'Crear usuario' })).toBeTruthy();
    expect(screen.getByRole('tree')).toBeTruthy();
  });

  it('Registros: el árbol muestra las áreas con su número', async () => {
    montar();
    fireEvent.click(screen.getByText('Registros'));
    await waitFor(() => expect(screen.getByText('Seguridad').closest('button')!.textContent).toContain('5'));
  });

});

const SIN = { hecho: false, fecha: null };
const HECHO = { hecho: true, fecha: '2026-12-20T15:00:00Z' };
function mesDe(mes: string, extra: Partial<Cierre> = {}): Cierre {
  return {
    mes, estado: 'SIN_COMPILAR', archivadoEn: null, restauracionOk: null, filasDetalle: null, archivos: [], compilado: false,
    pasos: { compilar: SIN, archivos: SIN, drive: SIN, restauracion: SIN }, enCurso: null, puedeCerrar: false, motivo: 'Primero julio', ...extra,
  };
}
const JULIO = mesDe('2026-07', { puedeCerrar: true, motivo: null });
const archivo = (destinos: DestinoCopia[]) => ({
  archivoId: 1, linea: 1, lineaCodigo: 'L1', tipo: 'X', nombreArchivo: 'linea1', huellaHex: null, tamanoBytes: 1, filas: 1, generadoEn: null,
  copiasRequeridas: 4, copiasVerificadas: destinos.length, destinosFaltantes: [],
  copias: destinos.map((destino) => ({ destino, copiadoEn: HECHO.fecha, verificadoEn: HECHO.fecha, huellaOk: true, referencia: null, nota: null })),
});
const NOVIEMBRE = mesDe('2026-11', {
  estado: 'COMPILADO', compilado: true, archivos: [archivo(['DRIVE'])],
  pasos: { compilar: HECHO, archivos: HECHO, drive: HECHO, restauracion: HECHO },
});
const boton = (nombre: RegExp) => screen.getByRole('button', { name: nombre }) as HTMLButtonElement;
const accion = (nombre: RegExp) => screen.queryByRole('button', { name: nombre });
const dibujo = () => screen.getByRole('img', { name: 'Cierre mensual' });

describe('Cierres mensuales por mes', () => {
  it('selector en orden cronológico, entra en el más antiguo por cerrar y cambia de mes', () => {
    render(<Cierres cierres={[NOVIEMBRE, JULIO]} />);
    const meses = within(screen.getByRole('group', { name: 'Mes' })).getAllByRole('button');
    expect(meses.map((b) => b.textContent)).toEqual(['jul 2026', 'nov 2026']);
    expect(boton(/^julio de 2026: 0 de 5/).getAttribute('aria-pressed')).toBe('true');
    fireEvent.click(boton(/^noviembre de 2026: 3 de 5/));
    expect(boton(/^noviembre/).getAttribute('aria-pressed')).toBe('true');
    expect(screen.getByText('Cierre mensual · noviembre de 2026')).toBeTruthy();
  });

  it('mes con 0 hechos: ningún ✓, sin «aquí vamos» ni línea azul', () => {
    render(<Cierres cierres={[JULIO]} />);
    expect(dibujo().textContent).not.toContain('✓');
    expect(dibujo().textContent).not.toContain('aquí vamos');
    expect(dibujo().querySelectorAll('[data-tramo]')).toHaveLength(0);
    expect(boton(/^Cerrar mes$/).querySelector('[data-icono="cerrar"]')).toBeTruthy();
    expect(accion(/Copiar a/)).toBeNull();
  });

  it('noviembre con Drive y restauración: copias 1 de 4 y purga bloqueada', () => {
    expect(pasosDe(NOVIEMBRE).map((p) => p.ok)).toEqual([1, 1, 0.5, 1, 0]);
    render(<Cierres cierres={[NOVIEMBRE]} />);
    expect(within(dibujo() as unknown as HTMLElement).getByText('1 de 4')).toBeTruthy();
    expect(within(dibujo() as unknown as HTMLElement).getByText('0 diferencias · 20/12/2026')).toBeTruthy();
    expect(dibujo().querySelectorAll('[data-tramo]')).toHaveLength(2);
    expect(screen.queryByRole('button', { name: 'Reintentar Drive' })).toBeNull();
    expect(accion(/^Copiar a USB$/)).toBeTruthy();
    expect(accion(/^Cerrar mes$/)).toBeNull();
    expect(accion(/^Purgar detalle$/)).toBeNull();
    expect(dibujo().querySelector('[data-icono="candado"]')).toBeTruthy();
  });

  it('sin poder cerrar: botón apagado con el motivo', () => {
    render(<Cierres cierres={[mesDe('2026-08')]} />);
    expect(accion(/^Cerrar mes$/)).toBeNull();
    expect(screen.getByText('Primero julio')).toBeTruthy();
  });

  it('copiar a correo: envía sin preguntar y muestra el avance dentro del dibujo', async () => {
    const confirmar = vi.spyOn(window, 'confirm');
    llamar.mockResolvedValue({ mes: '2026-11', estado: 'EN_CURSO' });
    render(<Cierres cierres={[NOVIEMBRE]} />);
    expect(dibujo().querySelector('[data-avance]')).toBeNull();
    fireEvent.click(boton(/^Copiar a correo 1$/));
    expect(confirmar).not.toHaveBeenCalled();
    expect(llamar).toHaveBeenCalledWith('/api/admin/cierres/2026-11/copias/correo', { method: 'POST', body: { destino: 'CORREO_1' } });
    await waitFor(() => expect(dibujo().querySelector('[data-avance]')?.textContent).toBe('Enviando por correo y comprobando las huellas'));
    expect(dibujo().querySelector('[data-viva="CORREO_1"]')).toBeTruthy();
    expect(accion(/^Copiar a/)).toBeNull();
    confirmar.mockRestore();
  });

  it('si el envío falla, el error queda a la vista y el avance desaparece', async () => {
    llamar.mockRejectedValue(new Error('Cierre en curso'));
    render(<Cierres cierres={[NOVIEMBRE]} />);
    fireEvent.click(boton(/^Copiar a correo 2$/));
    expect((await screen.findByRole('alert')).textContent).toContain('Cierre en curso');
    expect(dibujo().querySelector('[data-avance]')).toBeNull();
  });

  it('al recargar durante el envío retoma el seguimiento', () => {
    render(<Cierres cierres={[{ ...NOVIEMBRE, enCurso: 'CORREO' }]} />);
    expect(screen.getByText('Enviando por correo y comprobando las huellas')).toBeTruthy();
    expect(accion(/^Copiar a/)).toBeNull();
    expect(boton(/^noviembre de 2026: 3 de 5/)).toBeTruthy();
  });

  it('archivado: la papelera pide escribir PURGAR y sin eso no llama al servidor', () => {
    const pedir = vi.spyOn(window, 'prompt').mockReturnValue('no');
    render(<Cierres cierres={[{ ...NOVIEMBRE, estado: 'ARCHIVADO', archivos: [archivo(['DRIVE', 'CORREO_1', 'CORREO_2', 'USB'])] }]} />);
    expect(accion(/^Copiar a/)).toBeNull();
    fireEvent.click(boton(/^Purgar detalle$/));
    expect(pedir).toHaveBeenCalledTimes(1);
    expect(llamar).not.toHaveBeenCalled();
    pedir.mockRestore();
  });

  it('tras recargar los datos se conserva el mes elegido', () => {
    const { rerender } = render(<Cierres cierres={[NOVIEMBRE, JULIO]} />);
    fireEvent.click(boton(/^noviembre/));
    rerender(<Cierres cierres={[{ ...NOVIEMBRE }, { ...JULIO }]} />);
    expect(boton(/^noviembre/).getAttribute('aria-pressed')).toBe('true');
  });
});

describe('utilidades', () => {
  it('fx usa coma decimal', () => {
    expect(fx(2.5, 2)).toBe('2,50');
  });
  it('estadoDestino: ok, parcial o falta', () => {
    const copia = (destino: 'DRIVE' | 'USB', v: string | null) => ({ destino, copiadoEn: v, verificadoEn: v, huellaOk: true, referencia: null, nota: null });
    const arch = (copias: ReturnType<typeof copia>[]) => ({ archivoId: 1, linea: 1, lineaCodigo: 'L1', tipo: 'X', nombreArchivo: 'a', huellaHex: null, tamanoBytes: 1, filas: 1, generadoEn: null, copiasRequeridas: 4, copiasVerificadas: 0, destinosFaltantes: [], copias });
    const c = { ...mesDe('2026-07'), estado: 'COMPILADO', archivos: [arch([copia('DRIVE', 'x')]), arch([])] };
    expect(estadoDestino(c, 'DRIVE')).toBe('parcial');
    expect(estadoDestino(c, 'USB')).toBe('falta');
    expect(estadoDestino({ ...c, archivos: [arch([copia('DRIVE', 'x')])] }, 'DRIVE')).toBe('ok');
  });

  describe('Roles', () => {
    const abrirRoles = async () => {
      montar(<Cambiar a="roles" />);
      fireEvent.click(screen.getByText('ir-roles'));
      await screen.findByLabelText('tec.l2 Producción');
    };
    const puts = () => llamar.mock.calls.filter((c) => c[1]?.method === 'PUT');

    it('dibuja la matriz, el rol bajo el usuario y la fila de administrador deshabilitada', async () => {
      await abrirRoles();
      expect((screen.getByLabelText('tec.l2 Dashboard') as HTMLSelectElement).value).toBe('VER');
      expect((screen.getByLabelText('admin.demo Producción') as HTMLSelectElement).disabled).toBe(true);
      expect((screen.getByLabelText('admin.demo Producción') as HTMLSelectElement).value).toBe('EDITAR');
      expect(screen.getAllByText('●')).toHaveLength(2);
      expect(screen.getAllByText('🔒')).toHaveLength(2);
      expect(screen.getByText('Por rol')).toBeTruthy();
      expect(screen.getByText('Por usuario')).toBeTruthy();
      // Por rol, áreas; por usuario, pestañas con No/Ver/Editar y sin «Hereda»
      expect(Array.from((screen.getByLabelText('tec.l2 Producción') as HTMLSelectElement).options).map((o) => o.value)).toEqual(['NO', 'VER', 'EDITAR']);
      expect((screen.getByLabelText('tec.l2 Administración') as HTMLSelectElement).disabled).toBe(true);
      expect(screen.queryByLabelText('TECNICO Producción')).toBeNull();
      expect((screen.getByLabelText('TECNICO Líneas de esmaltado') as HTMLSelectElement).value).toBe('VER');
      expect((screen.getByLabelText('TECNICO Insumos de gas') as HTMLSelectElement).value).toBe('NO');
      expect(screen.getByText('Los cambios de permisos quedan en Registros (área Roles).')).toBeTruthy();
      const sel = screen.getByLabelText('Usuario del atajo') as HTMLSelectElement;
      expect(Array.from(sel.options).map((o) => o.text)).toEqual(['tec.l2']);
    });

    it('cambiar una celda hace PUT con el motivo del boceto', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(screen.getByLabelText('tec.l2 Producción'), { target: { value: 'EDITAR' } });
      await waitFor(() => expect(puts()).toHaveLength(1));
      const [ruta, init] = puts()[0];
      expect(ruta).toBe('/api/admin/roles/u2');
      expect(init.body.motivo).toBe('tec.l2: Producción pasa a «Editar»');
      expect(init.body.matriz).toEqual([{ pestana: 'PRODUCCION', nivel: 'EDITAR' }]);
    });

    it('«Cargar órdenes»: la casilla pide la clave y hace PUT /roles/accion por usuario y por rol', async () => {
      await abrirRoles();
      expect((screen.getByLabelText('admin.demo Cargar órdenes') as HTMLInputElement).disabled).toBe(true);
      expect((screen.getByLabelText('tec.l2 Cargar órdenes') as HTMLInputElement).checked).toBe(false);
      fireEvent.click(screen.getByLabelText('tec.l2 Cargar órdenes'));
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(screen.getByLabelText('Tu contraseña'), { target: { value: 'mi-clave' } });
      fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
      await waitFor(() => expect(puts()).toHaveLength(1));
      expect(puts()[0][0]).toBe('/api/admin/roles/accion');
      expect(puts()[0][1].body).toEqual({ accion: 'CARGAR_ORDENES_MANT', permitido: true, password_actual: 'mi-clave', usuarioId: 'u2' });
      fireEvent.click(screen.getByLabelText('TECNICO Cargar órdenes'));
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(await screen.findByLabelText('Tu contraseña'), { target: { value: 'mi-clave' } });
      fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
      await waitFor(() => expect(puts()).toHaveLength(2));
      expect(puts()[1][1].body).toEqual({ accion: 'CARGAR_ORDENES_MANT', permitido: true, password_actual: 'mi-clave', rolCodigo: 'TECNICO' });
    });

    it('cambiar un rol hace PUT por rol con solo el área que cambia', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(screen.getByLabelText('TECNICO Insumos de gas'), { target: { value: 'EDITAR' } });
      await waitFor(() => expect(puts()).toHaveLength(1));
      expect(puts()[0][0]).toBe('/api/admin/roles/rol/TECNICO');
      expect(puts()[0][1].body.matriz).toEqual([{ area: 'INSUMOS_GAS', nivel: 'EDITAR' }]);
      expect(puts()[0][1].body.motivo).toBe('TECNICO: Insumos de gas pasa a «Editar»');
    });

    it('un atajo guarda toda la matriz del usuario elegido', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.click(screen.getByRole('button', { name: 'Solo Producción' }));
      await waitFor(() => expect(puts()).toHaveLength(1));
      const { motivo, matriz } = puts()[0][1].body;
      expect(motivo).toBe('tec.l2: atajo «Solo Producción»');
      expect(matriz).toEqual([{ pestana: 'DASHBOARD', nivel: 'NO' }, { pestana: 'PRODUCCION', nivel: 'EDITAR' }, { pestana: 'ADMINISTRACION', nivel: 'NO' }]);
    });

    it('«Insumos de gas» por usuario: guarda «Editar» y vuelve a «Como el rol»', async () => {
      await abrirRoles();
      const gas = () => screen.getByLabelText('tec.l2 Insumos de gas') as HTMLSelectElement;
      expect(gas().value).toBe('');
      expect(gas().options[0].text).toBe('Como el rol (Ver)');
      const conPropio = { ...ROLES_RESP, filas: ROLES_RESP.filas.map((f) => (f.usuarioId === 'u2' ? { ...f, gas: { propio: 'EDITAR', rol: 'VER' } } : f)) };
      llamar.mockImplementationOnce(async () => conPropio);
      fireEvent.change(gas(), { target: { value: 'EDITAR' } });
      await waitFor(() => expect(gas().disabled).toBe(false));
      expect(gas().value).toBe('EDITAR');
      expect(puts()[0][0]).toBe('/api/admin/roles/area-usuario');
      expect(puts()[0][1].body).toEqual({ usuarioId: 'u2', area: 'INSUMOS_GAS', nivel: 'EDITAR' });
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(gas(), { target: { value: '' } });
      await waitFor(() => expect(puts()).toHaveLength(2));
      expect(puts()[1][1].body).toEqual({ usuarioId: 'u2', area: 'INSUMOS_GAS', nivel: null });
    });

    it('«Insumos de gas» queda deshabilitado cuando el rol da No', async () => {
      const previa = llamar.getMockImplementation()!;
      const sinArea = { ...ROLES_RESP, filas: ROLES_RESP.filas.map((f) => (f.esAdmin ? f : { ...f, gas: { propio: null, rol: 'NO' } })) };
      llamar.mockImplementation(async (...x: Parameters<typeof previa>) => (x[0] === '/api/admin/roles' ? sinArea : previa(...x)));
      await abrirRoles();
      const gas = screen.getByLabelText('tec.l2 Insumos de gas') as HTMLSelectElement;
      expect(gas.disabled).toBe(true);
      expect(gas.value).toBe('NO');
    });

    it('si el PUT falla avisa y vuelve al estado del servidor', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => { throw new Error('rechazado'); });
      fireEvent.change(screen.getByLabelText('tec.l2 Producción'), { target: { value: 'EDITAR' } });
      expect((await screen.findByRole('alert')).textContent).toContain('rechazado');
      await waitFor(() => expect((screen.getByLabelText('tec.l2 Producción') as HTMLSelectElement).value).toBe('VER'));
    });
  });

  it('Planta y equipos: solo para el administrador; al pulsarla se ve la Distribución embebida', () => {
    montar();
    expect(screen.queryByText('Planta y equipos')).toBeNull();
    cleanup();
    const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
    sessionStorage.setItem('vx_token', `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol: ['ADMINISTRADOR'], exp: Math.floor(Date.now() / 1000) + 3600 })}.x`);
    try {
      montar();
      fireEvent.click(screen.getByText('Planta y equipos'));
      expect(screen.getByTestId('consola-stub').textContent).toBe('Distribución');
    } finally {
      sessionStorage.clear();
    }
  });
});
