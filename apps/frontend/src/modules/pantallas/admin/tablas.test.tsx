import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';

const llamar = vi.hoisted(() => vi.fn());
vi.mock('../../consola/adminApi', async (orig) => ({ ...(await orig<object>()), llamarAdmin: llamar }));

const sesion = vi.hoisted(() => ({ rol: ['ADMINISTRADOR'] as string[] }));
vi.mock('../../auth/auth.service', async (orig) => ({ ...(await orig<object>()), leerSesion: () => ({ userId: 'u', username: 'x', email: null, rol: sesion.rol, debeCambiar: false }) }));

import { PantallaAdmin } from './PantallaAdmin';
import { ArbolAdmin } from './ArbolAdmin';
import { AdminProvider, useAdmin } from './adminContext';

const CATALOGO = {
  sectores: [
    { codigo: 'ele', nombre: 'Eléctrico', tablas: [{ tabla: 'Cajas', queGuarda: 'equipos', edicion: 'VAE', vaciaPermitida: false, filas: 12 }, { tabla: 'Vacia', queGuarda: 'nada', edicion: 'VAE', vaciaPermitida: true, filas: 0 }] },
    { codigo: 'par', nombre: 'Parámetros', tablas: [{ tabla: 'Parametros', queGuarda: 'valor con vigencia', edicion: 'H', vaciaPermitida: false, filas: 3 }] },
  ],
};
const GRILLA = { tabla: 'Cajas', columnas: [{ nombre: 'codigo', tipo: 'varchar', nula: false, esClave: true }, { nombre: 'creado', tipo: 'datetime2', nula: true, esClave: false }], filas: [['INV-1', '2026-12-10T05:00:00Z']], total: 12, limite: 200 };
const PARAM = { filas: [{ id: 1, clave: 'IVA_PCT', valor: '19', ambito: 'GLOBAL', ambitoId: null, vigenteDesde: '2026-12-04T05:00:00Z', vigenteHasta: null, motivo: 'Colombia', cambiadoPor: null }] };

function Ir({ t }: { t: string }) {
  const { setSub, setTabla, abrir } = useAdmin();
  return <button onClick={() => { abrir(); setSub('tablas'); setTabla(t); }}>ir-{t}</button>;
}
function montar(t = 'Cajas') {
  render(
    <AdminProvider>
      <ArbolAdmin />
      <PantallaAdmin />
      <Ir t={t} />
    </AdminProvider>,
  );
  fireEvent.click(screen.getByText(`ir-${t}`));
}

