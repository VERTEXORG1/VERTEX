import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Registro de cambios (F04): lista, filtros, "Mostrar más", detalle antes → después y textos. */

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const tokenAdmin = () => `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol: ['ADMINISTRADOR'], exp: Math.floor(Date.now() / 1000) + 3600 })}.x`;
const respuesta = (cuerpo: unknown, status = 200) => ({ ok: status < 400, status, json: async () => cuerpo });

beforeEach(() => {
  sessionStorage.clear();
  vi.resetModules();
});

afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

function fila(n: number, extra: Record<string, unknown> = {}) {
  return {
    id: `id-${n}`,
    fuente: 'AUDITORIA',
    // 2026-12-01 13:12 UTC = 08:12 en Colombia
    fecha: new Date(Date.UTC(2026, 11, 1, 13, 12) - n * 60000).toISOString(),
    accion: 'LOGIN',
    categoria: 'INGRESO',
    area: 'SEG',
    origen: 'MANUAL',
    resultado: 'EXITO',
    usuario: 'admin.demo',
    entidad: 'Usuarios',
    entidad_id: null,
    cero: null,
    caja: null,
    sonda: null,
    valor_anterior: null,
    valor_nuevo: null,
    detalle: null,
    motivo: null,
    ...extra,
  };
}

const POR_AREA = { todo: 40, SEG: 10, PLA: 20, AJU: 0, PRO: 0, MAN: 10 };
const CONT = { cambios: 40, manuales: 30, automaticos: 10, fallos: 3 };

function simular(respuestas: (url: URL) => unknown) {
  const mock = vi.fn(async (entrada: string) => respuesta(respuestas(new URL(entrada))));
  vi.stubGlobal('fetch', mock);
  sessionStorage.setItem('vx_token', tokenAdmin());
  return mock;
}

async function pintar() {
  const { RegistroCambiosPage } = await import('./RegistroCambiosPage');
  render(<RegistroCambiosPage />);
}

