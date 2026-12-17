import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { useEffect } from 'react';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';

const llamar = vi.hoisted(() => vi.fn());
vi.mock('../../consola/adminApi', async (orig) => ({ ...(await orig<object>()), llamarAdmin: llamar }));

vi.mock('../../consola/ConsolaPage', () => ({
  ConsolaPage: ({ embebida }: { embebida?: boolean }) => <div data-testid="consola-stub">{embebida ? 'Distribución' : 'sin embeber'}</div>,
}));

import { AdminC3 } from './AdminC3';
import { ArbolAdmin } from './ArbolAdmin';
import { AdminProvider, useAdmin } from './adminContext';
import { estadoDestino } from './adminC3.service';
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
const ERRORES_RESUMEN = [{ codigo: 'X1', descripcion: 'Fila rara', tabla: 'Paros', accionSugerida: 'Revisar', abiertos: 1 }];
const ERROR_FILA = { errorId: 7, filaId: 1, codigo: 'X1', tabla: 'Paros', clave: 'k1', fechaDato: '2026-07-02T10:00:00Z', detalle: null, descripcion: 'Fila rara', explicacion: null, accionSugerida: null, estado: 'ABIERTO', creado: null, usuario: null, accion: null, valorAnterior: null, valorNuevo: null };

const ROLES_RESP = {
  pestanas: [{ codigo: 'DASHBOARD', nombre: 'Dashboard', orden: 1 }, { codigo: 'PRODUCCION', nombre: 'Producción', orden: 2 }, { codigo: 'ADMINISTRACION', nombre: 'Administración', orden: 3 }],
  filas: [
    { usuarioId: 'u1', username: 'admin.demo', rolBase: 'ADMINISTRADOR', esAdmin: true, verCostos: true, niveles: { DASHBOARD: 'EDITAR', PRODUCCION: 'EDITAR', ADMINISTRACION: 'EDITAR' }, propios: [] },
    { usuarioId: 'u2', username: 'tec.l2', rolBase: 'TECNICO', esAdmin: false, verCostos: false, niveles: { DASHBOARD: 'VER', PRODUCCION: 'VER', ADMINISTRACION: 'NO' }, propios: ['DASHBOARD'] },
  ],
  roles: [
    { codigo: 'ADMINISTRADOR', nombre: 'Administrador', esAdmin: true, verCostos: true, niveles: { DASHBOARD: 'EDITAR', PRODUCCION: 'EDITAR', ADMINISTRACION: 'EDITAR' } },
    { codigo: 'TECNICO', nombre: 'Técnico', esAdmin: false, verCostos: false, niveles: { DASHBOARD: 'VER', PRODUCCION: 'VER', ADMINISTRACION: 'NO' } },
  ],
};
const respuestas: Record<string, unknown> = {
  '/api/admin/cierres': { cierres: [] },
  '/api/admin/compilaciones': { compilaciones: [] },
  '/api/admin/espacio': ESPACIO,
  '/api/admin/modelos': MODELOS,
  '/api/identity/usuarios': USUARIOS,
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
const montar = (extra?: React.ReactNode, onUsuarios?: () => void) =>
  render(
    <AdminProvider>
      <Abrir />
      <ArbolAdmin />
      <AdminC3 onUsuarios={onUsuarios} />
      {extra}
    </AdminProvider>,
  );

beforeEach(() => {
  llamar.mockImplementation(async (path: string) => {
    if (path.startsWith('/api/admin/auditoria')) return REG;
    if (path.startsWith('/api/admin/minado/resumen')) return ERRORES_RESUMEN;
    if (path.startsWith('/api/admin/minado/errores')) return [ERROR_FILA];
    if (path.startsWith('/api/admin/minado/columnas-fecha')) return { Paros: ['Instante'] };
    if (path.startsWith('/api/admin/minado/errores/') ) return { ok: true, mensaje: 'hecho' };
    const clave = path.split('?')[0];
    if (clave in respuestas) return respuestas[clave];
    throw new Error(`ruta sin simular ${path}`);
  });
});
afterEach(() => {
  cleanup();
  llamar.mockReset();
});

describe('Administración del C3', () => {
  it('árbol con las subvistas en el orden del boceto y Errores del minado tras Registros', () => {
    montar();
    const nombres = within(screen.getByRole('tree')).getAllByRole('button').map((b) => b.textContent);
    expect(nombres.slice(0, 5)).toEqual(['Cierres mensuales', 'Espacio (copias de seguridad)', 'Modelos', 'Usuarios', 'Roles']);
    const i = nombres.findIndex((n) => n?.startsWith('▶Registros'));
    expect(i).toBe(5);
    expect(nombres[i + 1]).toBe('Errores del minado');
    expect(nombres[nombres.length - 1]).toBe('Tablas');
  });

  it('Cierres mensuales vacío: aviso, 5 pasos en gris y nada inventado', async () => {
    montar();
    expect(await screen.findByText(/Aún no hay meses cerrados/)).toBeTruthy();
    const dibujo = screen.getByRole('img', { name: 'Cierre mensual' });
    expect(within(dibujo as unknown as HTMLElement).getByText('Purga del detalle')).toBeTruthy();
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

  it('Modelos: el clic en la fila cambia el mapa de registros y el alta está deshabilitada', async () => {
    montar();
    fireEvent.click(screen.getByText('Modelos'));
    expect(await screen.findByText('FRECUENCIA_SALIDA')).toBeTruthy();
    expect(screen.getByText('0024')).toBeTruthy();
    fireEvent.click(screen.getByText('ABB'));
    expect(screen.getByText('BUS_DC')).toBeTruthy();
    expect(screen.queryByText('FRECUENCIA_SALIDA')).toBeNull();
    expect(screen.getByText('por confirmar')).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Dar de alta' }) as HTMLButtonElement).disabled).toBe(true);
  });

  it('Usuarios: lista y «Crear usuario» abre la gestión existente', async () => {
    const abrir = vi.fn();
    montar(undefined, abrir);
    fireEvent.click(screen.getByRole('tree').querySelectorAll('button')[3]);
    expect(await screen.findByText('admin.demo')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Crear usuario' }));
    expect(abrir).toHaveBeenCalledTimes(1);
  });

  it('Usuarios: «Gestionar usuarios» arriba de la lista abre la gestión', async () => {
    const abrir = vi.fn();
    montar(undefined, abrir);
    fireEvent.click(screen.getByRole('tree').querySelectorAll('button')[3]);
    await screen.findByText('admin.demo');
    fireEvent.click(screen.getByRole('button', { name: 'Gestionar usuarios' }));
    expect(abrir).toHaveBeenCalledTimes(1);
  });

  it('Registros: el árbol muestra las áreas con su número', async () => {
    montar();
    fireEvent.click(screen.getByText('Registros'));
    await waitFor(() => expect(screen.getByText('Seguridad').closest('button')!.textContent).toContain('5'));
  });

  it('Errores del minado: «Cancelar» pide confirmación antes de aceptar el error', async () => {
    montar();
    fireEvent.click(screen.getByText('Errores del minado'));
    fireEvent.click(await screen.findByRole('button', { name: 'Cancelar' }));
    const llamadasAccion = () => llamar.mock.calls.filter((c) => String(c[0]).includes('/accion'));
    expect(llamadasAccion()).toHaveLength(0);
    expect(screen.getByText('Aceptar el error')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Sí, aceptar el error' }));
    await waitFor(() => expect(llamadasAccion()).toHaveLength(1));
    expect(llamadasAccion()[0][1]).toMatchObject({ method: 'POST', body: { accion: 'CANCELAR' } });
  });
});

describe('utilidades', () => {
  it('fx usa coma decimal', () => {
    expect(fx(2.5, 2)).toBe('2,50');
  });
  it('estadoDestino: ok, parcial o falta', () => {
    const copia = (destino: 'DRIVE' | 'USB', v: string | null) => ({ destino, copiadoEn: v, verificadoEn: v, huellaOk: true, referencia: null, nota: null });
    const arch = (copias: ReturnType<typeof copia>[]) => ({ archivoId: 1, linea: 1, lineaCodigo: 'L1', tipo: 'X', nombreArchivo: 'a', huellaHex: null, tamanoBytes: 1, filas: 1, generadoEn: null, copiasRequeridas: 4, copiasVerificadas: 0, destinosFaltantes: [], copias });
    const c = { mes: '2026-07', estado: 'COMPILADO', archivadoEn: null, restauracionOk: null, filasDetalle: null, archivos: [arch([copia('DRIVE', 'x')]), arch([])] };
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
      // Sin fila propia: Hereda con el nivel efectivo; ADMINISTRACION va deshabilitada en ambos bloques
      expect((screen.getByLabelText('tec.l2 Producción') as HTMLSelectElement).value).toBe('HEREDA');
      expect(within(screen.getByLabelText('tec.l2 Producción')).getByText('Hereda (Ver)')).toBeTruthy();
      expect((screen.getByLabelText('tec.l2 Administración') as HTMLSelectElement).disabled).toBe(true);
      expect((screen.getByLabelText('TECNICO Administración') as HTMLSelectElement).disabled).toBe(true);
      expect((screen.getByLabelText('TECNICO Producción') as HTMLSelectElement).value).toBe('VER');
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

    it('Hereda envía HEREDA solo de esa pestaña', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(screen.getByLabelText('tec.l2 Dashboard'), { target: { value: 'HEREDA' } });
      await waitFor(() => expect(puts()).toHaveLength(1));
      expect(puts()[0][0]).toBe('/api/admin/roles/u2');
      expect(puts()[0][1].body.matriz).toEqual([{ pestana: 'DASHBOARD', nivel: 'HEREDA' }]);
      expect(puts()[0][1].body.motivo).toBe('tec.l2: Dashboard pasa a «Hereda»');
    });

    it('cambiar un rol hace PUT por rol con solo la pestaña que cambia', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => ROLES_RESP);
      fireEvent.change(screen.getByLabelText('TECNICO Producción'), { target: { value: 'EDITAR' } });
      await waitFor(() => expect(puts()).toHaveLength(1));
      expect(puts()[0][0]).toBe('/api/admin/roles/rol/TECNICO');
      expect(puts()[0][1].body.matriz).toEqual([{ pestana: 'PRODUCCION', nivel: 'EDITAR' }]);
      expect(puts()[0][1].body.motivo).toBe('TECNICO: Producción pasa a «Editar»');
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

    it('si el PUT falla avisa y vuelve al estado del servidor', async () => {
      await abrirRoles();
      llamar.mockImplementationOnce(async () => { throw new Error('rechazado'); });
      fireEvent.change(screen.getByLabelText('tec.l2 Producción'), { target: { value: 'EDITAR' } });
      expect((await screen.findByRole('alert')).textContent).toContain('rechazado');
      await waitFor(() => expect((screen.getByLabelText('tec.l2 Producción') as HTMLSelectElement).value).toBe('HEREDA'));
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