beforeEach(() => {
  sesion.rol = ['ADMINISTRADOR'];
  llamar.mockImplementation(async (path: string, init?: { method?: string }) => {
    if (path === '/api/admin/tablas') return CATALOGO;
    if (path === '/api/admin/tablas/Cajas') return GRILLA;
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

  it('fuera de Parametros Editar y Agregar están deshabilitados', async () => {
    montar();
    await screen.findByText('INV-1');
    for (const n of ['+ Agregar', 'Editar', 'Guardar']) {
      const b = screen.getByRole('button', { name: n });
      expect((b as HTMLButtonElement).disabled).toBe(true);
      expect(b.getAttribute('title')).toBe('Tanda siguiente');
    }
  });

  it('Parametros: vigentes, historial y POST de la vigencia', async () => {
    montar('Parametros');
    expect(await screen.findByText('IVA_PCT')).toBeTruthy();
    fireEvent.click(screen.getByLabelText('ver historial'));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith(expect.stringContaining('todos=1')));
    fireEvent.click(screen.getByRole('button', { name: '+ Agregar vigencia' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'PORCENTAJE_EVENTO' } });
    fireEvent.change(screen.getByLabelText('Valor'), { target: { value: '5' } });
    fireEvent.change(screen.getByLabelText('Vigente desde'), { target: { value: '10/12/2026' } });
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
    montar('Parametros');
    await screen.findByText('IVA_PCT');
    fireEvent.click(screen.getByRole('button', { name: '+ Agregar vigencia' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'X' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('Valor fuera de rango')).toBeTruthy();
    expect(screen.getByLabelText('Clave')).toBeTruthy();
  });
});

const CAT_ENE = {
  sectores: [{
    codigo: 'ene', nombre: 'Energía',
    tablas: [
      { tabla: 'Secciones', queGuarda: 'medidores', edicion: 'VAE', vaciaPermitida: false, filas: 2, conEditor: true },
      { tabla: 'CostosUnitarios', queGuarda: 'tarifas', edicion: 'H', vaciaPermitida: false, filas: 1, conEditor: true },
      { tabla: 'PreciosProducto', queGuarda: 'precios', edicion: 'H', vaciaPermitida: true, filas: 0, conEditor: true },
      { tabla: 'Sistemas', queGuarda: 'líneas', edicion: 'VAE', vaciaPermitida: false, filas: 1, conEditor: true },
    ],
  }],
};
const FORM_MED = {
  tabla: 'Secciones', edicion: 'VAE',
  campos: [
    { nombre: 'codigo', etiqueta: 'Código', tipo: 'texto', obligatorio: true },
    { nombre: 'kw', etiqueta: 'Potencia kW', tipo: 'numero', obligatorio: false, ayuda: 'vacío = sin dato' },
    { nombre: 'sistema_id', etiqueta: 'Línea', tipo: 'lista', obligatorio: false, opciones: [{ valor: '1', etiqueta: 'L1' }] },
    { nombre: 'activo', etiqueta: 'Activo', tipo: 'booleano', obligatorio: false, porDefecto: 'true' },
  ],
  filasEditables: [
    { id: 1, valores: { codigo: 'M-1', kw: 5, sistema_id: '1', activo: true } },
    { id: 2, valores: { codigo: 'M-2', kw: null, sistema_id: null, activo: true } },
  ],
};
const FORM_TAR = { tabla: 'CostosUnitarios', edicion: 'H', campos: [{ nombre: 'valor', etiqueta: 'Valor kWh', tipo: 'numero', obligatorio: true }, { nombre: 'desde', etiqueta: 'Desde', tipo: 'fecha', obligatorio: false }] };
const FORM_PRE = {
  tabla: 'PreciosProducto', edicion: 'H', campos: [], ivaPct: 19,
  precios: [
    { productoId: 1, formatoId: 2, productoFormato: 'Kalahari 60×60', calidad: 'PRIMERA', calidadActiva: true, copM2: 40000, desde: '2026-12-01', hasta: null },
    { productoId: 1, formatoId: 2, productoFormato: 'Kalahari 60×60', calidad: 'SEGUNDA', calidadActiva: true, copM2: null, desde: null, hasta: null },
    { productoId: 1, formatoId: 2, productoFormato: 'Kalahari 60×60', calidad: 'TERCERA', calidadActiva: false, copM2: null, desde: null, hasta: null },
  ],
};

describe('Administración › Tablas · edición 2c-1', () => {
  beforeEach(() => {
    llamar.mockImplementation(async (path: string, init?: { method?: string; body?: unknown }) => {
      if (path === '/api/admin/tablas') return CAT_ENE;
      if (path.endsWith('/formulario')) return path.includes('Secciones') ? FORM_MED : path.includes('CostosUnitarios') ? FORM_TAR : FORM_PRE;
      if (init?.method) return { guardadas: 1 };
      if (path.startsWith('/api/admin/tablas/')) return { ...GRILLA, tabla: 'X' };
      throw new Error(`ruta sin simular ${path}`);
    });
  });

  it('botones según edición: H con Editar deshabilitado y title, VAE activo', async () => {
    montar('CostosUnitarios');
    const ed = await screen.findByRole('button', { name: 'Editar' });
    expect((ed as HTMLButtonElement).disabled).toBe(true);
    expect(ed.getAttribute('title')).toBe('Historial inmutable: solo se agrega; la fila nueva cierra la vigente');
    expect(await screen.findByRole('button', { name: '+ Agregar vigencia' })).toBeTruthy();
    cleanup();
    montar('Secciones');
    expect((await screen.findByRole('button', { name: 'Editar' }) as HTMLButtonElement).disabled).toBe(false);
  });

  it('Agregar pinta los campos, motivo corto bloquea y el POST lleva los valores', async () => {
    montar('Secciones');
    fireEvent.click(await screen.findByRole('button', { name: '+ Agregar' }));
    const cod = await screen.findByLabelText('Código');
    expect(screen.getByLabelText('Potencia kW').getAttribute('title')).toBe('vacío = sin dato');
    expect((screen.getByLabelText('Activo') as HTMLInputElement).checked).toBe(true);
    fireEvent.change(cod, { target: { value: 'M-9' } });
    fireEvent.change(screen.getByLabelText('Potencia kW'), { target: { value: '7.5' } });
    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'corto' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('Escribe el motivo del cambio (al menos 10 caracteres).')).toBeTruthy();
    expect(llamar.mock.calls.some((c) => c[1]?.method === 'POST')).toBe(false);
    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'alta del medidor nuevo' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith('/api/admin/tablas/Secciones/filas', {
      method: 'POST',
      body: { filas: [{ codigo: 'M-9', kw: 7.5, sistema_id: null, activo: true }], motivo: 'alta del medidor nuevo' },
    }));
    expect(await screen.findByText('Guardado: 1 fila(s) en Secciones. Queda en Registros › Tablas.')).toBeTruthy();
    expect(screen.queryByLabelText('Código')).toBeNull();
  });

  it('campo obligatorio vacío y error del backend visibles', async () => {
    montar('CostosUnitarios');
    fireEvent.click(await screen.findByRole('button', { name: '+ Agregar vigencia' }));
    await screen.findByLabelText('Valor kWh');
    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'tarifa nueva de diciembre' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('Falta el campo obligatorio «Valor kWh».')).toBeTruthy();
    llamar.mockImplementation(async (path: string, init?: { method?: string }) => {
      if (path === '/api/admin/tablas') return CAT_ENE;
      if (path.endsWith('/formulario')) return FORM_TAR;
      if (init?.method) throw new Error('Fila 1: valor fuera de rango');
      if (path.startsWith('/api/admin/tablas/')) return GRILLA;
      throw new Error(`ruta sin simular ${path}`);
    });
    fireEvent.change(screen.getByLabelText('Valor kWh'), { target: { value: '-5' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('Fila 1: valor fuera de rango')).toBeTruthy();
  });

  it('Editar de Secciones manda PUT solo de la fila cambiada', async () => {
    montar('Secciones');
    fireEvent.click(await screen.findByRole('button', { name: 'Editar' }));
    const kw = await screen.findByLabelText('Potencia kW · 2');
    expect(screen.queryByLabelText('Código · 1')).toBeNull(); // 1.ª columna solo lectura
    fireEvent.change(kw, { target: { value: '12' } });
    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'potencia de placa' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith('/api/admin/tablas/Secciones/filas/2', {
      method: 'PUT',
      body: { valores: { codigo: 'M-2', kw: 12, sistema_id: null, activo: true }, motivo: 'potencia de placa' },
    }));
    expect(llamar.mock.calls.filter((c) => c[1]?.method === 'PUT')).toHaveLength(1);
  });

  it('campos clave: varios en solo lectura en Editar y el PUT solo sale si cambia un campo no clave', async () => {
    const GUID = 7; // v2: id numérico
    const FORM_K = {
      tabla: 'Sistemas', edicion: 'VAE',
      campos: [
        { nombre: 'planta', etiqueta: 'Planta', tipo: 'texto', obligatorio: true, clave: true },
        { nombre: 'codigo', etiqueta: 'Código', tipo: 'texto', obligatorio: true, clave: true },
        { nombre: 'nombre', etiqueta: 'Nombre', tipo: 'texto', obligatorio: false },
      ],
      filasEditables: [{ id: GUID, valores: { planta: 'P1', codigo: 'L1', nombre: 'Línea 1' } }],
    };
    const base = llamar.getMockImplementation()!;
    llamar.mockImplementation(async (path: string, init?: { method?: string; body?: unknown }) => path.endsWith('/Sistemas/formulario') ? FORM_K : base(path, init));
    montar('Sistemas');
    fireEvent.click(await screen.findByRole('button', { name: '+ Agregar' }));
    expect(await screen.findByLabelText('Planta')).toBeTruthy(); // en Agregar son editables
    expect(screen.getByLabelText('Código')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Editar' }));
    const nombre = await screen.findByLabelText(`Nombre · ${GUID}`);
    expect(screen.queryByLabelText(`Planta · ${GUID}`)).toBeNull();
    expect(screen.queryByLabelText(`Código · ${GUID}`)).toBeNull();
    fireEvent.change(screen.getByLabelText('Motivo del cambio'), { target: { value: 'sin cambios reales' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(await screen.findByText('No hay filas cambiadas.')).toBeTruthy();
    expect(llamar.mock.calls.some((c) => c[1]?.method === 'PUT')).toBe(false);
    fireEvent.change(nombre, { target: { value: 'Línea uno' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith(`/api/admin/tablas/Sistemas/filas/${GUID}`, {
      method: 'PUT',
      body: { valores: { planta: 'P1', codigo: 'L1', nombre: 'Línea uno' }, motivo: 'sin cambios reales' },
    }));
  });

  it('PreciosProducto: plano con TERCERA deshabilitada, IVA calculado y POST solo de celdas cambiadas', async () => {
    montar('PreciosProducto');
    const p2 = await screen.findByLabelText('Precio sin IVA Kalahari 60×60 SEGUNDA');
    expect((screen.getByLabelText('Precio sin IVA Kalahari 60×60 TERCERA') as HTMLInputElement).disabled).toBe(true);
    expect(screen.getByLabelText('Precio sin IVA Kalahari 60×60 TERCERA').getAttribute('placeholder')).toBe('sin precio · desactivada');
    expect(screen.getByText('Con IVA 19 %')).toBeTruthy();
    expect(screen.getByText((40000 * 1.19).toLocaleString('es-CO'))).toBeTruthy();
    expect(screen.getByText('Historial')).toBeTruthy();
    fireEvent.change(p2, { target: { value: '38000' } });
    fireEvent.change(screen.getByLabelText('Motivo de las vigencias'), { target: { value: 'precio de diciembre' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar vigencias' }));
    expect(await screen.findByText('Escribe la fuente del precio.')).toBeTruthy();
    fireEvent.change(screen.getByLabelText('Fuente'), { target: { value: 'lista Corona' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar vigencias' }));
    await waitFor(() => expect(llamar).toHaveBeenCalledWith('/api/admin/tablas/PreciosProducto/filas', {
      method: 'POST',
      body: { filas: [{ producto_id: 1, formato_id: 2, calidad: 'SEGUNDA', cop_m2: 38000, desde: null, hasta: null, fuente: 'lista Corona', es_estimado: true }], motivo: 'precio de diciembre' },
    }));
  });
});

describe('Administración › Tablas · rol, sinAlta y campos solo de edición (F07)', () => {
  const cat = (tabla: string) => ({ sectores: [{ codigo: 'x', nombre: 'X', tablas: [{ tabla, queGuarda: 'q', edicion: 'VAE', vaciaPermitida: false, filas: 1, conEditor: true }] }] });
  const campos = [
    { nombre: 'codigo', etiqueta: 'Código', tipo: 'texto', obligatorio: true, clave: true },
    { nombre: 'vigente_hasta', etiqueta: 'Vigente hasta', tipo: 'fecha', obligatorio: false },
  ];
  function simular(tabla: string, extra: object = {}) {
    llamar.mockImplementation(async (path: string) => {
      if (path === '/api/admin/tablas') return cat(tabla);
      if (path.endsWith('/formulario')) return { tabla, edicion: 'VAE', campos, filasEditables: [{ id: 1, valores: { codigo: 'P-1', vigente_hasta: null } }], ...extra };
      if (path.startsWith('/api/admin/tablas/')) return { ...GRILLA, tabla };
      throw new Error('ruta sin simular ' + path);
    });
  }

  it('PlanesMantenimiento: vigente_hasta no sale en Agregar, sí en Editar', async () => {
    simular('PlanesMantenimiento');
    montar('PlanesMantenimiento');
    fireEvent.click(await screen.findByRole('button', { name: '+ Agregar' }));
    expect(await screen.findByLabelText('Código')).toBeTruthy();
    expect(screen.queryByLabelText('Vigente hasta')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Editar' }));
    expect(await screen.findByLabelText('Vigente hasta · 1')).toBeTruthy();
  });

  it('sinAlta oculta Agregar y deja Editar', async () => {
    simular('Usuarios', { sinAlta: true });
    montar('Usuarios');
    expect(await screen.findByRole('button', { name: 'Editar' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: '+ Agregar' })).toBeNull();
  });

  it('Usuarios nunca muestra Agregar (el backend responde 405), aunque no llegue sinAlta', async () => {
    simular('Usuarios');
    montar('Usuarios');
    expect(await screen.findByRole('button', { name: 'Editar' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: '+ Agregar' })).toBeNull();
  });

  it('sin rol ADMINISTRADOR no hay Agregar, Editar ni Guardar', async () => {
    sesion.rol = ['CONSULTA'];
    simular('PlanesMantenimiento');
    montar('PlanesMantenimiento');
    await screen.findByText('solo lectura · edita el ADMINISTRADOR');
    for (const n of ['+ Agregar', 'Editar', 'Guardar']) expect(screen.queryByRole('button', { name: n })).toBeNull();
  });
});