describe('RegistroCambiosPage', () => {
  it('pinta botones de área con número, contadores, separador de día y filas', async () => {
    simular(() => ({
      filas: [fila(0), fila(1, { accion: 'LOGIN', resultado: 'FALLO', usuario: null, origen: 'MANUAL' }), fila(2, { accion: 'SEED_MEDICIONES', origen: 'AUTOMATICO', usuario: null, area: 'PLA' })],
      contadores: CONT,
      porArea: POR_AREA,
      desplazar: 0,
      tam: 50,
    }));
    await pintar();
    await screen.findByText('Entró al sistema');
    expect(screen.getByText('martes 1 de dic de 2026')).toBeTruthy();
    expect(screen.getByText('08:12')).toBeTruthy();
    expect(screen.getByText('Contraseña incorrecta')).toBeTruthy();
    expect(screen.getByText('Falló')).toBeTruthy();
    expect(screen.getAllByText('Sistema').length).toBeGreaterThan(0);
    expect(screen.getByText('Automático')).toBeTruthy();
    expect(screen.getByRole('button', { name: /^Planta\s*20/ })).toBeTruthy();
    expect(screen.getByText('Fallos o negados:').textContent).toContain('3');
  });

  it('el filtro de área pide con area y Limpiar filtros vuelve a Todo y sin fechas', async () => {
    const mock = simular(() => ({ filas: [fila(0)], contadores: CONT, porArea: POR_AREA, desplazar: 0, tam: 50 }));
    await pintar();
    await screen.findByText('Entró al sistema');
    fireEvent.click(screen.getByRole('button', { name: /^Planta/ }));
    await waitFor(() => expect(mock.mock.calls.some(([u]) => new URL(u).searchParams.get('area') === 'PLA')).toBe(true));
    fireEvent.change(screen.getByLabelText('Desde'), { target: { value: '2026-11-30' } });
    await waitFor(() => expect(mock.mock.calls.some(([u]) => new URL(u).searchParams.get('desde') === '2026-11-30')).toBe(true));
    fireEvent.click(screen.getByRole('button', { name: 'Limpiar filtros' }));
    await waitFor(() => {
      const u = new URL(mock.mock.calls[mock.mock.calls.length - 1][0]);
      expect(u.searchParams.get('area')).toBeNull();
      expect(u.searchParams.get('desde')).toBeNull();
      expect(u.searchParams.get('desplazar')).toBe('0');
    });
    expect((screen.getByLabelText('Desde') as HTMLInputElement).value).toBe('');
    expect(screen.getByRole('button', { name: /^Todo/ }).getAttribute('aria-current')).toBe('true');
  });

  it('"Mostrar 50 más" pide la página siguiente con desplazar y la agrega; al final dice "Fin de la lista"', async () => {
    const pagina = (desde: number, n: number) => Array.from({ length: n }, (_, i) => fila(desde + i, { accion: 'CAJA_EDITAR', area: 'PLA' }));
    const mock = simular((u) => {
      const d = Number(u.searchParams.get('desplazar'));
      return { filas: d === 0 ? pagina(0, 50) : pagina(50, 15), contadores: { ...CONT, cambios: 65 }, porArea: POR_AREA, desplazar: d, tam: 50 };
    });
    await pintar();
    await screen.findByText('Mostrar 50 más (15 restantes)');
    expect(screen.getAllByText('Cambió datos de una caja')).toHaveLength(50);
    fireEvent.click(screen.getByRole('button', { name: /Mostrar 50 más/ }));
    await screen.findByText('Fin de la lista · 65 cambios');
    expect(screen.getAllByText('Cambió datos de una caja')).toHaveLength(65);
    expect(mock.mock.calls.some(([u]) => new URL(u).searchParams.get('desplazar') === '50')).toBe(true);
  });

  it('el árbol: Todo → áreas → acciones; la flecha despliega y un clic en una acción filtra esa acción', async () => {
    const mock = simular((u) => ({
      filas: [fila(0, { accion: 'CAJA_EDITAR', area: 'PLA' }), fila(1, { accion: 'SONDA_BAJA', area: 'PLA' })],
      contadores: CONT,
      porArea: POR_AREA,
      desplazar: 0,
      tam: Number(u.searchParams.get('tam')),
    }));
    await pintar();
    await screen.findByText('Cambió datos de una caja');
    // Las cinco áreas cuelgan de Todo y aún no se ven sus acciones
    for (const n of ['Seguridad', 'Planta', 'Ajustes', 'Producción', 'Mantenimiento']) expect(screen.getByRole('button', { name: new RegExp(`^${n}`) })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Dio de baja una sonda' })).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Desplegar Planta' }));
    expect(screen.getByRole('button', { name: 'Cerrar Planta' }).getAttribute('aria-expanded')).toBe('true');
    fireEvent.click(await screen.findByRole('button', { name: 'Dio de baja una sonda' }));
    await waitFor(() => expect(mock.mock.calls.some(([u]) => new URL(u).searchParams.get('area') === 'PLA')).toBe(true));
    // La acción filtra las filas: solo queda la baja de sonda
    await waitFor(() => expect(screen.queryByRole('cell', { name: 'Cambió datos de una caja' })).toBeNull());
    expect(screen.getAllByText('Dio de baja una sonda').length).toBeGreaterThan(1);
    expect(screen.getByRole('button', { name: 'Dio de baja una sonda' }).getAttribute('aria-current')).toBe('true');
    // Un clic en el área quita el filtro de acción
    fireEvent.click(screen.getByRole('button', { name: /^Planta/ }));
    await screen.findByRole('cell', { name: 'Cambió datos de una caja' });
    fireEvent.click(screen.getByRole('button', { name: /^Todo/ }));
    await waitFor(() => {
      const u = new URL(mock.mock.calls[mock.mock.calls.length - 1][0]);
      expect(u.searchParams.get('area')).toBeNull();
      expect(u.searchParams.get('tam')).toBe('50');
    });
  });

  it('con una acción elegida, si no hay coincidencias en lo cargado avisa y ofrece buscar en más filas', async () => {
    simular((u) => ({
      filas: Array.from({ length: 50 }, (_, i) => fila(i, { accion: 'CAJA_EDITAR', area: 'PLA' })),
      contadores: { ...CONT, cambios: 80 },
      porArea: POR_AREA,
      desplazar: Number(u.searchParams.get('desplazar')),
      tam: 50,
    }));
    await pintar();
    await screen.findByText('Mostrar 50 más (30 restantes)');
    fireEvent.click(screen.getByRole('button', { name: 'Desplegar Planta' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Dio de baja una sonda' }));
    await screen.findByText(/Ninguna de las 50 filas cargadas es de esta acción/);
    expect(screen.getByRole('button', { name: /Buscar en 50 más \(30 sin revisar del área\)/ })).toBeTruthy();
  });

  it('los totales (Manuales, Cambios, Fallos o negados, Automáticos) van sobre la tabla y los filtros de fecha en la columna', async () => {
    simular(() => ({ filas: [fila(0)], contadores: CONT, porArea: POR_AREA, desplazar: 0, tam: 50 }));
    await pintar();
    await screen.findByText('Entró al sistema');
    for (const [t, n] of [['Manuales:', '30'], ['Cambios:', '40'], ['Fallos o negados:', '3'], ['Automáticos:', '10']]) expect(screen.getByText(t).textContent).toContain(n);
    const col = screen.getByRole('complementary', { name: 'Áreas y fechas' });
    expect(within(col).getByLabelText('Desde')).toBeTruthy();
    expect(within(col).getByLabelText('Hasta')).toBeTruthy();
    expect(within(col).getByRole('button', { name: 'Cerrar sesión' })).toBeTruthy();
  });

  it('sin resultados dice "Nada coincide con estos filtros."', async () => {
    simular(() => ({ filas: [], contadores: { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 }, porArea: { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 }, desplazar: 0, tam: 50 }));
    await pintar();
    await screen.findByText('Nada coincide con estos filtros.');
  });

  it('un error de la API se muestra en español', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => respuesta({ error: 'Fechas inválidas' }, 400)));
    sessionStorage.setItem('vx_token', tokenAdmin());
    await pintar();
    expect((await screen.findByRole('alert')).textContent).toBe('Fechas inválidas');
  });

  it('al tocar una fila abre el detalle antes → después, sin clave, y otra vez lo cierra', async () => {
    simular(() => ({
      filas: [
        fila(0, {
          accion: 'CAJA_EDITAR',
          area: 'PLA',
          cero: 'CERO-011',
          caja: 'L1-C02',
          valor_anterior: '{"ubicacion":"Pasillo norte","observaciones":"igual"}',
          valor_nuevo: '{"ubicacion":"Pasillo sur","observaciones":"igual"}',
          motivo: 'La caja se movió.',
          detalle: 'Edición de caja',
        }),
      ],
      contadores: CONT,
      porArea: POR_AREA,
      desplazar: 0,
      tam: 50,
    }));
    await pintar();
    const celda = await screen.findByText('Cambió datos de una caja');
    expect(screen.getByText('CERO-011 · L1-C02')).toBeTruthy();
    fireEvent.click(celda);
    expect(screen.getByText('Qué cambió')).toBeTruthy();
    expect(screen.getByText('Ubicación')).toBeTruthy();
    expect(screen.getByText('Pasillo norte')).toBeTruthy();
    expect(screen.getByText('Pasillo sur')).toBeTruthy();
    expect(screen.queryByText('Observaciones')).toBeNull();
    expect(screen.getByText('La caja se movió.')).toBeTruthy();
    expect(screen.getByText('CAJA_EDITAR · PLA')).toBeTruthy();
    expect(screen.getByText('2026-12-01 13:12')).toBeTruthy();
    expect(screen.queryByText(/contraseña para ver el detalle/i)).toBeNull();
    fireEvent.click(celda);
    expect(screen.queryByText('Qué cambió')).toBeNull();
  });

  it('un hecho sin JSON dice que no cambia ningún valor; un automático muestra la regla aplicada', async () => {
    simular(() => ({
      filas: [fila(0, { accion: 'CAMBIO_ESTADO_SISTEMA', origen: 'AUTOMATICO', usuario: null, area: 'MAN', detalle: 'Volvió a enviar datos' })],
      contadores: CONT,
      porArea: POR_AREA,
      desplazar: 0,
      tam: 50,
    }));
    await pintar();
    fireEvent.click(await screen.findByText('Explicó un cambio de estado'));
    expect(screen.getByText('Este hecho no cambia ningún valor.')).toBeTruthy();
    expect(screen.getByText('Regla aplicada')).toBeTruthy();
    expect(screen.getByText('Volvió a enviar datos')).toBeTruthy();
  });
});

describe('textos del registro', () => {
  it('traduce acciones, con respaldo legible para las desconocidas', async () => {
    const t = await import('./textos');
    expect(t.textoAccion('LOGIN', 'EXITO')).toBe('Entró al sistema');
    expect(t.textoAccion('LOGIN', 'FALLO')).toBe('Contraseña incorrecta');
    expect(t.textoAccion('LOGIN', 'DENEGADO')).toBe('Ingreso bloqueado');
    expect(t.textoAccion('SONDA_ASIGNAR')).toBe('Puso una sonda en un CERO');
    expect(t.textoAccion('CAMBIO_ESTADO_SISTEMA')).toBe('Explicó un cambio de estado');
    expect(t.textoAccion('ALGO_NUEVO_RARO')).toBe('Algo nuevo raro');
  });

  it('compara JSON, etiqueta claves y muestra las fechas en hora de Colombia', async () => {
    const t = await import('./textos');
    expect(t.cambiosDeValores({ valor_anterior: null, valor_nuevo: '{"rom":"SD-1","desde":"2026-12-01T13:12:00.000Z","activa":true}' })).toEqual([
      { clave: 'Sonda', antes: '—', despues: 'SD-1' },
      { clave: 'Desde', antes: '—', despues: '01/12/2026 08:12' },
      { clave: 'Activa', antes: '—', despues: 'Sí' },
    ]);
    expect(t.cambiosDeValores({ valor_anterior: null, valor_nuevo: null })).toEqual([]);
    expect(t.cambiosDeValores({ valor_anterior: 'no es json', valor_nuevo: null })).toEqual([]);
    expect(t.etiquetaClave('motivo')).toBe('Motivo');
    expect(t.etiquetaClave('otra_cosa')).toBe('Otra cosa');
  });

  it('separa los días en hora de Colombia', async () => {
    const t = await import('./textos');
    // 03:30 UTC del 2 de dic sigue siendo 1 de dic a las 22:30 en Colombia
    expect(t.diaColombia('2026-12-02T03:30:00Z')).toBe('2026-12-01');
    expect(t.horaColombia('2026-12-02T03:30:00Z')).toBe('22:30');
    expect(t.textoDia('2026-12-01')).toBe('martes 1 de dic de 2026');
  });
});

describe('modo demo', () => {
  it('no pide nada y queda vacío', async () => {
    vi.stubEnv('VITE_DEMO_MODE', 'true');
    const mock = vi.fn();
    vi.stubGlobal('fetch', mock);
    const { leerRegistro } = await import('./registro.service');
    expect((await leerRegistro()).filas).toEqual([]);
    expect(mock).not.toHaveBeenCalled();
  });
});
